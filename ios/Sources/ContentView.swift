import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ChatStore
    @State private var mostrandoAjustes = false

    var body: some View {
        TabView {
            NavigationStack {
                ChatView()
                    .navigationTitle(store.nombreBotActual)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { menuBots }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { mostrandoAjustes = true } label: {
                                Image(systemName: "slider.horizontal.3")
                            }
                            .accessibilityLabel(T("Ajustes"))
                        }
                    }
            }
            .tabItem { Label(T("Chat"), systemImage: "bubble.left.and.bubble.right") }

            NavigationStack {
                ArchivosView()
                    .navigationTitle(T("Archivos"))
                    .navigationBarTitleDisplayMode(.inline)
            }
            .tabItem { Label(T("Archivos"), systemImage: "folder") }
        }
        .sheet(isPresented: $mostrandoAjustes) {
            AjustesView().environmentObject(store)
        }
        .onAppear {
            if !store.configurado { mostrandoAjustes = true }
            store.cargarBots()
        }
    }

    /// Menú para cambiar de bot: cada perfil de Hermes con su memoria y sus skills.
    private var menuBots: some View {
        Menu {
            ForEach(store.bots) { item in
                Button {
                    store.cambiarBot(item.bot)
                } label: {
                    if item.bot == store.bot {
                        Label(item.nombre, systemImage: "checkmark")
                    } else {
                        Text(item.nombre)
                    }
                }
            }
            if store.bots.isEmpty {
                Text(T("Sin bots todavía"))
            }
            Divider()
            Button(T("Actualizar lista")) { store.cargarBots() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "person.2.circle")
                Text(store.nombreBotActual)
                    .font(.caption)
                    .lineLimit(1)
            }
        }
        .accessibilityLabel(T("Elegir bot"))
    }
}
