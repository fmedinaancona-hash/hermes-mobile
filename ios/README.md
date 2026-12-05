# Hermes para iPhone

App de chat privada, un solo usuario, para hablar con Hermes desde el teléfono.
No pasa por la App Store: se instala por compilación directa (ad hoc) con una
cuenta de desarrollador de Apple. Versión 1.2.

---

## Qué hay aquí

```
project.yml                 definición del proyecto para XcodeGen
Sources/HermesApp.swift     arranque
Sources/ContentView.swift   pestañas y menú de bots
Sources/ChatView.swift      hilo, fotos, archivos y notas de voz
Sources/ArchivosView.swift  entregables que deja el servidor
Sources/AjustesView.swift   servidor, clave y bot
Sources/ChatStore.swift     estado, envío, sondeo de trabajos, hilo guardado
Sources/ClienteHermes.swift llamadas HTTP al canal
Sources/Grabador.swift      grabación de notas de voz
Sources/Modelos.swift       mensajes, bots, trabajos y errores
Sources/Keychain.swift      la clave se guarda en el llavero
```

Sin dependencias externas. iOS 17 o superior. SwiftUI.

## Qué sabe hacer

- Conversar por texto, con el hilo guardado en el teléfono entre reinicios.
- Mandar **fotos y videos**; el agente los ve con visión.
- Mandar **archivos** de cualquier tipo.
- Mandar **notas de voz**: el servidor las transcribe con Whisper y el agente
  contesta al texto.
- Elegir **bot**: cada perfil de Hermes (Principal, Live, Redacción, Social) con
  su memoria, sus skills y su modelo.
- **Trabajos largos**: el envío se encola, la app consulta el avance cada 1.5 s,
  muestra los segundos transcurridos y deja cancelar sin colgar la pantalla.
- **Archivos**: pestaña con lo que el servidor dejó en `/srv/descargas` y
  `/srv/adjuntos`, con enlace para abrir o compartir.

## Requisitos en la Mac

- Xcode 15 o superior.
- iOS 17 en el simulador o en el teléfono.
- Opcional: `brew install xcodegen` para generar el proyecto desde `project.yml`.

## Abrir el proyecto

### Opción A, con XcodeGen

```bash
cd hermes-iphone
xcodegen generate
open HermesPhone.xcodeproj
```

### Opción B, sin XcodeGen

1. Xcode → File → New → Project → iOS → App.
2. Nombre del producto: `HermesPhone`. Interfaz: SwiftUI. Lenguaje: Swift.
3. Borra los archivos que crea Xcode dentro del grupo de la app y arrastra los
   ocho archivos de `Sources/`.
4. En la pestaña Signing, elige el equipo de la cuenta de desarrollador.

## Probarlo en el simulador

1. Elige un simulador de iPhone, por ejemplo iPhone 15.
2. Run (⌘R).
3. Al abrir, la app pide dos datos:
   - **Servidor:** `https://TU-SERVIDOR/`
   - **Clave:** la del canal, que se entrega aparte.
4. Pulsa «Probar conexión». Si contesta que la conexión se verificó, escribe
   cualquier mensaje y espera la respuesta.

La dirección termina en barra. Si el servidor cambia de dominio, se ajusta ahí
mismo, sin recompilar.

## Instalación permanente en el teléfono (ad hoc)

Con una cuenta de desarrollador de pago, la app instalada así no caduca a los
90 días: vive mientras el perfil esté vigente, un año. El límite es de 100
aparatos registrados por año, y aquí se usa uno.

1. **Registrar el aparato.** En developer.apple.com → Certificates, Identifiers &
   Profiles → Devices → añadir el UDID del iPhone. Se obtiene conectando el
   teléfono a la Mac y abriendo la app Dispositivos, o en Ajustes → General →
   Información.
2. **Identificador de la app.** Identifiers → App IDs → agregar
   `com.example.hermes` (coincide con `PRODUCT_BUNDLE_IDENTIFIER`).
3. **Perfil Ad Hoc.** Profiles → Distribution → Ad Hoc, con ese identificador y
   ese aparato.
4. **En Xcode**, con el proyecto abierto: Signing & Capabilities → Team → la
   cuenta; Product → Scheme → Edit Scheme → Run → Build Configuration:
   **Release**.
5. Product → Archive. En el organizador: Distribute App → Release Testing (Ad Hoc)
   → elegir el perfil → Export. Queda un `.ipa`.
6. **Instalarlo.** Con el iPhone conectado, arrastrar el `.ipa` a Apple
   Configurator. O subirlo a un servicio de distribución ad hoc que genere un
   enlace de instalación con su propio manifiesto.

Al abrir la app por primera vez, iOS pide confiar en el desarrollador:
Ajustes → General → VPN y gestión de dispositivos → confiar en la cuenta.

## Qué necesita el servidor

- HTTPS con certificado válido. iOS no acepta HTTP simple ni certificados
  autofirmados.
- `POST /hablar` (turno síncrono) y `POST /trabajo` (turno en segundo plano),
  con `Authorization: Bearer <clave>`.
- `POST /adjuntar` para subir fotos, archivos y audios (base64).
- `GET /trabajo/<id>` para el avance y `POST /trabajo/<id>/cancelar`.
- `GET /bots` con los perfiles de Hermes y sus conversaciones recientes.
- `GET /archivos` con lo disponible, y `GET /descarga/<ruta>`.
- `GET /salud`, que es lo que usa «Probar conexión».

Hoy responde en `https://TU-SERVIDOR/`. Cuando el dominio propio
apunte al servidor, `app.tudominio.com` funcionará igual y solo hay que cambiar
la dirección en los ajustes de la app.

## Lo que la app no hace todavía

- No muestra la respuesta palabra por palabra: aparece completa cuando termina.
  El contador de segundos cubre la espera.
- El hilo se guarda por bot en el teléfono, no en el servidor: si se reinstala la
  app, la pantalla empieza limpia, pero la memoria de Hermes sigue en el servidor.
- Una conversación a la vez por bot; los trabajos hacen cola de hasta tres.
- El bot usa la sesión `iphone` de su perfil; no se elige entre todas las
  conversaciones viejas todavía.
