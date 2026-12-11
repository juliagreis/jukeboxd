#!/bin/sh
# Copia html/, css/, js/ e images/ para backend/priv/static (no Windows: sync-static.ps1).
# Uso: sh scripts/sync-static.sh        (sincroniza)
#      sh scripts/sync-static.sh --check (só confere; sai com 1 se estiver desatualizado)
set -e
cd "$(dirname "$0")/.."
DEST=backend/priv/static
DRY=""; [ "$1" = "--check" ] && DRY="--dry-run"
OUT=$(rsync -rcti $DRY --exclude data.js --exclude "*.gz" html/ "$DEST/"; for d in css js images; do rsync -rcti --delete --exclude "*.gz" $DRY "$d/" "$DEST/$d/"; done)
[ -n "$OUT" ] && echo "$OUT"
if [ -n "$DRY" ] && [ -n "$OUT" ]; then echo "priv/static está desatualizado."; exit 1; fi
echo "priv/static em sincronia com html/, css/, js/ e images/."
