import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ChatView: View {
    @EnvironmentObject private var store: ChatStore
    @StateObject private var grabador = Grabador()

    @State private var borrador = ""
    @State private var mostrandoMenu = false
    @State private var eligiendoFoto = false
    @State private var eligiendoArchivo = false
    @State private var fotoElegida: PhotosPickerItem?
    @State private var avisoPermiso = false
    @FocusState private var escribiendo: Bool

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if store.mensajes.isEmpty { Vacío() }
                        ForEach(store.mensajes) { mensaje in
                            Burbuja(mensaje: mensaje).id(mensaje.id)
                        }
                        if store.enviando {
                            HStack(spacing: 12) {
                                Escribiendo(escuchando: grabador.grabando,
                                            segundos: store.transcurrido)
                                Button(T("Cancelar")) { store.cancelar() }
                                    .font(.caption)
                            }
                            .id("escribiendo")
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .onChange(of: store.mensajes.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.2)) {
                        if store.enviando { proxy.scrollTo("escribiendo", anchor: .bottom) }
                        else if let ultimo = store.mensajes.last { proxy.scrollTo(ultimo.id, anchor: .bottom) }
                    }
                }
                .onChange(of: store.enviando) { _, activo in
                    if activo { withAnimation { proxy.scrollTo("escribiendo", anchor: .bottom) } }
                }
            }

            if !store.adjuntos.isEmpty { BandejaAdjuntos() }

            Divider()

            BarraEnvio(
                texto: $borrador,
                escribiendo: $escribiendo,
                grabando: grabador.grabando,
                segundos: grabador.segundos,
                alAdjuntar: { mostrandoMenu = true },
                alMicrofono: alternarGrabacion,
                alEnviar: mandar
            )
            .disabled(store.enviando || !store.configurado)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .confirmationDialog(T("Adjuntar"), isPresented: $mostrandoMenu, titleVisibility: .visible) {
            Button(T("Foto o video")) { eligiendoFoto = true }
            Button(T("Archivo")) { eligiendoArchivo = true }
            Button(T("Cancelar"), role: .cancel) {}
        }
        .photosPicker(isPresented: $eligiendoFoto, selection: $fotoElegida, matching: .any(of: [.images, .videos]))
        .onChange(of: fotoElegida) { _, nueva in
            guard let nueva else { return }
            Task {
                if let datos = try? await nueva.loadTransferable(type: Data.self) {
                    let nombre = nueva.itemIdentifier ?? "foto"
                    store.adjuntar(datos, nombre: "\(nombre).jpg", esImagen: true)
                }
                fotoElegida = nil
            }
        }
        .fileImporter(isPresented: $eligiendoArchivo, allowedContentTypes: [.item]) { resultado in
            guard case let .success(url) = resultado else { return }
            let acceso = url.startAccessingSecurityScopedResource()
            defer { if acceso { url.stopAccessingSecurityScopedResource() } }
            if let datos = try? Data(contentsOf: url) {
                store.adjuntar(datos, nombre: url.lastPathComponent, esImagen: false)
            }
        }
        .alert(T("Micrófono"), isPresented: $avisoPermiso) {
            Button(T("Entendido"), role: .cancel) {}
        } message: {
            Text(T("Para mandar notas de voz hay que dar permiso al micrófono en Ajustes del teléfono."))
        }
        .alert(T("Aviso"), isPresented: Binding(
            get: { store.error != nil },
            set: { if !$0 { store.error = nil } }
        )) {
            Button(T("Entendido"), role: .cancel) { store.error = nil }
        } message: {
            Text(store.error ?? "")
        }
    }

    private func mandar() {
        store.enviar(borrador)
        borrador = ""
    }

    private func alternarGrabacion() {
        if grabador.grabando {
            if let audio = grabador.terminar() {
                store.adjuntar(audio, nombre: "nota de voz.m4a", esImagen: false)
                store.enviar("")
            }
            return
        }
        Task {
            let permitido = await grabador.pedirPermiso()
            guard permitido else { avisoPermiso = true; return }
            try? await grabador.empezar()
        }
    }
}

private struct Vacío: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(T("Escríbeme o mándame una nota de voz."))
                .font(.headline)
            Text(T("Los mensajes llegan al servidor y la respuesta vuelve aquí. Si algo tarda, es que está trabajando."))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BandejaAdjuntos: View {
    @EnvironmentObject private var store: ChatStore

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.adjuntos) { adjunto in
                    HStack(spacing: 6) {
                        Image(systemName: adjunto.esImagen ? "photo" : "doc")
                        Text(adjunto.nombre).lineLimit(1)
                        Button {
                            store.quitar(adjunto)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                    }
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
}

private struct Burbuja: View {
    let mensaje: Mensaje

    private var esMio: Bool { mensaje.autor == .yo }
    private var esSistema: Bool { mensaje.autor == .sistema }

    var body: some View {
        HStack {
            if esMio { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 4) {
                if !mensaje.texto.isEmpty {
                    Text(mensaje.texto)
                        .font(.body)
                        .textSelection(.enabled)
                }
                ForEach(mensaje.adjuntos, id: \.self) { nombre in
                    Label(nombre, systemImage: "paperclip")
                        .font(.caption)
                        .opacity(0.8)
                }
            }
            .foregroundStyle(esSistema ? Color.secondary : (esMio ? Color.white : Color.primary))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(fondo)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            if !esMio { Spacer(minLength: 40) }
        }
        .frame(maxWidth: .infinity, alignment: esMio ? .trailing : .leading)
    }

    private var fondo: Color {
        if esSistema { return Color(uiColor: .secondarySystemGroupedBackground) }
        return esMio ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground)
    }
}

private struct Escribiendo: View {
    var escuchando: Bool
    var segundos: Int
    @State private var puntos = 1

    var body: some View {
        HStack(spacing: 6) {
            if escuchando {
                Image(systemName: "waveform").foregroundStyle(.secondary)
            } else {
                ForEach(0..<3) { i in
                    Circle().frame(width: 6, height: 6)
                        .opacity(i < puntos ? 0.9 : 0.25)
                }
            }
            if segundos >= 3 {
                Text("\(segundos) s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.secondary)
        .padding(.vertical, 10)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(320))
                puntos = puntos % 3 + 1
            }
        }
    }
}

private struct BarraEnvio: View {
    @Binding var texto: String
    @FocusState.Binding var escribiendo: Bool
    var grabando: Bool
    var segundos: Int
    var alAdjuntar: () -> Void
    var alMicrofono: () -> Void
    var alEnviar: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Button(action: alAdjuntar) {
                Image(systemName: "paperclip").font(.system(size: 22))
            }
            .accessibilityLabel(T("Adjuntar"))

            if grabando {
                HStack(spacing: 8) {
                    Circle().fill(.red).frame(width: 10, height: 10)
                    Text(T("Grabando") + " \(segundos) s").font(.subheadline)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                TextField(T("Escribe aquí"), text: $texto, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .focused($escribiendo)
                    .submitLabel(.send)
                    .onSubmit {
                        if !texto.trimmingCharacters(in: .whitespaces).isEmpty { alEnviar() }
                    }
            }

            Button(action: alMicrofono) {
                Image(systemName: grabando ? "stop.circle.fill" : "mic.fill")
                    .font(.system(size: 24))
            }
            .accessibilityLabel(grabando ? T("Detener y enviar") : T("Grabar nota de voz"))

            if !grabando {
                Button(action: alEnviar) {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 30))
                }
                .disabled(texto.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}
