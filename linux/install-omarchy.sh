#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

BIN_DIR="$HOME/.local/bin"
APP_DIR="$HOME/.local/share/applications"
ICON_DIR="$HOME/.local/share/icons/hicolor/256x256/apps"
ICON_OUT="$ICON_DIR/echo-linux.png"
DESKTOP_FILE="$APP_DIR/Echo.desktop"

echo "Building echo-linux (release)..."
(cd "$SCRIPT_DIR" && cargo build --release)

install -Dm755 "$SCRIPT_DIR/target/release/echo-linux" "$BIN_DIR/echo-linux"
echo "Installed binary -> $BIN_DIR/echo-linux"

mkdir -p "$ICON_DIR" "$APP_DIR"

# Extract 256x256 PNG (ic08) directly from Echo's Resources/AppIcon.icns
if [[ -f "$REPO_ROOT/Resources/AppIcon.icns" ]]; then
  python3 - "$REPO_ROOT/Resources/AppIcon.icns" "$ICON_OUT" <<'PY'
import struct, sys

icns_path, out_path = sys.argv[1], sys.argv[2]
data = open(icns_path, "rb").read()
if data[:4] != b"icns":
    raise SystemExit("Not a valid .icns file")

pos = 8
pngs = {}
while pos + 8 <= len(data):
    tag = data[pos:pos+4]
    size = struct.unpack(">I", data[pos+4:pos+8])[0]
    if size < 8 or pos + size > len(data):
        break
    payload = data[pos+8:pos+size]
    if payload.startswith(b"\x89PNG\r\n\x1a\n"):
        pngs[tag] = payload
    pos += size

for preferred in (b"ic08", b"ic13", b"ic09", b"ic07"):
    if preferred in pngs:
        open(out_path, "wb").write(pngs[preferred])
        print(f"Extracted {preferred.decode()} PNG icon -> {out_path}")
        raise SystemExit(0)

if pngs:
    tag, payload = next(iter(pngs.items()))
    open(out_path, "wb").write(payload)
    print(f"Extracted {tag.decode()} PNG icon -> {out_path}")
    raise SystemExit(0)

raise SystemExit("No embedded PNG found in AppIcon.icns")
PY
  gtk-update-icon-cache "$HOME/.local/share/icons/hicolor" &>/dev/null || true
fi

cat >"$DESKTOP_FILE" <<EOF
[Desktop Entry]
Version=1.0
Name=Echo
Comment=Mac screen sharing over Tailscale (HEVC 4:4:4 over QUIC)
Exec=xdg-terminal-exec --app-id=TUI.float -e $BIN_DIR/echo-linux launch
Terminal=false
Type=Application
Icon=echo-linux
StartupWMClass=echo-linux
Categories=Network;RemoteAccess;
Keywords=mac;screen;sharing;tailscale;remote;vnc;
StartupNotify=true
EOF

chmod 755 "$DESKTOP_FILE"
update-desktop-database "$APP_DIR" &>/dev/null || true

echo "Installed Omarchy launcher entry -> $DESKTOP_FILE"
echo "Press SUPER + SPACE and search 'Echo' to launch!"
