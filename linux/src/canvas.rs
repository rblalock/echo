//! Shared 2D anti-aliased SDF + `ab_glyph` rasterizer for Echo's native Linux UI
//! (the top-edge hover bar and the native Echo launcher window).

use ab_glyph::{Font, FontArc, PxScale, ScaleFont};
use std::fs;
use std::process::Command;

pub struct Fonts {
    pub sans: Option<FontArc>,
    pub mono: Option<FontArc>,
}

impl Fonts {
    pub fn load() -> Self {
        let sans = load_first_font(
            &[
                "/usr/share/fonts/Adwaita/AdwaitaSans-Regular.ttf",
                "/usr/share/fonts/TTF/Inter-Regular.ttf",
                "/usr/share/fonts/liberation/LiberationSans-Regular.ttf",
                "/usr/share/fonts/TTF/DejaVuSans.ttf",
            ],
            "sans-serif",
        );
        let mono = load_first_font(&[], "monospace").or_else(|| sans.clone());
        Self { sans, mono }
    }
}

fn load_first_font(preferred_paths: &[&str], fc_query: &str) -> Option<FontArc> {
    for path in preferred_paths {
        if let Ok(bytes) = fs::read(path)
            && let Ok(font) = FontArc::try_from_vec(bytes)
        {
            return Some(font);
        }
    }
    if let Ok(out) = Command::new("fc-match")
        .args(["-f", "%{file}", fc_query])
        .output()
        && out.status.success()
    {
        let path = String::from_utf8_lossy(&out.stdout).trim().to_owned();
        if let Ok(bytes) = fs::read(&path)
            && let Ok(font) = FontArc::try_from_vec(bytes)
        {
            return Some(font);
        }
    }
    None
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MacKind {
    Laptop,
    Mini,
    Desktop,
}

impl MacKind {
    pub fn guess(name: &str) -> Self {
        let lower = name.to_ascii_lowercase();
        if lower.contains("mbp") || lower.contains("macbook") || lower.contains("air") {
            Self::Laptop
        } else if lower.contains("mini") || lower.contains("studio") {
            Self::Mini
        } else {
            Self::Desktop
        }
    }
}

pub struct Canvas {
    pub w: i32,
    pub h: i32,
    pub rgba: Vec<u8>,
}

impl Canvas {
    pub fn new(w: i32, h: i32) -> Self {
        Self {
            w,
            h,
            rgba: vec![0u8; (w.max(0) * h.max(0) * 4) as usize],
        }
    }

    pub fn clear(&mut self, color: [u8; 4]) {
        for px in self.rgba.chunks_exact_mut(4) {
            px.copy_from_slice(&color);
        }
    }

    pub fn blend_pixel(&mut self, x: i32, y: i32, src: [u8; 4]) {
        if x < 0 || y < 0 || x >= self.w || y >= self.h || src[3] == 0 {
            return;
        }
        let idx = ((y * self.w + x) * 4) as usize;
        let sa = src[3] as f32 / 255.0;
        let da = self.rgba[idx + 3] as f32 / 255.0;
        let out_a = sa + da * (1.0 - sa);
        if out_a <= 0.0001 {
            return;
        }
        for c in 0..3 {
            let sc = src[c] as f32 / 255.0;
            let dc = self.rgba[idx + c] as f32 / 255.0;
            let out_c = (sc * sa + dc * da * (1.0 - sa)) / out_a;
            self.rgba[idx + c] = (out_c * 255.0).round().clamp(0.0, 255.0) as u8;
        }
        self.rgba[idx + 3] = (out_a * 255.0).round().clamp(0.0, 255.0) as u8;
    }

    pub fn fill_rounded_rect(&mut self, x: f32, y: f32, w: f32, h: f32, r: f32, color: [u8; 4]) {
        if w <= 0.0 || h <= 0.0 || color[3] == 0 {
            return;
        }
        let r = r.min(w * 0.5).min(h * 0.5);
        let x0 = (x - 1.0).floor().max(0.0) as i32;
        let y0 = (y - 1.0).floor().max(0.0) as i32;
        let x1 = (x + w + 1.0).ceil().min(self.w as f32) as i32;
        let y1 = (y + h + 1.0).ceil().min(self.h as f32) as i32;
        let cx = x + w * 0.5;
        let cy = y + h * 0.5;
        let hx = w * 0.5 - r;
        let hy = h * 0.5 - r;

        for py in y0..y1 {
            for px in x0..x1 {
                let qx = (px as f32 + 0.5 - cx).abs() - hx;
                let qy = (py as f32 + 0.5 - cy).abs() - hy;
                let dist = qx.max(0.0).hypot(qy.max(0.0)) + qx.max(qy).min(0.0) - r;
                let cov = (0.5 - dist).clamp(0.0, 1.0);
                if cov > 0.0 {
                    let a = (color[3] as f32 * cov).round() as u8;
                    self.blend_pixel(px, py, [color[0], color[1], color[2], a]);
                }
            }
        }
    }

    pub fn stroke_rounded_rect(
        &mut self,
        x: f32,
        y: f32,
        w: f32,
        h: f32,
        r: f32,
        thickness: f32,
        color: [u8; 4],
    ) {
        if w <= 0.0 || h <= 0.0 || color[3] == 0 {
            return;
        }
        let r = r.min(w * 0.5).min(h * 0.5);
        let x0 = (x - thickness - 1.0).floor().max(0.0) as i32;
        let y0 = (y - thickness - 1.0).floor().max(0.0) as i32;
        let x1 = (x + w + thickness + 1.0).ceil().min(self.w as f32) as i32;
        let y1 = (y + h + thickness + 1.0).ceil().min(self.h as f32) as i32;
        let cx = x + w * 0.5;
        let cy = y + h * 0.5;
        let hx = w * 0.5 - r;
        let hy = h * 0.5 - r;
        let half_t = thickness * 0.5;

        for py in y0..y1 {
            for px in x0..x1 {
                let qx = (px as f32 + 0.5 - cx).abs() - hx;
                let qy = (py as f32 + 0.5 - cy).abs() - hy;
                let dist = qx.max(0.0).hypot(qy.max(0.0)) + qx.max(qy).min(0.0) - r;
                let edge_dist = (dist + half_t).abs() - half_t;
                let cov = (0.5 - edge_dist).clamp(0.0, 1.0);
                if cov > 0.0 {
                    let a = (color[3] as f32 * cov).round() as u8;
                    self.blend_pixel(px, py, [color[0], color[1], color[2], a]);
                }
            }
        }
    }

    pub fn fill_circle(&mut self, cx: f32, cy: f32, r: f32, color: [u8; 4]) {
        let x0 = (cx - r - 1.0).floor().max(0.0) as i32;
        let y0 = (cy - r - 1.0).floor().max(0.0) as i32;
        let x1 = (cx + r + 1.0).ceil().min(self.w as f32) as i32;
        let y1 = (cy + r + 1.0).ceil().min(self.h as f32) as i32;
        for py in y0..y1 {
            for px in x0..x1 {
                let d = (px as f32 + 0.5 - cx).hypot(py as f32 + 0.5 - cy) - r;
                let cov = (0.5 - d).clamp(0.0, 1.0);
                if cov > 0.0 {
                    let a = (color[3] as f32 * cov).round() as u8;
                    self.blend_pixel(px, py, [color[0], color[1], color[2], a]);
                }
            }
        }
    }

    pub fn stroke_circle(&mut self, cx: f32, cy: f32, r: f32, thickness: f32, color: [u8; 4]) {
        let half_t = thickness * 0.5;
        let pad = r + half_t + 1.5;
        let x0 = (cx - pad).floor().max(0.0) as i32;
        let y0 = (cy - pad).floor().max(0.0) as i32;
        let x1 = (cx + pad).ceil().min(self.w as f32) as i32;
        let y1 = (cy + pad).ceil().min(self.h as f32) as i32;
        for py in y0..y1 {
            for px in x0..x1 {
                let d = ((px as f32 + 0.5 - cx).hypot(py as f32 + 0.5 - cy) - r).abs() - half_t;
                let cov = (0.5 - d).clamp(0.0, 1.0);
                if cov > 0.0 {
                    let a = (color[3] as f32 * cov).round() as u8;
                    self.blend_pixel(px, py, [color[0], color[1], color[2], a]);
                }
            }
        }
    }

    pub fn draw_line(&mut self, x0: f32, y0: f32, x1: f32, y1: f32, thickness: f32, color: [u8; 4]) {
        let half_t = thickness * 0.5;
        let pad = half_t + 1.5;
        let min_x = (x0.min(x1) - pad).floor().max(0.0) as i32;
        let min_y = (y0.min(y1) - pad).floor().max(0.0) as i32;
        let max_x = (x0.max(x1) + pad).ceil().min(self.w as f32) as i32;
        let max_y = (y0.max(y1) + pad).ceil().min(self.h as f32) as i32;
        let dx = x1 - x0;
        let dy = y1 - y0;
        let len_sq = (dx * dx + dy * dy).max(1e-6);

        for py in min_y..max_y {
            for px in min_x..max_x {
                let fx = px as f32 + 0.5 - x0;
                let fy = py as f32 + 0.5 - y0;
                let t = ((fx * dx + fy * dy) / len_sq).clamp(0.0, 1.0);
                let dist = (fx - t * dx).hypot(fy - t * dy) - half_t;
                let cov = (0.5 - dist).clamp(0.0, 1.0);
                if cov > 0.0 {
                    let a = (color[3] as f32 * cov).round() as u8;
                    self.blend_pixel(px, py, [color[0], color[1], color[2], a]);
                }
            }
        }
    }

    /// Draws Echo's exact geometric brand mark from `EchoLayout.swift`:
    /// a solid disc in front, an open ring behind with a clean cutout gap between them.
    /// `swap` in `0.0..=1.0` smoothly trades their horizontal positions (used while connecting).
    pub fn draw_echo_mark(
        &mut self,
        cx: f32,
        cy: f32,
        size: f32,
        active: bool,
        swap: f32,
        color: [u8; 4],
    ) {
        let s = size / 100.0;
        let front_x = cx + (-11.0 + 22.0 * swap) * s;
        let behind_x = cx + (11.0 - 22.0 * swap) * s;
        let disc_r = 22.0 * s;
        let gap_r = 27.0 * s;
        let ring_r = 18.75 * s;
        let ring_half = 3.25 * s;

        let pad = 42.0 * s;
        let x0 = (cx - pad).floor().max(0.0) as i32;
        let y0 = (cy - pad).floor().max(0.0) as i32;
        let x1 = (cx + pad).ceil().min(self.w as f32) as i32;
        let y1 = (cy + pad).ceil().min(self.h as f32) as i32;

        for py in y0..y1 {
            for px in x0..x1 {
                let fx = px as f32 + 0.5;
                let fy = py as f32 + 0.5;

                // Front disc coverage
                let d_front = (fx - front_x).hypot(fy - cy) - disc_r;
                let cov_front = (0.5 - d_front).clamp(0.0, 1.0);

                // Cutout gap mask around front disc (0 inside gap, 1 outside gap)
                let d_gap = (fx - front_x).hypot(fy - cy) - gap_r;
                let outside_gap = (d_gap + 0.5).clamp(0.0, 1.0);

                // Behind ring (or filled disc when active)
                let d_behind = if active {
                    (fx - behind_x).hypot(fy - cy) - disc_r
                } else {
                    ((fx - behind_x).hypot(fy - cy) - ring_r).abs() - ring_half
                };
                let cov_behind = (0.5 - d_behind).clamp(0.0, 1.0) * outside_gap;

                let cov = cov_front.max(cov_behind);
                if cov > 0.0 {
                    let a = (color[3] as f32 * cov).round() as u8;
                    self.blend_pixel(px, py, [color[0], color[1], color[2], a]);
                }
            }
        }
    }

    /// Clean vector silhouette for a Mac device (Laptop / Mac mini / Desktop).
    pub fn draw_mac_icon(&mut self, cx: f32, cy: f32, size: f32, kind: MacKind, color: [u8; 4]) {
        let stroke = (size * 0.075).max(1.3);
        match kind {
            MacKind::Laptop => {
                let sw = size * 0.72;
                let sh = size * 0.48;
                let sx = cx - sw * 0.5;
                let sy = cy - sh * 0.56;
                self.stroke_rounded_rect(sx, sy, sw, sh, size * 0.08, stroke, color);
                // Base deck
                let bw = size * 0.92;
                let bh = stroke * 1.15;
                self.fill_rounded_rect(
                    cx - bw * 0.5,
                    sy + sh + stroke * 0.7,
                    bw,
                    bh,
                    bh * 0.5,
                    color,
                );
            }
            MacKind::Mini => {
                let mw = size * 0.84;
                let mh = size * 0.34;
                let mx = cx - mw * 0.5;
                let my = cy - mh * 0.5;
                self.stroke_rounded_rect(mx, my, mw, mh, size * 0.10, stroke, color);
                // Tiny front status LED on right side of chassis
                self.fill_circle(mx + mw - size * 0.14, cy, (size * 0.045).max(1.2), color);
            }
            MacKind::Desktop => {
                let sw = size * 0.80;
                let sh = size * 0.54;
                let sx = cx - sw * 0.5;
                let sy = cy - sh * 0.62;
                self.stroke_rounded_rect(sx, sy, sw, sh, size * 0.08, stroke, color);
                // Stand neck + foot
                self.draw_line(cx, sy + sh, cx, sy + sh + size * 0.16, stroke, color);
                self.draw_line(
                    cx - size * 0.22,
                    sy + sh + size * 0.17,
                    cx + size * 0.22,
                    sy + sh + size * 0.17,
                    stroke,
                    color,
                );
            }
        }
    }

    /// Clean vector key icon for saved unlock login affordance.
    pub fn draw_key_icon(&mut self, cx: f32, cy: f32, size: f32, color: [u8; 4]) {
        let stroke = (size * 0.11).max(1.3);
        let head_r = size * 0.24;
        let head_x = cx - size * 0.22;
        self.stroke_circle(head_x, cy, head_r, stroke, color);
        let shaft_x0 = head_x + head_r;
        let shaft_x1 = cx + size * 0.42;
        self.draw_line(shaft_x0, cy, shaft_x1, cy, stroke, color);
        // Two teeth
        self.draw_line(
            shaft_x1 - size * 0.04,
            cy,
            shaft_x1 - size * 0.04,
            cy + size * 0.20,
            stroke,
            color,
        );
        self.draw_line(
            shaft_x1 - size * 0.20,
            cy,
            shaft_x1 - size * 0.20,
            cy + size * 0.15,
            stroke,
            color,
        );
    }

    pub fn draw_chevron_right(&mut self, cx: f32, cy: f32, size: f32, color: [u8; 4]) {
        let stroke = (size * 0.13).max(1.3);
        let hw = size * 0.22;
        let hh = size * 0.36;
        self.draw_line(cx - hw, cy - hh, cx + hw, cy, stroke, color);
        self.draw_line(cx + hw, cy, cx - hw, cy + hh, stroke, color);
    }

    pub fn draw_check_icon(&mut self, cx: f32, cy: f32, size: f32, color: [u8; 4]) {
        let stroke = (size * 0.14).max(1.5);
        self.draw_line(
            cx - size * 0.30,
            cy + size * 0.02,
            cx - size * 0.06,
            cy + size * 0.26,
            stroke,
            color,
        );
        self.draw_line(
            cx - size * 0.06,
            cy + size * 0.26,
            cx + size * 0.32,
            cy - size * 0.24,
            stroke,
            color,
        );
    }

    pub fn measure_text(font: Option<&FontArc>, px: f32, text: &str) -> i32 {
        let Some(font) = font else {
            return (text.chars().count() as f32 * px * 0.56).ceil() as i32;
        };
        let scaled = font.as_scaled(PxScale::from(px));
        let mut width = 0.0f32;
        let mut prev = None;
        for ch in text.chars() {
            let gid = scaled.glyph_id(ch);
            if let Some(p) = prev {
                width += scaled.kern(p, gid);
            }
            width += scaled.h_advance(gid);
            prev = Some(gid);
        }
        width.ceil() as i32
    }

    pub fn draw_text(
        &mut self,
        font: Option<&FontArc>,
        px: f32,
        start_x: i32,
        center_y: i32,
        text: &str,
        color: [u8; 4],
    ) {
        let Some(font) = font else {
            return;
        };
        let scaled = font.as_scaled(PxScale::from(px));
        let baseline_y = center_y as f32 + (scaled.ascent() + scaled.descent()) * 0.34;
        let mut pen_x = start_x as f32;
        let mut prev = None;

        for ch in text.chars() {
            let gid = scaled.glyph_id(ch);
            if let Some(p) = prev {
                pen_x += scaled.kern(p, gid);
            }
            let glyph = gid.with_scale_and_position(
                PxScale::from(px),
                ab_glyph::point(pen_x, baseline_y),
            );
            if let Some(outlined) = font.outline_glyph(glyph) {
                let bounds = outlined.px_bounds();
                outlined.draw(|gx, gy, cov| {
                    let px_x = bounds.min.x as i32 + gx as i32;
                    let px_y = bounds.min.y as i32 + gy as i32;
                    let a = ((cov * color[3] as f32).round() as i32).clamp(0, 255) as u8;
                    if a > 0 {
                        self.blend_pixel(px_x, px_y, [color[0], color[1], color[2], a]);
                    }
                });
            }
            pen_x += scaled.h_advance(gid);
            prev = Some(gid);
        }
    }

    pub fn draw_text_centered(
        &mut self,
        font: Option<&FontArc>,
        px: f32,
        center_x: i32,
        center_y: i32,
        text: &str,
        color: [u8; 4],
    ) {
        let w = Self::measure_text(font, px, text);
        self.draw_text(font, px, center_x - w / 2, center_y, text, color);
    }

    /// Draws text with optional bold faux-weight (subtle 0.55px horizontal pass) for clean heading hierarchy.
    pub fn draw_text_semibold(
        &mut self,
        font: Option<&FontArc>,
        px: f32,
        start_x: i32,
        center_y: i32,
        text: &str,
        color: [u8; 4],
    ) {
        self.draw_text(font, px, start_x, center_y, text, color);
        let soft = [color[0], color[1], color[2], (color[3] as f32 * 0.42) as u8];
        self.draw_text(font, px, start_x + 1, center_y, text, soft);
    }

    pub fn draw_text_semibold_centered(
        &mut self,
        font: Option<&FontArc>,
        px: f32,
        center_x: i32,
        center_y: i32,
        text: &str,
        color: [u8; 4],
    ) {
        let w = Self::measure_text(font, px, text);
        self.draw_text_semibold(font, px, center_x - w / 2, center_y, text, color);
    }
}
