//! Async viewer session managing Echo's Control, Input, Video, and File lanes.

use crate::clipboard;
use crate::decode::{DecodedPicture, HevcDecoder};
use crate::files;
use crate::transport::{EchoLink, recv_control, recv_video, send_control, send_input};
use crate::wire::{ControlMessage, DisplayInfo, InputMessage, Lane, Notice, VideoFrame};
use std::collections::VecDeque;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tokio::sync::{Notify, mpsc};
use tracing::{debug, info, warn};

/// Monotonic nanosecond clock shared across FrameAck and InputMessage timestamps
/// so the Mac host's `InputFreshness` tracks latency cleanly without NTP.
#[derive(Clone)]
pub struct MonoClock {
    epoch: Instant,
}

impl MonoClock {
    pub fn new() -> Self {
        Self {
            epoch: Instant::now(),
        }
    }

    pub fn now_ns(&self) -> u64 {
        self.epoch.elapsed().as_nanos() as u64
    }
}

/// Commands sent from the winit UI thread into the async QUIC session.
pub enum SessionCommand {
    Input(InputMessage),
    /// Requests a viewport size (`0, 0` requests full native Mac display pixels for 1:1 mode).
    Resize { width: u32, height: u32 },
    /// Cycles to the next display on a multi-monitor Mac.
    NextDisplay,
    /// Smart bidirectional clipboard sync (pushes new Linux clipboard or pulls Mac clipboard).
    SyncClipboard,
    DropFile { path: PathBuf, x: u16, y: u16 },
    Disconnect,
}

/// Events sent from the async QUIC/decode pipeline back to the winit UI thread.
pub enum UiEvent {
    PictureReady,
    StatusUpdate(StatusInfo),
    ClipboardSynced(String),
    Disconnected(String),
}

#[derive(Debug, Clone)]
pub struct StatusInfo {
    pub mac_name: String,
    pub display_size: Option<(u32, u32)>,
    pub display_index: usize,
    pub display_count: usize,
    pub display_name: Option<String>,
    pub rtt_ms: Option<f64>,
    pub decode_ms: Option<f64>,
    pub fps: f32,
    pub notice: Option<String>,
}

/// Latest-frame-wins slot shared between the decode thread and the wgpu UI renderer.
#[derive(Default)]
pub struct FrameSlot {
    pub latest: Mutex<Option<DecodedPicture>>,
}

impl FrameSlot {
    pub fn store(&self, pic: DecodedPicture) {
        if let Ok(mut g) = self.latest.lock() {
            *g = Some(pic);
        }
    }

    pub fn take(&self) -> Option<DecodedPicture> {
        self.latest.lock().ok().and_then(|mut g| g.take())
    }
}

/// Coalescing input outbox matching `Sources/EchoViewer/Session/InputOutbox.swift`:
/// a queued `Pointer` move is replaced by a newer move instead of building lag,
/// while keys, clicks, scrolls, ACKs, and clipboard messages stay strictly ordered.
struct InputOutbox {
    queue: Mutex<VecDeque<InputMessage>>,
    notify: Notify,
}

impl InputOutbox {
    fn new() -> Self {
        Self {
            queue: Mutex::new(VecDeque::with_capacity(64)),
            notify: Notify::new(),
        }
    }

    fn push(&self, msg: InputMessage) {
        if let Ok(mut q) = self.queue.lock() {
            if matches!(msg, InputMessage::Pointer { .. })
                && let Some(last) = q.back_mut()
                && matches!(last, InputMessage::Pointer { .. })
            {
                *last = msg;
                return;
            }
            q.push_back(msg);
        }
        self.notify.notify_one();
    }

    async fn next(&self) -> InputMessage {
        loop {
            if let Some(msg) = self.queue.lock().ok().and_then(|mut q| q.pop_front()) {
                return msg;
            }
            self.notify.notified().await;
        }
    }
}

pub fn spawn_session(
    link: EchoLink,
    mac_name: String,
    initial_size: (u32, u32),
    frame_slot: Arc<FrameSlot>,
    event_proxy: winit::event_loop::EventLoopProxy<crate::AppEvent>,
    rt: &tokio::runtime::Handle,
) -> mpsc::UnboundedSender<SessionCommand> {
    let (cmd_tx, cmd_rx) = mpsc::unbounded_channel();
    rt.spawn(run_session(
        link,
        mac_name,
        initial_size,
        frame_slot,
        event_proxy,
        cmd_rx,
    ));
    cmd_tx
}

