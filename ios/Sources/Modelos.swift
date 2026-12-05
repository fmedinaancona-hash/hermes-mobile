import Foundation

struct Mensaje: Identifiable, Codable, Equatable {
    enum Autor: String, Codable {
        case yo
        case hermes
        case sistema
    }

    let id: UUID
    let autor: Autor
    var texto: String
    var adjuntos: [String]
    let fecha: Date

    init(id: UUID = UUID(), autor: Autor, texto: String,
         adjuntos: [String] = [], fecha: Date = Date()) {
        self.id = id
        self.autor = autor
        self.texto = texto
        self.adjuntos = adjuntos
        self.fecha = fecha
    }
}

/// Archivo elegido en el teléfono, listo para subir.
struct Adjunto: Identifiable, Equatable {
    let id = UUID()
    let nombre: String
    let datos: Data
    let esImagen: Bool
}

struct RespuestaHermes: Decodable {
    let respuesta: String
    let segundos: Double?
}

struct RespuestaSubida: Decodable {
    let ok: Bool
    let ruta: String
    let bytes: Int
}

struct ArchivoRemoto: Decodable, Identifiable {
    var id: String { ruta }
    let nombre: String
    let ruta: String
    let bytes: Int
    let modificado: String

    var tamano: String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

struct ListaArchivos: Decodable {
    let archivos: [ArchivoRemoto]
}

// MARK: - Bots y trabajos

/// Una conversación que ya existe en el servidor.
struct SesionRemota: Decodable, Identifiable {
    let id: String
    let sesion: String
    let mensajes: Int
    let ultima: Double
}

/// Un perfil de Hermes: el bot con el que se habla.
struct BotRemoto: Decodable, Identifiable {
    var id: String { bot }
    let bot: String
    let nombre: String
    let modelo: String
    let sesiones: [SesionRemota]
}

struct ListaBots: Decodable {
    let bots: [BotRemoto]
}

/// Lo que responde el servidor al encolar un trabajo.
struct NuevoTrabajo: Decodable {
    let id: String
    let estado: String
    let adelante: Int?
}

/// Estado de un trabajo en curso o terminado.
struct Trabajo: Decodable {
    let id: String
    let estado: String
    let respuesta: String
    let error: String
    let segundos: Double
}

enum ErrorHermes: LocalizedError {
    case urlInvalida
    case sinClave
    case noAutorizado
    case servidor(Int, String?)
    case vacia

    var errorDescription: String? {
        switch self {
        case .urlInvalida: return "La dirección del servidor no es válida."
        case .sinClave: return "Falta la clave de acceso."
        case .noAutorizado: return "La clave fue rechazada por el servidor."
        case let .servidor(codigo, detalle):
            return "El servidor respondió \(codigo).\(detalle.map { " \($0)" } ?? "")"
        case .vacia: return "La respuesta llegó vacía."
        }
    }
}
