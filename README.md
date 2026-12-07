# Echo

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-lightgrey) ![Swift 6](https://img.shields.io/badge/swift-6-orange) ![HEVC 4:4:4](https://img.shields.io/badge/video-HEVC%204%3A4%3A4-blue) ![QUIC](https://img.shields.io/badge/transport-QUIC-blueviolet) ![MIT](https://img.shields.io/badge/license-MIT-green)

Echo shows one of your Macs on another and lets you control it, straight between the two over Tailscale or your local network, with no account, cloud or server of its own.

The shared Mac captures its screen only when something changes and encodes it in hardware as HEVC with full 4:4:4 colour, so small text stays as sharp as on the screen itself. It learns how fast the link is from every frame and sends only what the link can carry right now, so a slow link lowers the frame rate instead of building a lag, and a still screen sharpens until text is crisp. Picture, input and control travel as separate streams on one encrypted QUIC connection, so your keys never wait behind video.

## Install

Requires a Mac with Apple silicon and macOS 26 or later, on both sides. Download the disk image from [Releases](https://github.com/theiskaa/echo/releases) and drag Echo to Applications on each. Echo walks you through its permissions the first time, then opens its window whenever you open it from Spotlight, Finder or the Dock. Its menu bar item stays there too, with the window closed.

## Encryption and privacy

Echo has no server of its own. Besides your other Mac, it goes online only to check its update feed, a small file signed by its developer, once a day when its window opens (turn this off in Settings, under About) and whenever you choose Check for Updates, and, when you click Update, to download the update and have macOS confirm that Apple notarized it. It installs an update only once its signature, notarization and version all check out. To find your Macs nearby, it also looks on your local network. The connection between your Macs is QUIC, which always runs TLS 1.3, and each Mac proves itself in the handshake with its own P-256 key, made and kept in its Keychain and never leaving it. Over Tailscale the traffic also runs inside your tailnet's WireGuard tunnel.

The pairing code comes from both keys and random values one side commits to before seeing the other's, so no one in between can make two connections match, and after pairing each Mac accepts only the other's key. Input is never posted while the shared Mac is locked or into Echo's own windows, copies a password manager marks as private never cross, and nothing you type or copy is logged.
