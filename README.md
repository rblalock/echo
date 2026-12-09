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

This fork adds a native Linux viewer ([`linux/`](linux/README.md)) so you can view and control Macs running **stock Echo** from Linux (Wayland / Hyprland / Omarchy) with full 4:4:4 Retina clarity and low latency.

### Quick Install (Omarchy / Arch Linux)

```sh
sudo pacman -S --needed ffmpeg wl-clipboard libsecret wayland-protocols tailscale rust
git clone https://github.com/rblalock/echo.git
cd echo
./linux/install-omarchy.sh
```

`install-omarchy.sh` builds `echo-linux`, installs `~/.local/bin/echo-linux`, extracts Echo's app icon, and adds **Echo** to your app launcher (`SUPER + SPACE` → **Echo**).

### Features

- **Native Launcher Window:** Opens a standalone Wayland window listing your Tailscale Macs with live online, paired, and unlock-login status. First-time 6-digit pairing and optional unlock login happen right inside the window before transitioning into the live session.
- **4:4:4 HEVC & Low Latency:** Zero-frame-delay HEVC 4:4:4 decoding (`libavcodec`) with direct Vulkan BT.709 YCbCr → RGB rendering (`wgpu`).
- **Keyboard Shortcut Passthrough:** Grabs Wayland/Hyprland shortcuts while focused so `Super+C`, `Super+V`, `Super+W`, `Super+Space`, `Super+Tab`, etc. go straight to the Mac as `⌘` shortcuts. Tap **`Right Ctrl`** (or **`Ctrl+Alt+Shift+G`**) at any time to release shortcuts back to Linux.
- **Top-Edge Hover Bar:** Move your cursor to the top-center edge to reveal controls for keyboard grab, **Fit / 1:1 Retina** scaling (with cursor-follow panning), clipboard sync, multi-display switching, `Cmd` modifier mapping (`Super` / `Alt`), live FPS/RTT stats, fullscreen, and close.
- **Unlock Locked Macs:** Echo intentionally blocks input on the macOS lock screen. With **Screen Sharing** enabled on the Mac (*System Settings → General → Sharing*), click the key icon (or press `L`) to save your macOS login in your Linux system keyring and automatically unlock a locked Mac when connecting (re-locking when you close Echo).
- **Clipboard & Drag-and-Drop:** `⌘V` pushes your Wayland clipboard to the Mac, unfocusing pulls text copied on the Mac back to Linux, and dropping local files or folders onto the window sends them to the Mac.

See [`linux/README.md`](linux/README.md) for the full CLI reference and technical details.


