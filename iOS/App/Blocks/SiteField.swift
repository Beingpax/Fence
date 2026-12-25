import SwiftUI

struct SiteEntry: Equatable {
    var text = ""
    var problem: String?

    mutating func add(to sites: inout [String]) -> Bool {
        problem = nil
        for entry in text.split(whereSeparator: { $0 == "," || $0.isWhitespace }).map(String.init) {
            guard let address = WebsiteAddress(entry: entry), address.host.contains(".") else {
                problem = "“\(entry)” isn’t a site. Try something like youtube.com."
                return false
            }
            // iOS blocks whole sites only, so a page would quietly block more than was asked.
            guard address.isDomainOnly else {
                problem = "iOS can only block whole sites. Add \(address.host) instead?"
                return false
            }
            if !sites.contains(address.host) { sites.append(address.host) }
        }
        text = ""
        return true
    }
}

struct SiteField: View {
    @Binding var entry: SiteEntry
    let add: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Add a site, like youtube.com", text: $entry.text)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done)
                    .onSubmit(add)
                    .onChange(of: entry.text) { entry.problem = nil }
                if !entry.text.isEmpty { Button("Add", action: add).fontWeight(.semibold) }
            }
            if let problem = entry.problem { Text(problem).font(.footnote).foregroundStyle(.red) }
        }
    }
}
