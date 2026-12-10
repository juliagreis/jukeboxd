#!/bin/sh
# Versão macOS/Linux de sync-static.ps1: copia html/, css/, js/ e images/ para backend/priv/static.
# Uso: sh scripts/sync-static.sh        (sincroniza)
#      sh scripts/sync-static.sh --check (só confere; sai com 1 se estiver desatualizado)
set -e
cd "$(dirname "$0")/.."
DEST=backend/priv/static
DRY=""; [ "$1" = "--check" ] && DRY="--dry-run"
OUT=$(rsync -rcti $DRY --exclude data.js --exclude "*.gz" html/ "$DEST/"; for d in css js images; do rsync -rcti --delete --exclude "*.gz" $DRY "$d/" "$DEST/$d/"; done)
[ -n "$OUT" ] && echo "$OUT"
if [ -n "$DRY" ] && [ -n "$OUT" ]; then echo "priv/static está desatualizado."; exit 1; fi
# versões .gz ao lado (o Plug.Static as serve quando o navegador aceita); -n deixa o arquivo reproduzível
if [ -z "$DRY" ]; then
  find "$DEST" -path "$DEST/uploads" -prune -o -type f \( -name '*.html' -o -name '*.css' -o -name '*.js' -o -name '*.svg' -o -name '*.txt' \) -print | while read -r f; do gzip -9 -n -c "$f" > "$f.gz"; done
fi
echo "priv/static em sincronia com html/, css/, js/ e images/."
