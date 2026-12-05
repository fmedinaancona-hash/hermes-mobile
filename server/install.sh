#!/usr/bin/env bash
# Instala el canal como servicio de systemd de usuario.
# Uso:  ./install.sh
set -euo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATOS="${HWC_DATA:-$HOME/.hermes-canal}"
SERVICIO="$HOME/.config/systemd/user/hermes-canal.service"

echo "· datos en $DATOS"
mkdir -p "$DATOS"/{descargas,adjuntos}

if [ ! -f "$DATOS/config.env" ]; then
  sed "s|/home/TU_USUARIO|$HOME|g" "$AQUI/config.env.example" > "$DATOS/config.env"
  echo "· config.env creado, revísalo si quieres cambiar el puerto o las sesiones"
fi

if [ ! -f "$DATOS/token" ]; then
  python3 -c "import os,sys;open(sys.argv[1],'w').write(os.urandom(24).hex())" "$DATOS/token"
  chmod 600 "$DATOS/token"
  echo "· token generado en $DATOS/token"
fi

mkdir -p "$(dirname "$SERVICIO")"
cat > "$SERVICIO" <<EOF
[Unit]
Description=Canal móvil para Hermes
After=network.target

[Service]
Type=simple
WorkingDirectory=$AQUI
EnvironmentFile=$DATOS/config.env
ExecStart=/usr/bin/env python3 $AQUI/canal.py
Restart=always
RestartSec=3

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now hermes-canal.service
sleep 1
systemctl --user is-active hermes-canal.service

echo
echo "Token:   $(cat "$DATOS/token")"
echo "Prueba:  curl -s http://127.0.0.1:${HWC_PORT:-8770}/salud"
echo
echo "Falta ponerle HTTPS delante. Dos caminos:"
echo "  Caddy:    app.tudominio.com { reverse_proxy 127.0.0.1:${HWC_PORT:-8770} }"
echo "  Traefik:  router Host(\`app.tudominio.com\`) -> http://127.0.0.1:${HWC_PORT:-8770}"
echo
echo "Sin HTTPS propio puedes usar el truco de nip.io: tu-ip.nip.io apunta a tu IP."
