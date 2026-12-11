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
flutter create --no-pub --platforms=android \
  --org com.makerstars --project-name maker_stars "$target"

# Discard only the generated counter-app test, never existing user files.
rm -f "$target/test/widget_test.dart"
mkdir -p "$target/test"
cp -R "$source_dir/lib/." "$target/lib/"
cp -R "$source_dir/test/." "$target/test/"
cp "$source_dir/pubspec.yaml" "$target/pubspec.yaml"
# Compile the native MP4 prototype with the generated Android project.
native_target="$target/android/app/src/main/kotlin/com/makerstars/maker_stars"
test -d "$native_target"
cp "$source_dir/native/android/PrivateMp4Muxer.kt" "$native_target/PrivateMp4Muxer.kt"
cp "$source_dir/native/android/PrivateAacEncoder.kt" "$native_target/PrivateAacEncoder.kt"
cp "$source_dir/native/android/PrivateAacDecoder.kt" "$native_target/PrivateAacDecoder.kt"
cp "$source_dir/native/android/PrivateVideoChannel.kt" "$native_target/PrivateVideoChannel.kt"
cp "$source_dir/native/android/PrivateVideoPicker.kt" "$native_target/PrivateVideoPicker.kt"
cp "$source_dir/native/android/MainActivity.kt" "$native_target/MainActivity.kt"
mkdir -p "$target/assets"
cp -R "$source_dir/assets/." "$target/assets/"

# Configure only necessary permissions. Do not enable background audio,
# external storage access, or cleartext networking.
python3 - "$target" <<'PY'
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
root = Path(sys.argv[1])
manifest = root / "android/app/src/main/AndroidManifest.xml"
ns = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", ns)
tree = ET.parse(manifest)
node = tree.getroot()
for permission in ("android.permission.INTERNET", "android.permission.RECORD_AUDIO", "android.permission.CAMERA"):
    if not any(el.get(f"{{{ns}}}name") == permission for el in node.findall("uses-permission")):
        el = ET.Element("uses-permission", {f"{{{ns}}}name": permission})
        node.insert(0, el)
# Camera is optional; the audio-only app remains usable without it.
for feature in ("android.hardware.camera", "android.hardware.camera.autofocus", "android.hardware.camera.front"):
    existing = next((el for el in node.findall("uses-feature") if el.get(f"{{{ns}}}name") == feature), None)
    if existing is None:
        existing = ET.Element("uses-feature", {f"{{{ns}}}name": feature})
        node.insert(0, existing)
    existing.set(f"{{{ns}}}required", "false")
tree.write(manifest, encoding="utf-8", xml_declaration=True)
# Prevent sensitive local drafts and auth data from normal backup or transfer.
application = node.find("application")
if application is None:
    raise RuntimeError("Missing Android application element")
application.set(f"{{{ns}}}allowBackup", "false")
application.set(f"{{{ns}}}fullBackupContent", "false")
application.set(f"{{{ns}}}dataExtractionRules", "@xml/maker_stars_data_extraction")
application.set(f"{{{ns}}}label", "Maker Stars")
rules = manifest.parent / "res/xml/maker_stars_data_extraction.xml"
rules.parent.mkdir(parents=True, exist_ok=True)
rules.write_text("""<?xml version="1.0" encoding="utf-8"?>
<data-extraction-rules>
    <cloud-backup>
        <exclude domain="root" path="." />
        <exclude domain="file" path="." />
        <exclude domain="database" path="." />
        <exclude domain="sharedpref" path="." />
        <exclude domain="external" path="." />
    </cloud-backup>
    <device-transfer>
        <exclude domain="root" path="." />
        <exclude domain="file" path="." />
        <exclude domain="database" path="." />
        <exclude domain="sharedpref" path="." />
        <exclude domain="external" path="." />
    </device-transfer>
</data-extraction-rules>
""", encoding="utf-8")
tree.write(manifest, encoding="utf-8", xml_declaration=True)
PY
echo "Development scaffold created: $target"
echo "Run flutter pub get, flutter analyze and flutter test inside it."
