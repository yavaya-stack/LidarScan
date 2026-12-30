import Foundation
import Observation
import RealityKit
import SwiftUI
import UIKit

/// Ablauf: Fotos + LiDAR aufnehmen -> Modell auf dem iPhone berechnen -> USDZ speichern.
@MainActor @Observable
final class ObjectScanModel {
    enum Phase {
        case capturing
        case reconstructing(Double)
        case done
        case failed(String, canRetry: Bool)
    }

    private(set) var phase: Phase = .capturing
    private(set) var session: ObjectCaptureSession?

    private let folder = URL.cachesDirectory.appending(path: "scan-\(UUID().uuidString)")
    private var images: URL { folder.appending(path: "images") }
    private var checkpoints: URL { folder.appending(path: "checkpoints") }
    private var work: Task<Void, Never>?
    private var closed = false

    func start() {
        guard session == nil, work == nil else { return }
        do {
            try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: checkpoints, withIntermediateDirectories: true)
        } catch {
            phase = .failed(error.localizedDescription, canRetry: false)
            return
        }
        UIApplication.shared.isIdleTimerDisabled = true

        let session = ObjectCaptureSession()
        var config = ObjectCaptureSession.Configuration()
        config.checkpointDirectory = checkpoints
        self.session = session
        session.start(imagesDirectory: images, configuration: config)

        work = Task { [weak self] in
            for await state in session.stateUpdates {
                guard let self, !self.closed else { return }
                switch state {
                case .completed:
                    // Kamera-Session freigeben, bevor die Berechnung startet (Speicher).
                    self.session = nil
                    self.reconstruct()
                    return
                case .failed(let error):
                    self.session = nil
                    self.phase = .failed(error.localizedDescription, canRetry: false)
                    return
                default:
                    break
                }
            }
        }
    }

    func reconstruct() {
        phase = .reconstructing(0)
        work = Task { [weak self] in
            guard let self else { return }
            let temp = self.folder.appending(path: "model.usdz")
            try? FileManager.default.removeItem(at: temp)
            do {
                var config = PhotogrammetrySession.Configuration()
                config.checkpointDirectory = self.checkpoints
                let photo = try PhotogrammetrySession(input: self.images, configuration: config)
                try photo.process(requests: [.modelFile(url: temp)])

                for try await output in photo.outputs {
                    if self.closed { photo.cancel(); return }
                    switch output {
                    case .requestProgress(_, let fraction):
                        self.phase = .reconstructing(fraction)
                    case .requestError(_, let error):
                        throw error
                    case .processingCancelled:
                        throw CancellationError()
                    case .processingComplete:
                        try FileManager.default.moveItem(at: temp, to: ScanStore.newModelURL(.object))
                        self.phase = .done
                        UIApplication.shared.isIdleTimerDisabled = false
                        return
                    default:
                        break
                    }
                }
            } catch {
                if !self.closed {
                    self.phase = .failed(error.localizedDescription, canRetry: true)
                }
            }
        }
    }

    func close() {
        closed = true
        session?.cancel()
        session = nil
        work?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        try? FileManager.default.removeItem(at: folder)
    }
}
