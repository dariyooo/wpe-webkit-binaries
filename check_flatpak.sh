#!/usr/bin/env bash
# Fails when a library or helper in the unpacked archive at $1 links something
# the flatpak runtime in versions.env does not carry. The libraries the app's own
# flatpak modules provide (FLATPAK_APP_LIBRARIES) count as present.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=versions.env
source "$HERE/versions.env"
STAGE="$(cd "$1" && pwd)"
RUNTIME="$FLATPAK_RUNTIME//$FLATPAK_RUNTIME_VERSION"

flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install -y --user --noninteractive flathub "$RUNTIME"

# flatpak needs a session bus, which a CI runner has none of
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-$(mktemp -d)}"
# ldd prints "f: <tab>libxml2.so.2 => not found"; match the library names exactly
provided="$(echo "$FLATPAK_APP_LIBRARIES" | sed 's/\./\\./g' | tr ' ' '|')"
missing="$(dbus-run-session -- flatpak run --filesystem="$STAGE" --command=sh "$RUNTIME" -c '
  cd "$0"
  for f in lib/*.so.* lib/wpe-webkit-2.0/injected-bundle/*.so libexec/wpe-webkit-2.0/*; do
    [ -L "$f" ] && continue
    LD_LIBRARY_PATH="$PWD/lib" ldd "$f" 2>/dev/null | grep "not found" | sed "s|^|$f: |"
  done
' "$STAGE" | { grep -vE ":[[:space:]]+($provided) => not found" || true; })"

if [ -n "$missing" ]; then
  echo "$RUNTIME lacks:"
  echo "$missing"
  exit 1
fi
echo "every library resolves in $RUNTIME"
