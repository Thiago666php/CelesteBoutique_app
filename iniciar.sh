#!/usr/bin/env bash
# ============================================================
#  Celeste Boutique — enciende todo con un solo comando:
#     ./iniciar.sh
#  1. Base de datos propia de la app (MariaDB en el puerto 3307,
#     carpeta datos-bd/). La primera vez la crea con ~/Vídeos/vase.sql
#     y agrega un usuario de acceso por rol.
#  2. La API en http://<IP-del-PC>:8000 (queda encendida en segundo plano;
#     se apaga con ./detener.sh).
#  No toca tu MariaDB del sistema (puerto 3306).
# ============================================================
set -euo pipefail

APP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATOS="$APP/datos-bd"
PUERTO_BD=3307
PUERTO_API=8000
SOCK="/tmp/celeste-bd.sock"      # ruta corta (MariaDB no acepta rutas largas)
VOLCADO="${VOLCADO:-$HOME/Vídeos/vase.sql}"

bd() { mariadb --no-defaults -h127.0.0.1 -P"$PUERTO_BD" -uroot "$@" 2>/dev/null; }
bd_lista() { bd -e "SELECT 1" >/dev/null 2>&1; }

encender_bd() {
  if bd_lista; then return; fi
  echo "▶ Encendiendo base de datos (puerto $PUERTO_BD)…"
  setsid nohup mariadbd --no-defaults --datadir="$DATOS" --port="$PUERTO_BD" --bind-address=127.0.0.1 \
    --socket="$SOCK" --pid-file="$APP/datos-bd.pid" >"$APP/datos-bd.log" 2>&1 < /dev/null &
  for _ in $(seq 1 40); do bd_lista && return; sleep 0.25; done
  echo "✖ La base no encendió. Revisa $APP/datos-bd.log"; exit 1
}

# ── 1. Base de datos ──────────────────────────────────────────
if [ ! -d "$DATOS/mysql" ]; then
  [ -f "$VOLCADO" ] || { echo "✖ No encuentro $VOLCADO"; exit 1; }
  echo "▶ Primera vez: creando la base de la app…"
  mariadb-install-db --no-defaults --datadir="$DATOS" --auth-root-authentication-method=normal >/dev/null
  encender_bd
  bd < "$VOLCADO"
  echo "▶ Creando usuarios de acceso por rol…"
  php "$APP/api/crear_usuarios.php" 127.0.0.1 "$PUERTO_BD"
else
  encender_bd
fi

# ── 2. Configuración de la API ────────────────────────────────
if [ ! -f "$APP/api/config.local.php" ]; then
  SECRETO="$(php -r 'echo bin2hex(random_bytes(24));')"
  cat >"$APP/api/config.local.php" <<EOF
<?php
// Creado por iniciar.sh: la API usa la base de la app (puerto $PUERTO_BD).
return [
    'db_port' => '$PUERTO_BD',
    'secret'  => '$SECRETO',
];
EOF
fi

# ── 3. API (queda corriendo aunque cierres la terminal) ────────
api_lista() { curl -s -m 2 "http://127.0.0.1:$PUERTO_API/index.php?r=ping" | grep -q '"ok":true'; }
if api_lista; then
  echo "▶ La API ya estaba encendida."
else
  echo "▶ Encendiendo la API (puerto $PUERTO_API)…"
  cd "$APP/api"
  setsid nohup php -d opcache.revalidate_freq=0 -d upload_max_filesize=8M -d post_max_size=10M \
    -S 0.0.0.0:$PUERTO_API >"$APP/api.log" 2>&1 < /dev/null &
  echo $! >"$APP/api.pid"
  cd "$APP"
  for _ in $(seq 1 20); do api_lista && break; sleep 0.25; done
  api_lista || { echo "✖ La API no encendió. Revisa $APP/api.log"; exit 1; }
fi

# ── 4. Direcciones para la app ────────────────────────────────
echo
echo "✔ Todo encendido. En la app, botón «Servidor», escribe una de estas:"
ip -4 -o addr show scope global | awk -v p="$PUERTO_API" '{split($4,a,"/"); printf "     http://%s:%s   (red %s)\n", a[1], p, $2}'
echo "     http://localhost:$PUERTO_API   (solo en este PC)"
echo "  (o toca «Buscar servidor» en la app y lo encuentra sola)"
echo
if systemctl is-active --quiet ufw 2>/dev/null; then
  echo "⚠  El firewall (ufw) está activo. Si el celular no conecta, ejecuta UNA vez:"
  echo "     sudo ufw allow $PUERTO_API/tcp"
  echo
fi
echo "Para apagar todo: ./detener.sh"
