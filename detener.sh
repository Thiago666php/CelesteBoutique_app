#!/usr/bin/env bash
# Apaga la API y la base de datos de la app.
APP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for n in api datos-bd; do
  f="$APP/$n.pid"
  if [ -f "$f" ] && kill "$(cat "$f")" 2>/dev/null; then echo "✔ $n apagado."; rm -f "$f"; else echo "· $n no estaba encendido."; fi
done
