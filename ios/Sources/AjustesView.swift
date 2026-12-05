import SwiftUI

struct AjustesView: View {
    @EnvironmentObject private var store: ChatStore
    @Environment(\.dismiss) private var cerrar
    @State private var confirmandoBorrado = false
    @State private var mostrandoClave = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://tu-servidor/", text: $store.direccion)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text(T("Servidor"))
                } footer: {
                    Text(T("La dirección tiene que empezar por https."))
                }

                Section {
                    if mostrandoClave {
                        TextField(T("Clave de acceso"), text: $store.clave)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField(T("Clave de acceso"), text: $store.clave)
                    }
                    Toggle(T("Mostrar la clave"), isOn: $mostrandoClave)
                } header: {
                    Text(T("Clave"))
                } footer: {
                    Text(T("Se guarda en el llavero del teléfono, no en las preferencias."))
                }

                Section {
                    Picker("Bot", selection: Binding<String>(
                        get: { store.bot },
                        set: { store.cambiarBot($0) }
                    )) {
                        ForEach(store.bots) { item in
                            Text(item.nombre).tag(item.bot)
                        }
                        if store.bots.isEmpty {
                            Text(store.nombreBotActual).tag(store.bot)
                        }
                    }
                    Button(T("Actualizar lista de bots")) { store.cargarBots() }
                } header: {
                    Text("Bot")
                } footer: {
                    Text("Cada bot es un perfil de Hermes, con su propia memoria y sus skills.")
                }

                Section {
                    Button(T("Probar conexión")) { store.probarConexion() }
                    Button(T("Vaciar la conversación"), role: .destructive) {
                        confirmandoBorrado = true
                    }
                }

                Section {
                    LabeledContent(T("Versión"), value: "1.2")
                }
            }
            .navigationTitle(T("Ajustes"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("Listo")) { cerrar() }
                        .disabled(!store.configurado)
                }
            }
            .confirmationDialog("¿Vaciar la conversación de esta pantalla?",
                                isPresented: $confirmandoBorrado,
                                titleVisibility: .visible) {
                Button(T("Vaciar"), role: .destructive) { store.limpiarConversacion() }
                Button(T("Cancelar"), role: .cancel) {}
            } message: {
                Text(T("No borra nada en el servidor."))
            }
        }
    }
}
