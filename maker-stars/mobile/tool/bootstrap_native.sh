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
echo "Development scaffold created: $target"
echo "Run flutter pub get, flutter analyze and flutter test inside it."
