#!/usr/bin/env bash
# Downloads the official Godot WebRTC extension (godotengine/webrtc-native, MIT) into
# godot/addons/webrtc_native/. Invite codes (online play without port forwarding) need
# it; LAN and join-by-IP play work without it. Only the desktop libraries are kept
# (Linux, Windows, macOS), so the builds stay small. CI runs this before exporting.
#
#   godot/tools/webrtc/fetch.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION=1.2.2-stable
SHA256=98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5
DEST=addons/webrtc_native
if [ -f "$DEST/.version" ] && [ "$(cat "$DEST/.version")" = "$VERSION" ]; then
  echo "WebRTC extension $VERSION already in $DEST"
  exit 0
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
curl -fsSL -o "$TMP/webrtc.zip" "https://github.com/godotengine/webrtc-native/releases/download/$VERSION/godot-extension-webrtc_native.zip"
echo "$SHA256  $TMP/webrtc.zip" | sha256sum -c --quiet -
unzip -q "$TMP/webrtc.zip" -d "$TMP/x"
rm -rf "$DEST"
mkdir -p "$DEST/lib"
cp "$TMP"/x/addons/webrtc_native/LICENSE* "$TMP/x/addons/webrtc_native/webrtc_native.gdextension" "$DEST/"
for f in "$TMP"/x/addons/webrtc_native/lib/*; do
  case "$(basename "$f")" in
    *linux*x86_64.so|*windows*x86_64.dll|*windows*arm64.dll|*macos*) cp -r "$f" "$DEST/lib/" ;;
  esac
done
# list only the libraries kept, so exports never look for the others
grep -vE '^(android|ios)\.|\.(x86_32|arm32) =|^linux\.[a-z]+\.arm64' "$DEST/webrtc_native.gdextension" > "$TMP/ext"
mv "$TMP/ext" "$DEST/webrtc_native.gdextension"
echo "$VERSION" > "$DEST/.version"
echo "WebRTC extension $VERSION installed in $DEST"
