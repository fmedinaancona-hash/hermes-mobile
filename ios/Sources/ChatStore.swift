import Foundation
import SwiftUI

@MainActor
final class ChatStore: ObservableObject {
    @Published var mensajes: [Mensaje] = []
    @Published var adjuntos: [Adjunto] = []
    @Published var enviando = false
    @Published var subiendo = false
    @Published var transcurrido = 0
    @Published var error: String?
    @Published var archivos: [ArchivoRemoto] = []
    @Published var bots: [BotRemoto] = []
    @Published var bot: String = "default"
    @Published var direccion: String {
        didSet { UserDefaults.standard.set(direccion, forKey: "hdo.direccion") }
    }
    @Published var clave: String {
        didSet { Keychain.guardar(clave, cuenta: "hdo.clave") }
    }

    private var tarea: Task<Void, Never>?
    private var trabajo: String?
    private let sesion = "iphone"

    init() {
        direccion = UserDefaults.standard.string(forKey: "hdo.direccion")
            ?? "https://TU-SERVIDOR/"
        clave = Keychain.leer(cuenta: "hdo.clave") ?? ""
        bot = UserDefaults.standard.string(forKey: "hdo.bot") ?? "default"
        mensajes = Self.leerHilo(bot: bot)
    }

    /// Acepta "TU-SERVIDOR" y lo deja como dirección completa con barra final.
    static func normalizar(_ texto: String) -> String {
        var limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !limpio.isEmpty else { return limpio }
        if !limpio.lowercased().hasPrefix("http://") && !limpio.lowercased().hasPrefix("https://") {
            limpio = "https://" + limpio
        }
        if !limpio.hasSuffix("/") { limpio += "/" }
        return limpio
    }

    var configurado: Bool {
        !clave.trimmingCharacters(in: .whitespaces).isEmpty
            && URL(string: Self.normalizar(direccion)) != nil
    }

    var nombreBotActual: String {
        if let encontrado = bots.first(where: { $0.bot == bot }) { return encontrado.nombre }
        return bot == "default" ? T("Principal") : bot
    }

    private func cliente() throws -> ClienteHermes {
        guard let url = URL(string: Self.normalizar(direccion)) else {
            throw ErrorHermes.urlInvalida
        }
        return ClienteHermes(baseURL: url,
                             clave: clave.trimmingCharacters(in: .whitespaces),
                             sesion: sesion,
                             bot: bot)
    }

    // MARK: - Bots

    func cargarBots() {
        guard configurado else { return }
        Task {
            do {
                bots = try await cliente().botsLista()
            } catch {
                // La lista de bots no es imprescindible para conversar.
            }
        }
    }

    func cambiarBot(_ nuevo: String) {
        guard nuevo != bot, !enviando else { return }
        bot = nuevo
        UserDefaults.standard.set(nuevo, forKey: "hdo.bot")
        mensajes = Self.leerHilo(bot: nuevo)
        if mensajes.isEmpty {
            mensajes = [Mensaje(autor: .sistema,
                                texto: "Hablas con \(bot == "default" ? T("Principal") : bot). Escribe lo que necesites o mándale una foto.")]
            guardarHilo()
        }
    }

    // MARK: - Envío

    func adjuntar(_ datos: Data, nombre: String, esImagen: Bool) {
        let limpio = nombre.isEmpty ? "archivo" : nombre
        adjuntos.append(Adjunto(nombre: limpio, datos: datos, esImagen: esImagen))
    }

    func quitar(_ adjunto: Adjunto) {
        adjuntos.removeAll { $0.id == adjunto.id }
    }

