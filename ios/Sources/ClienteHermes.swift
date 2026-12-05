import Foundation

/// Habla con el canal HTTP: texto, adjuntos, bots y trabajos.
struct ClienteHermes {
    var baseURL: URL
    var clave: String
    var sesion: String = "iphone"
    var bot: String = "default"

    private struct CuerpoTexto: Encodable {
        let texto: String
        let sesion: String
        let bot: String
        let adjuntos: [String]
    }

    private struct CuerpoAdjunto: Encodable {
        let sesion: String
        let bot: String
        let nombre: String
        let tipo: String
        let datos: String
    }

    private func peticion(_ ruta: String, metodo: String = "POST") throws -> URLRequest {
        guard let url = URL(string: ruta, relativeTo: baseURL), url.scheme != nil else {
            throw ErrorHermes.urlInvalida
        }
        var p = URLRequest(url: url)
        p.httpMethod = metodo
        p.timeoutInterval = 900
        p.setValue("application/json", forHTTPHeaderField: "Content-Type")
        p.setValue("Bearer \(clave)", forHTTPHeaderField: "Authorization")
        return p
    }

    private func enviarPeticion(_ peticion: URLRequest) async throws -> Data {
        let (datos, respuesta) = try await URLSession.shared.data(for: peticion)
        guard let http = respuesta as? HTTPURLResponse else {
            throw ErrorHermes.servidor(-1, nil)
        }
        switch http.statusCode {
        case 200...299: return datos
        case 401, 403: throw ErrorHermes.noAutorizado
        default:
            throw ErrorHermes.servidor(http.statusCode, String(data: datos, encoding: .utf8))
        }
    }

    /// Sube un archivo y devuelve la ruta en el servidor.
    func subir(_ adjunto: Adjunto) async throws -> String {
        guard !clave.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ErrorHermes.sinClave
        }
        var p = try peticion("adjuntar")
        p.timeoutInterval = 300
        let cuerpo = CuerpoAdjunto(
            sesion: sesion,
            bot: bot,
            nombre: adjunto.nombre,
            tipo: adjunto.esImagen ? "image" : "archivo",
            datos: adjunto.datos.base64EncodedString()
        )
        p.httpBody = try JSONEncoder().encode(cuerpo)
        let datos = try await enviarPeticion(p)
        return try JSONDecoder().decode(RespuestaSubida.self, from: datos).ruta
    }

    /// Encola un turno y vuelve al instante con el identificador del trabajo.
    func crearTrabajo(_ texto: String, adjuntos: [String] = []) async throws -> NuevoTrabajo {
        guard !clave.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ErrorHermes.sinClave
        }
        var p = try peticion("trabajo")
        p.timeoutInterval = 60
        p.httpBody = try JSONEncoder().encode(
            CuerpoTexto(texto: texto, sesion: sesion, bot: bot, adjuntos: adjuntos)
        )
        let datos = try await enviarPeticion(p)
        return try JSONDecoder().decode(NuevoTrabajo.self, from: datos)
    }

    func estadoTrabajo(_ id: String) async throws -> Trabajo {
        var p = try peticion("trabajo/\(id)", metodo: "GET")
        p.timeoutInterval = 25
        let datos = try await enviarPeticion(p)
        return try JSONDecoder().decode(Trabajo.self, from: datos)
    }

    func cancelarTrabajo(_ id: String) async {
        guard var p = try? peticion("trabajo/\(id)/cancelar", metodo: "POST") else { return }
        p.timeoutInterval = 15
        p.httpBody = Data("{}".utf8)
        _ = try? await URLSession.shared.data(for: p)
    }

    /// Turno síncrono, por si el teléfono no quiere sondear.
    func enviar(_ texto: String, adjuntos: [String] = []) async throws -> RespuestaHermes {
        guard !clave.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ErrorHermes.sinClave
        }
        var p = try peticion("hablar")
        p.httpBody = try JSONEncoder().encode(
            CuerpoTexto(texto: texto, sesion: sesion, bot: bot, adjuntos: adjuntos)
        )
        let datos = try await enviarPeticion(p)
        let respuesta = try JSONDecoder().decode(RespuestaHermes.self, from: datos)
        guard !respuesta.respuesta.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ErrorHermes.vacia
        }
        return respuesta
    }

    func botsLista() async throws -> [BotRemoto] {
        var p = try peticion("bots", metodo: "GET")
        p.timeoutInterval = 40
        let datos = try await enviarPeticion(p)
        return try JSONDecoder().decode(ListaBots.self, from: datos).bots
    }

    func archivos() async throws -> [ArchivoRemoto] {
        var p = try peticion("archivos", metodo: "GET")
        p.timeoutInterval = 30
        let datos = try await enviarPeticion(p)
        return try JSONDecoder().decode(ListaArchivos.self, from: datos).archivos
    }

    /// Comprueba que el servidor responde. Devuelve nil si todo bien, o el motivo.
    func saludar() async throws -> String? {
        var p = try peticion("salud", metodo: "GET")
        p.timeoutInterval = 20
        let (_, respuesta) = try await URLSession.shared.data(for: p)
        guard let http = respuesta as? HTTPURLResponse else {
            return "respuesta sin código HTTP"
        }
        return http.statusCode == 200 ? nil : "código \(http.statusCode)"
    }

    /// URL de un archivo, para abrirlo o compartirlo. Los adjuntos piden la clave
    /// en la propia dirección porque Safari y la hoja de compartir no mandan cabeceras.
    func urlArchivo(_ ruta: String) -> URL? {
        let codificada = ruta.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ruta
        var texto = "descarga/\(codificada)"
        if ruta.hasPrefix("adjuntos/") {
            texto += "?clave=\(clave)"
        }
        return URL(string: texto, relativeTo: baseURL)
    }
}
