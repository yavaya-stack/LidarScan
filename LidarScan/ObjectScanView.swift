import SwiftUI
import RealityKit

struct ObjectScanView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = ObjectScanModel()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch model.phase {
            case .capturing:
                if let session = model.session {
                    ObjectCaptureView(session: session).ignoresSafeArea()
                    CaptureControls(session: session)
                }
            case .reconstructing(let progress):
                VStack(spacing: 16) {
                    ProgressView(value: progress)
                    Text("Modell wird berechnet: \(Int(progress * 100)) %")
                    Text("App geöffnet lassen.").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(32)
            case .done:
                VStack(spacing: 16) {
                    Label("Modell gespeichert", systemImage: "checkmark.circle").font(.title2)
                    Button("Fertig") { dismiss() }.buttonStyle(.borderedProminent)
                }
            case .failed(let message, let canRetry):
                VStack(spacing: 16) {
                    Label("Fehlgeschlagen", systemImage: "exclamationmark.triangle").font(.title2)
                    Text(message).multilineTextAlignment(.center)
                    if canRetry {
                        Button("Berechnung wiederholen") { model.reconstruct() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding(32)
            }
        }
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").padding(12).background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Schließen")
            .padding()
        }
        .preferredColorScheme(.dark)
        .onAppear { model.start() }
        .onDisappear { model.close() }
    }
}

private struct CaptureControls: View {
    let session: ObjectCaptureSession
    private let minimumShots = 20

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            if let hint { capsule(hint) }
            controls
        }
        .padding(.horizontal)
        .padding(.bottom, 24)
    }

    @ViewBuilder private var controls: some View {
        switch session.state {
        case .ready:
            capsule("Objekt in die Bildmitte nehmen")
            Button("Objekt erkennen") { _ = session.startDetecting() }
                .buttonStyle(.borderedProminent)
        case .detecting:
            capsule("Rahmen am Objekt ausrichten")
            HStack {
                Button("Zurück") { _ = session.resetDetection() }.buttonStyle(.bordered)
                Button("Aufnahme starten") { session.startCapturing() }.buttonStyle(.borderedProminent)
            }
        case .capturing:
            if session.userCompletedScanPass {
                capsule("Runde fertig (\(session.numberOfShotsTaken) Fotos)")
                HStack {
                    Button("Andere Höhe") { session.beginNewScanPass() }
                    if !session.feedback.contains(.objectNotFlippable) {
                        Button("Umdrehen") { session.beginNewScanPassAfterFlip() }
                    }
                }
                .buttonStyle(.bordered)
                Button("Modell berechnen") { session.finish() }.buttonStyle(.borderedProminent)
            } else {
                capsule("Langsam ums Objekt gehen – \(session.numberOfShotsTaken) Fotos")
                if session.numberOfShotsTaken >= minimumShots {
                    Button("Vorzeitig berechnen") { session.finish() }.buttonStyle(.bordered)
                }
            }
        case .finishing:
            ProgressView("Fotos werden gespeichert")
        default:
            ProgressView()
        }
    }

    private var hint: String? {
        let f = session.feedback
        if f.contains(.environmentTooDark) { return "Zu dunkel" }
        if f.contains(.environmentLowLight) { return "Mehr Licht wäre besser" }
        if f.contains(.movingTooFast) { return "Langsamer bewegen" }
        if f.contains(.objectTooClose) { return "Weiter weg" }
        if f.contains(.objectTooFar) { return "Näher ran" }
        if f.contains(.outOfFieldOfView) { return "Objekt nicht im Bild" }
        return nil
    }

    private func capsule(_ text: String) -> some View {
        Text(text)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
    }
}
