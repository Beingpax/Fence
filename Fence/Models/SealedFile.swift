import CryptoKit
import Foundation

/// A saved file that can't be deleted or edited to get out of a lock.
///
/// Every save is numbered, sealed and kept twice (`blocks.json` and `blocks.backup.json`).
/// A file that's missing, unreadable, edited by hand or older than the newest save known is
/// put back from that save, whether it's this process's own or the second copy.
///
/// The seal is one line above the JSON, so the rest stays readable: `tail -n +2 blocks.json`.
/// Its key ships inside the app: this stops a text editor, not a programmer.
struct SealedFile<Value: Codable & Equatable> {
    let url: URL
    private(set) var value: Value

    private var version: UInt64 = 0
    private var stamp: FileStamp?
    private var hasLoaded = false
    /// The newest save isn't safely on disk: it was damaged, or isn't sealed yet.
    private var needsSaving = false

    init(url: URL, empty: Value) {
        self.url = url
        value = empty
    }

    private var backupURL: URL { url.deletingPathExtension().appendingPathExtension("backup.json") }

    /// Keeps the other process out until it's released. Hold it to reload and save as one step.
    func lock() throws -> ProcessLease {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return try ProcessLease(url: url.appendingPathExtension("lock"), wait: true)
    }

    /// Takes in the newest save. Returns `true` when the file has to be written again:
    /// take the lock, reload once more, and save if it still says so.
    ///
    /// `acceptsEdits` is given the newest save known and says whether a change made outside
    /// Fence may stand. It may while nothing is locked, since the app would allow it too.
    mutating func reload(acceptsEdits: (Value) -> Bool) throws -> Bool {
        let onDisk = FileStamp(url)
        guard !hasLoaded || needsSaving || onDisk != stamp else { return false }

        let data = try? Data(contentsOf: url)
        let file = data.flatMap(Self.unseal)
        if hasLoaded, let file, file.version >= version {
            adopt(file, stamp: onDisk)
            return false
        }

        // First load, or something is wrong with the file: the second copy has a say.
        var newest: Copy? = hasLoaded ? Copy(version: version, value: value) : nil
        if let backup = (try? Data(contentsOf: backupURL)).flatMap(Self.unseal), backup.version > newest?.version ?? 0 {
            newest = backup
        }
        if let file, file.version >= newest?.version ?? 0 {
            adopt(file, stamp: onDisk)
            return false
        }
        guard let newest else {
            // Nothing sealed anywhere: a first launch, or a save from before seals. One that
            // can't be read is left alone.
            guard onDisk != nil else {
                hasLoaded = true
                return false
            }
            let older = try Self.decode(Self.content(of: Data(contentsOf: url)))
            adopt(Copy(version: 0, value: older), stamp: onDisk, needsSaving: true)
            return true
        }
        if let data, acceptsEdits(newest.value), let edited = try? Self.decode(Self.content(of: data)) {
            adopt(Copy(version: newest.version, value: edited), stamp: onDisk, needsSaving: true)
        } else {
            adopt(newest, stamp: onDisk, needsSaving: true)
        }
        return true
    }

    mutating func save(_ newValue: Value) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let sealed = Self.seal(try encoder.encode(newValue), version: version + 1)
        try sealed.write(to: url, options: .atomic)
        version += 1
        value = newValue
        stamp = FileStamp(url)
        hasLoaded = true
        needsSaving = false
        // The save itself is done. A failed second copy is replaced by the next one.
        try? sealed.write(to: backupURL, options: .atomic)
    }

    private mutating func adopt(_ copy: Copy, stamp: FileStamp?, needsSaving: Bool = false) {
        version = copy.version
        value = copy.value
        self.stamp = stamp
        self.needsSaving = needsSaving
        hasLoaded = true
    }

    // MARK: Sealing

    private struct Copy {
        let version: UInt64
        let value: Value
    }

    private static var mark: String { "fence-seal" }

    private static func seal(_ content: Data, version: UInt64) -> Data {
        Data("\(mark) \(version) \(signature(of: content, version: version))\n".utf8) + content
    }

    /// The save inside, or `nil` when the seal is missing or doesn't match.
    private static func unseal(_ data: Data) -> Copy? {
        guard let line = header(of: data) else { return nil }
        let parts = line.split(separator: " ").map(String.init)
        guard parts.count == 3, let version = UInt64(parts[1]) else { return nil }
        let json = content(of: data)
        guard parts[2] == signature(of: json, version: version), let value = try? decode(json) else { return nil }
        return Copy(version: version, value: value)
    }

    private static func header(of data: Data) -> String? {
        guard data.starts(with: Data(mark.utf8)), let end = data.firstIndex(of: 0x0A) else { return nil }
        return String(data: data[..<end], encoding: .utf8)
    }

    /// The JSON, without the seal above it.
    private static func content(of data: Data) -> Data {
        guard header(of: data) != nil, let end = data.firstIndex(of: 0x0A) else { return data }
        return Data(data[data.index(after: end)...])
    }

    private static func decode(_ content: Data) throws -> Value {
        try JSONDecoder().decode(Value.self, from: content)
    }

    private static func signature(of content: Data, version: UInt64) -> String {
        let key = SymmetricKey(data: Data("com.prakashjoshipax.Fence.saves".utf8))
        let code = HMAC<SHA256>.authenticationCode(for: Data("\(version)\n".utf8) + content, using: key)
        return code.map { String(format: "%02x", $0) }.joined()
    }
}

/// Which version of a file is on disk, so an unchanged one is never read again.
private struct FileStamp: Equatable {
    private let inode: UInt64
    private let size: Int64
    private let seconds: Int
    private let nanoseconds: Int

    init?(_ url: URL) {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        inode = UInt64(info.st_ino)
        size = Int64(info.st_size)
        seconds = info.st_mtimespec.tv_sec
        nanoseconds = info.st_mtimespec.tv_nsec
    }
}
