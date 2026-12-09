use std::env;
use std::path::{Path, PathBuf};
use std::process::Command;

fn main() {
    println!("cargo:rerun-if-changed=csrc/hevc_decode.c");
    println!("cargo:rerun-if-changed=csrc/wayland_inhibit.c");

    // 1. FFmpeg HEVC 4:4:4 low-latency decoder shim
    let avcodec = pkg_config::Config::new()
        .probe("libavcodec")
        .expect("libavcodec (ffmpeg) development headers not found via pkg-config");
    let avutil = pkg_config::Config::new()
        .probe("libavutil")
        .expect("libavutil (ffmpeg) development headers not found via pkg-config");

    let mut dec_build = cc::Build::new();
    dec_build.file("csrc/hevc_decode.c");
    dec_build.flag_if_supported("-O3");
    dec_build.flag_if_supported("-Wall");
    dec_build.flag_if_supported("-Wextra");
    for path in avcodec.include_paths.iter().chain(avutil.include_paths.iter()) {
        dec_build.include(path);
    }
    dec_build.compile("echo_hevc_decode");

    // 2. Wayland keyboard-shortcuts-inhibit-unstable-v1 shim (so Hyprland/Sway/GNOME
    //    pass Super+C / Super+V / Super+W / Super+Space / Super+Tab straight to the Mac)
    let out_dir = PathBuf::from(env::var("OUT_DIR").expect("OUT_DIR not set"));
    let xml = Path::new(
        "/usr/share/wayland-protocols/unstable/keyboard-shortcuts-inhibit/keyboard-shortcuts-inhibit-unstable-v1.xml",
    );

    let mut wl_build = cc::Build::new();
    wl_build.file("csrc/wayland_inhibit.c");
    wl_build.flag_if_supported("-O3");
    wl_build.flag_if_supported("-Wall");
    wl_build.flag_if_supported("-Wextra");

    if xml.exists()
        && let Ok(wl_client) = pkg_config::Config::new().probe("wayland-client")
    {
        let proto_h = out_dir.join("keyboard-shortcuts-inhibit-unstable-v1-client-protocol.h");
        let proto_c = out_dir.join("keyboard-shortcuts-inhibit-unstable-v1-client-protocol.c");

        let ok_h = Command::new("wayland-scanner")
            .args(["client-header", xml.to_str().unwrap(), proto_h.to_str().unwrap()])
            .status()
            .is_ok_and(|s| s.success());
        let ok_c = Command::new("wayland-scanner")
            .args(["private-code", xml.to_str().unwrap(), proto_c.to_str().unwrap()])
            .status()
            .is_ok_and(|s| s.success());

        if ok_h && ok_c {
            wl_build.define("ECHO_HAVE_WAYLAND_INHIBIT", "1");
            wl_build.include(&out_dir);
            wl_build.file(&proto_c);
            for path in &wl_client.include_paths {
                wl_build.include(path);
            }
        }
    }

    wl_build.compile("echo_wayland_inhibit");
}
