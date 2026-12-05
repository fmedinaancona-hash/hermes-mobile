#!/usr/bin/env python3
"""Canal de conversación: Muse, iPhone y Hermes.

    POST /hablar    {"texto": "...", "bot": "live", "sesion": "iphone", "adjuntos": [rutas]}
    POST /adjuntar  {"sesion": "...", "nombre": "...", "datos": "<base64>", "bot": "..."}
    POST /trabajo   igual que /hablar, pero responde un id al instante
    GET  /trabajo/<id>            estado y resultado del trabajo
    POST /trabajo/<id>/cancelar   termina un trabajo en curso
    GET  /bots      perfiles de Hermes (los bots) y sus conversaciones recientes
    GET  /archivos  (con clave)   lista de archivos disponibles para el teléfono
    GET  /descarga/<ruta>         entrega el archivo
    GET  /salud

La conversación vive en una sesión de Hermes por nombre, así el hilo se conserva.
El campo "bot" elige el perfil de Hermes (default, live, redaccion, social...).
"""
import base64
import json
import os
import queue
import re
import sqlite3
import subprocess
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote

# ---------------------------------------------------------------- configuración
# Todo sale de variables de entorno para que el archivo no lleve nada personal.
# Ver config.env.example.

DATA = Path(os.environ.get("HWC_DATA", Path.home() / ".hermes-canal"))
PUERTO = int(os.environ.get("HWC_PORT", "8770"))

TOKEN = Path(os.environ.get("HWC_TOKEN_FILE", DATA / "token"))
HERMES = os.environ.get("HWC_HERMES") or "hermes"

# Sesiones permitidas: una por dispositivo o por uso. "iphone" por omisión.
SESIONES = {s.strip() for s in os.environ.get("HWC_SESSIONS", "iphone").split(",") if s.strip()}
SESION = os.environ.get("HWC_DEFAULT_SESSION", "iphone")

ESPERA_MAX = int(os.environ.get("HWC_TIMEOUT", "900"))
ESPERA_TRABAJO = int(os.environ.get("HWC_JOB_TIMEOUT", "3600"))
MAX_CUERPO = int(os.environ.get("HWC_MAX_BODY", str(25_000_000)))
MAX_TRABAJOS_EN_COLA = int(os.environ.get("HWC_QUEUE", "3"))

CWD = os.environ.get("HWC_CWD", str(Path.home()))
LOG = Path(os.environ.get("HWC_LOG", DATA / "canal.log"))
DESCARGAS = Path(os.environ.get("HWC_DOWNLOADS", DATA / "descargas"))
ADJUNTOS = Path(os.environ.get("HWC_UPLOADS", DATA / "adjuntos"))
PERFILES = Path(os.environ.get("HWC_PROFILES", Path.home() / ".hermes" / "profiles"))

# Transcripción de notas de voz. Opcional: si no hay clave, la app sigue
# funcionando con texto y con archivos.
CLAVE_OPENROUTER = Path(os.environ.get("HWC_OPENROUTER_ENV",
                                       Path.home() / ".hermes-canal" / "openrouter.env"))
FFMPEG = os.environ.get("HWC_FFMPEG") or "ffmpeg"
MODELO_VOZ = os.environ.get("HWC_WHISPER", "openai/whisper-large-v3-turbo")

NOMBRE_VALIDO = re.compile(r"^[A-Za-z0-9][A-Za-z0-9 ._-]{0,59}$")
TIPOS = {
    ".zip": "application/zip",
    ".md": "text/markdown; charset=utf-8",
    ".txt": "text/plain; charset=utf-8",
    ".html": "text/html; charset=utf-8",
    ".pdf": "application/pdf",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    ".xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
}

candado = threading.Lock()
trabajos = {}
cola = queue.Queue()


def anota(msg):
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with LOG.open("a", encoding="utf-8") as f:
        f.write(f"{time.strftime('%Y-%m-%dT%H:%M:%S')} {msg}\n")


