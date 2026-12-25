import SwiftUI

struct BlocksView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: FenceBlock?
    @State private var creating: FenceBlock?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(model.state.blocks) { block in
                        BlockRow(block: block) { editing = block }.clipShape(.rect(cornerRadius: Metrics.cardRadius, style: .continuous))
                    }
                }
                .padding(Metrics.side)
                .column()
            }
            .background(Palette.page)
            .overlay { if model.state.blocks.isEmpty { empty } }
            .navigationTitle("Blocks")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New block", systemImage: "plus") { creating = FenceBlock() }
                }
            }
            .sheet(item: $editing) { BlockEditor(block: $0, isNew: false).environment(model) }
            .sheet(item: $creating) { BlockEditor(block: $0, isNew: true).environment(model) }
        }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            LumiAtFence(mood: .thinking, isUp: false).frame(maxWidth: 260).clipShape(.rect(cornerRadius: 24))
            Text("No blocks yet").font(.rounded(.title2, .bold))
            BigButton(title: "New block") { creating = FenceBlock() }.fixedSize(horizontal: true, vertical: false).padding(.top, 6)
        }
        .padding(32)
    }
}
