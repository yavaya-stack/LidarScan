import SwiftUI
import RealityKit
import RoomPlan

struct HomeView: View {
    @Environment(ScanStore.self) private var store
    @State private var showObject = false
    @State private var showRoom = false
    @State private var errorText: String?

    private var objectSupported: Bool {
        ObjectCaptureSession.isSupported && PhotogrammetrySession.isSupported
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Neuer Scan") {
                    Button { showObject = true } label: {
                        Label("Objekt scannen", systemImage: "cube")
                    }
                    .disabled(!objectSupported)
                    Button { showRoom = true } label: {
                        Label("Raum scannen", systemImage: "house")
                    }
                    .disabled(!RoomCaptureSession.isSupported)
                    if !objectSupported || !RoomCaptureSession.isSupported {
                        Text("Dieses Gerät unterstützt nicht alle Scan-Arten (LiDAR nötig).")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Modelle") {
                    if store.scans.isEmpty {
                        Text("Noch keine Modelle").foregroundStyle(.secondary)
                    }
                    ForEach(store.scans) { scan in
                        NavigationLink(value: scan) {
                            Label(scan.name, systemImage: scan.icon)
                        }
                    }
                    .onDelete { offsets in
                        for scan in offsets.map({ store.scans[$0] }) {
                            do { try store.delete(scan) } catch { errorText = error.localizedDescription }
                        }
                    }
                }
            }
            .navigationTitle("LidarScan")
            .navigationDestination(for: Scan.self) { ScanDetailView(scan: $0) }
            .fullScreenCover(isPresented: $showObject, onDismiss: store.reload) { ObjectScanView() }
            .fullScreenCover(isPresented: $showRoom, onDismiss: store.reload) { RoomScanView() }
            .alert("Fehler", isPresented: Binding(
                get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorText ?? "") }
        }
    }
}
