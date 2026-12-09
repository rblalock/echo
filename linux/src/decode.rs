//! Low-latency HEVC 4:4:4 decoder backed by system FFmpeg (libavcodec) via `csrc/hevc_decode.c`.
//! Converts Echo's HVCC/AVCC 4-byte length-prefixed NALs + parameter sets into Annex-B.

use crate::wire::VideoFrame;
use anyhow::{Result, bail};
use std::ffi::c_void;

#[repr(C)]
struct EchoDecodedPlane {
    data: *const u8,
    linesize: i32,
}

#[repr(C)]
struct EchoDecodedFrame {
    width: i32,
    height: i32,
    pix_fmt: i32,
    color_range: i32,
    planes: [EchoDecodedPlane; 3],
}

unsafe extern "C" {
    fn echo_hevc_create(thread_count: i32) -> *mut c_void;
    fn echo_hevc_destroy(dec: *mut c_void);
    fn echo_hevc_flush(dec: *mut c_void);
    fn echo_hevc_decode(
        dec: *mut c_void,
        annexb_data: *const u8,
        annexb_len: i32,
        out: *mut EchoDecodedFrame,
    ) -> i32;
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PixelFormat {
    Yuv444,
    Yuv420,
    Yuv422,
}

/// Owned tightly-packed Y, U, V planes ready for GPU upload.
pub struct DecodedPicture {
    pub width: u32,
    pub height: u32,
    #[allow(dead_code)]
    pub format: PixelFormat,
    pub full_range: bool,
    pub y: Vec<u8>,
    pub u: Vec<u8>,
    pub v: Vec<u8>,
    pub uv_width: u32,
    pub uv_height: u32,
}

pub struct HevcDecoder {
    raw: *mut c_void,
    annexb_buf: Vec<u8>,
    generation: Option<u32>,
    has_keyframe: bool,
}

// FFmpeg decoder instance is strictly used on one dedicated decode thread.
unsafe impl Send for HevcDecoder {}

impl HevcDecoder {
    pub fn new(threads: i32) -> Result<Self> {
        let raw = unsafe { echo_hevc_create(threads) };
        if raw.is_null() {
            bail!("failed to initialize FFmpeg HEVC decoder");
        }
        Ok(Self {
            raw,
            annexb_buf: Vec::with_capacity(512 * 1024),
            generation: None,
            has_keyframe: false,
        })
    }

    pub fn reset(&mut self) {
        unsafe { echo_hevc_flush(self.raw) };
        self.has_keyframe = false;
    }

    /// Decodes a `VideoFrame`. Always decodes inter-frames to maintain DPB state,
    /// but skips copying planes to CPU output when `extract_picture` is false.
    pub fn decode(
        &mut self,
        frame: &VideoFrame,
        extract_picture: bool,
    ) -> Result<Option<DecodedPicture>> {
        if self.generation != Some(frame.generation) {
            self.reset();
            self.generation = Some(frame.generation);
        }

        if frame.is_key_frame() {
            self.has_keyframe = true;
        } else if !self.has_keyframe {
            // Wait for the first keyframe of this generation.
            return Ok(None);
        }

        self.annexb_buf.clear();
        // Prepend VPS/SPS/PPS parameter sets on keyframes.
        for ps in &frame.parameter_sets {
            self.annexb_buf.extend_from_slice(&[0, 0, 0, 1]);
            self.annexb_buf.extend_from_slice(ps);
        }

        // Convert 4-byte big-endian length-prefixed NAL units into Annex-B start codes.
        let units = &frame.units;
        let mut pos = 0usize;
        while pos + 4 <= units.len() {
            let nal_len =
                u32::from_be_bytes([units[pos], units[pos + 1], units[pos + 2], units[pos + 3]])
                    as usize;
            pos += 4;
            if nal_len == 0 || pos + nal_len > units.len() {
                bail!(
                    "malformed HVCC NAL length {nal_len} at offset {pos} (total {})",
                    units.len()
                );
            }
            self.annexb_buf.extend_from_slice(&[0, 0, 0, 1]);
            self.annexb_buf.extend_from_slice(&units[pos..pos + nal_len]);
            pos += nal_len;
        }

        if self.annexb_buf.is_empty() {
            return Ok(None);
        }

        let mut out = EchoDecodedFrame {
            width: 0,
            height: 0,
            pix_fmt: -1,
            color_range: 0,
            planes: [
                EchoDecodedPlane {
                    data: std::ptr::null(),
                    linesize: 0,
                },
                EchoDecodedPlane {
                    data: std::ptr::null(),
                    linesize: 0,
                },
                EchoDecodedPlane {
                    data: std::ptr::null(),
                    linesize: 0,
                },
            ],
        };

        let rc = unsafe {
            echo_hevc_decode(
                self.raw,
                self.annexb_buf.as_ptr(),
                self.annexb_buf.len() as i32,
                &mut out,
            )
        };

        if rc < 0 {
            if frame.is_key_frame() {
                self.reset();
            }
            bail!("HEVC decode error (code {rc})");
        }
        if rc == 0 || !extract_picture {
            return Ok(None);
        }

        let width = out.width as u32;
        let height = out.height as u32;
        let (format, uv_width, uv_height) = match out.pix_fmt {
            0 => (PixelFormat::Yuv444, width, height),
            1 => (PixelFormat::Yuv420, width.div_ceil(2), height.div_ceil(2)),
            2 => (PixelFormat::Yuv422, width.div_ceil(2), height),
            other => bail!("unsupported decoded pixel format {other}"),
        };

        let y = unsafe { copy_plane(out.planes[0].data, out.planes[0].linesize, width, height) };
        let u = unsafe {
            copy_plane(
                out.planes[1].data,
                out.planes[1].linesize,
                uv_width,
                uv_height,
            )
        };
        let v = unsafe {
            copy_plane(
                out.planes[2].data,
                out.planes[2].linesize,
                uv_width,
                uv_height,
            )
        };

        Ok(Some(DecodedPicture {
            width,
            height,
            format,
            full_range: out.color_range != 0,
            y,
            u,
            v,
            uv_width,
            uv_height,
        }))
    }
}

unsafe fn copy_plane(src: *const u8, linesize: i32, width: u32, height: u32) -> Vec<u8> {
    let w = width as usize;
    let h = height as usize;
    let stride = linesize as isize;
    let mut dst = vec![0u8; w * h];
    for row in 0..h {
        unsafe {
            let row_ptr = src.offset(row as isize * stride);
            std::ptr::copy_nonoverlapping(row_ptr, dst.as_mut_ptr().add(row * w), w);
        }
    }
    dst
}

impl Drop for HevcDecoder {
    fn drop(&mut self) {
        if !self.raw.is_null() {
            unsafe { echo_hevc_destroy(self.raw) };
            self.raw = std::ptr::null_mut();
        }
    }
}
