#!/usr/bin/env bash
# Generate a disposable native Flutter project without modifying the source tree.
set -euo pipefail

if [[ "$#" -ne 1 || -z "$1" ]]; then
  echo "Usage: bash tool/bootstrap_native.sh /path/to/new-directory" >&2
  exit 2
fi
source_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
target="$1"
if [[ -e "$target" || -L "$target" ]]; then
  echo "Refusing to overwrite an existing destination: $target" >&2
  exit 2
fi

# Provisional application identifier; confirm ownership before store release.
flutter create --no-pub --platforms=android,ios \
  --org com.makerstars --project-name maker_stars "$target"

# Discard only the generated counter-app test, never existing user files.
rm -f "$target/test/widget_test.dart"
mkdir -p "$target/test"
cp -R "$source_dir/lib/." "$target/lib/"
cp -R "$source_dir/test/." "$target/test/"
cp "$source_dir/pubspec.yaml" "$target/pubspec.yaml"

# Configure only necessary permissions. Do not enable background audio,
# external storage access, or cleartext networking.
python3 - "$target" <<'PY'
import sys
import plistlib
import xml.etree.ElementTree as ET
from pathlib import Path
root = Path(sys.argv[1])
manifest = root / "android/app/src/main/AndroidManifest.xml"
ns = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", ns)
tree = ET.parse(manifest)
node = tree.getroot()
for permission in ("android.permission.INTERNET", "android.permission.RECORD_AUDIO"):
    if not any(el.get(f"{{{ns}}}name") == permission for el in node.findall("uses-permission")):
        el = ET.Element("uses-permission", {f"{{{ns}}}name": permission})
        node.insert(0, el)
tree.write(manifest, encoding="utf-8", xml_declaration=True)
plist = root / "ios/Runner/Info.plist"
with plist.open("rb") as stream:
    data = plistlib.load(stream)
data["NSMicrophoneUsageDescription"] = "Maker Stars utilise le microphone uniquement lorsque tu choisis d’enregistrer ta voix."
with plist.open("wb") as stream:
    plistlib.dump(data, stream, sort_keys=False)
PY
echo "Development scaffold created: $target"
echo "Run flutter pub get, flutter analyze and flutter test inside it."
