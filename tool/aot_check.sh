#!/usr/bin/env bash
# Compila um app descartável que usa a lib em AOT (modo profile, com
# --obfuscate, no Linux), gera um PDF e falha se der erro ou aviso novo.
#
# O `flutter test` roda em JIT e não vê o que só quebra no app do cliente:
# membros que só funcionam em debug e código cortado ou renomeado.
#
# Roda sem abrir janela: no Xvfb (CI) ou no broadway do GTK. O renderizador
# por software precisa do Skia, porque o Impeller exige uma placa de vídeo.
#
# Uso: tool/aot_check.sh [pdf de saída]
# Precisa de: clang, cmake, ninja, GTK 3 (dev) e xvfb-run ou broadwayd.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="$(realpath -m "${1:-$repo/build/aot/aot.pdf}")"
flutter="${FLUTTER:-flutter}"
work="$(mktemp -d)"
broadway=''
cleanup() {
  if [ -n "$broadway" ]; then kill "$broadway" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT

app="$work/aot_check"
"$flutter" create --platforms=linux --empty --project-name aot_check "$app" >/dev/null
cat > "$app/pubspec.yaml" <<YAML
name: aot_check
publish_to: none
environment:
  sdk: ^3.13.1
dependencies:
  flutter:
    sdk: flutter
  lib_pdf:
    path: $repo
$(grep -E '^  (flutter_svg|qr_flutter):' "$repo/pubspec.yaml")
flutter:
  uses-material-design: true
  assets:
    - assets/
  fonts:
    - family: Montserrat
      fonts:
        - asset: assets/Montserrat-Regular.ttf
        - asset: assets/Montserrat-Bold.ttf
YAML
# Nos mesmos lugares do repositório, para os imports relativos valerem.
mkdir -p "$app/tool/aot_check" "$app/test/support" "$app/assets" "$(dirname "$out")"
cp "$repo/tool/aot_check/main.dart" "$app/tool/aot_check/"
cp "$repo/test/support/svg_samples.dart" "$app/test/support/"
rm -f "$out"
cp "$repo"/test/fixtures/images/* "$repo"/test/fixtures/fonts/Montserrat-{Regular,Bold}.ttf "$app/assets/"
(cd "$app" && "$flutter" build linux --profile -t tool/aot_check/main.dart --obfuscate --split-debug-info="$work/symbols")

run=("$app/build/linux/x64/profile/bundle/aot_check")
if command -v xvfb-run >/dev/null; then
  run=(xvfb-run -a "${run[@]}")
else
  display=":$((20 + RANDOM % 70))"
  broadwayd --unixsocket "$work/broadway.sock" "$display" >/dev/null 2>&1 &
  broadway=$!
  sleep 1
  export GDK_BACKEND=broadway BROADWAY_DISPLAY="$display"
fi
export AOT_OUT="$out" FLUTTER_LINUX_RENDERER=software
export FLUTTER_ENGINE_SWITCHES=1 FLUTTER_ENGINE_SWITCH_1=enable-impeller=false
status=0
timeout 120 "${run[@]}" > "$work/log" 2>&1 || status=$?
cat "$work/log"
# O AOT_OK é obrigatório: um app que fecha sozinho antes de gerar sai com 0.
if [ "$status" -ne 0 ] || ! grep -q '^\(flutter: \)\?AOT_OK' "$work/log"; then
  echo "A conferência em AOT falhou (saída $status)." >&2
  exit 1
fi
echo "PDF gerado em AOT: $out"
