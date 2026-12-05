import AVFoundation
import Foundation

/// Graba una nota de voz y la devuelve como datos listos para subir.
@MainActor
final class Grabador: NSObject, ObservableObject {
    @Published var grabando = false
    @Published var segundos = 0

    private var grabador: AVAudioRecorder?
    private var archivo: URL?
    private var reloj: Task<Void, Never>?

    func pedirPermiso() async -> Bool {
        await withCheckedContinuation { continuacion in
            AVAudioSession.sharedInstance().requestRecordPermission { concedido in
                continuacion.resume(returning: concedido)
            }
        }
    }

    func empezar() async throws {
        let sesion = AVAudioSession.sharedInstance()
        try sesion.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try sesion.setActive(true)

        let destino = FileManager.default.temporaryDirectory
            .appendingPathComponent("nota_\(Int(Date().timeIntervalSince1970)).m4a")
        let ajustes: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]

        let nuevo = try AVAudioRecorder(url: destino, settings: ajustes)
        nuevo.isMeteringEnabled = true
        nuevo.record()

        grabador = nuevo
        archivo = destino
        grabando = true
        segundos = 0
        reloj = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, self.grabando else { return }
                self.segundos += 1
            }
        }
    }

    /// Detiene la grabación y devuelve los datos del audio.
    func terminar() -> Data? {
        reloj?.cancel()
        reloj = nil
        grabando = false
        grabador?.stop()
        grabador = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        guard let archivo else { return nil }
        defer { try? FileManager.default.removeItem(at: archivo) }
        self.archivo = nil
        return try? Data(contentsOf: archivo)
    }

    func cancelar() {
        _ = terminar()
    }
}
