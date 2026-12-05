import Foundation

/// Traducciones de la interfaz. Sigue el idioma del teléfono y, si no hay
/// traducción, cae al inglés y después al texto original en español.
enum Textos {
    static let idioma: String = {
        let preferido = Locale.preferredLanguages.first ?? "es"
        let codigo = String(preferido.prefix(2)).lowercased()
        return ["es", "en", "fr"].contains(codigo) ? codigo : "en"
    }()

    private static let tabla: [String: [String: String]] = [
        "en": [
            "Chat": "Chat",
            "Archivos": "Files",
            "Ajustes": "Settings",
            "Escribe aquí": "Type here",
            "Adjuntar": "Attach",
            "Foto o video": "Photo or video",
            "Archivo": "File",
            "Cancelar": "Cancel",
            "Cerrar": "Close",
            "Entendido": "Got it",
            "Aviso": "Notice",
            "Listo": "Done",
            "Micrófono": "Microphone",
            "Grabar nota de voz": "Record a voice note",
            "Detener y enviar": "Stop and send",
            "Grabando": "Recording",
            "Escríbeme o mándame una nota de voz.": "Write to me or send a voice note.",
            "Los mensajes llegan al servidor y la respuesta vuelve aquí. Si algo tarda, es que está trabajando.":
                "Messages go to the server and the reply comes back here. If it takes a while, it is working.",
            "Para mandar notas de voz hay que dar permiso al micrófono en Ajustes del teléfono.":
                "To send voice notes, allow the microphone in the phone settings.",
            "Servidor": "Server",
            "Clave": "Key",
            "Clave de acceso": "Access key",
            "Mostrar la clave": "Show the key",
            "La dirección tiene que empezar por https.": "The address must start with https.",
            "Se guarda en el llavero del teléfono, no en las preferencias.":
                "Stored in the phone keychain, not in preferences.",
            "Probar conexión": "Test connection",
            "Vaciar la conversación": "Clear the conversation",
            "Vaciar": "Clear",
            "No borra nada en el servidor.": "Nothing is deleted on the server.",
            "Versión": "Version",
            "Sin archivos todavía": "No files yet",
            "Aquí aparecen los documentos que se generen del lado del servidor.":
                "Documents created on the server show up here.",
            "Actualizar": "Refresh",
            "Actualizar lista": "Refresh list",
            "Actualizar lista de bots": "Refresh bot list",
            "Abrir": "Open",
            "Compartir": "Share",
            "Puedes abrirlo en el navegador o mandarlo a otra app.":
                "You can open it in the browser or send it to another app.",
            "Elegir bot": "Choose bot",
            "Principal": "Default",
            "Sin bots todavía": "No bots yet",
            "Trabajo cancelado.": "Job cancelled.",
        ],
        "fr": [
            "Chat": "Discussion",
            "Archivos": "Fichiers",
            "Ajustes": "Réglages",
            "Escribe aquí": "Écrivez ici",
            "Adjuntar": "Joindre",
            "Foto o video": "Photo ou vidéo",
            "Archivo": "Fichier",
            "Cancelar": "Annuler",
            "Cerrar": "Fermer",
            "Entendido": "Compris",
            "Aviso": "Avis",
            "Listo": "Terminé",
            "Micrófono": "Microphone",
            "Grabar nota de voz": "Enregistrer une note vocale",
            "Detener y enviar": "Arrêter et envoyer",
            "Grabando": "Enregistrement",
            "Escríbeme o mándame una nota de voz.": "Écrivez-moi ou envoyez une note vocale.",
            "Los mensajes llegan al servidor y la respuesta vuelve aquí. Si algo tarda, es que está trabajando.":
                "Les messages partent au serveur et la réponse revient ici. Si cela prend du temps, il travaille.",
            "Para mandar notas de voz hay que dar permiso al micrófono en Ajustes del teléfono.":
                "Pour envoyer des notes vocales, autorisez le microphone dans les réglages du téléphone.",
            "Servidor": "Serveur",
            "Clave": "Clé",
            "Clave de acceso": "Clé d'accès",
            "Mostrar la clave": "Afficher la clé",
            "La dirección tiene que empezar por https.": "L'adresse doit commencer par https.",
            "Se guarda en el llavero del teléfono, no en las preferencias.":
                "Conservée dans le trousseau du téléphone, pas dans les préférences.",
            "Probar conexión": "Tester la connexion",
            "Vaciar la conversación": "Vider la conversation",
            "Vaciar": "Vider",
            "No borra nada en el servidor.": "Rien n'est supprimé sur le serveur.",
            "Versión": "Version",
            "Sin archivos todavía": "Aucun fichier",
            "Aquí aparecen los documentos que se generen del lado del servidor.":
                "Les documents créés sur le serveur apparaissent ici.",
            "Actualizar": "Actualiser",
            "Actualizar lista": "Actualiser la liste",
            "Actualizar lista de bots": "Actualiser la liste des bots",
            "Abrir": "Ouvrir",
            "Compartir": "Partager",
            "Puedes abrirlo en el navegador o mandarlo a otra app.":
                "Vous pouvez l'ouvrir dans le navigateur ou l'envoyer à une autre app.",
            "Elegir bot": "Choisir le bot",
            "Principal": "Par défaut",
            "Sin bots todavía": "Aucun bot",
            "Trabajo cancelado.": "Tâche annulée.",
        ],
    ]

    static func t(_ clave: String) -> String {
        if idioma == "es" { return clave }
        return tabla[idioma]?[clave] ?? tabla["en"]?[clave] ?? clave
    }
}

/// Atajo: T("Adjuntar") devuelve el texto en el idioma del teléfono.
func T(_ clave: String) -> String { Textos.t(clave) }