    func enviar(_ texto: String) {
        let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        let pendientes = adjuntos
        guard (!limpio.isEmpty || !pendientes.isEmpty), !enviando else { return }

        error = nil
        mensajes.append(Mensaje(autor: .yo, texto: limpio, adjuntos: pendientes.map { $0.nombre }))
        guardarHilo()
        adjuntos = []
        enviando = true
        subiendo = !pendientes.isEmpty
        transcurrido = 0

        tarea = Task { [weak self] in
            guard let self else { return }
            do {
                let cliente = try self.cliente()
                var rutas: [String] = []
                for adjunto in pendientes {
                    rutas.append(try await cliente.subir(adjunto))
                }
                self.subiendo = false
                let nuevo = try await cliente.crearTrabajo(limpio, adjuntos: rutas)
                self.trabajo = nuevo.id
                let respuesta = try await self.esperar(nuevo.id, cliente: cliente)
                self.mensajes.append(Mensaje(autor: .hermes, texto: respuesta))
                self.guardarHilo()
            } catch is CancellationError {
                // Cancelado desde la pantalla: no hace falta avisar.
            } catch {
                self.subiendo = false
                let motivo = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.error = motivo
                self.mensajes.append(Mensaje(autor: .sistema,
                                             texto: "No pude completar el envío. \(motivo)"))
                self.guardarHilo()
            }
            self.trabajo = nil
            self.subiendo = false
            self.enviando = false
        }
    }

    /// Sondea el trabajo hasta que termina, para no dejar el teléfono esperando.
    private func esperar(_ id: String, cliente: ClienteHermes) async throws -> String {
        var fallos = 0
        while true {
            try await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { throw CancellationError() }
            do {
                let estado = try await cliente.estadoTrabajo(id)
                fallos = 0
                transcurrido = Int(estado.segundos)
                switch estado.estado {
                case "listo":
                    let limpia = estado.respuesta.trimmingCharacters(in: .whitespacesAndNewlines)
                    if limpia.isEmpty { throw ErrorHermes.vacia }
                    return limpia
                case "error", "expirado", "cancelado":
                    let detalle = estado.error.isEmpty ? estado.estado : estado.error
                    throw ErrorHermes.servidor(-2, detalle)
                default:
                    continue
                }
            } catch ErrorHermes.servidor(let codigo, _) where codigo >= 500 {
                // Un reinicio del canal devuelve 502/504 un instante: el turno sigue
                // vivo en el servidor, así que se reintenta en vez de pintar el error.
                fallos += 1
                if fallos >= 20 { throw ErrorHermes.servidor(codigo, nil) }
            } catch let conocido as ErrorHermes {
                throw conocido
            } catch {
                fallos += 1
                if fallos >= 5 { throw error }
            }
        }
    }

    func cancelar() {
        let pendiente = trabajo
        tarea?.cancel()
        tarea = nil
        enviando = false
        subiendo = false
        transcurrido = 0
        trabajo = nil
        if let pendiente, let cliente = try? cliente() {
            Task { await cliente.cancelarTrabajo(pendiente) }
        }
        mensajes.append(Mensaje(autor: .sistema, texto: T("Trabajo cancelado.")))
        guardarHilo()
    }

    // MARK: - Conexión y archivos

    func probarConexion() {
        Task {
            let direccionUsada = Self.normalizar(direccion)
            do {
                let detalle = try await cliente().saludar()
                if detalle == nil {
                    error = nil
                    mensajes.append(Mensaje(autor: .sistema,
                                            texto: "Conexión verificada con \(direccionUsada)"))
                } else {
                    error = detalle
                    mensajes.append(Mensaje(autor: .sistema,
                                            texto: "El servidor contestó, pero no como se esperaba. \(detalle ?? "")"))
                }
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                mensajes.append(Mensaje(autor: .sistema,
                                        texto: "No pude llegar a \(direccionUsada). \(self.error ?? "")"))
            }
            guardarHilo()
        }
    }

    func cargarArchivos() {
        Task {
            do {
                archivos = try await cliente().archivos()
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    func urlArchivo(_ archivo: ArchivoRemoto) -> URL? {
        try? cliente().urlArchivo(archivo.ruta)
    }

    func limpiarConversacion() {
        mensajes.removeAll()
        guardarHilo()
    }

    // MARK: - Hilo guardado en el teléfono

    private func guardarHilo() {
        guard let datos = try? JSONEncoder().encode(mensajes) else { return }
        UserDefaults.standard.set(datos, forKey: "hdo.hilo.\(bot)")
    }

    private static func leerHilo(bot: String) -> [Mensaje] {
        guard let datos = UserDefaults.standard.data(forKey: "hdo.hilo.\(bot)"),
              let lista = try? JSONDecoder().decode([Mensaje].self, from: datos) else {
            return []
        }
        return lista
    }
}
