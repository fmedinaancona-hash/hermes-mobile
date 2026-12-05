import SwiftUI

/// Archivos que dejó el servidor: entregables, documentos, reportes.
struct ArchivosView: View {
    @EnvironmentObject private var store: ChatStore
    @State private var abriendo: ArchivoRemoto?

    var body: some View {
        Group {
            if store.archivos.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "folder")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text(T("Sin archivos todavía")).font(.headline)
                    Text(T("Aquí aparecen los documentos que se generen del lado del servidor."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Button(T("Actualizar")) { store.cargarArchivos() }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                List(store.archivos) { archivo in
                    Button {
                        abriendo = archivo
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: icono(archivo.nombre))
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(archivo.nombre)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                Text("\(archivo.tamano) · \(archivo.modificado.replacingOccurrences(of: "T", with: " "))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.down.circle")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .refreshable { store.cargarArchivos() }
            }
        }
        .task { store.cargarArchivos() }
        .sheet(item: $abriendo) { archivo in
            if let url = store.urlArchivo(archivo) {
                NavegadorArchivo(url: url, titulo: archivo.nombre)
            }
        }
    }

    private func icono(_ nombre: String) -> String {
        let ext = nombre.lowercased().split(separator: ".").last.map(String.init) ?? ""
        switch ext {
        case "pdf": return "doc.richtext"
        case "xlsx", "csv": return "tablecells"
        case "docx": return "doc.text"
        case "html": return "globe"
        case "png", "jpg", "jpeg": return "photo"
        case "zip": return "archivebox"
        default: return "doc"
        }
    }
}

/// Muestra o comparte el archivo abierto.
private struct NavegadorArchivo: View {
    let url: URL
    let titulo: String
    @Environment(\.dismiss) private var cerrar

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 52))
                    .foregroundStyle(.tint)
                Text(titulo)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(T("Puedes abrirlo en el navegador o mandarlo a otra app."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Link(destination: url) {
                    Label(T("Abrir"), systemImage: "safari")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.accentColor.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding(.horizontal)

                ShareLink(item: url) {
                    Label(T("Compartir"), systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.accentColor.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 32)
            .navigationTitle(T("Archivo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("Cerrar")) { cerrar() }
                }
            }
        }
    }
}
