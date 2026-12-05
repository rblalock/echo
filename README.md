# Echo

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-lightgrey) ![Swift 6](https://img.shields.io/badge/swift-6-orange) ![HEVC 4:4:4](https://img.shields.io/badge/video-HEVC%204%3A4%3A4-blue) ![QUIC](https://img.shields.io/badge/transport-QUIC-blueviolet) ![MIT](https://img.shields.io/badge/license-MIT-green)

Echo shows one of your Macs on another and lets you control it, straight between the two over Tailscale or your local network, with no account, cloud or server of its own.

The shared Mac captures its screen only when something changes and encodes it in hardware as HEVC with full 4:4:4 colour, so small text stays as sharp as on the screen itself. It learns how fast the link is from every frame and sends only what the link can carry right now, so a slow link lowers the frame rate instead of building a lag, and a still screen sharpens until text is crisp. Picture, input and control travel as separate streams on one encrypted QUIC connection, so your keys never wait behind video.

## Install

Requires a Mac with Apple silicon and macOS 26 or later, on both sides. Download the disk image from [Releases](https://github.com/theiskaa/echo/releases) and drag Echo to Applications on each. Echo walks you through its permissions the first time, then opens its window whenever you open it from Spotlight, Finder or the Dock. Its menu bar item stays there too, with the window closed.

## Use

Turn on **Share this Mac** on the Mac you want to reach, in the sidebar of Echo's window or its menu bar item; it needs Screen Recording, and Accessibility to be controlled. On the other Mac, pick it under **Your Macs** in the sidebar, found through Tailscale or Bonjour, and click **Open**. The first time, both show the same six-digit code: click **They Match**, then **Allow** on the shared Mac, and tick **Remember this Mac** to skip this next time.

The other Mac's screen fills the window as the sidebar slides away; the toggle beside the window buttons brings the sidebar back over it. Press **⌘Esc** to take control and again to give it back; Settings › Keyboard sets another shortcut. With Accessibility on here too, ⌘Tab and ⌘Space reach the other Mac, and copied text goes both ways. **Fit**, **100%**, full screen and a display picker are above the picture. **Disconnect** ends the session, and the shared Mac always shows when it is in use, with **Stop** to end it from there.

## Encryption and privacy

Echo has no server: it talks only to your other Mac. The connection is QUIC, which always runs TLS 1.3, and each Mac proves itself in the handshake with its own P-256 key, made and kept in its Keychain and never leaving it. Over Tailscale the traffic also runs inside your tailnet's WireGuard tunnel.

The pairing code comes from both keys and random values one side commits to before seeing the other's, so no one in between can make two connections match, and after pairing each Mac accepts only the other's key. Input is never posted while the shared Mac is locked or into Echo's own windows, copies a password manager marks as private never cross, and nothing you type or copy is logged.
