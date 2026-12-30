import SwiftUI
import RoomPlan
import UIKit

/// RoomCaptureViewDelegate verlangt NSCoding, daher NSObject und die beiden Coder-Methoden.
@objc(LidarScanRoomController)
final class RoomController: NSObject, ObservableObject, RoomCaptureViewDelegate {
    enum Phase: Equatable { case scanning, processing, review, failed(String) }

    @Published var phase: Phase = .scanning
    private var room: CapturedRoom?
    private weak var captureView: RoomCaptureView?

    override init() { super.init() }
    required init?(coder: NSCoder) { super.init() }
    func encode(with coder: NSCoder) {}

    @MainActor func attach(_ view: RoomCaptureView) {
        captureView = view
        view.delegate = self
        view.captureSession.run(configuration: RoomCaptureSession.Configuration())
        UIApplication.shared.isIdleTimerDisabled = true
    }

    @MainActor func finish() {
        phase = .processing
        captureView?.captureSession.stop()
    }

    @MainActor func close() {
        if phase == .scanning { captureView?.captureSession.stop() }
        UIApplication.shared.isIdleTimerDisabled = false
    }

    @MainActor func save() -> Bool {
        guard let room else { return false }
        do {
            try room.export(to: ScanStore.newModelURL(.room), exportOptions: .mesh)
            return true
        } catch {
            phase = .failed(error.localizedDescription)
            return false
        }
    }

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool {
        if let error { report(error) }
        return error == nil
    }

    func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {
        if let error { report(error); return }
        DispatchQueue.main.async {
            self.room = processedResult
            self.phase = .review
        }
    }

    private func report(_ error: any Error) {
        let text = error.localizedDescription
        DispatchQueue.main.async { self.phase = .failed(text) }
    }
}

private struct RoomCaptureContainer: UIViewRepresentable {
    let controller: RoomController

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        controller.attach(view)
        return view
    }

    func updateUIView(_ view: RoomCaptureView, context: Context) {}
}

struct RoomScanView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = RoomController()

    var body: some View {
        ZStack(alignment: .bottom) {
            RoomCaptureContainer(controller: controller).ignoresSafeArea()
            Group {
                switch controller.phase {
                case .scanning:
                    Button("Scan beenden") { controller.finish() }
                case .processing:
                    ProgressView("Raum wird berechnet")
                case .review:
                    Button("Speichern") { if controller.save() { dismiss() } }
                case .failed(let message):
                    Text(message).padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .buttonStyle(.borderedProminent)
            .padding(.bottom, 32)
        }
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").padding(12).background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Schließen")
            .padding()
        }
        .preferredColorScheme(.dark)
        .onDisappear { controller.close() }
    }
}
