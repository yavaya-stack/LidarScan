import SwiftUI
import RealityKit
import QuickLook

struct ScanDetailView: View {
    let scan: Scan
    @State private var preview: URL?
    @State private var extents: SIMD3<Float>?   // Meter
    @State private var stl: URL?
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        List {
            Section {
                Button { preview = scan.url } label: { Label("3D-Ansicht / AR", systemImage: "arkit") }
                if let e = extents {
                    LabeledContent("Maße B × H × T", value: sizeText(e))
                }
            }
            Section("Export") {
                ShareLink(item: scan.url) { Label("USDZ teilen", systemImage: "square.and.arrow.up") }
                if let stl {
                    ShareLink(item: stl) { Label("STL teilen", systemImage: "square.and.arrow.up") }
                } else {
                    Button { Task { await makeSTL() } } label: {
                        if busy { ProgressView("STL wird erzeugt") }
                        else { Label("STL erzeugen (mm)", systemImage: "printer") }
                    }
                    .disabled(busy || extents == nil)
                }
            }
            if let errorText {
                Section { Text(errorText).foregroundStyle(.red) }
            }
        }
        .navigationTitle(scan.name)
        .navigationBarTitleDisplayMode(.inline)
        .quickLookPreview($preview)
        .task { await measure() }
    }

    private func sizeText(_ e: SIMD3<Float>) -> String {
        let mm = e * 1000
        return String(format: "%.0f × %.0f × %.0f mm", mm.x, mm.y, mm.z)
    }

    private func measure() async {
        do {
            let entity = try await Entity(contentsOf: scan.url)
            extents = entity.visualBounds(relativeTo: nil).extents
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func makeSTL() async {
        guard let extents else { return }
        busy = true
        defer { busy = false }
        let source = scan.url
        let target = URL.temporaryDirectory.appending(path: scan.name + ".stl")
        do {
            try await Task.detached(priority: .userInitiated) {
                try STLExporter.export(usdz: source, to: target, realExtent: extents.max())
            }.value
            stl = target
        } catch {
            errorText = error.localizedDescription
        }
    }
}
