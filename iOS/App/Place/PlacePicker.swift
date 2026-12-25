import MapKit
import SwiftUI

struct PlacePicker: View {
    var start: Place?
    let onPick: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @State private var place = Place(latitude: 0, longitude: 0)
    @State private var camera = MapCameraPosition.automatic
    @State private var pointsPerMetre = 0.0
    @State private var hasMoved = false
    @State private var search = ""
    @State private var results: [MKMapItem] = []
    @State private var isFinding = false
    @State private var note: String?
    @State private var isEditing = false
    @FocusState private var naming: Bool

    private static let names = [("Work", "briefcase.fill"), ("School", "graduationcap.fill"), ("Home", "house.fill"), ("Library", "books.vertical.fill")]

    var body: some View {
        map
            .safeAreaInset(edge: .bottom, spacing: 0) { card }
            .overlay { if !search.isEmpty { resultList } }
            .navigationTitle("Pick a place")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search for a place")
            .task(id: search) { await find() }
            .task {
                if let start { place = start; show(start.coordinate, animated: false) }
                else if PlaceWatcher.shared.canLook { await goHere() }
            }
    }

    // MARK: Map

    private var map: some View {
        GeometryReader { space in
            Map(position: $camera, interactionModes: [.pan, .zoom]) { UserAnnotation() }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .mapControlVisibility(.hidden)
                .onMapCameraChange(frequency: .continuous) { context in
                    let centre = context.region.center
                    place.latitude = centre.latitude
                    place.longitude = centre.longitude
                    let metres = context.region.span.longitudeDelta * 111_320 * cos(centre.latitude * .pi / 180)
                    pointsPerMetre = metres > 0 ? space.size.width / metres : 0
                }
                .overlay {
                    let width = min(space.size.width * 3, max(12, place.radius * 2 * pointsPerMetre))
                    ZStack {
                        Circle().fill(Palette.accentSolid.opacity(0.16))
                        Circle().strokeBorder(Palette.accentSolid, lineWidth: 2.5)
                        Image(systemName: "mappin.circle.fill").font(.title).foregroundStyle(.white, Palette.accentSolid).shadow(radius: 3, y: 1)
                    }
                    .frame(width: width, height: width)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .overlay(alignment: .bottomTrailing) {
                    RoundButton(symbol: isFinding ? "ellipsis" : "location.fill", label: "Where I am now") { Task { await goHere() } }.disabled(isFinding).padding(16)
                }
        }
        .ignoresSafeArea(.keyboard)
    }

    private func show(_ coordinate: CLLocationCoordinate2D, animated: Bool = true) {
        hasMoved = true
        let size = place.radius * 3.4
        let next = MapCameraPosition.region(MKCoordinateRegion(center: coordinate, latitudinalMeters: size, longitudinalMeters: size))
        withAnimation(animated && !reduceMotion ? .smooth(duration: 0.8) : nil) { camera = next }
    }

    private func goHere() async {
        isFinding = true
        defer { isFinding = false }
        note = nil
        await PlaceWatcher.shared.askToLook()
        guard PlaceWatcher.shared.canLook else { return note = "Location is off for Fence. Search for the place instead." }
        guard let here = await PlaceWatcher.here() else { return note = "Couldn’t find where you are. Search for the place instead." }
        show(here.coordinate)
    }

    // MARK: Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let note { Label(note, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.secondary) }
            let line = largeType ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
            line {
                HStack(spacing: 14) {
                    IconTile(symbol: Self.names.first { $0.0 == place.name }?.1 ?? "mappin", color: .indigo, size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name.isEmpty ? "This place" : place.name).font(.rounded(.title3, .bold)).lineLimit(2)
                        Text("\(size) around it").font(.subheadline).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { isEditing.toggle(); if !isEditing { naming = false } } label: {
                    Text(isEditing ? "OK" : "Rename").font(.rounded(.subheadline, .semibold)).foregroundStyle(.primary).fixedSize()
                        .padding(.horizontal, 16).frame(minHeight: 44).background(Palette.well, in: .capsule).contentShape(.capsule)
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Its name and the size of the circle")
            }
            if isEditing || place.name.isEmpty { suggestions.transition(.opacity) }
            if isEditing { details.transition(.opacity) }
            BigButton(title: "Use this place") {
                naming = false
                Task {
                    await PlaceWatcher.shared.ask()
                    onPick(place)
                    dismiss()
                }
            }
            .disabled(!hasMoved && pointsPerMetre < 0.02)
        }
        .padding(18)
        .background(Palette.card, in: .rect(cornerRadius: 36, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 18, y: 6)
        .column()
        .padding(.horizontal, 10)
        .padding(.bottom, naming ? 10 : 0)
        .animation(.smooth(duration: 0.3), value: isEditing)
        .animation(.smooth(duration: 0.3), value: place.name.isEmpty)
    }

    private var suggestions: some View {
        FlowLayout {
            ForEach(Self.names, id: \.0) { name, _ in
                Button { naming = false; place.name = name } label: {
                    Text(name).font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(minHeight: 44)
                        .foregroundStyle(place.name == name ? Color.white : .primary)
                        .background(place.name == name ? AnyShapeStyle(Palette.accentSolid) : AnyShapeStyle(Palette.well), in: .capsule)
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(place.name == name ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var details: some View {
        TextField("Name, like Work", text: $place.name)
            .font(.rounded(.title3, .semibold)).focused($naming).submitLabel(.done)
            .padding(.horizontal, 14).frame(minHeight: 48)
            .background(Palette.well, in: .rect(cornerRadius: 14, style: .continuous))
        HStack(spacing: 14) {
            Text(size).font(.subheadline.weight(.medium)).monospacedDigit().contentTransition(.numericText()).frame(minWidth: 64, alignment: .leading)
            Slider(value: Binding(get: { place.radius }, set: { place.radius = $0; show(place.coordinate, animated: false) }), in: Place.radii, step: 50) { Text("Size of the circle") }
                .tint(Palette.accentSolid)
                .accessibilityValue(size)
        }
    }

    private var size: String {
        Measurement(value: place.radius, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road))
    }

    // MARK: Search

    private var resultList: some View {
        List(results, id: \.self) { item in
            Button {
                if place.name.isEmpty { place.name = item.name ?? "" }
                search = ""
                show(item.location.coordinate)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name ?? "Unnamed place").foregroundStyle(Color.primary)
                    if let address = item.address?.shortAddress ?? item.address?.fullAddress { Text(address).font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
        .listStyle(.plain)
        .background(Palette.card)
    }

    private func find() async {
        let words = search.trimmingCharacters(in: .whitespaces)
        guard words.count > 1 else { return results = [] }
        try? await Task.sleep(for: .seconds(0.35))
        guard !Task.isCancelled else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = words
        if let region = camera.region { request.region = region }
        guard let found = try? await MKLocalSearch(request: request).start(), !Task.isCancelled else { return }
        results = found.mapItems
    }
}

struct PlaceMap: View {
    let place: Place
    var height: CGFloat = 130

    var body: some View {
        let size = place.radius * 3.2
        Map(initialPosition: .region(MKCoordinateRegion(center: place.coordinate, latitudinalMeters: size, longitudinalMeters: size)), interactionModes: []) {
            MapCircle(center: place.coordinate, radius: place.radius).foregroundStyle(Palette.accentSolid.opacity(0.18)).stroke(Palette.accentSolid, lineWidth: 2.5)
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .id("\(place.latitude),\(place.longitude),\(place.radius)")
        .frame(height: height)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("Map of \(place.title)")
    }
}

extension View {
    func locationAlert(_ block: Binding<FenceBlock?>) -> some View {
        alert("Fence can’t see where you are", isPresented: Binding(get: { block.wrappedValue != nil }, set: { if !$0 { block.wrappedValue = nil } })) {
            Button("Open Settings", action: PlaceWatcher.openSettings)
            Button("Not now", role: .cancel) {}
        } message: {
            Text("To know when you get there and when you leave, it needs Location set to Always, with Precise Location on.")
        }
    }
}
