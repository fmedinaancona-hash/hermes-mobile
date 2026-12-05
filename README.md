# Hermes en el bolsillo

Cliente de iPhone y canal HTTP para hablar con tu propio agente de
[Hermes](https://github.com/NousResearch/hermes-agent) desde el teléfono.

No es un servicio: es una receta. Tu servidor, tu Hermes, tu clave. Nadie pasa
por en medio.

```
 iPhone  ──HTTPS──►  canal (Python, 200 líneas)  ──►  hermes chat -c <sesión>
```

*In English: [README.en.md](README.en.md) · En français : [README.fr.md](README.fr.md)*

---

## Qué resuelve

El agente de Hermes vive en una máquina. Esta app te da una pantalla de chat en el
teléfono, con notas de voz y archivos, contra ese mismo agente: misma memoria,
mismas herramientas, mismos permisos.

Lo que sí y lo que no:

| Sí | No |
|---|---|
| Conversación con hilo persistente | Varios usuarios en un servidor |
| Notas de voz transcritas | Voz de vuelta (todavía) |
| Fotos y archivos en las dos direcciones | Notificaciones push |
| Varios perfiles de Hermes | Cuentas ni facturación |
| Trabajos largos con cola y cancelación | Cifrado propio más allá de HTTPS |

Una clave, un dueño. El canal no está pensado para compartirse: quien tiene el
token tiene el agente entero, con acceso a la máquina.

## Lo que necesitas

En el servidor:

- Hermes instalado y funcionando (`hermes --version`).
- Python 3.9 o superior. Nada más: el canal usa solo la biblioteca estándar.
- Un dominio con HTTPS delante. Sin eso iOS no deja hablar con el servidor.

En la Mac:

- Xcode 16 o superior.
- iOS 17 en el simulador o en el teléfono.

## Instalar el servidor

```bash
git clone <este-repo>
cd hermes-mobile/server
./install.sh
```

El instalador genera la clave, escribe la configuración y deja el servicio como
`hermes-canal` en systemd de usuario. Al final imprime el token y una prueba con
`curl`.

Configuración en `~/.hermes-canal/config.env`: puerto, sesiones, directorio de
trabajo y tiempos. La transcripción de voz es opcional y usa OpenRouter; si no
pones clave, la app sigue sirviendo para texto y archivos.

### HTTPS

Con Caddy, dos líneas:

```
app.tudominio.com {
    reverse_proxy 127.0.0.1:8770
}
```

Con Traefik, un router que apunte a `http://127.0.0.1:8770`. Y si no tienes
dominio a mano, `tu-ip.nip.io` resuelve a tu IP y sirve para el primer día.

## Compilar la app

```bash
cd ios
xcodegen generate
open HermesPhone.xcodeproj
```

Si no tienes XcodeGen, crea una app iOS en blanco en Xcode y arrastra los
archivos de `ios/Sources/`.

En la app: dirección del servidor y clave. Ambas se guardan en el llavero del
teléfono.

Para instalarla en el iPhone sin pasar por la App Store, usa un perfil Ad Hoc con
tu cuenta de desarrollador. Los pasos están en `ios/README.md`.


### Instalar en el iPhone

Cuatro caminos, de menos a más trámite:

| Camino | Duración | Quién lo hace |
|---|---|---|
| Simulador en la Mac | lo que dure la sesión | cualquiera, sin cuenta |
| Apple ID gratuito | 7 días, se reinstala | cualquiera con una Mac |
| Perfil Ad Hoc | 1 año, hasta 100 aparatos | una cuenta de 99 dólares |
| TestFlight | 90 días por compilación | una cuenta de 99 dólares |

TestFlight es el mejor para repartir: con una sola cuenta de desarrollador hasta
cien personas instalan sin Mac, sin cuenta y sin siete días. Cada compilación
caduca a los 90 días y hay que subir una nueva; el trámite son diez minutos.

Para uso propio y estable, el perfil Ad Hoc es el que menos molesta: se firma una
vez y dura un año.

En todos los casos la app pide la dirección del servidor y la clave al abrir: no
viene atada a ninguno, así que sirve para cualquier instalación del canal.

## La API, si quieres hacer tu propio cliente

Todas las rutas piden `Authorization: Bearer <token>` salvo `/salud` y
`/descarga`.

| Ruta | Qué hace |
|---|---|
| `GET /salud` | Comprueba que está vivo |
| `POST /hablar` | `{"texto": "...", "sesion": "iphone", "adjuntos": [rutas]}` y espera la respuesta |
| `POST /trabajo` | Igual, pero contesta un id al instante |
| `GET /trabajo/<id>` | Estado y resultado |
| `POST /trabajo/<id>/cancelar` | Corta un trabajo en curso |
| `POST /adjuntar` | `{"nombre": "...", "datos": "<base64>"}` |
| `GET /archivos` | Lista de archivos del servidor |
| `GET /descarga/<ruta>` | Descarga un archivo |

Las notas de voz se transcriben solas: si mandas un audio con `adjuntos` y sin
`texto`, el servidor lo pasa a texto antes de que el agente lo vea.

## Seguridad

- El token es la única puerta. Se genera de 48 caracteres y vive con permisos
  `600`. Si se filtra, se rota: borra el archivo y reinicia el servicio.
- El canal solo acepta adjuntos y descargas dentro de sus dos carpetas.
- El agente corre con tus permisos. Si tu usuario puede borrar la máquina, el
  canal también. No lo expongas sin HTTPS y no repartas el token.
- Las sesiones se guardan en el historial normal de Hermes.

## Estado

Funciona y se usa a diario, pero es pequeño a propósito: un archivo de Python y
una app de SwiftUI. Sin dependencias, sin base de datos, sin servicios de terceros.

Lo que falta, en orden de utilidad: notificaciones push, respuestas palabra por
palabra y audio de vuelta.

## Licencia

MIT. Usa, cambia y publica lo que quieras.