def token_valido(cabecera):
    if not cabecera or not cabecera.startswith("Bearer "):
        return False
    esperado = TOKEN.read_text(encoding="utf-8").strip()
    recibido = cabecera[7:].strip()
    if len(esperado) != len(recibido):
        return False
    return sum(a != b for a, b in zip(esperado, recibido)) == 0


def clave_en(cabecera, consulta):
    """La clave llega en la cabecera o en ?clave= (enlaces abiertos por Safari)."""
    recibida = (parse_qs(consulta or "").get("clave") or [""])[0].strip()
    if recibida:
        return token_valido("Bearer " + recibida)
    return token_valido(cabecera)


def nombre_seguro(nombre):
    limpio = re.sub(r"[^A-Za-z0-9._ -]", "_", nombre or "archivo").strip() or "archivo"
    return limpio[:80]


def bot_valido(bot):
    """Un perfil existe si es 'default' o hay carpeta con ese nombre."""
    if bot in ("", None, "default"):
        return "default"
    if NOMBRE_VALIDO.match(bot) and (PERFILES / bot).is_dir():
        return bot
    return "default"


# ---------------------------------------------------------------- bots


_cache_bots = {"cuando": 0.0, "datos": []}


def modelos_por_perfil():
    """Lee la columna de modelo de `hermes profile list`."""
    salida = {}
    try:
        r = subprocess.run([HERMES, "profile", "list"], capture_output=True,
                           text=True, timeout=25, cwd=CWD,
                           env=dict(os.environ))
    except Exception:
        return salida
    for linea in r.stdout.splitlines():
        partes = re.split(r"\s{2,}", linea.strip())
        if len(partes) < 2:
            continue
        nombre = partes[0].replace("◆", "").strip()
        if not nombre or not re.match(r"^[a-z0-9_.-]+$", nombre):
            continue
        salida[nombre] = partes[1]
    return salida


def sesiones_de(bot):
    """Conversaciones recientes del perfil, leídas de su state.db."""
    base = Path(os.environ.get("HWC_HERMES_HOME", Path.home() / ".hermes")) if bot == "default" else PERFILES / bot
    db = base / "state.db"
    if not db.is_file():
        return []
    filas = []
    try:
        con = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=5)
        con.row_factory = sqlite3.Row
        for f in con.execute(
            "select title, id, last_activity_at, message_count, started_at from sessions "
            "where title is not null and trim(title) <> '' "
            "order by coalesce(last_activity_at, started_at) desc limit 8"
        ):
            filas.append({
                "sesion": f["title"],
                "id": f["id"],
                "mensajes": f["message_count"] or 0,
                "ultima": f["last_activity_at"] or f["started_at"] or 0,
            })
        con.close()
    except Exception as e:
        anota(f"no pude leer sesiones de {bot}: {e}")
    return filas


def bots():
    if time.time() - _cache_bots["cuando"] < 30:
        return _cache_bots["datos"]
    modelos = modelos_por_perfil()
    lista = [{"bot": "default", "nombre": "Principal",
              "modelo": modelos.get("default", ""), "sesiones": sesiones_de("default")}]
    try:
        for d in sorted(PERFILES.iterdir()):
            if d.is_dir() and not d.name.startswith(".") and NOMBRE_VALIDO.match(d.name):
                lista.append({"bot": d.name, "nombre": d.name[:1].upper() + d.name[1:],
                              "modelo": modelos.get(d.name, ""),
                              "sesiones": sesiones_de(d.name)})
    except OSError:
        pass
    _cache_bots["cuando"] = time.time()
    _cache_bots["datos"] = lista
    return lista


# ---------------------------------------------------------------- agente


IMAGENES = {".png", ".jpg", ".jpeg", ".heic", ".heif", ".gif", ".webp"}
AUDIOS = {".m4a", ".mp3", ".wav", ".ogg", ".opus", ".aac", ".caf"}


def clave_openrouter():
    try:
        for linea in CLAVE_OPENROUTER.read_text(encoding="utf-8").splitlines():
            if linea.startswith("OPENROUTER_API_KEY="):
                return linea.split("=", 1)[1].strip().strip('"').strip("'")
    except OSError:
        pass
    return ""


