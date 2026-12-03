#!/usr/bin/env bash
# ============================================================
#  Publica la API + la versión web en Wasmer Edge.
#     ./publicar_wasmer.sh
#  Arma la carpeta despliegue/ (solo lo necesario, sin claves locales)
#  y ejecuta `wasmer deploy`. La base MySQL la crea Wasmer
#  (capabilities.database) y la API la lee de DB_HOST, DB_PORT, ...
# ============================================================
set -euo pipefail

APP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="$APP/despliegue"
NOMBRE="${WASMER_APP:-celeste-boutique}"
DUENO="${WASMER_OWNER:-angelnicolasabrilq}"
URL="https://$NOMBRE.wasmer.app"

[ -f "$APP/api/app/index.html" ] || { echo "✖ Falta la versión web en api/app (compílala primero)"; exit 1; }

mkdir -p "$DEST/config" "$DEST/storage"
# Archivos de la API (nunca config.local.php ni scripts de consola)
cp "$APP/api/index.php" "$APP/api/config.php" "$DEST/"
rsync -a --delete "$APP/api/app/" "$DEST/app/"
# Fotos actuales: van incluidas (solo lectura); las nuevas se guardan en el volumen /data
rsync -a --delete "$APP/api/storage/productos/" "$DEST/storage/productos/" 2>/dev/null || mkdir -p "$DEST/storage/productos"

cat >"$DEST/config/php.ini" <<'EOF'
upload_max_filesize = "8M"
post_max_size = "10M"
memory_limit = "256M"
date.timezone = "America/Bogota"
EOF

cat >"$DEST/wasmer.toml" <<'EOF'
[dependencies]
"php/php" = "=8.3.4"

[fs]
"/app" = "."
"/config" = "config"

[[command]]
name = "run"
module = "php/php:php"
runner = "wasi"

[command.annotations.wasi]
env = ["PHPRC=/config/"]
main-args = ["-t", "/app", "-S", "localhost:8080"]
EOF

# Clave secreta de los tokens: se crea una vez y se reutiliza (no va a git).
[ -f "$APP/.secreto_wasmer" ] || php -r 'echo bin2hex(random_bytes(32));' >"$APP/.secreto_wasmer"
SECRETO="$(cat "$APP/.secreto_wasmer")"

# Conserva el app_id si ya se publicó antes.
APP_ID_LINEA=""
[ -f "$DEST/app.yaml" ] && APP_ID_LINEA="$(grep '^app_id:' "$DEST/app.yaml" || true)"

cat >"$DEST/app.yaml" <<EOF
kind: wasmer.io/App.v0
name: $NOMBRE
owner: $DUENO
package: .
env:
  APP_SECRET: '$SECRETO'
  PUBLIC_URL: '$URL'
  FOTOS_DIR: /data/fotos
capabilities:
  database:
    engine: mysql
volumes:
  - name: data
    mount: /data
locality:
  regions:
    - fr-roub1
scaling:
  mode: single_concurrency
$APP_ID_LINEA
EOF

echo "▶ Publicando en Wasmer ($URL)…"
cd "$DEST"
wasmer deploy --non-interactive "$@"