async fn run_session(
    link: EchoLink,
    mac_name: String,
    initial_size: (u32, u32),
    frame_slot: Arc<FrameSlot>,
    event_proxy: winit::event_loop::EventLoopProxy<crate::AppEvent>,
    mut cmd_rx: mpsc::UnboundedReceiver<SessionCommand>,
) {
    let clock = MonoClock::new();
    let outbox = Arc::new(InputOutbox::new());
    let (ctrl_tx_ch, mut ctrl_tx_rx) = mpsc::unbounded_channel::<ControlMessage>();
    let (decode_tx, mut decode_rx) = mpsc::unbounded_channel::<(VideoFrame, Instant)>();
    let backlog = Arc::new(AtomicUsize::new(0));
    let rtt_ns = Arc::new(AtomicU64::new(0));
    let decode_us = Arc::new(AtomicU64::new(0));
    let frames_in_sec = Arc::new(AtomicU64::new(0));
    let status_state = Arc::new(Mutex::new(StatusInfo {
        mac_name: mac_name.clone(),
        display_size: None,
        display_index: 0,
        display_count: 1,
        display_name: None,
        rtt_ms: None,
        decode_ms: None,
        fps: 0.0,
        notice: None,
    }));

    let EchoLink {
        connection,
        mut control_tx,
        mut control_rx,
        mut input_tx,
        mut video_rx,
        ..
    } = link;

    // 1) Dedicated OS thread for HEVC 4:4:4 decoding so decode never blocks Tokio or UI.
    let decode_slot = frame_slot.clone();
    let decode_proxy = event_proxy.clone();
    let decode_ctrl = ctrl_tx_ch.clone();
    let decode_backlog = backlog.clone();
    let decode_us_metric = decode_us.clone();
    let decode_fps_metric = frames_in_sec.clone();
    let decode_thread = std::thread::Builder::new()
        .name("echo-hevc-decode".into())
        .spawn(move || {
            let mut decoder = match HevcDecoder::new(4) {
                Ok(d) => d,
                Err(e) => {
                    warn!("failed to create HEVC decoder: {e:#}");
                    return;
                }
            };
            let mut last_kf_req = Instant::now() - Duration::from_secs(10);

            while let Some((frame, _arrived)) = decode_rx.blocking_recv() {
                let remaining = decode_backlog.fetch_sub(1, Ordering::AcqRel) - 1;
                let is_newest = remaining == 0;
                let t0 = Instant::now();
                match decoder.decode(&frame, is_newest) {
                    Ok(Some(pic)) => {
                        let dt_us = t0.elapsed().as_micros() as u64;
                        decode_us_metric.store(dt_us, Ordering::Relaxed);
                        decode_fps_metric.fetch_add(1, Ordering::Relaxed);
                        decode_slot.store(pic);
                        let _ = decode_proxy.send_event(crate::AppEvent::Ui(UiEvent::PictureReady));
                    }
                    Ok(None) => {
                        if !is_newest {
                            debug!("skipped drawing stale frame {}", frame.id);
                        }
                    }
                    Err(e) => {
                        warn!("HEVC decode error on frame {}: {e:#}", frame.id);
                        if last_kf_req.elapsed() > Duration::from_millis(250) {
                            last_kf_req = Instant::now();
                            let _ = decode_ctrl.send(ControlMessage::KeyFrameRequest {
                                generation: frame.generation,
                            });
                        }
                    }
                }
            }
        })
        .ok();

    // 2) Control writer task
    let ctrl_writer = tokio::spawn(async move {
        while let Some(msg) = ctrl_tx_rx.recv().await {
            if let Err(e) = send_control(&mut control_tx, &msg).await {
                return Err(e);
            }
        }
        Ok(())
    });

    // 3) Input writer task
    let input_outbox = outbox.clone();
    let input_writer = tokio::spawn(async move {
        loop {
            let msg = input_outbox.next().await;
            if let Err(e) = send_input(&mut input_tx, &msg).await {
                return Err(e);
            }
        }
    });

    // 4) Video reader task — sends FrameAck IMMEDIATELY before handing frame to decoder!
    let vid_outbox = outbox.clone();
    let vid_clock = clock.clone();
    let vid_backlog = backlog.clone();
    let video_reader = tokio::spawn(async move {
        loop {
            let frame = recv_video(&mut video_rx).await?;
            let received = vid_clock.now_ns();
            vid_outbox.push(InputMessage::FrameAck {
                id: frame.id,
                received,
            });
            vid_backlog.fetch_add(1, Ordering::AcqRel);
            if decode_tx.send((frame, Instant::now())).is_err() {
                break;
            }
        }
        Ok::<(), anyhow::Error>(())
    });

    // 5) Control reader task
    let displays_state = Arc::new(Mutex::new(Vec::<DisplayInfo>::new()));
    let active_display = Arc::new(Mutex::new(None::<u32>));
    let win_size = Arc::new(Mutex::new(initial_size));
    let last_mac_clip = Arc::new(Mutex::new(None::<String>));
    let last_pushed_clip = Arc::new(Mutex::new(None::<String>));
    let ctrl_clock = clock.clone();
    let ctrl_tx_for_reader = ctrl_tx_ch.clone();
    let ctrl_rtt = rtt_ns.clone();
    let ctrl_status = status_state.clone();
    let ctrl_proxy = event_proxy.clone();
    let ctrl_displays = displays_state.clone();
    let ctrl_display = active_display.clone();
    let ctrl_winsize = win_size.clone();
    let ctrl_mac_clip = last_mac_clip.clone();
    let control_reader = tokio::spawn(async move {
        loop {
            let msg = recv_control(&mut control_rx, Lane::Control.max_body_len()).await?;
            match msg {
                ControlMessage::Displays(list) => {
                    if let Ok(mut ds) = ctrl_displays.lock() {
                        *ds = list.clone();
                    }
                    // Keep current display if it still exists; otherwise pick the primary (first).
                    let current_id = ctrl_display.lock().ok().and_then(|g| *g);
                    let chosen_idx = current_id
                        .and_then(|id| list.iter().position(|d| d.id == id))
                        .unwrap_or(0);
                    if let Some(chosen) = list.get(chosen_idx) {
                        info!(
                            "Mac displays ({}): using '{}' ({}x{} px)",
                            list.len(),
                            chosen.name,
                            chosen.pixel_width,
                            chosen.pixel_height
                        );
                        if let Ok(mut s) = ctrl_status.lock() {
                            s.display_index = chosen_idx;
                            s.display_count = list.len();
                            s.display_name = Some(chosen.name.clone());
                            let _ = ctrl_proxy.send_event(crate::AppEvent::Ui(UiEvent::StatusUpdate(s.clone())));
                        }
                        set_display_and_send_viewport(
                            chosen,
                            &ctrl_display,
                            &ctrl_winsize,
                            &ctrl_tx_for_reader,
                        );
                    }
                }
                ControlMessage::StreamStarted {
                    generation,
                    display: display_id,
                    width,
                    height,
                } => {
                    info!(
                        "Stream started: gen={generation} display={display_id} {width}x{height} (HEVC 4:4:4)"
                    );
                    if let Ok(mut s) = ctrl_status.lock() {
                        s.display_size = Some((width, height));
                        let _ = ctrl_proxy.send_event(crate::AppEvent::Ui(UiEvent::StatusUpdate(s.clone())));
                    }
                }
                ControlMessage::ClockProbe { id, sent } => {
                    let received = ctrl_clock.now_ns();
                    let replied = ctrl_clock.now_ns();
                    let _ = ctrl_tx_for_reader.send(ControlMessage::ClockReply {
                        id,
                        sent,
                        received,
                        replied,
                    });
                }
                ControlMessage::ClockReply {
                    sent,
                    received,
                    replied,
                    ..
                } => {
                    let now = ctrl_clock.now_ns();
                    let held = replied.saturating_sub(received);
                    let total = now.saturating_sub(sent);
                    if total >= held {
                        ctrl_rtt.store(total - held, Ordering::Relaxed);
                    }
                }
                ControlMessage::Clipboard(text) => {
                    debug!("Received {} bytes of clipboard text from Mac", text.len());
                    if let Ok(mut last) = ctrl_mac_clip.lock() {
                        *last = Some(text.clone());
                    }
                    std::thread::spawn(move || clipboard::write_text(&text));
                    let _ = ctrl_proxy.send_event(crate::AppEvent::Ui(UiEvent::ClipboardSynced(
                        "Pulled Mac clipboard".to_owned(),
                    )));
                }
                ControlMessage::Notice(notice) => {
                    let text = match notice {
                        Notice::Locked => Some("Mac is locked".to_owned()),
                        Notice::Unlocked => None,
                        Notice::ScreenRecordingOff => {
                            Some("Enable Screen Recording for Echo on Mac".to_owned())
                        }
                        Notice::AccessibilityOff => {
                            Some("Watch-only: enable Accessibility for Echo on Mac".to_owned())
                        }
                        Notice::WatchOnly => Some("Watch-only mode".to_owned()),
                        Notice::ControlBack => None,
                        Notice::PictureFailed => Some("Mac screen capture failed".to_owned()),
                        Notice::ClipboardNotAllowed => {
                            Some("Allow Paste from Other Apps in Echo on Mac".to_owned())
                        }
                        Notice::FilesUnreadable => Some("Mac could not read copied files".to_owned()),
                        Notice::Ended => {
                            info!("Session ended by Mac");
                            return Err(anyhow::anyhow!("Session ended by Mac"));
                        }
                    };
                    info!("Mac notice: {notice:?}");
                    if let Ok(mut s) = ctrl_status.lock() {
                        s.notice = text;
                        let _ = ctrl_proxy.send_event(crate::AppEvent::Ui(UiEvent::StatusUpdate(s.clone())));
                    }
                }
                ControlMessage::FilesOffered { name, items, .. } => {
                    info!("Mac offered {items} copied file(s): {name}");
                }
                ControlMessage::DragOffered { items, .. } => {
                    info!("Mac offered {} dragged item(s)", items.len());
                }
                other => {
                    debug!("Ignoring control message: {other:?}");
                }
            }
        }
        #[allow(unreachable_code)]
        Ok::<(), anyhow::Error>(())
    });

    // 6) Periodic ClockProbe + 1s stats publisher
    let probe_tx = ctrl_tx_ch.clone();
    let probe_clock = clock.clone();
    let probe_rtt = rtt_ns.clone();
    let probe_dec = decode_us.clone();
    let probe_fps = frames_in_sec.clone();
    let probe_status = status_state.clone();
    let probe_proxy = event_proxy.clone();
    let probe_task = tokio::spawn(async move {
        let mut id = 0u32;
        let mut ticks = 0u32;
        let mut interval = tokio::time::interval(Duration::from_millis(200));
        loop {
            interval.tick().await;
            id = id.wrapping_add(1);
            if probe_tx
                .send(ControlMessage::ClockProbe {
                    id,
                    sent: probe_clock.now_ns(),
                })
                .is_err()
            {
                break;
            }
            ticks += 1;
            if ticks.is_multiple_of(5) {
                let fps = probe_fps.swap(0, Ordering::Relaxed) as f32;
                let rtt = probe_rtt.load(Ordering::Relaxed);
                let dec = probe_dec.load(Ordering::Relaxed);
                if let Ok(mut s) = probe_status.lock() {
                    s.fps = fps;
                    s.rtt_ms = if rtt > 0 {
                        Some(rtt as f64 / 1_000_000.0)
                    } else {
                        None
                    };
                    s.decode_ms = if dec > 0 {
                        Some(dec as f64 / 1_000.0)
                    } else {
                        None
                    };
                    let _ = probe_proxy.send_event(crate::AppEvent::Ui(UiEvent::StatusUpdate(s.clone())));
                }
            }
        }
    });

    // 7) UI command forwarder
    let cmd_clock = clock.clone();
    let cmd_outbox = outbox.clone();
    let cmd_ctrl = ctrl_tx_ch.clone();
    let cmd_displays = displays_state.clone();
    let cmd_display = active_display.clone();
    let cmd_winsize = win_size.clone();
    let cmd_status = status_state.clone();
    let cmd_proxy = event_proxy.clone();
    let cmd_mac_clip = last_mac_clip.clone();
    let cmd_pushed_clip = last_pushed_clip.clone();
    let cmd_conn = connection.clone();
    let cmd_task = tokio::spawn(async move {
        while let Some(cmd) = cmd_rx.recv().await {
            match cmd {
                SessionCommand::Input(msg) => {
                    if let InputMessage::Clipboard(ref text) = msg
                        && let Ok(mut p) = cmd_pushed_clip.lock()
                    {
                        *p = Some(text.clone());
                    }
                    cmd_outbox.push(msg.stamp(cmd_clock.now_ns()));
                }
                SessionCommand::Resize { width, height } => {
                    if let Ok(mut ws) = cmd_winsize.lock() {
                        *ws = (width, height);
                    }
                    if let Ok(Some(display)) = cmd_display.lock().map(|g| *g) {
                        let _ = cmd_ctrl.send(ControlMessage::Viewport {
                            display,
                            width,
                            height,
                        });
                    }
                }
                SessionCommand::NextDisplay => {
                    let list = cmd_displays.lock().ok().map(|g| g.clone()).unwrap_or_default();
                    if list.len() > 1 {
                        let current_id = cmd_display.lock().ok().and_then(|g| *g);
                        let cur_idx = current_id
                            .and_then(|id| list.iter().position(|d| d.id == id))
                            .unwrap_or(0);
                        let next_idx = (cur_idx + 1) % list.len();
                        let next = &list[next_idx];
                        info!(
                            "Switching to display {}/{}: '{}' ({}x{} px)",
                            next_idx + 1,
                            list.len(),
                            next.name,
                            next.pixel_width,
                            next.pixel_height
                        );
                        if let Ok(mut s) = cmd_status.lock() {
                            s.display_index = next_idx;
                            s.display_count = list.len();
                            s.display_name = Some(next.name.clone());
                            let _ = cmd_proxy.send_event(crate::AppEvent::Ui(UiEvent::StatusUpdate(s.clone())));
                        }
                        set_display_and_send_viewport(next, &cmd_display, &cmd_winsize, &cmd_ctrl);
                    }
                }
                SessionCommand::SyncClipboard => {
                    let local_text = tokio::task::spawn_blocking(clipboard::read_text)
                        .await
                        .ok()
                        .flatten();
                    let should_push = match local_text.as_deref() {
                        Some(t) if !t.is_empty() => {
                            let same_as_mac = cmd_mac_clip
                                .lock()
                                .ok()
                                .and_then(|g| g.clone())
                                .as_deref()
                                == Some(t);
                            let same_as_pushed = cmd_pushed_clip
                                .lock()
                                .ok()
                                .and_then(|g| g.clone())
                                .as_deref()
                                == Some(t);
                            !same_as_mac && !same_as_pushed
                        }
                        _ => false,
                    };
                    if should_push && let Some(text) = local_text {
                        if let Ok(mut p) = cmd_pushed_clip.lock() {
                            *p = Some(text.clone());
                        }
                        cmd_outbox.push(InputMessage::Clipboard(text));
                        let _ = cmd_proxy.send_event(crate::AppEvent::Ui(UiEvent::ClipboardSynced(
                            "Pushed clipboard -> Mac".to_owned(),
                        )));
                    } else {
                        // Trigger Mac HostSession to read its clipboard and send ControlMessage::Clipboard.
                        cmd_outbox.push(InputMessage::LetGo);
                    }
                }
                SessionCommand::DropFile { path, x, y } => {
                    let conn = cmd_conn.clone();
                    tokio::spawn(async move {
                        info!("Sending dropped file {} to Mac...", path.display());
                        match files::send_dropped_path(&conn, path, x, y).await {
                            Ok(summary) => info!("Dropped file landed on Mac: {summary}"),
                            Err(e) => warn!("File drop failed: {e:#}"),
                        }
                    });
                }
                SessionCommand::Disconnect => {
                    cmd_outbox.push(InputMessage::LetGo);
                    tokio::time::sleep(Duration::from_millis(25)).await;
                    cmd_conn.close(0u32.into(), b"user closed");
                    break;
                }
            }
        }
    });

    let reason = tokio::select! {
        res = control_reader => format_exit("control lane", res),
        res = video_reader => format_exit("video lane", res),
        res = input_writer => format_exit("input lane", res),
        res = ctrl_writer => format_exit("control send", res),
        _ = cmd_task => "closed".to_owned(),
    };

    probe_task.abort();
    connection.close(0u32.into(), b"session ended");
    let _ = event_proxy.send_event(crate::AppEvent::Ui(UiEvent::Disconnected(reason)));
    drop(decode_thread);
}

fn set_display_and_send_viewport(
    display: &DisplayInfo,
    active_display: &Mutex<Option<u32>>,
    win_size: &Mutex<(u32, u32)>,
    ctrl_tx: &mpsc::UnboundedSender<ControlMessage>,
) {
    if let Ok(mut d) = active_display.lock() {
        *d = Some(display.id);
    }
    let (w, h) = win_size
        .lock()
        .map(|g| *g)
        .unwrap_or((display.pixel_width, display.pixel_height));
    let _ = ctrl_tx.send(ControlMessage::Viewport {
        display: display.id,
        width: w,
        height: h,
    });
}

fn format_exit(
    name: &str,
    res: Result<Result<(), anyhow::Error>, tokio::task::JoinError>,
) -> String {
    match res {
        Ok(Ok(())) => format!("{name} closed"),
        Ok(Err(e)) => format!("{name}: {e}"),
        Err(e) => format!("{name} panicked: {e}"),
    }
}
