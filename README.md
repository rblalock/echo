# Echo

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-lightgrey) ![Swift 6](https://img.shields.io/badge/swift-6-orange) ![HEVC 4:4:4](https://img.shields.io/badge/video-HEVC%204%3A4%3A4-blue) ![QUIC](https://img.shields.io/badge/transport-QUIC-blueviolet) ![MIT](https://img.shields.io/badge/license-MIT-green)

Echo shows one of your Macs on another and lets you control it, straight between the two over Tailscale or your local network, with no account, cloud or server of its own.

The shared Mac captures its screen only when something changes and encodes it in hardware as HEVC with full 4:4:4 colour, so small text stays as sharp as on the screen itself. It learns how fast the link is from every frame and sends only what the link can carry right now, so a slow link lowers the frame rate instead of building a lag, and a still screen sharpens until text is crisp. Picture, input and control travel as separate streams on one encrypted QUIC connection, so your keys never wait behind video.

## Install

Requires a Mac with Apple silicon and macOS 26 or later, on both sides. On each Mac, run this in Terminal:

```sh
curl --proto '=https' -fsSL https://echotail.net/install.sh | sh
```

It downloads Echo, checks the download's checksum, Apple's notarization and Echo's signature, and moves it into Applications, all without sudo. Or download the disk image from [echotail.net](https://echotail.net) and drag Echo to Applications.

Echo walks you through its permissions the first time, then opens its window whenever you open it from Spotlight, Finder or the Dock. Its menu bar item stays there too, with the window closed. It updates itself: when a new version is out, Echo says so and installs it when you click Update.

## Encryption and privacy

Echo has no server of its own. Besides your other Mac, it goes online only to check its update feed, a small file we sign, once a day when its window opens (turn this off in Settings, under About) and whenever you choose Check for Updates, and, when you click Update, to download the update and have macOS confirm that Apple notarized it. It installs an update only once its signature, notarization and version all check out. To find your Macs nearby, it also looks on your local network. The connection between your Macs is QUIC, which always runs TLS 1.3, and each Mac proves itself in the handshake with its own P-256 key, made and kept in its Keychain and never leaving it. Over Tailscale the traffic also runs inside your tailnet's WireGuard tunnel.

The pairing code comes from both keys and random values one side commits to before seeing the other's, so no one in between can make two connections match, and after pairing each Mac accepts only the other's key. Input is never posted while the shared Mac is locked or into Echo's own windows, copies a password manager marks as private never cross, and nothing you type or copy is logged.

## Linux / Omarchy Viewer (`echo-linux`)

This fork adds a native Linux viewer (`echo-linux`, in [`linux/`](linux/README.md)) speaking EchoWire v3 over QUIC/mTLS so you can view and control Macs running **unmodified stock Echo** from Linux (Wayland / Hyprland / Omarchy) with full 4:4:4 Retina clarity and low latency.

### Quick Install (Omarchy / Arch Linux)

```sh
sudo pacman -S --needed ffmpeg wl-clipboard libsecret wayland-protocols tailscale rust
git clone https://github.com/rblalock/echo.git
cd echo
./linux/install-omarchy.sh
```

`install-omarchy.sh` builds `echo-linux` in release mode, installs `~/.local/bin/echo-linux`, extracts Echo's native icon from `Resources/AppIcon.icns`, and adds **Echo** to your app launcher (`SUPER + SPACE` → **Echo**).

### How It Works

1. **Native Launcher Window (`SUPER + SPACE` → `Echo`):** Opens a standalone Wayland window (no terminal required) listing your Tailscale Macs with live online, paired, and auto-unlock status. Click a Mac or use `↑/↓` + `Enter` to connect; first-time 6-digit pairing and optional unlock login happen right inside the window, then transition seamlessly into the live 4:4:4 viewer.
2. **Sharp 4:4:4 Video & Low Latency:** Decodes Echo's HEVC Main 4:4:4 stream with zero-frame-delay slice threading (`libavcodec`) and renders BT.709 YCbCr 4:4:4 → RGB directly on the GPU via `wgpu` (Vulkan), sending immediate `FrameAck`s and `ClockProbe` replies so the Mac's adaptive pacer stays responsive.
3. **Keyboard Shortcut Passthrough (Hyprland / Wayland):** Uses Wayland's `zwp_keyboard_shortcuts_inhibit_v1` protocol while focused so `Super+C`, `Super+V`, `Super+W`, `Super+Space`, `Super+Tab`, etc. go straight to the Mac as `⌘` shortcuts instead of triggering Omarchy/Hyprland bindings. Tap **`Right Ctrl`** (or **`Ctrl+Alt+Shift+G`**) at any time to release shortcuts back to Linux.
4. **Top-Edge Hover Bar:** Move your cursor to the very top edge (centered) to fade in a compact control pill:
   - Toggle **Keys → Mac / Linux** (`RCtrl`) and **Cmd: Super / Alt**
   - Toggle **Fit** vs **1:1** native Retina pixels (with smooth cursor-follow panning)
   - One-click **Sync Clip** (push/pull Wayland clipboard)
   - **Display 1/N** switcher on multi-monitor Macs
   - Live **FPS / RTT / decode** stats (click for detailed view), **Fullscreen**, and **Close**
5. **Unlocking a Locked Mac & Keyring Persistence:** Echo intentionally blocks input on the macOS lock screen. With **Screen Sharing** enabled on the Mac (*System Settings → General → Sharing*), clicking the key icon (or `L`) saves your macOS unlock login encrypted in your Linux system keyring (`gnome-keyring` via `secret-tool`). Whenever you open a locked Mac, `echo-linux` probes Echo first (skipping VNC if already unlocked), unlocks via Apple Screen Sharing (RFB 3.8 + ARD type 30), holds an idle zero-video-traffic VNC session so macOS doesn't immediately re-lock, and drops the hold when you close Echo so macOS auto-locks the Mac back up.
6. **Clipboard & Drag-and-Drop:** Pressing `⌘V` automatically pushes your Wayland clipboard to the Mac; unfocusing the window pulls text copied on the Mac into Linux; dropping local files or folders onto the Echo window sends them to the Mac over Echo's file lane.

### Privacy & Local State

No personal hostnames, keys, or credentials are stored in this repository. Runtime state lives strictly in standard XDG user directories:
- `~/.local/share/echo/identity.p8` (`0600`) — this Linux machine's ECDSA P-256 identity key
- `~/.local/share/echo/paired.json` (`0600`) — pinned Mac public-key hashes
- **Linux System Keyring** (`org.freedesktop.secrets`) — optional encrypted macOS unlock credentials (never written to plain-text files)

See [`linux/README.md`](linux/README.md) for the full CLI reference (`list`, `connect`, `unlock`, `auth`, `forget`, `launch --tui`) and architecture details.