def transcribe(ruta: Path) -> str:
    """Convierte la nota de voz a texto con el mismo motor del live."""
    import urllib.request

    clave = clave_openrouter()
    if not clave:
        return ""
    # Nunca escribir sobre el mismo archivo: si ya es mp3, se usa tal cual.
    if ruta.suffix.lower() == ".mp3":
        mp3 = ruta
        temporal = False
    else:
        mp3 = ruta.with_name(ruta.stem + "_convertido.mp3")
        temporal = True
        try:
            subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", str(ruta), "-vn",
                            "-ac", "1", "-ar", "16000", "-b:a", "32k", str(mp3)],
                           check=True, timeout=300)
        except (subprocess.SubprocessError, OSError) as e:
            anota(f"no pude convertir el audio: {type(e).__name__}")
            return ""
    try:
        datos = base64.b64encode(mp3.read_bytes()).decode()
        cuerpo = json.dumps({
            "model": "openai/whisper-large-v3-turbo",
            "input_audio": {"data": datos, "format": "mp3"},
            "language": "es",
            "response_format": "json",
        }).encode()
        req = urllib.request.Request(
            "https://openrouter.ai/api/v1/audio/transcriptions", data=cuerpo,
            headers={"Authorization": f"Bearer {clave}", "Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=300) as r:
            texto = json.loads(r.read().decode()).get("text") or ""
        anota(f"audio transcrito: {len(texto)} caracteres")
        return texto.strip()
    except Exception as e:
        anota(f"falló la transcripción: {type(e).__name__}: {e}")
        return ""
    finally:
        if temporal:
            try:
                mp3.unlink()
            except OSError:
                pass


def limpia_salida(texto):
    """Quita el banner de sesión reanudada y la línea final con el id."""
    lineas = []
    for linea in texto.splitlines():
        if linea.startswith("↻") or linea.startswith("session_id:"):
            continue
        lineas.append(linea)
    return "\n".join(lineas).strip()


def comando(texto, bot, sesion, adjuntos):
    args = [HERMES]
    if bot and bot != "default":
        args += ["-p", bot]
    args += ["chat", "-c", sesion, "--create-if-missing", "-Q", "-q", texto]
    # Solo las imágenes se adjuntan. Un audio o un documento como --image
    # revienta el turno con «Not a supported image file».
    for ruta in adjuntos:
        if Path(ruta).suffix.lower() in IMAGENES:
            args += ["--image", ruta]
    return args


def ejecuta(texto, bot, sesion, adjuntos, espera, ficha=None):
    """Corre un turno de Hermes y devuelve (respuesta, segundos)."""
    if adjuntos:
        fotos = [a for a in adjuntos if Path(a).suffix.lower() in IMAGENES]
        otros = [a for a in adjuntos if a not in fotos]
        partes = []
        if fotos:
            partes.append("Fotos que te acabo de mandar desde el teléfono:\n" +
                          "\n".join(f"- {a}" for a in fotos))
        if otros:
            partes.append("Archivos guardados en el servidor, no son imágenes: " +
                          ", ".join(otros))
        if partes:
            texto = (texto + "\n\n" if texto else "") + "\n\n".join(partes)
    t0 = time.time()
    proc = subprocess.Popen(comando(texto, bot, sesion, adjuntos),
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                            cwd=CWD, env=dict(os.environ))
    if ficha is not None:
        ficha["proc"] = proc
    try:
        salida, err = proc.communicate(timeout=espera)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.communicate()
        raise TimeoutError(f"sin respuesta en {espera} s")
    segundos = round(time.time() - t0, 1)
    if proc.returncode != 0:
        raise RuntimeError((err or salida or "").strip()[-800:] or "Hermes falló")
    limpio = limpia_salida(salida)
    if not limpio:
        raise RuntimeError((err or "").strip()[-400:] or "respuesta vacía")
    return limpio, segundos


# ---------------------------------------------------------------- trabajos


def trabajador():
    while True:
        identificador = cola.get()
        ficha = trabajos.get(identificador)
        if ficha is None:
            continue
        ficha["estado"] = "corriendo"
        ficha["inicio"] = time.time()
        try:
            with candado:
                respuesta, segundos = ejecuta(ficha["texto"], ficha["bot"], ficha["sesion"],
                                              ficha["adjuntos"], ESPERA_TRABAJO, ficha)
            ficha["respuesta"] = respuesta
            ficha["segundos"] = segundos
            ficha["estado"] = "listo"
        except TimeoutError as e:
            ficha["estado"] = "expirado"
            ficha["error"] = str(e)
        except Exception as e:
            ficha["estado"] = "error"
            ficha["error"] = str(e)
        finally:
            ficha["fin"] = time.time()
            ficha["proc"] = None
            anota(f"trabajo {identificador} {ficha['estado']} en "
                  f"{round(ficha['fin'] - ficha['inicio'], 1)} s")
            cola.task_done()
            if len(trabajos) > 40:
                for clave, _ in sorted(trabajos.items(),
                                       key=lambda kv: kv[1].get("creado", 0))[:15]:
                    if trabajos[clave]["estado"] != "corriendo":
                        trabajos.pop(clave, None)


def describe(ficha):
    ahora = time.time()
    if ficha["estado"] == "corriendo":
        transcurrido = round(ahora - ficha.get("inicio", ahora), 1)
    else:
        transcurrido = ficha.get("segundos") or round(
            ficha.get("fin", ahora) - ficha.get("inicio", ahora), 1)
    return {
        "id": ficha["id"],
        "estado": ficha["estado"],
        "respuesta": ficha.get("respuesta", ""),
        "error": ficha.get("error", ""),
        "segundos": transcurrido,
        "bot": ficha["bot"],
        "sesion": ficha["sesion"],
    }


class Handler(BaseHTTPRequestHandler):
    server_version = "HermesCanal/3.0"

    def log_message(self, formato, *args):
        pass

    def _responde(self, codigo, objeto):
        cuerpo = json.dumps(objeto, ensure_ascii=False).encode("utf-8")
        self.send_response(codigo)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(cuerpo)))
        self.end_headers()
        self.wfile.write(cuerpo)

    def _leer_json(self):
        try:
            largo = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            largo = 0
        if largo <= 0 or largo > MAX_CUERPO:
            return None
        try:
            return json.loads(self.rfile.read(largo).decode("utf-8"))
        except Exception:
            return None

    def do_GET(self):
        ruta = self.path.split("?")[0]
        if ruta.startswith("/salud"):
            self._responde(200, {"status": "ok", "version": 3,
                                 "sesiones": sorted(SESIONES),
                                 "trabajos": cola.qsize()})
            return
        if ruta.startswith("/descarga/"):
            self._descarga()
            return
        if not token_valido(self.headers.get("Authorization")):
            self._responde(401, {"error": "token inválido"})
            return
        if ruta.startswith("/bots"):
            self._responde(200, {"bots": bots()})
            return
        if ruta.startswith("/trabajo/"):
            identificador = ruta.split("/trabajo/", 1)[1]
            ficha = trabajos.get(identificador)
            if ficha is None:
                self._responde(404, {"error": "trabajo desconocido"})
            else:
                self._responde(200, describe(ficha))
            return
        if ruta.startswith("/archivos"):
            self._lista_archivos()
            return
        self._responde(404, {"error": "ruta desconocida"})

    def _lista_archivos(self):
        items = []
        for carpeta in (DESCARGAS, ADJUNTOS):
            if not carpeta.exists():
                continue
            for p in carpeta.rglob("*"):
                if p.is_file() and not p.name.startswith("."):
                    items.append({
                        "nombre": p.name,
                        "ruta": f"{carpeta.name}/{p.relative_to(carpeta).as_posix()}",
                        "bytes": p.stat().st_size,
                        "modificado": time.strftime("%Y-%m-%dT%H:%M:%S",
                                                    time.localtime(p.stat().st_mtime)),
                    })
        items.sort(key=lambda x: x["modificado"], reverse=True)
        self._responde(200, {"archivos": items[:200]})

    def _descarga(self):
        """Entrega un archivo de las carpetas de trabajo, sin salir de ellas."""
        rel = Path(unquote(self.path.split("/descarga/", 1)[1].split("?")[0]))
        consulta = self.path.split("?", 1)[1] if "?" in self.path else ""
        if rel.is_absolute() or ".." in rel.parts:
            self._responde(400, {"error": "ruta no permitida"})
            return
        # La lista de /archivos antepone la carpeta: descargas/... o adjuntos/...
        candidatos = []
        partes = rel.parts
        if partes and partes[0] == DESCARGAS.name:
            candidatos.append(DESCARGAS / Path(*partes[1:]))
        elif partes and partes[0] == ADJUNTOS.name:
            candidatos.append(ADJUNTOS / Path(*partes[1:]))
        candidatos.append(DESCARGAS / rel)
        candidatos.append(ADJUNTOS / rel)
        for posible in candidatos:
            if posible.is_file():
                ruta = posible
                break
        else:
            self._responde(404, {"error": "no existe"})
            return
        # Los adjuntos del teléfono (fotos, notas de voz) no son públicos:
        # /srv/descargas sí lo es, para que el paquete de la app se baje sin clave.
        if ADJUNTOS in ruta.parents and not clave_en(self.headers.get("Authorization"), consulta):
            self._responde(401, {"error": "token inválido"})
            return
        datos = ruta.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", TIPOS.get(ruta.suffix.lower(), "application/octet-stream"))
        self.send_header("Content-Disposition", f'attachment; filename="{ruta.name}"')
        self.send_header("Content-Length", str(len(datos)))
        self.end_headers()
        self.wfile.write(datos)
        anota(f"descarga servida: {ruta.name} ({len(datos)} bytes)")

    def do_POST(self):
        ruta = self.path.split("?")[0]
        if not token_valido(self.headers.get("Authorization")):
            anota("401 token inválido")
            self._responde(401, {"error": "token inválido"})
            return
        datos = self._leer_json()
        if datos is None:
            self._responde(400, {"error": "cuerpo inválido o demasiado grande"})
            return
        if ruta.startswith("/adjuntar"):
            self._adjuntar(datos)
        elif ruta.startswith("/trabajo/") and ruta.endswith("/cancelar"):
            self._cancelar(ruta)
        elif ruta.startswith("/trabajo"):
            self._nuevo_trabajo(datos)
        elif ruta.startswith("/hablar"):
            self._hablar(datos)
        else:
            self._responde(404, {"error": "ruta desconocida"})

    def _adjuntar(self, datos):
        bot = bot_valido(datos.get("bot"))
        sesion = datos.get("sesion") or "iphone"
        if not NOMBRE_VALIDO.match(sesion):
            sesion = "iphone"
        nombre = nombre_seguro(datos.get("nombre"))
        crudo = datos.get("datos") or ""
        try:
            contenido = base64.b64decode(crudo.split(",")[-1])
        except Exception:
            self._responde(400, {"error": "base64 inválido"})
            return
        destino = ADJUNTOS / bot / sesion
        destino.mkdir(parents=True, exist_ok=True)
        archivo = destino / f"{int(time.time())}_{nombre}"
        archivo.write_bytes(contenido)
        anota(f"adjunto recibido [{bot}/{sesion}]: {archivo.name} ({len(contenido)} bytes)")
        self._responde(200, {"ok": True, "ruta": str(archivo), "bytes": len(contenido)})

    def _datos_turno(self, datos):
        texto = (datos.get("texto") or "").strip()
        bot = bot_valido(datos.get("bot"))
        sesion = datos.get("sesion") or SESION
        if not NOMBRE_VALIDO.match(sesion):
            sesion = SESION
        adjuntos = []
        for ruta in (datos.get("adjuntos") or []):
            if not isinstance(ruta, str) or not ruta:
                continue
            archivo = Path(ruta)
            if not archivo.is_file():
                continue
            if ADJUNTOS not in archivo.parents:
                continue
            adjuntos.append(archivo)
        return texto, bot, sesion, adjuntos

    def _transcribir(self, texto, adjuntos):
        """Las notas de voz se convierten a texto antes de pasar al agente."""
        transcripciones = []
        for archivo in adjuntos:
            if archivo.suffix.lower() in AUDIOS:
                dicho = transcribe(archivo)
                if dicho:
                    transcripciones.append(dicho)
        if transcripciones:
            return (texto + "\n\n" if texto else "") + "\n\n".join(transcripciones)
        return texto

    def _hablar(self, datos):
        texto, bot, sesion, adjuntos = self._datos_turno(datos)
        if not texto and not adjuntos:
            self._responde(400, {"error": "falta texto"})
            return
        texto = self._transcribir(texto, adjuntos)
        if not texto:
            texto = "Mira lo que te mandé y dime qué ves."
        try:
            respuesta, segundos = ejecuta(texto, bot, sesion,
                                          [str(a) for a in adjuntos], ESPERA_MAX)
        except TimeoutError:
            anota(f"timeout {ESPERA_MAX}s [{bot}/{sesion}]: {texto[:120]}")
            self._responde(504, {"error": "Hermes no respondió a tiempo"})
            return
        except Exception as e:
            anota(f"error [{bot}/{sesion}]: {str(e)[:300]}")
            self._responde(500, {"error": "Hermes falló", "detalle": str(e)[-500:]})
            return
        anota(f"ok {segundos}s [{bot}/{sesion}] · {len(texto)} -> {len(respuesta)} caracteres")
        self._responde(200, {"respuesta": respuesta, "segundos": segundos,
                             "bot": bot, "sesion": sesion})

    def _nuevo_trabajo(self, datos):
        texto, bot, sesion, adjuntos = self._datos_turno(datos)
        if not texto and not adjuntos:
            self._responde(400, {"error": "falta texto"})
            return
        if cola.qsize() >= MAX_TRABAJOS_EN_COLA:
            self._responde(429, {"error": "hay varios trabajos esperando; prueba en un momento"})
            return
        texto = self._transcribir(texto, adjuntos)
        if not texto:
            texto = "Mira lo que te mandé y dime qué ves."
        identificador = uuid.uuid4().hex[:16]
        trabajos[identificador] = {
            "id": identificador, "texto": texto, "bot": bot, "sesion": sesion,
            "adjuntos": [str(a) for a in adjuntos], "estado": "en_cola",
            "creado": time.time(), "inicio": time.time(), "proc": None,
        }
        cola.put(identificador)
        anota(f"trabajo {identificador} encolado [{bot}/{sesion}]: {texto[:80]}")
        self._responde(202, {"id": identificador, "estado": "en_cola",
                             "adelante": cola.qsize() - 1})

    def _cancelar(self, ruta):
        identificador = ruta.split("/trabajo/", 1)[1].split("/")[0]
        ficha = trabajos.get(identificador)
        if ficha is None:
            self._responde(404, {"error": "trabajo desconocido"})
            return
        proc = ficha.get("proc")
        if proc is not None and proc.poll() is None:
            proc.kill()
            ficha["estado"] = "cancelado"
            ficha["error"] = "cancelado desde el teléfono"
            anota(f"trabajo {identificador} cancelado")
        self._responde(200, describe(ficha))


if __name__ == "__main__":
    DATA.mkdir(parents=True, exist_ok=True)
    if not TOKEN.exists():
        TOKEN.write_text(os.urandom(24).hex(), encoding="utf-8")
        TOKEN.chmod(0o600)
    for carpeta in (DESCARGAS, ADJUNTOS):
        carpeta.mkdir(parents=True, exist_ok=True)
    threading.Thread(target=trabajador, daemon=True).start()
    srv = ThreadingHTTPServer(("0.0.0.0", PUERTO), Handler)
    print(f"canal v3 escuchando en :{PUERTO}", flush=True)
    srv.serve_forever()
