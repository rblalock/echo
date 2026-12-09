//! Lightweight floating top-edge hover bar rasterized into a HiDPI RGBA buffer using `ab_glyph`.
//!
//! Only re-rasterizes when visible text/state/hover changes (zero per-frame CPU overhead during
//! normal video playback), and fades smoothly in/out via a single GPU quad in `render.rs`.

use crate::keymap::CmdKeyMode;
use crate::render::ScaleMode;
use crate::session::StatusInfo;
use ab_glyph::{Font, FontArc, PxScale, ScaleFont};
use std::fs;
use std::process::Command;
use std::time::{Duration, Instant};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OverlayAction {
    ToggleGrab,
    ToggleFullscreen,
    ToggleScaleMode,
    ToggleCmdKey,
    ToggleStats,
    NextDisplay,
    SyncClipboard,
    Close,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct OverlayButton {
    pub action: OverlayAction,
    /// Bounding box in pill-local physical pixels.
    pub x: i32,
    pub y: i32,
    pub w: i32,
    pub h: i32,
}

#[derive(Debug, Clone, PartialEq)]
pub struct OverlayView {
    pub mac_name: String,
    pub grab_active: bool,
    pub grab_supported: bool,
    pub fullscreen: bool,
    pub scale_mode: ScaleMode,
    pub cmd_mode: CmdKeyMode,
    pub show_detailed_stats: bool,
    pub display_index: usize,
    pub display_count: usize,
    pub clip_flash: Option<String>,
    pub fps: u32,
    pub rtt_tenths_ms: Option<u32>,
    pub decode_tenths_ms: Option<u32>,
    pub notice: Option<String>,
    pub scale_milli: u32,
}

impl OverlayView {
    #[allow(clippy::too_many_arguments)]
    pub fn from_state(
        mac_name: &str,
        status: Option<&StatusInfo>,
        grab_active: bool,
        grab_supported: bool,
        fullscreen: bool,
        scale_mode: ScaleMode,
        cmd_mode: CmdKeyMode,
        show_detailed_stats: bool,
        clip_flash: Option<&str>,
        scale_factor: f64,
    ) -> Self {
        Self {
            mac_name: status
                .map(|s| s.mac_name.clone())
                .unwrap_or_else(|| mac_name.to_owned()),
            grab_active,
            grab_supported,
            fullscreen,
            scale_mode,
            cmd_mode,
            show_detailed_stats,
            display_index: status.map(|s| s.display_index).unwrap_or(0),
            display_count: status.map(|s| s.display_count).unwrap_or(1),
            clip_flash: clip_flash.map(ToOwned::to_owned),
            fps: status.map(|s| s.fps.round() as u32).unwrap_or(0),
            rtt_tenths_ms: status.and_then(|s| s.rtt_ms.map(|v| (v * 10.0).round() as u32)),
            decode_tenths_ms: status.and_then(|s| s.decode_ms.map(|v| (v * 10.0).round() as u32)),
            notice: status.and_then(|s| s.notice.clone()),
            scale_milli: (scale_factor.clamp(1.0, 3.0) * 1000.0).round() as u32,
        }
    }
}

pub struct RasterizedPill {
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

pub struct TopOverlay {
    font: Option<FontArc>,
    opacity: f32,
    target_visible: bool,
    hovering_bar: bool,
    toast_until: Option<Instant>,
    last_tick: Instant,
    hovered_action: Option<OverlayAction>,
    last_rendered_view: Option<OverlayView>,
    last_rendered_hover: Option<OverlayAction>,
    pill_size: (u32, u32),
    buttons: Vec<OverlayButton>,
    dirty_texture: Option<RasterizedPill>,
}

impl TopOverlay {
    pub fn new() -> Self {
        Self {
            font: load_system_font(),
            opacity: 0.0,
            target_visible: false,
            hovering_bar: false,
            // Brief welcome toast when the window first opens so the shortcut hint is immediately discoverable.
            toast_until: Some(Instant::now() + Duration::from_millis(2600)),
            last_tick: Instant::now(),
            hovered_action: None,
            last_rendered_view: None,
            last_rendered_hover: None,
            pill_size: (0, 0),
            buttons: Vec::new(),
            dirty_texture: None,
        }
    }

    /// Briefly reveals the pill (e.g. when toggling keyboard grab with Right Ctrl).
    pub fn flash_toast(&mut self, dur: Duration) {
        let until = Instant::now() + dur;
        self.toast_until = Some(match self.toast_until {
            Some(prev) if prev > until => prev,
            _ => until,
        });
        self.last_tick = Instant::now();
    }

    pub fn opacity(&self) -> f32 {
        self.opacity
    }

    pub fn is_animating(&self) -> bool {
        let want = self.want_visible();
        let target = if want { 1.0 } else { 0.0 };
        (self.opacity - target).abs() > 0.004 || self.toast_until.is_some()
    }

    pub fn next_wake(&self) -> Option<Instant> {
        let want = self.want_visible();
        let target = if want { 1.0 } else { 0.0 };
        if (self.opacity - target).abs() > 0.004 {
            return Some(Instant::now() + Duration::from_millis(16));
        }
        self.toast_until
    }

    fn want_visible(&self) -> bool {
        self.target_visible
            || self.hovering_bar
            || self.toast_until.is_some_and(|t| Instant::now() < t)
    }

    /// Advances smooth fade-in / fade-out opacity. Returns true if opacity changed.
    pub fn tick(&mut self) -> bool {
        let now = Instant::now();
        let dt = now.saturating_duration_since(self.last_tick).as_secs_f32().min(0.05);
        self.last_tick = now;

        if self.toast_until.is_some_and(|t| now >= t) {
            self.toast_until = None;
        }

        let target = if self.want_visible() { 1.0f32 } else { 0.0f32 };
        let prev = self.opacity;
        if (self.opacity - target).abs() <= 0.003 {
            self.opacity = target;
        } else if target > self.opacity {
            // Crisp 140ms fade-in
            self.opacity = (self.opacity + dt / 0.14).min(1.0);
        } else {
            // Smooth 220ms fade-out
            self.opacity = (self.opacity - dt / 0.22).max(0.0);
        }

        (self.opacity - prev).abs() > 0.0005
    }

    /// Returns the pill's top-left `(x, y)` in physical window pixels (with subtle slide-in).
    pub fn pill_origin(&self, win_w: u32, scale: f64) -> (f32, f32) {
        let pw = self.pill_size.0 as f32;
        let x = ((win_w as f32 - pw) * 0.5).max(8.0);
        let rest_y = (10.0 * scale) as f32;
        let slide = (1.0 - ease_out(self.opacity)) * (8.0 * scale) as f32;
        (x, rest_y - slide)
    }

    pub fn pill_size(&self) -> (u32, u32) {
        self.pill_size
    }

    pub fn eased_opacity(&self) -> f32 {
        ease_out(self.opacity)
    }

    /// Updates cursor hover state. Returns `true` if the pointer is currently over the visible pill
    /// (meaning clicks/moves should be consumed by the overlay rather than sent to the Mac).
    pub fn on_cursor_moved(
        &mut self,
        cx: f64,
        cy: f64,
        win_w: u32,
        scale: f64,
    ) -> (bool, bool) {
        let top_edge_zone = (8.0 * scale).max(6.0);
        let (px, py) = self.pill_origin(win_w, scale);
        let (pw, ph) = (self.pill_size.0 as f64, self.pill_size.1 as f64);

        // Reveal when cursor reaches the very top edge near center (or extreme top 4px anywhere).
        let near_center_x = pw == 0.0 || (cx >= px as f64 - 120.0 * scale && cx <= px as f64 + pw + 120.0 * scale);
        let in_top_trigger = cy <= (4.0 * scale).max(3.0) || (cy <= top_edge_zone && near_center_x);

        let inside_pill = self.opacity > 0.15
            && pw > 0.0
            && cx >= px as f64
            && cx <= px as f64 + pw
            && cy >= py as f64
            && cy <= py as f64 + ph;

        let in_keep_zone = self.opacity > 0.05
            && pw > 0.0
            && cx >= px as f64 - 24.0 * scale
            && cx <= px as f64 + pw + 24.0 * scale
            && cy <= py as f64 + ph + 14.0 * scale;

        let prev_want = self.want_visible();
        self.target_visible = in_top_trigger;
        self.hovering_bar = in_keep_zone;

        let new_hover = if inside_pill {
            let lx = (cx - px as f64).round() as i32;
            let ly = (cy - py as f64).round() as i32;
            self.buttons
                .iter()
                .find(|b| lx >= b.x && lx < b.x + b.w && ly >= b.y && ly < b.y + b.h)
                .map(|b| b.action)
        } else {
            None
        };

        let hover_changed = new_hover != self.hovered_action;
        self.hovered_action = new_hover;

        if self.want_visible() != prev_want {
            self.last_tick = Instant::now();
        }

        (inside_pill, hover_changed || self.want_visible() != prev_want)
    }

    pub fn on_cursor_left(&mut self) {
        self.target_visible = false;
        self.hovering_bar = false;
        self.hovered_action = None;
    }

    /// Checks if a click at `(cx, cy)` hits the visible pill, returning `Some(action)` or
    /// `Some(None)` if it landed on the pill background (still consuming the click).
    pub fn hit_test_click(
        &self,
        cx: f64,
        cy: f64,
        win_w: u32,
        scale: f64,
    ) -> Option<Option<OverlayAction>> {
        if self.opacity <= 0.15 || self.pill_size.0 == 0 {
            return None;
        }
        let (px, py) = self.pill_origin(win_w, scale);
        let (pw, ph) = (self.pill_size.0 as f64, self.pill_size.1 as f64);
        if cx < px as f64 || cx > px as f64 + pw || cy < py as f64 || cy > py as f64 + ph {
            return None;
        }
        let lx = (cx - px as f64).round() as i32;
        let ly = (cy - py as f64).round() as i32;
        let act = self
            .buttons
            .iter()
            .find(|b| lx >= b.x && lx < b.x + b.w && ly >= b.y && ly < b.y + b.h)
            .map(|b| b.action);
        Some(act)
    }

    /// Ensures the pill texture matches `view` + current hover state; returns a newly rasterized
    /// buffer only when something actually changed.
    pub fn prepare_texture(&mut self, view: &OverlayView) -> Option<RasterizedPill> {
        let need_redraw = self.last_rendered_view.as_ref() != Some(view)
            || self.last_rendered_hover != self.hovered_action;
        if need_redraw {
            let (pill, buttons) = rasterize_pill(self.font.as_ref(), view, self.hovered_action);
            self.pill_size = (pill.width, pill.height);
            self.buttons = buttons;
            self.last_rendered_view = Some(view.clone());
            self.last_rendered_hover = self.hovered_action;
            self.dirty_texture = Some(pill);
        }
        self.dirty_texture.take()
    }
}

fn ease_out(t: f32) -> f32 {
    let inv = 1.0 - t.clamp(0.0, 1.0);
    1.0 - inv * inv * inv
}

fn load_system_font() -> Option<FontArc> {
    if let Ok(out) = Command::new("fc-match")
        .args(["-f", "%{file}", "sans-serif:weight=medium"])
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

    for fallback in [
        "/usr/share/fonts/liberation/LiberationSans-Regular.ttf",
        "/usr/share/fonts/TTF/DejaVuSans.ttf",
        "/usr/share/fonts/Adwaita/AdwaitaSans-Regular.ttf",
        "/usr/share/fonts/noto/NotoSans-Regular.ttf",
    ] {
        if let Ok(bytes) = fs::read(fallback)
            && let Ok(font) = FontArc::try_from_vec(bytes)
        {
            return Some(font);
        }
    }
    None
}

enum Segment {
    Label {
        text: String,
        dot_color: [u8; 4],
    },
    Divider,
    Button {
        action: OverlayAction,
        text: String,
        chip: Option<String>,
        tone: ButtonTone,
    },
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum ButtonTone {
    Neutral,
    AccentGreen,
    Danger,
}

fn rasterize_pill(
    font: Option<&FontArc>,
    view: &OverlayView,
    hovered: Option<OverlayAction>,
) -> (RasterizedPill, Vec<OverlayButton>) {
    let s = (view.scale_milli as f32 / 1000.0).clamp(1.0, 3.0);
    let font_px = 13.0 * s;
    let chip_font_px = 11.0 * s;
    let bar_h = (36.0 * s).round() as i32;
    let pad_x = (12.0 * s).round() as i32;
    let gap = (6.0 * s).round() as i32;
    let btn_h = (26.0 * s).round() as i32;
    let btn_y = (bar_h - btn_h) / 2;
    let btn_pad_x = (10.0 * s).round() as i32;
    let chip_pad_x = (5.0 * s).round() as i32;
    let shadow_pad = (6.0 * s).round() as i32;

    let mut segments = Vec::new();

    let dot_color = if view.notice.is_some() {
        [245, 185, 75, 255] // warm amber for Locked / Watch-only
    } else {
        [72, 214, 128, 255] // crisp green when live
    };
    let title = match &view.notice {
        Some(n) => format!("{}  ({n})", view.mac_name),
        None => view.mac_name.clone(),
    };
    segments.push(Segment::Label {
        text: title,
        dot_color,
    });
    segments.push(Segment::Divider);

    if view.grab_supported {
        let (text, tone) = if view.grab_active {
            ("Keys -> Mac".to_owned(), ButtonTone::AccentGreen)
        } else {
            ("Keys -> Linux".to_owned(), ButtonTone::Neutral)
        };
        segments.push(Segment::Button {
            action: OverlayAction::ToggleGrab,
            text,
            chip: Some("RCtrl".to_owned()),
            tone,
        });
    }

    if view.display_count > 1 {
        segments.push(Segment::Button {
            action: OverlayAction::NextDisplay,
            text: format!("Display {}/{}", view.display_index + 1, view.display_count),
            chip: None,
            tone: ButtonTone::Neutral,
        });
    }

    let (scale_label, scale_tone) = match view.scale_mode {
        ScaleMode::Fit => ("Fit", ButtonTone::Neutral),
        ScaleMode::Native1to1 => ("1:1", ButtonTone::AccentGreen),
    };
    segments.push(Segment::Button {
        action: OverlayAction::ToggleScaleMode,
        text: scale_label.to_owned(),
        chip: None,
        tone: scale_tone,
    });

    let (clip_label, clip_tone) = match &view.clip_flash {
        Some(msg) => (msg.clone(), ButtonTone::AccentGreen),
        None => ("Sync Clip".to_owned(), ButtonTone::Neutral),
    };
    segments.push(Segment::Button {
        action: OverlayAction::SyncClipboard,
        text: clip_label,
        chip: None,
        tone: clip_tone,
    });

    let cmd_label = match view.cmd_mode {
        CmdKeyMode::Super => "Cmd: Super",
        CmdKeyMode::Alt => "Cmd: Alt",
    };
    segments.push(Segment::Button {
        action: OverlayAction::ToggleCmdKey,
        text: cmd_label.to_owned(),
        chip: None,
        tone: ButtonTone::Neutral,
    });

    let stats_text = if view.show_detailed_stats {
        let rtt = view
            .rtt_tenths_ms
            .map(|v| format!("rtt {:.1}ms", v as f32 / 10.0))
            .unwrap_or_else(|| "rtt --".to_owned());
        let dec = view
            .decode_tenths_ms
            .map(|v| format!("dec {:.1}ms", v as f32 / 10.0))
            .unwrap_or_else(|| "dec --".to_owned());
        format!("{}fps  {rtt}  {dec}", view.fps)
    } else if let Some(rtt) = view.rtt_tenths_ms {
        format!("{}fps  {:.1}ms", view.fps, rtt as f32 / 10.0)
    } else {
        format!("{}fps", view.fps)
    };
    segments.push(Segment::Button {
        action: OverlayAction::ToggleStats,
        text: stats_text,
        chip: None,
        tone: ButtonTone::Neutral,
    });

    segments.push(Segment::Button {
        action: OverlayAction::ToggleFullscreen,
        text: if view.fullscreen { "Windowed" } else { "Fullscreen" }.to_owned(),
        chip: None,
        tone: ButtonTone::Neutral,
    });

    segments.push(Segment::Divider);

    segments.push(Segment::Button {
        action: OverlayAction::Close,
        text: "Close".to_owned(),
        chip: None,
        tone: ButtonTone::Danger,
    });

    // Measure total bar width
    let dot_d = (8.0 * s).round() as i32;
    let dot_gap = (7.0 * s).round() as i32;
    let chip_gap = (6.0 * s).round() as i32;

    let mut cur_x = pad_x;
    let mut seg_widths = Vec::with_capacity(segments.len());
    for seg in &segments {
        let w = match seg {
            Segment::Label { text, .. } => dot_d + dot_gap + measure_text(font, font_px, text),
            Segment::Divider => (1.0 * s).round().max(1.0) as i32 + gap,
            Segment::Button { text, chip, .. } => {
                let tw = measure_text(font, font_px, text);
                let cw = chip
                    .as_ref()
                    .map(|c| chip_gap + measure_text(font, chip_font_px, c) + chip_pad_x * 2)
                    .unwrap_or(0);
                btn_pad_x * 2 + tw + cw
            }
        };
        seg_widths.push(w);
        cur_x += w + gap;
    }
    let inner_w = (cur_x - gap + pad_x).max(160);
    let total_w = (inner_w + shadow_pad * 2) as u32;
    let total_h = (bar_h + shadow_pad * 2) as u32;

    let mut canvas = Canvas::new(total_w as i32, total_h as i32);

    // Outer shadow + frosted capsule pill
    let ox = shadow_pad as f32;
    let oy = shadow_pad as f32;
    let radius = bar_h as f32 * 0.5;
    canvas.fill_rounded_rect(
        ox,
        oy + 2.0 * s,
        inner_w as f32,
        bar_h as f32,
        radius,
        [0, 0, 0, 95],
    );
    canvas.fill_rounded_rect(
        ox,
        oy,
        inner_w as f32,
        bar_h as f32,
        radius,
        [24, 24, 29, 232],
    );
    canvas.stroke_rounded_rect(
        ox,
        oy,
        inner_w as f32,
        bar_h as f32,
        radius,
        (1.0 * s).max(1.0),
        [255, 255, 255, 38],
    );

    let mut buttons = Vec::new();
    let mut x = shadow_pad + pad_x;
    for (seg, w) in segments.into_iter().zip(seg_widths) {
        match seg {
            Segment::Label { text, dot_color } => {
                let cy = shadow_pad as f32 + bar_h as f32 * 0.5;
                let cx = x as f32 + dot_d as f32 * 0.5;
                canvas.fill_circle(cx, cy, dot_d as f32 * 0.5, dot_color);
                draw_text(
                    &mut canvas,
                    font,
                    font_px,
                    x + dot_d + dot_gap,
                    shadow_pad + bar_h / 2,
                    &text,
                    [242, 242, 246, 255],
                );
            }
            Segment::Divider => {
                let dx = x + gap / 2;
                let div_h = (16.0 * s).round() as i32;
                let dy = shadow_pad + (bar_h - div_h) / 2;
                canvas.fill_rounded_rect(
                    dx as f32,
                    dy as f32,
                    (1.0 * s).max(1.0),
                    div_h as f32,
                    0.5,
                    [255, 255, 255, 36],
                );
            }
            Segment::Button {
                action,
                text,
                chip,
                tone,
            } => {
                let is_hover = hovered == Some(action);
                let by = shadow_pad + btn_y;
                let (bg, fg) = match (tone, is_hover) {
                    (ButtonTone::AccentGreen, false) => ([46, 152, 92, 130], [235, 255, 242, 255]),
                    (ButtonTone::AccentGreen, true) => ([56, 176, 108, 185], [255, 255, 255, 255]),
                    (ButtonTone::Danger, false) => ([255, 255, 255, 16], [242, 165, 165, 255]),
                    (ButtonTone::Danger, true) => ([215, 68, 68, 215], [255, 255, 255, 255]),
                    (ButtonTone::Neutral, false) => ([255, 255, 255, 16], [224, 224, 232, 255]),
                    (ButtonTone::Neutral, true) => ([255, 255, 255, 42], [255, 255, 255, 255]),
                };
                canvas.fill_rounded_rect(
                    x as f32,
                    by as f32,
                    w as f32,
                    btn_h as f32,
                    btn_h as f32 * 0.5,
                    bg,
                );

                let text_x = x + btn_pad_x;
                draw_text(
                    &mut canvas,
                    font,
                    font_px,
                    text_x,
                    by + btn_h / 2,
                    &text,
                    fg,
                );

                if let Some(chip_text) = chip {
                    let tw = measure_text(font, font_px, &text);
                    let cw = measure_text(font, chip_font_px, &chip_text) + chip_pad_x * 2;
                    let ch = (18.0 * s).round() as i32;
                    let cx = text_x + tw + chip_gap;
                    let cy = by + (btn_h - ch) / 2;
                    canvas.fill_rounded_rect(
                        cx as f32,
                        cy as f32,
                        cw as f32,
                        ch as f32,
                        (4.0 * s).max(3.0),
                        [0, 0, 0, 95],
                    );
                    draw_text(
                        &mut canvas,
                        font,
                        chip_font_px,
                        cx + chip_pad_x,
                        cy + ch / 2,
                        &chip_text,
                        [215, 225, 220, 230],
                    );
                }

                buttons.push(OverlayButton {
                    action,
                    x,
                    y: by,
                    w,
                    h: btn_h,
                });
            }
        }
        x += w + gap;
    }

    (
        RasterizedPill {
            width: total_w,
            height: total_h,
            rgba: canvas.rgba,
        },
        buttons,
    )
}

fn measure_text(font: Option<&FontArc>, px: f32, text: &str) -> i32 {
    let Some(font) = font else {
        return (text.chars().count() as f32 * px * 0.58).ceil() as i32;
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

fn draw_text(
    canvas: &mut Canvas,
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
    // Vertically center around cap-height / x-height visual midline.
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
                    canvas.blend_pixel(px_x, px_y, [color[0], color[1], color[2], a]);
                }
            });
        }
        pen_x += scaled.h_advance(gid);
        prev = Some(gid);
    }
}

struct Canvas {
    w: i32,
    h: i32,
    rgba: Vec<u8>,
}

impl Canvas {
    fn new(w: i32, h: i32) -> Self {
        Self {
            w,
            h,
            rgba: vec![0u8; (w * h * 4) as usize],
        }
    }

    fn blend_pixel(&mut self, x: i32, y: i32, src: [u8; 4]) {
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

    fn fill_rounded_rect(&mut self, x: f32, y: f32, w: f32, h: f32, r: f32, color: [u8; 4]) {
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

    fn stroke_rounded_rect(
        &mut self,
        x: f32,
        y: f32,
        w: f32,
        h: f32,
        r: f32,
        thickness: f32,
        color: [u8; 4],
    ) {
        let r = r.min(w * 0.5).min(h * 0.5);
        let x0 = (x - 1.0).floor().max(0.0) as i32;
        let y0 = (y - 1.0).floor().max(0.0) as i32;
        let x1 = (x + w + 1.0).ceil().min(self.w as f32) as i32;
        let y1 = (y + h + 1.0).ceil().min(self.h as f32) as i32;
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

    fn fill_circle(&mut self, cx: f32, cy: f32, r: f32, color: [u8; 4]) {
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
}
