# Echo Linux / Omarchy Viewer (`echo-linux`)

Native Linux viewer for [Echo](https://echotail.net/) — low-latency HEVC 4:4:4 Mac screen sharing over Tailscale or LAN via QUIC/mTLS.

Works directly with **unmodified stock Echo** on macOS 26+ (Apple Silicon).

## Requirements (Omarchy / Arch Linux)

```sh
sudo pacman -S --needed ffmpeg wl-clipboard libsecret wayland-protocols tailscale rust
```

(`gum` is optional and only used if you launch the fallback terminal picker with `echo-linux launch --tui`.)

## Install (Omarchy)

```sh
./linux/install-omarchy.sh
```

This builds `echo-linux` in release mode, installs `~/.local/bin/echo-linux`, extracts Echo's native 256×256 icon from `Resources/AppIcon.icns`, and installs `~/.local/share/applications/Echo.desktop` so **Echo** appears in your app launcher (`SUPER + SPACE`).

## Native Launcher Window

Press **`SUPER + SPACE`** and launch **Echo** (or run `echo-linux` with no arguments):

- Opens a standalone native Wayland window (no terminal window required) listing every macOS peer on your tailnet with live `Online / Offline`, `Paired / New`, and `Auto-unlock` status.
- **Navigation:**
  - `↑` / `↓` and `Enter` (or click a row) — connect and transition directly into the live 4:4:4 viewer in the same window
  - `L` (or click the **key icon** on a row) — save, update, or clear that Mac's unlock login in your Linux system keyring
  - `R` (or click **Refresh**) — refresh Tailscale peers
  - `Esc` — back / close
- **In-window pairing:** First-time pairing displays the 6-digit commit-reveal code right inside the window to match against Echo's macOS approval prompt.
- **In-window unlock prompt:** Selecting a locked Mac without a saved login opens a masked login sheet (supports `Tab`, `Backspace`, `Ctrl+V` paste, and saving in GNOME Keyring).

## Top-Edge Hover Bar

While viewing a Mac, move your mouse to the very top edge near the center of the window to fade in the floating control pill (positioned so macOS's left app menus and right status icons stay unobstructed):

| Control | What it does |
|---|---|
| **`● <Mac>`** | Live status indicator (green when active, amber with notice text when Locked or Watch-only) |
| **`Keys -> Mac [RCtrl]`** | Click (or tap **`Right Ctrl`** / **`Ctrl+Alt+Shift+G`**) to toggle Wayland shortcut grab |
| **`Display 1/N`** | Shown automatically on multi-display Macs; click to cycle displays live |
| **`Fit` / `1:1`** | Toggle between window-fit scaling and native 1:1 Retina pixels (smooth cursor-follow pan when larger than your window) |
| **`Sync Clip`** | Smart one-click clipboard sync (pushes new Linux clipboard text to Mac, or pulls Mac clipboard into Linux) |
| **`Cmd: Super` / `Alt`** | Swap which Linux modifier sends macOS `⌘` Command on the fly |
| **`60fps  4.2ms`** | Live stats chip; click to toggle detailed readout including HEVC decode time |
| **`Fullscreen` / `Windowed`** | Toggle native Wayland borderless fullscreen |
| **`Close`** | Cleanly disconnects Echo and drops any active VNC unlock hold |

The pill also briefly flashes for ~2 seconds on connect and whenever you toggle keyboard grab, so you always have clear feedback even in borderless/tiled Hyprland windows.

## Keyboard Shortcuts, Clipboard & Drag-and-Drop

- **Wayland Shortcut Grab (`zwp_keyboard_shortcuts_inhibit_v1`):** Active automatically while the viewer window is focused, so `Super+C`, `Super+V`, `Super+W`, `Super+Space`, `Super+Tab`, `Super+Q`, etc. go straight to the Mac as `⌘` shortcuts instead of triggering Omarchy/Hyprland bindings.
- **Release / Re-grab:** Tap **`Right Ctrl`** (or press **`Ctrl + Alt + Shift + G`**) to hand shortcuts back to Hyprland/Omarchy. Moving focus away from the Echo window releases grab automatically.
- **Clipboard Sync:** Pressing `⌘V` automatically pushes your local Wayland clipboard (`wl-paste`) to the Mac right before the keystroke. Unfocusing the Echo window sends `LetGo`, which releases any held keys and pulls text copied on the Mac into your Linux clipboard (`wl-copy`).
- **Drag-and-Drop Files:** Drop a local file or folder onto the Echo window to transfer it to the Mac at the drop coordinates over Echo's side file lane (`Lane 5`) with `FileCredit` flow control.

## Unlocking a Locked Mac & Keyring Persistence

Echo intentionally blocks remote input while a Mac is locked (and macOS blocks third-party user-space apps on the Lock Screen). `echo-linux` solves this cleanly using Apple's built-in Screen Sharing daemon:

1. Enable **Screen Sharing** (or **Remote Management**) on the Mac in *System Settings → General → Sharing*.
2. Save your macOS login once via the launcher's **key icon** (`L`) or `echo-linux auth set <mac>`. Credentials are stored encrypted in your Linux system keyring (`gnome-keyring` via `secret-tool`), never in plain text.
3. When opening a Mac:
   - `echo-linux` probes Echo over QUIC first — if the Mac is **already unlocked**, VNC is skipped completely.
   - If the Mac is **locked** (or at the LoginWindow after a reboot), `echo-linux` authenticates over Apple Screen Sharing (**RFB 3.8 + ARD type 30**, port `5900`), wakes and unlocks the screen, and waits for Echo's live `Notice::Unlocked`.
   - Because macOS `screensharingd` automatically re-locks a Mac when the VNC session that unlocked it disconnects, `echo-linux` holds an idle **zero-video-traffic** VNC connection in the background while you work in Echo (all video and input still flow 100% over Echo's 4:4:4 QUIC session). When you close Echo, the hold drops and macOS automatically locks the Mac back up.

## CLI Reference

```sh
# Open the native Wayland Echo launcher window
echo-linux
echo-linux launch

# Open the terminal TUI picker instead
echo-linux launch --tui

# List macOS peers on your tailnet with pairing & saved keyring login status
echo-linux list

# Connect directly to a Mac (pairs automatically if new)
echo-linux connect <mac-name>

# Connect and auto-unlock via Apple Screen Sharing if locked
echo-linux connect <mac-name> --unlock
echo-linux unlock <mac-name>

# Unlock only without opening the viewer window
echo-linux unlock <mac-name> --no-connect

# Start without grabbing Wayland/Hyprland shortcuts (optional: map Alt -> Command)
echo-linux connect <mac-name> --no-grab --cmd-key alt

# Manage saved macOS unlock logins in GNOME Keyring
echo-linux auth set <mac-name> [--user <macos-username>]
echo-linux auth clear <mac-name>

# Forget a paired Mac locally or inspect this machine's P-256 identity
echo-linux forget <mac-name>
echo-linux identity
```

## Privacy & Local State

No personal hostnames, keys, or passwords are stored in this repository. Runtime state lives strictly under standard XDG directories:

- `~/.local/share/echo/identity.p8` (`0600`) — this Linux machine's ECDSA P-256 private key
- `~/.local/share/echo/paired.json` (`0600`) — pinned Mac public-key hashes and addresses
- `~/.local/state/echo/echo.log` — detached launcher logs (when using `--tui`)
- **Linux System Keyring** (`org.freedesktop.secrets`) — optional encrypted macOS unlock credentials

## Architecture & Testing

- **Wire compatibility:** `src/wire.rs` implements EchoWire v3 and unit-tests round-trip encoding/decoding directly against the golden binary fixtures in `../Tests/EchoWireTests/Fixtures/v3/`.
- **Low-latency decode & render:** `csrc/hevc_decode.c` configures FFmpeg `libavcodec` with `AV_CODEC_FLAG_LOW_DELAY` and `FF_THREAD_SLICE` (zero frame-queue buffering) and `src/render.rs` uploads Y/U/V planes directly to Vulkan via `wgpu` using Echo's exact BT.709 video-range matrix (`PictureShader.swift`).

```sh
cd linux && cargo test
```
