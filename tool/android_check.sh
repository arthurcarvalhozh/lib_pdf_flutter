#!/usr/bin/env bash
# Confere que o visualizador dos apps mostra os PDFs da lib como os outros
# leitores: num aparelho Android conectado, desenha os PDFs dos testes com o
# `Printing.raster` (o que o `PdfPreview` usa) e compara com a pintura do
# Flutter (build/visual/) e com o Poppler e o Ghostscript (build/pdfs/).
#
# Instala um app descartável com id próprio e o desinstala no fim: não mexe nos
# apps de produção. Rode antes `flutter test`, que gera os PDFs.
#
# Uso: tool/android_check.sh [versão do printing] [serial do aparelho]
# Precisa de: adb, o SDK do Android, pdftoppm, gs e o Pillow. Leva uns 8 minutos.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
printing="${1:-5.15.0}" # a do valvulas; a do diagnox é a 5.13.4
if [ -n "${2:-}" ]; then export ANDROID_SERIAL="$2"; fi
flutter="${FLUTTER:-flutter}"
id=br.com.libpdf.lib_pdf_android_check
out="$repo/build/android/$printing"
work="$(mktemp -d)"
cleanup() {
  adb uninstall "$id" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

app="$work/app"
"$flutter" create --platforms=android --empty --org br.com.libpdf --project-name lib_pdf_android_check "$app" >/dev/null
cat > "$app/pubspec.yaml" <<YAML
name: lib_pdf_android_check
publish_to: none
environment:
  sdk: ^3.13.1
dependencies:
  flutter:
    sdk: flutter
  printing: $printing
  path_provider: any
flutter:
  assets:
    - pdfs/
YAML
cp "$repo/tool/android_check/main.dart" "$app/lib/main.dart"
mkdir "$app/pdfs"
for f in "$repo"/build/visual/*.pdf; do cp "$f" "$app/pdfs/visual__$(basename "$f")"; done
for f in "$repo"/build/pdfs/*.pdf; do cp "$f" "$app/pdfs/teste__$(basename "$f")"; done
(cd "$app" && "$flutter" build apk --release --target-platform "android-arm64")

adb install -r "$app/build/app/outputs/flutter-apk/app-release.apk" >/dev/null
adb logcat -c
adb shell am start -n "$id/.MainActivity" >/dev/null
for _ in $(seq 1 300); do
  if adb logcat -d -s flutter | grep -q 'ANDROID_FIM'; then break; fi
  sleep 2
done
adb logcat -d -s flutter | sed -n 's/.*\(ANDROID_.*\)/\1/p' | tee "$work/log"
grep -q '^ANDROID_FIM: [0-9]' "$work/log" || { echo 'O app não terminou.' >&2; exit 1; }
if grep -q '^ANDROID_FALHOU' "$work/log"; then exit 1; fi

rm -rf "$out"
mkdir -p "$out"
adb pull "/sdcard/Android/data/$id/files/png" "$out" >/dev/null
python3 "$repo/tool/android_check/compare.py" "$out/png" "$repo/build"
