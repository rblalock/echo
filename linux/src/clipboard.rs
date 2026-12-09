//! Wayland clipboard integration using `wl-copy` / `wl-paste` (standard on Omarchy/Hyprland).

use crate::wire::CLIPBOARD_MAX_BYTES;
use std::io::Write;
use std::process::{Command, Stdio};

/// Reads plain UTF-8 text from the local Linux clipboard, up to Echo's 256 KiB wire limit.
pub fn read_text() -> Option<String> {
    let out = Command::new("wl-paste")
        .args(["--no-newline", "--type", "text/plain;charset=utf-8"])
        .stderr(Stdio::null())
        .output()
        .or_else(|_| {
            Command::new("wl-paste")
                .args(["--no-newline"])
                .stderr(Stdio::null())
                .output()
        })
        .ok()?;
    if !out.status.success() || out.stdout.is_empty() || out.stdout.len() > CLIPBOARD_MAX_BYTES {
        return None;
    }
    String::from_utf8(out.stdout).ok()
}

/// Writes plain UTF-8 text received from the Mac into the local Linux clipboard.
pub fn write_text(text: &str) {
    let Ok(mut child) = Command::new("wl-copy")
        .args(["--type", "text/plain;charset=utf-8"])
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
    else {
        return;
    };
    if let Some(mut stdin) = child.stdin.take() {
        let _ = stdin.write_all(text.as_bytes());
    }
    // `wl-copy` forks to serve Wayland selections and exits the parent quickly.
    let _ = child.wait();
}
