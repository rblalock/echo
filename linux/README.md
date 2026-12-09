# Echo Linux Viewer (`echo-linux`)

Native Linux viewer for [Echo](https://echotail.net/) — low-latency HEVC 4:4:4 Mac screen sharing over Tailscale or LAN via QUIC/mTLS.

Works directly with unmodified Echo on macOS 26+ (Apple Silicon).

## Features

- **EchoWire v3** over QUIC (UDP `7678`, ALPN `echo`, mTLS ECDSA P-256)
- **Commit-reveal 6-digit pairing** compatible with Echo's macOS approval dialog
- **Zero-frame-delay HEVC 4:4:4 decode** (FFmpeg `libavcodec` slice-threaded low-delay mode)
- **GPU BT.709 YCbCr 4:4:4 → RGB rendering** via `wgpu` (Vulkan/Wayland) with `Mailbox`/`Immediate` low-latency presentation
- **Low-latency input** with pointer coalescing, monotonic timestamps, and immediate `FrameAck` / `ClockProbe` pacing
- **Clipboard sync** (`wl-copy` / `wl-paste` on Wayland): automatically pushes Linux clipboard to the Mac before `⌘V`, and pulls Mac clipboard when window focus leaves
- **Drag-and-drop files & folders** from Linux onto the Echo window (over Echo's side file lane `5`)
- **Tailscale discovery** via `tailscale status --json`

## Privacy & Local State

No personal hostnames, keys, or certificates are stored in this repository. Runtime state is stored strictly in `$XDG_DATA_HOME/echo/` (default `~/.local/share/echo/`) with `0600` permissions:

- `identity.p8` — this Linux machine's ECDSA P-256 private key
- `paired.json` — pinned Mac public key hashes and addresses

## Requirements (Arch / Omarchy)

```sh
sudo pacman -S --needed ffmpeg wl-clipboard tailscale rust
```

## Build & Install

```sh
cd linux
cargo test
cargo build --release
install -Dm755 target/release/echo-linux ~/.local/bin/echo-linux
```

## Usage

```sh
# List macOS peers on your tailnet and pairing status
echo-linux list

# Connect (and pair on first run) using Tailscale short name, DNS name, or IP
echo-linux connect <mac-name>

# Unlock a locked Mac via Apple Screen Sharing (VNC/ARD port 5900), then open Echo
# (Automatically checks Echo first and skips VNC if the Mac is already unlocked!)
echo-linux unlock <mac-name>
# or
echo-linux connect <mac-name> --unlock

# Start without grabbing Wayland/Hyprland shortcuts (optional: map Alt -> Command instead)
echo-linux connect <mac-name> --no-grab --cmd-key alt

# Forget a paired Mac locally
echo-linux forget <mac-name>
```

### Unlocking a Locked Mac (`unlock`)

Echo intentionally blocks remote input on the macOS lock screen. `echo-linux unlock <mac>` solves this cleanly:
1. First probes Echo over QUIC — if the Mac is already unlocked, it **skips VNC completely** (never prompts for your password and never risks typing it into an open app).
2. If the Mac is locked (or at the LoginWindow after a reboot), it prompts for your macOS username and password (TTY echo disabled, never stored or logged, wiped from memory), authenticates over Apple Screen Sharing (**RFB 3.8 + ARD type 30**, port `5900`), unlocks the screen, disconnects VNC, and drops straight into your low-latency 4:4:4 Echo session.
3. Requires **Screen Sharing** (or **Remote Management**) enabled in macOS *System Settings → General → Sharing*.

### Omarchy / Hyprland Tips

- **Wayland Shortcut Grab (`zwp_keyboard_shortcuts_inhibit_v1`)** is enabled automatically while the Echo window is focused, so **`Super+C`, `Super+V`, `Super+W`, `Super+Space`, `Super+Tab`, `Super+Q`**, etc. go straight to your Mac as macOS `⌘` shortcuts instead of triggering Hyprland/Omarchy bindings.
- **Tap `Right Ctrl`** (or press **`Ctrl + Alt + Shift + G`**) at any time to release shortcut grab back to Hyprland/Omarchy (tap again to re-grab). Moving focus out of the window also releases grab automatically.
- Switching focus away from the Echo window releases all held keys/buttons (`LetGo`) and triggers the Mac to send any text you copied there into your Linux clipboard.
- Dropping a local file or folder onto the Echo window transfers it straight to the Mac at the cursor location.
