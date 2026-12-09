fn main() {
    println!("cargo:rerun-if-changed=csrc/hevc_decode.c");

    let avcodec = pkg_config::Config::new()
        .probe("libavcodec")
        .expect("libavcodec (ffmpeg) development headers not found via pkg-config");
    let avutil = pkg_config::Config::new()
        .probe("libavutil")
        .expect("libavutil (ffmpeg) development headers not found via pkg-config");

    let mut build = cc::Build::new();
    build.file("csrc/hevc_decode.c");
    build.flag_if_supported("-O3");
    build.flag_if_supported("-Wall");
    build.flag_if_supported("-Wextra");

    for path in avcodec.include_paths.iter().chain(avutil.include_paths.iter()) {
        build.include(path);
    }

    build.compile("echo_hevc_decode");
}
