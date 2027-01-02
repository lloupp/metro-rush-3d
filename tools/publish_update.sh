#!/usr/bin/env bash
# Publica o APK release + version.json no GitHub Releases do repo de atualizações.
# Uso: tools/publish_update.sh ["notas da versão"] [caminho do apk]
# O app (UpdateManager) consulta:
#   https://github.com/<REPO>/releases/latest/download/version.json
# e baixa:
#   https://github.com/<REPO>/releases/latest/download/metro-rush.apk
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="lloupp/metro-rush-3d"
NOTES="${1:-Atualização do Metro Rush 3D.}"
APK="${2:-build/metro-rush-release.apk}"
[ -f "$APK" ] || { echo "APK não encontrado: $APK"; exit 1; }
VERSION_CODE=$(grep -m1 '^version/code=' export_presets.cfg | cut -d= -f2 | tr -d '\r ')
VERSION_NAME=$(grep -m1 '^version/name=' export_presets.cfg | cut -d= -f2 | tr -d '"\r ')
SCRIPT_CODE=$(grep -m1 '^const VERSION_CODE' autoload/update_manager.gd | grep -o '[0-9]\+')
SCRIPT_NAME=$(grep -m1 '^const VERSION_NAME' autoload/update_manager.gd | sed 's/.*"\(.*\)".*/\1/')
if [ "$VERSION_CODE" != "$SCRIPT_CODE" ] || [ "$VERSION_NAME" != "$SCRIPT_NAME" ]; then
  echo "AVISO: versão do export_presets ($VERSION_NAME/$VERSION_CODE) difere do update_manager.gd ($SCRIPT_NAME/$SCRIPT_CODE) — atualize o update_manager.gd!"
  exit 1
fi
mkdir -p build/update
cp "$APK" build/update/metro-rush.apk
python3 - "$VERSION_CODE" "$VERSION_NAME" "$NOTES" <<'PY'
import hashlib, json, os, sys
code, name, notes = sys.argv[1], sys.argv[2], sys.argv[3]
p = 'build/update/metro-rush.apk'
h = hashlib.sha256(); size = os.path.getsize(p)
with open(p, 'rb') as f:
    for chunk in iter(lambda: f.read(1 << 20), b''): h.update(chunk)
data = {
    "version_code": int(code),
    "version_name": name,
    "apk_url": "https://github.com/lloupp/metro-rush-3d/releases/latest/download/metro-rush.apk",
    "size": size,
    "sha256": h.hexdigest(),
    "notes": notes,
}
open('build/update/version.json', 'w').write(json.dumps(data, ensure_ascii=False, indent=2))
print(json.dumps(data, ensure_ascii=False))
PY
TAG="v$VERSION_NAME"
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  gh release upload "$TAG" build/update/metro-rush.apk build/update/version.json --clobber --repo "$REPO"
else
  gh release create "$TAG" build/update/metro-rush.apk build/update/version.json \
    --repo "$REPO" --title "Metro Rush 3D $VERSION_NAME" --notes "$NOTES" --latest
fi
gh release edit "$TAG" --repo "$REPO" --latest >/dev/null
echo "Publicado $TAG em https://github.com/$REPO/releases/latest"
