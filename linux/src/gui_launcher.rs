//! Native Wayland/wgpu Echo launcher window matching Echo's macOS design language
//! (warm charcoal surface, Echo's exact disc+ring brand mark, unified Mac list,
//! inline masked unlock login sheet backed by GNOME Keyring, inline 6-digit pairing,
//! and animated connecting state — zero terminal window required).

use crate::canvas::{Canvas, Fonts, MacKind};
use crate::clipboard;
use crate::identity::{Identity, PairedStore, default_viewer_name};
use crate::keyring;
use crate::render::Renderer;
use crate::tailscale::{self, TailscaleMac};
use crate::transport::EchoLink;
use crate::unlock::{self, UnlockHold, UnlockSignal};
use anyhow::Result;
use std::time::{Duration, Instant};
use tokio::sync::oneshot;
use tracing::{info, warn};
use winit::event::{ElementState, KeyEvent, MouseButton, WindowEvent};
use winit::event_loop::{ActiveEventLoop, ControlFlow, EventLoopProxy};
use winit::keyboard::{Key, KeyCode, ModifiersState, NamedKey, PhysicalKey};
use winit::window::{CursorIcon, Window};

/// Result emitted when the native launcher connects to a Mac.
pub struct ConnectedMac {
    pub link: EchoLink,
    pub mac_name: String,
    pub unlock_hold: Option<UnlockHold>,
}

#[derive(Clone)]
struct MacRow {
    mac: TailscaleMac,
    paired: bool,
    saved_user: Option<String>,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum LoginField {
    Username,
    Password,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum HitTarget {
    Row(usize),
    RowLogin(usize),
    Refresh,
    LoginUsername,
    LoginPassword,
    LoginToggleSave,
    LoginClearSaved,
    LoginCancel,
    LoginSubmit,
    PairConfirm,
    PairCancel,
    ConnectCancel,
    ErrorBack,
    ErrorRetry,
}

#[derive(Clone, Copy)]
struct HitRect {
    target: HitTarget,
    x: i32,
    y: i32,
    w: i32,
    h: i32,
}

impl HitRect {
    fn contains(&self, px: f64, py: f64) -> bool {
        let x = px.round() as i32;
        let y = py.round() as i32;
        x >= self.x && x < self.x + self.w && y >= self.y && y < self.y + self.h
    }
}

enum Screen {
    List {
        selected: usize,
        status_note: Option<(String, Instant)>,
    },
    Login {
        mac: TailscaleMac,
        username: String,
        password: String,
        focus: LoginField,
        save_to_keyring: bool,
        has_saved: bool,
        connect_after: bool,
        error: Option<String>,
    },
    Connecting {
        stage: String,
        started: Instant,
        task_abort: Option<tokio::task::AbortHandle>,
    },
    Pairing {
        display_name: String,
        code: String,
        confirmed: bool,
        confirm_tx: Option<oneshot::Sender<bool>>,
        task_abort: Option<tokio::task::AbortHandle>,
    },
    Error {
        mac: TailscaleMac,
        message: String,
    },
}

pub enum LauncherEvent {
    Stage(String),
    NeedLogin {
        mac: TailscaleMac,
        reason: String,
    },
    NeedPairing {
        display_name: String,
        code: String,
        confirm_tx: oneshot::Sender<bool>,
    },
    Connected {
        link: EchoLink,
        mac_name: String,
        unlock_hold: Option<UnlockHold>,
    },
    Failed {
        mac: TailscaleMac,
        error: String,
    },
}

pub struct LauncherController {
    rt_handle: tokio::runtime::Handle,
    proxy: EventLoopProxy<crate::AppEvent>,
    fonts: Fonts,
    rows: Vec<MacRow>,
    screen: Screen,
    hits: Vec<HitRect>,
    hovered: Option<HitTarget>,
    cursor: (f64, f64),
    modifiers: ModifiersState,
    caret_epoch: Instant,
}

impl LauncherController {
    pub fn new(
        rt_handle: tokio::runtime::Handle,
        proxy: EventLoopProxy<crate::AppEvent>,
    ) -> Self {
        Self {
            rt_handle,
            proxy,
            fonts: Fonts::load(),
            rows: load_mac_rows(),
            screen: Screen::List {
                selected: 0,
                status_note: None,
            },
            hits: Vec::new(),
            hovered: None,
            cursor: (0.0, 0.0),
            modifiers: ModifiersState::empty(),
            caret_epoch: Instant::now(),
        }
    }

    pub fn cancel_inflight(&mut self) {
        match &mut self.screen {
            Screen::Connecting { task_abort, .. } | Screen::Pairing { task_abort, .. } => {
                if let Some(h) = task_abort.take() {
                    h.abort();
                }
            }
            _ => {}
        }
    }

    pub fn on_event(&mut self, event: LauncherEvent) -> Option<ConnectedMac> {
        match event {
            LauncherEvent::Stage(stage) => {
                if let Screen::Connecting { stage: s, .. } = &mut self.screen {
                    *s = stage;
                }
                None
            }
            LauncherEvent::NeedLogin { mac, reason } => {
                self.open_login_sheet(mac, true, Some(reason));
                None
            }
            LauncherEvent::NeedPairing {
                display_name,
                code,
                confirm_tx,
                ..
            } => {
                let abort = match &mut self.screen {
                    Screen::Connecting { task_abort, .. } => task_abort.take(),
                    _ => None,
                };
                self.screen = Screen::Pairing {
                    display_name,
                    code,
                    confirmed: false,
                    confirm_tx: Some(confirm_tx),
                    task_abort: abort,
                };
                None
            }
            LauncherEvent::Connected {
                link,
                mac_name,
                unlock_hold,
            } => Some(ConnectedMac {
                link,
                mac_name,
                unlock_hold,
            }),
            LauncherEvent::Failed { mac, error } => {
                self.screen = Screen::Error {
                    mac,
                    message: error,
                };
                None
            }
        }
    }

    pub fn on_about_to_wait(&mut self) -> bool {
        match &mut self.screen {
            Screen::Connecting { .. } | Screen::Login { .. } => true,
            Screen::List { status_note, .. } => {
                if status_note
                    .as_ref()
                    .is_some_and(|(_, until)| Instant::now() >= *until)
                {
                    *status_note = None;
                    true
                } else {
                    false
                }
            }
            _ => false,
        }
    }

    pub fn update_control_flow(&self, event_loop: &ActiveEventLoop) {
        let wake = match &self.screen {
            Screen::Connecting { .. } => Some(Instant::now() + Duration::from_millis(16)),
            Screen::Login { .. } => Some(Instant::now() + Duration::from_millis(500)),
            Screen::List {
                status_note: Some((_, until)),
                ..
            } => Some(*until),
            _ => None,
        };
        if let Some(t) = wake {
            event_loop.set_control_flow(ControlFlow::WaitUntil(t));
        } else {
            event_loop.set_control_flow(ControlFlow::Wait);
        }
    }

    /// Handles a window event; returns `(needs_redraw, should_exit)`.
    pub fn on_window_event(
        &mut self,
        event: &WindowEvent,
        win: &Window,
    ) -> (bool, bool) {
        match event {
            WindowEvent::ModifiersChanged(m) => {
                self.modifiers = m.state();
                (false, false)
            }
            WindowEvent::CursorMoved { position, .. } => {
                self.cursor = (position.x, position.y);
                let new_hover = self
                    .hits
                    .iter()
                    .rev()
                    .find(|h| h.contains(position.x, position.y))
                    .map(|h| h.target);
                if new_hover != self.hovered {
                    self.hovered = new_hover;
                    let cursor = match new_hover {
                        Some(HitTarget::LoginUsername | HitTarget::LoginPassword) => {
                            CursorIcon::Text
                        }
                        Some(_) => CursorIcon::Pointer,
                        None => CursorIcon::Default,
                    };
                    win.set_cursor(cursor);
                    return (true, false);
                }
                (false, false)
            }
            WindowEvent::CursorLeft { .. } => {
                if self.hovered.is_some() {
                    self.hovered = None;
                    win.set_cursor(CursorIcon::Default);
                    return (true, false);
                }
                (false, false)
            }
            WindowEvent::MouseInput {
                state: ElementState::Pressed,
                button: MouseButton::Left,
                ..
            } => {
                let hit = self
                    .hits
                    .iter()
                    .rev()
                    .find(|h| h.contains(self.cursor.0, self.cursor.1))
                    .map(|h| h.target);
                if let Some(target) = hit {
                    self.handle_hit(target);
                    return (true, false);
                }
                (false, false)
            }
            WindowEvent::KeyboardInput {
                event:
                    KeyEvent {
                        physical_key,
                        logical_key,
                        text,
                        state: ElementState::Pressed,
                        ..
                    },
                ..
            } => self.handle_key(*physical_key, logical_key.clone(), text.as_deref()),
            _ => (false, false),
        }
    }

    pub fn draw(&mut self, renderer: &mut Renderer, scale_factor: f64) {
        let (w, h) = renderer.surface_size();
        if w == 0 || h == 0 {
            return;
        }
        let scale = scale_factor.clamp(1.0, 3.0) as f32;
        let mut canvas = Canvas::new(w as i32, h as i32);
        let mut hits = Vec::new();

        // Echo dark charcoal canvas (#161618)
        canvas.clear([22, 22, 24, 255]);

        match &self.screen {
            Screen::List {
                selected,
                status_note,
            } => {
                let note = status_note
                    .as_ref()
                    .filter(|(_, until)| Instant::now() < *until)
                    .map(|(s, _)| s.as_str());
                draw_list_screen(
                    &mut canvas,
                    &self.fonts,
                    scale,
                    &self.rows,
                    *selected,
                    self.hovered,
                    note,
                    &mut hits,
                );
            }
            Screen::Login {
                mac,
                username,
                password,
                focus,
                save_to_keyring,
                has_saved,
                connect_after,
                error,
            } => {
                let caret_on = (self.caret_epoch.elapsed().as_millis() / 530).is_multiple_of(2);
                draw_login_screen(
                    &mut canvas,
                    &self.fonts,
                    scale,
                    &mac.name,
                    username,
                    password.chars().count(),
                    *focus,
                    *save_to_keyring,
                    *has_saved,
                    *connect_after,
                    error.as_deref(),
                    caret_on,
                    self.hovered,
                    &mut hits,
                );
            }
            Screen::Connecting { stage, started, .. } => {
                let t = started.elapsed().as_secs_f32();
                let swap = 0.5 - 0.5 * (t * 2.8).cos();
                draw_connecting_screen(
                    &mut canvas,
                    &self.fonts,
                    scale,
                    stage,
                    swap,
                    self.hovered,
                    &mut hits,
                );
            }
            Screen::Pairing {
                display_name,
                code,
                confirmed,
                ..
            } => {
                draw_pairing_screen(
                    &mut canvas,
                    &self.fonts,
                    scale,
                    display_name,
                    code,
                    *confirmed,
                    self.hovered,
                    &mut hits,
                );
            }
            Screen::Error { mac, message } => {
                draw_error_screen(
                    &mut canvas,
                    &self.fonts,
                    scale,
                    &mac.name,
                    message,
                    self.hovered,
                    &mut hits,
                );
            }
        }

        self.hits = hits;
        if let Err(e) = renderer.draw_fullscreen_rgba(w, h, &canvas.rgba) {
            warn!("launcher render error: {e:#}");
        }
    }

    fn refresh_rows(&mut self) {
        self.rows = load_mac_rows();
        if let Screen::List { selected, .. } = &mut self.screen
            && !self.rows.is_empty()
        {
            *selected = (*selected).min(self.rows.len() - 1);
        }
    }

    fn open_login_sheet(&mut self, mac: TailscaleMac, connect_after: bool, error: Option<String>) {
        let saved_user = keyring::saved_username(&mac.dns_name);
        let default_user = saved_user
            .clone()
            .or_else(|| std::env::var("USER").ok())
            .unwrap_or_default();
        let focus = if default_user.is_empty() {
            LoginField::Username
        } else {
            LoginField::Password
        };
        self.screen = Screen::Login {
            mac,
            username: default_user,
            password: String::new(),
            focus,
            save_to_keyring: keyring::is_available(),
            has_saved: saved_user.is_some(),
            connect_after,
            error,
        };
        self.caret_epoch = Instant::now();
    }

    fn start_connect(
        &mut self,
        mac: TailscaleMac,
        explicit_creds: Option<(String, String, bool)>,
    ) {
        self.cancel_inflight();
        let proxy = self.proxy.clone();
        let mac_clone = mac.clone();

        let handle = self.rt_handle.spawn(async move {
            let res = connect_flow(mac_clone.clone(), explicit_creds, proxy.clone()).await;
            if let Err(e) = res {
                let _ = proxy.send_event(crate::AppEvent::Launcher(LauncherEvent::Failed {
                    mac: mac_clone,
                    error: format!("{e:#}"),
                }));
            }
        });

        self.screen = Screen::Connecting {
            stage: format!("Connecting to {}...", mac.name),
            started: Instant::now(),
            task_abort: Some(handle.abort_handle()),
        };
    }

    fn submit_login(&mut self) {
        let Screen::Login {
            mac,
            username,
            password,
            save_to_keyring,
            connect_after,
            error,
            ..
        } = &mut self.screen
        else {
            return;
        };

        let u = username.trim().to_owned();
        if u.is_empty() {
            *error = Some("Enter your macOS username.".to_owned());
            return;
        }
        if password.is_empty() {
            *error = Some("Enter your macOS password.".to_owned());
            return;
        }

        let mac_clone = mac.clone();
        let p = std::mem::take(password);
        let save = *save_to_keyring;
        let go_connect = *connect_after;

        if go_connect {
            self.start_connect(mac_clone, Some((u, p, save)));
        } else {
            let res = keyring::store(&mac_clone.dns_name, &u, &p);
            wipe_string(p);
            match res {
                Ok(()) => {
                    self.refresh_rows();
                    self.screen = Screen::List {
                        selected: self
                            .rows
                            .iter()
                            .position(|r| r.mac.dns_name == mac_clone.dns_name)
                            .unwrap_or(0),
                        status_note: Some((
                            format!("Saved unlock login for {}", mac_clone.name),
                            Instant::now() + Duration::from_secs(3),
                        )),
                    };
                }
                Err(e) => {
                    if let Screen::Login { error, .. } = &mut self.screen {
                        *error = Some(format!("Could not save to keyring: {e}"));
                    }
                }
            }
        }
    }

    fn handle_hit(&mut self, target: HitTarget) {
        match target {
            HitTarget::Row(idx) => {
                if let Some(row) = self.rows.get(idx).cloned() {
                    if let Screen::List { selected, .. } = &mut self.screen {
                        *selected = idx;
                    }
                    self.start_connect(row.mac, None);
                }
            }
            HitTarget::RowLogin(idx) => {
                if let Some(row) = self.rows.get(idx).cloned() {
                    self.open_login_sheet(row.mac, false, None);
                }
            }
            HitTarget::Refresh => {
                self.refresh_rows();
                if let Screen::List { status_note, .. } = &mut self.screen {
                    *status_note = Some((
                        "Refreshed tailnet list".to_owned(),
                        Instant::now() + Duration::from_secs(2),
                    ));
                }
            }
            HitTarget::LoginUsername => {
                if let Screen::Login { focus, .. } = &mut self.screen {
                    *focus = LoginField::Username;
                    self.caret_epoch = Instant::now();
                }
            }
            HitTarget::LoginPassword => {
                if let Screen::Login { focus, .. } = &mut self.screen {
                    *focus = LoginField::Password;
                    self.caret_epoch = Instant::now();
                }
            }
            HitTarget::LoginToggleSave => {
                if let Screen::Login {
                    save_to_keyring, ..
                } = &mut self.screen
                {
                    *save_to_keyring = !*save_to_keyring;
                }
            }
            HitTarget::LoginClearSaved => {
                let mac_dns = if let Screen::Login { mac, .. } = &self.screen {
                    Some((mac.dns_name.clone(), mac.name.clone()))
                } else {
                    None
                };
                if let Some((dns, name)) = mac_dns {
                    let _ = keyring::clear(&dns);
                    self.refresh_rows();
                    self.screen = Screen::List {
                        selected: 0,
                        status_note: Some((
                            format!("Cleared saved login for {name}"),
                            Instant::now() + Duration::from_secs(3),
                        )),
                    };
                }
            }
            HitTarget::LoginCancel | HitTarget::ErrorBack => {
                self.refresh_rows();
                self.screen = Screen::List {
                    selected: 0,
                    status_note: None,
                };
            }
            HitTarget::LoginSubmit => {
                self.submit_login();
            }
            HitTarget::PairConfirm => {
                if let Screen::Pairing {
                    confirm_tx,
                    confirmed,
                    ..
                } = &mut self.screen
                {
                    *confirmed = true;
                    if let Some(tx) = confirm_tx.take() {
                        let _ = tx.send(true);
                    }
                }
            }
            HitTarget::PairCancel => {
                if let Screen::Pairing { confirm_tx, .. } = &mut self.screen
                    && let Some(tx) = confirm_tx.take()
                {
                    let _ = tx.send(false);
                }
                self.cancel_inflight();
                self.refresh_rows();
                self.screen = Screen::List {
                    selected: 0,
                    status_note: None,
                };
            }
            HitTarget::ConnectCancel => {
                self.cancel_inflight();
                self.refresh_rows();
                self.screen = Screen::List {
                    selected: 0,
                    status_note: None,
                };
            }
            HitTarget::ErrorRetry => {
                let mac = if let Screen::Error { mac, .. } = &self.screen {
                    Some(mac.clone())
                } else {
                    None
                };
                if let Some(mac) = mac {
                    self.start_connect(mac, None);
                }
            }
        }
    }

    fn handle_key(
        &mut self,
        physical_key: PhysicalKey,
        logical_key: Key,
        text: Option<&str>,
    ) -> (bool, bool) {
        match &mut self.screen {
            Screen::List { selected, .. } => match logical_key {
                Key::Named(NamedKey::Escape) => return (false, true),
                Key::Named(NamedKey::ArrowDown) => {
                    if !self.rows.is_empty() {
                        *selected = (*selected + 1) % self.rows.len();
                        return (true, false);
                    }
                }
                Key::Named(NamedKey::ArrowUp) => {
                    if !self.rows.is_empty() {
                        *selected = (*selected + self.rows.len() - 1) % self.rows.len();
                        return (true, false);
                    }
                }
                Key::Named(NamedKey::Enter) => {
                    let idx = *selected;
                    self.handle_hit(HitTarget::Row(idx));
                    return (true, false);
                }
                _ => match physical_key {
                    PhysicalKey::Code(KeyCode::KeyR) => {
                        self.handle_hit(HitTarget::Refresh);
                        return (true, false);
                    }
                    PhysicalKey::Code(KeyCode::KeyL) => {
                        let idx = *selected;
                        self.handle_hit(HitTarget::RowLogin(idx));
                        return (true, false);
                    }
                    _ => {}
                },
            },
            Screen::Login {
                username,
                password,
                focus,
                error,
                ..
            } => {
                if self.modifiers.control_key()
                    && matches!(physical_key, PhysicalKey::Code(KeyCode::KeyV))
                {
                    if let Some(pasted) = clipboard::read_text() {
                        let clean: String = pasted
                            .chars()
                            .filter(|c| !c.is_control())
                            .take(128)
                            .collect();
                        let field = match focus {
                            LoginField::Username => username,
                            LoginField::Password => password,
                        };
                        field.push_str(&clean);
                        *error = None;
                        self.caret_epoch = Instant::now();
                        return (true, false);
                    }
                    return (false, false);
                }

                match logical_key {
                    Key::Named(NamedKey::Escape) => {
                        self.handle_hit(HitTarget::LoginCancel);
                        return (true, false);
                    }
                    Key::Named(NamedKey::Tab) => {
                        *focus = match *focus {
                            LoginField::Username => LoginField::Password,
                            LoginField::Password => LoginField::Username,
                        };
                        self.caret_epoch = Instant::now();
                        return (true, false);
                    }
                    Key::Named(NamedKey::Enter) => {
                        if *focus == LoginField::Username && password.is_empty() {
                            *focus = LoginField::Password;
                            self.caret_epoch = Instant::now();
                        } else {
                            self.handle_hit(HitTarget::LoginSubmit);
                        }
                        return (true, false);
                    }
                    Key::Named(NamedKey::Backspace) => {
                        let field = match focus {
                            LoginField::Username => username,
                            LoginField::Password => password,
                        };
                        field.pop();
                        *error = None;
                        self.caret_epoch = Instant::now();
                        return (true, false);
                    }
                    _ => {
                        if !self.modifiers.control_key()
                            && !self.modifiers.alt_key()
                            && !self.modifiers.super_key()
                            && let Some(t) = text
                        {
                            let chars: String = t.chars().filter(|c| !c.is_control()).collect();
                            if !chars.is_empty() {
                                let field = match focus {
                                    LoginField::Username => username,
                                    LoginField::Password => password,
                                };
                                if field.len() < 128 {
                                    field.push_str(&chars);
                                }
                                *error = None;
                                self.caret_epoch = Instant::now();
                                return (true, false);
                            }
                        }
                    }
                }
            }
            Screen::Connecting { .. } => {
                if matches!(logical_key, Key::Named(NamedKey::Escape)) {
                    self.handle_hit(HitTarget::ConnectCancel);
                    return (true, false);
                }
            }
            Screen::Pairing { .. } => match logical_key {
                Key::Named(NamedKey::Escape) => {
                    self.handle_hit(HitTarget::PairCancel);
                    return (true, false);
                }
                Key::Named(NamedKey::Enter) => {
                    self.handle_hit(HitTarget::PairConfirm);
                    return (true, false);
                }
                _ => {}
            },
            Screen::Error { .. } => match logical_key {
                Key::Named(NamedKey::Escape) => {
                    self.handle_hit(HitTarget::ErrorBack);
                    return (true, false);
                }
                Key::Named(NamedKey::Enter) => {
                    self.handle_hit(HitTarget::ErrorRetry);
                    return (true, false);
                }
                _ => {}
            },
        }
        (false, false)
    }
}

fn load_mac_rows() -> Vec<MacRow> {
    let store = PairedStore::load().unwrap_or_default();
    let macs = tailscale::discover_macs().unwrap_or_default();
    macs.into_iter()
        .map(|mac| {
            let paired = store.key_for_address(&mac.dns_name).is_some()
                || mac
                    .tailscale_ip
                    .as_deref()
                    .and_then(|ip| store.key_for_address(ip))
                    .is_some();
            let saved_user = keyring::saved_username(&mac.dns_name);
            MacRow {
                mac,
                paired,
                saved_user,
            }
        })
        .collect()
}

/// Runs the async probe -> optional ARD unlock -> Echo QUIC connect/pair pipeline for the GUI.
async fn connect_flow(
    mac: TailscaleMac,
    explicit_creds: Option<(String, String, bool)>,
    proxy: EventLoopProxy<crate::AppEvent>,
) -> Result<()> {
    let send = |ev: LauncherEvent| {
        let _ = proxy.send_event(crate::AppEvent::Launcher(ev));
    };
    let viewer_name = default_viewer_name();
    let identity = Identity::load_or_create(&viewer_name)?;
    let mut store = PairedStore::load()?;
    let dial_addr = mac.tailscale_ip.as_deref().unwrap_or(&mac.dns_name);
    let stable_addr = &mac.dns_name;
    let pinned_key = store
        .key_for_address(stable_addr)
        .or_else(|| store.key_for_address(dial_addr));

    let mut unlock_hold: Option<UnlockHold> = None;
    let mut retry_for_startup = false;

    if let Some(key) = pinned_key {
        send(LauncherEvent::Stage(format!("Checking {}...", mac.name)));
        match crate::probe_echo_lock_state(dial_addr, &identity, key, &viewer_name).await {
            crate::LockProbe::Unlocked => {}
            crate::LockProbe::Locked(mut watch_link) => {
                let creds = match explicit_creds {
                    Some((u, p, save)) => Some((u, p, save)),
                    None => keyring::lookup(stable_addr).map(|(u, p)| (u, p, false)),
                };
                let Some((username, password, save_after)) = creds else {
                    watch_link.connection.close(0u32.into(), b"need login");
                    send(LauncherEvent::NeedLogin {
                        mac,
                        reason: "This Mac is locked. Sign in once to unlock it.".to_owned(),
                    });
                    return Ok(());
                };

                send(LauncherEvent::Stage(format!("Unlocking {}...", mac.name)));

                let save_copy = if save_after {
                    Some((username.clone(), password.clone()))
                } else {
                    None
                };

                let sig = UnlockSignal::default();
                let sig_bg = sig.clone();
                let watch_conn = watch_link.connection.clone();
                let watcher = tokio::spawn(async move {
                    while let Ok(msg) = crate::transport::recv_control(
                        &mut watch_link.control_rx,
                        crate::wire::Lane::Control.max_body_len(),
                    )
                    .await
                    {
                        if matches!(
                            msg,
                            crate::wire::ControlMessage::Notice(crate::wire::Notice::Unlocked)
                        ) {
                            info!("Echo confirmed Mac is now UNLOCKED!");
                            sig_bg.mark_unlocked();
                            break;
                        }
                    }
                });

                let res =
                    unlock::unlock_via_ard(dial_addr, &username, password, Some(sig), true).await;
                watcher.abort();
                watch_conn.close(0u32.into(), b"unlock done");

                let (unlocked, hold) = res?;
                if let Some((u, p)) = save_copy {
                    if unlocked {
                        let _ = keyring::store(stable_addr, &u, &p);
                    }
                    wipe_string(p);
                }
                unlock_hold = hold;
            }
            crate::LockProbe::Unreachable => {
                let creds = match explicit_creds {
                    Some((u, p, save)) => Some((u, p, save)),
                    None => keyring::lookup(stable_addr).map(|(u, p)| (u, p, false)),
                };
                if let Some((username, password, save_after)) = creds {
                    send(LauncherEvent::Stage(format!(
                        "Waking & unlocking {}...",
                        mac.name
                    )));
                    let save_copy = if save_after {
                        Some((username.clone(), password.clone()))
                    } else {
                        None
                    };
                    let (unlocked, hold) =
                        unlock::unlock_via_ard(dial_addr, &username, password, None, true).await?;
                    if let Some((u, p)) = save_copy {
                        if unlocked {
                            let _ = keyring::store(stable_addr, &u, &p);
                        }
                        wipe_string(p);
                    }
                    unlock_hold = hold;
                    retry_for_startup = true;
                }
            }
        }
    }

    send(LauncherEvent::Stage(format!("Opening {}...", mac.name)));

    let mut link = if retry_for_startup {
        let mut last_err = None;
        let mut connected = None;
        for attempt in 1..=15 {
            match EchoLink::dial(dial_addr, &identity, pinned_key, Duration::from_secs(3)).await {
                Ok(l) => {
                    connected = Some(l);
                    break;
                }
                Err(e) => {
                    last_err = Some(e);
                    send(LauncherEvent::Stage(format!(
                        "Waiting for Echo on {} ({attempt}/15)...",
                        mac.name
                    )));
                    tokio::time::sleep(Duration::from_secs(1)).await;
                }
            }
        }
        match connected {
            Some(l) => l,
            None => return Err(last_err.unwrap()),
        }
    } else {
        EchoLink::dial(dial_addr, &identity, pinned_key, Duration::from_secs(6)).await?
    };

    let knows_mac = store.contains_key(link.peer_key);
    let proxy_for_pair = proxy.clone();

    let mac_name = link
        .admit(&viewer_name, knows_mac, |display_name, code| async move {
            let (tx, rx) = oneshot::channel();
            let _ = proxy_for_pair.send_event(crate::AppEvent::Launcher(
                LauncherEvent::NeedPairing {
                    display_name,
                    code,
                    confirm_tx: tx,
                },
            ));
            rx.await.unwrap_or(false)
        })
        .await?;

    store.remember(mac_name.clone(), stable_addr.to_owned(), link.peer_key)?;
    send(LauncherEvent::Connected {
        link,
        mac_name,
        unlock_hold,
    });
    Ok(())
}

// ============================================================================
// Drawing routines (Echo dark editorial aesthetic, zero nested cards, zero emoji)
// ============================================================================

const FG_PRIMARY: [u8; 4] = [245, 245, 247, 255];
const FG_SECONDARY: [u8; 4] = [152, 152, 157, 255];
const FG_MUTED: [u8; 4] = [110, 110, 115, 255];
const SURFACE_GROUP: [u8; 4] = [30, 30, 34, 255];
const SURFACE_HOVER: [u8; 4] = [42, 42, 49, 255];
const SURFACE_TILE: [u8; 4] = [44, 44, 52, 255];
const BORDER_SUBTLE: [u8; 4] = [255, 255, 255, 22];
const BORDER_SEP: [u8; 4] = [255, 255, 255, 14];
const ACCENT: [u8; 4] = [10, 132, 255, 255];
const ACCENT_HOVER: [u8; 4] = [41, 151, 255, 255];
const LIVE_GREEN: [u8; 4] = [48, 209, 88, 255];
const DANGER_TEXT: [u8; 4] = [255, 105, 97, 255];

#[allow(clippy::too_many_arguments)]
fn draw_list_screen(
    c: &mut Canvas,
    fonts: &Fonts,
    s: f32,
    rows: &[MacRow],
    selected: usize,
    hovered: Option<HitTarget>,
    note: Option<&str>,
    hits: &mut Vec<HitRect>,
) {
    let pad = (24.0 * s).round() as i32;
    let w = c.w;
    let h = c.h;
    let content_w = (w - pad * 2).min((520.0 * s).round() as i32).max(240);
    let content_x = (w - content_w) / 2;
    let row_h = (64.0 * s).round() as i32;
    let content_h = (96.0 * s).round() as i32
        + if rows.is_empty() {
            (170.0 * s).round() as i32
        } else {
            (rows.len().min(6) as i32) * row_h
        }
        + (52.0 * s).round() as i32;
    let top_y = ((h - content_h) / 2).max(0);

    // Header: Echo's exact disc+ring brand mark + title + Refresh pill
    let header_cy = top_y + (38.0 * s).round() as i32;
    c.draw_echo_mark(
        content_x as f32 + 19.0 * s,
        header_cy as f32,
        40.0 * s,
        false,
        0.0,
        FG_PRIMARY,
    );
    c.draw_text_semibold(
        fonts.sans.as_ref(),
        19.0 * s,
        content_x + (46.0 * s).round() as i32,
        header_cy,
        "Echo",
        FG_PRIMARY,
    );

    let ref_w = (72.0 * s).round() as i32;
    let ref_h = (28.0 * s).round() as i32;
    let ref_x = content_x + content_w - ref_w;
    let ref_y = header_cy - ref_h / 2;
    let ref_hover = hovered == Some(HitTarget::Refresh);
    c.fill_rounded_rect(
        ref_x as f32,
        ref_y as f32,
        ref_w as f32,
        ref_h as f32,
        8.0 * s,
        if ref_hover { SURFACE_HOVER } else { SURFACE_GROUP },
    );
    c.stroke_rounded_rect(
        ref_x as f32,
        ref_y as f32,
        ref_w as f32,
        ref_h as f32,
        8.0 * s,
        (1.0 * s).max(1.0),
        BORDER_SUBTLE,
    );
    c.draw_text_centered(
        fonts.sans.as_ref(),
        12.5 * s,
        ref_x + ref_w / 2,
        ref_y + ref_h / 2,
        "Refresh",
        if ref_hover { FG_PRIMARY } else { FG_SECONDARY },
    );
    hits.push(HitRect {
        target: HitTarget::Refresh,
        x: ref_x,
        y: ref_y,
        w: ref_w,
        h: ref_h,
    });

    // Section heading (tight to list, generous above)
    let sec_y = top_y + (80.0 * s).round() as i32;
    c.draw_text(
        fonts.sans.as_ref(),
        12.5 * s,
        content_x + (4.0 * s).round() as i32,
        sec_y,
        "Your Macs",
        FG_SECONDARY,
    );

    let list_x = content_x;
    let list_y = top_y + (96.0 * s).round() as i32;
    let list_w = content_w;

    if rows.is_empty() {
        let empty_h = (170.0 * s).round() as i32;
        c.fill_rounded_rect(
            list_x as f32,
            list_y as f32,
            list_w as f32,
            empty_h as f32,
            14.0 * s,
            SURFACE_GROUP,
        );
        c.stroke_rounded_rect(
            list_x as f32,
            list_y as f32,
            list_w as f32,
            empty_h as f32,
            14.0 * s,
            (1.0 * s).max(1.0),
            BORDER_SUBTLE,
        );
        c.draw_text_semibold_centered(
            fonts.sans.as_ref(),
            15.0 * s,
            w / 2,
            list_y + (68.0 * s).round() as i32,
            "No Macs found on your tailnet",
            FG_PRIMARY,
        );
        c.draw_text_centered(
            fonts.sans.as_ref(),
            13.0 * s,
            w / 2,
            list_y + (96.0 * s).round() as i32,
            "Make sure Tailscale is running and Echo is open on your Mac.",
            FG_SECONDARY,
        );
    } else {
        let row_h = (64.0 * s).round() as i32;
        let max_rows = ((h - list_y - (52.0 * s).round() as i32) / row_h).max(1) as usize;
        let visible = rows.len().min(max_rows);
        let group_h = (visible as i32) * row_h;

        c.fill_rounded_rect(
            list_x as f32,
            list_y as f32,
            list_w as f32,
            group_h as f32,
            14.0 * s,
            SURFACE_GROUP,
        );
        c.stroke_rounded_rect(
            list_x as f32,
            list_y as f32,
            list_w as f32,
            group_h as f32,
            14.0 * s,
            (1.0 * s).max(1.0),
            BORDER_SUBTLE,
        );

        let inset = (6.0 * s).round() as i32;
        for (i, row) in rows.iter().take(visible).enumerate() {
            let ry = list_y + (i as i32) * row_h;
            let is_lit = hovered == Some(HitTarget::Row(i))
                || hovered == Some(HitTarget::RowLogin(i))
                || (hovered.is_none() && i == selected);

            if is_lit {
                c.fill_rounded_rect(
                    (list_x + inset) as f32,
                    (ry + inset) as f32,
                    (list_w - inset * 2) as f32,
                    (row_h - inset * 2) as f32,
                    10.0 * s,
                    SURFACE_HOVER,
                );
            } else if i > 0 {
                // Hairline separator between resting rows
                c.fill_rounded_rect(
                    (list_x + (64.0 * s).round() as i32) as f32,
                    ry as f32,
                    (list_w - (78.0 * s).round() as i32) as f32,
                    (1.0 * s).max(1.0),
                    0.0,
                    BORDER_SEP,
                );
            }

            // Mac device icon tile
            let tile_s = (36.0 * s).round() as i32;
            let tile_x = list_x + (14.0 * s).round() as i32;
            let tile_y = ry + (row_h - tile_s) / 2;
            c.fill_rounded_rect(
                tile_x as f32,
                tile_y as f32,
                tile_s as f32,
                tile_s as f32,
                9.0 * s,
                if is_lit {
                    [58, 58, 68, 255]
                } else {
                    SURFACE_TILE
                },
            );
            c.draw_mac_icon(
                tile_x as f32 + tile_s as f32 * 0.5,
                tile_y as f32 + tile_s as f32 * 0.5,
                22.0 * s,
                MacKind::guess(&row.mac.name),
                if row.mac.online { FG_PRIMARY } else { FG_MUTED },
            );

            // Name + status line
            let text_x = tile_x + tile_s + (13.0 * s).round() as i32;
            c.draw_text_semibold(
                fonts.sans.as_ref(),
                14.5 * s,
                text_x,
                ry + (23.0 * s).round() as i32,
                &row.mac.name,
                if row.mac.online { FG_PRIMARY } else { FG_SECONDARY },
            );

            let dot_y = ry + (43.0 * s).round() as i32;
            let dot_r = (3.5 * s).max(2.5);
            c.fill_circle(
                text_x as f32 + dot_r,
                dot_y as f32,
                dot_r,
                if row.mac.online { LIVE_GREEN } else { FG_MUTED },
            );

            let mut meta = Vec::new();
            meta.push(if row.mac.online { "Online" } else { "Offline" });
            meta.push(if row.paired { "Paired" } else { "New" });
            if row.saved_user.is_some() {
                meta.push("Auto-unlock");
            }
            c.draw_text(
                fonts.sans.as_ref(),
                12.0 * s,
                text_x + (13.0 * s).round() as i32,
                dot_y,
                &meta.join("  ·  "),
                FG_SECONDARY,
            );

            // Row click hit target (pushed before child key button so key button wins)
            hits.push(HitRect {
                target: HitTarget::Row(i),
                x: list_x + inset,
                y: ry + inset,
                w: list_w - inset * 2,
                h: row_h - inset * 2,
            });

            // Right-side Key button (manage saved unlock login in system keyring)
            let key_s = (30.0 * s).round() as i32;
            let chev_space = (24.0 * s).round() as i32;
            let key_x = list_x + list_w - (14.0 * s).round() as i32 - chev_space - key_s;
            let key_y = ry + (row_h - key_s) / 2;
            let key_hover = hovered == Some(HitTarget::RowLogin(i));
            let key_bg = if key_hover {
                [255, 255, 255, 34]
            } else if row.saved_user.is_some() {
                [48, 209, 88, 28]
            } else {
                [255, 255, 255, 10]
            };
            c.fill_rounded_rect(
                key_x as f32,
                key_y as f32,
                key_s as f32,
                key_s as f32,
                8.0 * s,
                key_bg,
            );
            c.draw_key_icon(
                key_x as f32 + key_s as f32 * 0.5,
                key_y as f32 + key_s as f32 * 0.5,
                15.0 * s,
                if row.saved_user.is_some() {
                    LIVE_GREEN
                } else if key_hover {
                    FG_PRIMARY
                } else {
                    FG_SECONDARY
                },
            );
            hits.push(HitRect {
                target: HitTarget::RowLogin(i),
                x: key_x,
                y: key_y,
                w: key_s,
                h: key_s,
            });

            // Right chevron
            c.draw_chevron_right(
                (list_x + list_w - (18.0 * s).round() as i32) as f32,
                (ry + row_h / 2) as f32,
                12.0 * s,
                if is_lit { FG_PRIMARY } else { FG_MUTED },
            );
        }
    }

    // Footer status note or quiet keyboard hints
    let footer_y = h - (24.0 * s).round() as i32;
    if let Some(msg) = note {
        c.draw_text_centered(fonts.sans.as_ref(), 12.0 * s, w / 2, footer_y, msg, LIVE_GREEN);
    } else {
        c.draw_text_centered(
            fonts.sans.as_ref(),
            11.5 * s,
            w / 2,
            footer_y,
            "Enter Open   ·   L Unlock login   ·   R Refresh   ·   Esc Close",
            FG_MUTED,
        );
    }
}

#[allow(clippy::too_many_arguments)]
fn draw_login_screen(
    c: &mut Canvas,
    fonts: &Fonts,
    s: f32,
    mac_name: &str,
    username: &str,
    password_len: usize,
    focus: LoginField,
    save_to_keyring: bool,
    has_saved: bool,
    connect_after: bool,
    error: Option<&str>,
    caret_on: bool,
    hovered: Option<HitTarget>,
    hits: &mut Vec<HitRect>,
) {
    let pad = (28.0 * s).round() as i32;
    let w = c.w;
    let h = c.h;
    let field_w = (w - pad * 2).min((440.0 * s).round() as i32).max(220);
    let left_x = (w - field_w) / 2;
    let form_h = (360.0 * s).round() as i32;
    let top_y = ((h - form_h) / 2).max(0);

    // Header
    c.draw_echo_mark(
        left_x as f32 + 16.0 * s,
        (top_y as f32) + 38.0 * s,
        34.0 * s,
        false,
        0.0,
        FG_PRIMARY,
    );
    let title = if connect_after {
        format!("Unlock {mac_name}")
    } else {
        format!("Unlock login for {mac_name}")
    };
    c.draw_text_semibold(
        fonts.sans.as_ref(),
        17.5 * s,
        left_x + (40.0 * s).round() as i32,
        top_y + (38.0 * s).round() as i32,
        &title,
        FG_PRIMARY,
    );
    c.draw_text(
        fonts.sans.as_ref(),
        12.5 * s,
        left_x,
        top_y + (72.0 * s).round() as i32,
        "Used only over Apple Screen Sharing when this Mac is locked.",
        FG_SECONDARY,
    );

    // Username field
    let u_label_y = top_y + (108.0 * s).round() as i32;
    c.draw_text(
        fonts.sans.as_ref(),
        12.5 * s,
        left_x,
        u_label_y,
        "macOS Username",
        FG_SECONDARY,
    );
    let u_y = top_y + (122.0 * s).round() as i32;
    let field_h = (38.0 * s).round() as i32;
    draw_text_field(
        c,
        fonts,
        s,
        left_x,
        u_y,
        field_w,
        field_h,
        username,
        false,
        focus == LoginField::Username,
        caret_on,
    );
    hits.push(HitRect {
        target: HitTarget::LoginUsername,
        x: left_x,
        y: u_y,
        w: field_w,
        h: field_h,
    });

    // Password field
    let p_label_y = top_y + (182.0 * s).round() as i32;
    c.draw_text(
        fonts.sans.as_ref(),
        12.5 * s,
        left_x,
        p_label_y,
        "macOS Password",
        FG_SECONDARY,
    );
    let p_y = top_y + (196.0 * s).round() as i32;
    let masked = "•".repeat(password_len);
    draw_text_field(
        c,
        fonts,
        s,
        left_x,
        p_y,
        field_w,
        field_h,
        &masked,
        true,
        focus == LoginField::Password,
        caret_on,
    );
    hits.push(HitRect {
        target: HitTarget::LoginPassword,
        x: left_x,
        y: p_y,
        w: field_w,
        h: field_h,
    });

    // Save to keyring checkbox
    let chk_y = top_y + (254.0 * s).round() as i32;
    let chk_s = (18.0 * s).round() as i32;
    c.fill_rounded_rect(
        left_x as f32,
        chk_y as f32,
        chk_s as f32,
        chk_s as f32,
        5.0 * s,
        if save_to_keyring { ACCENT } else { SURFACE_GROUP },
    );
    if !save_to_keyring {
        c.stroke_rounded_rect(
            left_x as f32,
            chk_y as f32,
            chk_s as f32,
            chk_s as f32,
            5.0 * s,
            (1.0 * s).max(1.0),
            BORDER_SUBTLE,
        );
    } else {
        c.draw_check_icon(
            left_x as f32 + chk_s as f32 * 0.5,
            chk_y as f32 + chk_s as f32 * 0.5,
            11.0 * s,
            FG_PRIMARY,
        );
    }
    c.draw_text(
        fonts.sans.as_ref(),
        13.0 * s,
        left_x + chk_s + (10.0 * s).round() as i32,
        chk_y + chk_s / 2,
        "Save in Linux system keyring",
        FG_PRIMARY,
    );
    hits.push(HitRect {
        target: HitTarget::LoginToggleSave,
        x: left_x,
        y: chk_y - 4,
        w: (240.0 * s).round() as i32,
        h: chk_s + 8,
    });

    if let Some(err) = error {
        c.draw_text(
            fonts.sans.as_ref(),
            12.5 * s,
            left_x,
            top_y + (292.0 * s).round() as i32,
            err,
            DANGER_TEXT,
        );
    }

    // Bottom buttons
    let btn_h = (36.0 * s).round() as i32;
    let btn_y = (top_y + (316.0 * s).round() as i32).min(h - pad - btn_h);

    if has_saved {
        let clear_w = (104.0 * s).round() as i32;
        let clear_hover = hovered == Some(HitTarget::LoginClearSaved);
        if clear_hover {
            c.fill_rounded_rect(
                left_x as f32,
                btn_y as f32,
                clear_w as f32,
                btn_h as f32,
                9.0 * s,
                [255, 105, 97, 28],
            );
        }
        c.draw_text_centered(
            fonts.sans.as_ref(),
            13.0 * s,
            left_x + clear_w / 2,
            btn_y + btn_h / 2,
            "Clear saved",
            DANGER_TEXT,
        );
        hits.push(HitRect {
            target: HitTarget::LoginClearSaved,
            x: left_x,
            y: btn_y,
            w: clear_w,
            h: btn_h,
        });
    }

    let submit_label = if connect_after { "Unlock & Open" } else { "Save" };
    let submit_w = if connect_after {
        (124.0 * s).round() as i32
    } else {
        (84.0 * s).round() as i32
    };
    let cancel_w = (82.0 * s).round() as i32;
    let gap = (10.0 * s).round() as i32;
    let submit_x = left_x + field_w - submit_w;
    let cancel_x = submit_x - gap - cancel_w;

    draw_button(
        c,
        fonts,
        s,
        cancel_x,
        btn_y,
        cancel_w,
        btn_h,
        "Cancel",
        false,
        hovered == Some(HitTarget::LoginCancel),
    );
    hits.push(HitRect {
        target: HitTarget::LoginCancel,
        x: cancel_x,
        y: btn_y,
        w: cancel_w,
        h: btn_h,
    });

    draw_button(
        c,
        fonts,
        s,
        submit_x,
        btn_y,
        submit_w,
        btn_h,
        submit_label,
        true,
        hovered == Some(HitTarget::LoginSubmit),
    );
    hits.push(HitRect {
        target: HitTarget::LoginSubmit,
        x: submit_x,
        y: btn_y,
        w: submit_w,
        h: btn_h,
    });
}

#[allow(clippy::too_many_arguments)]
fn draw_text_field(
    c: &mut Canvas,
    fonts: &Fonts,
    s: f32,
    x: i32,
    y: i32,
    w: i32,
    h: i32,
    text: &str,
    masked: bool,
    focused: bool,
    caret_on: bool,
) {
    c.fill_rounded_rect(x as f32, y as f32, w as f32, h as f32, 9.0 * s, SURFACE_GROUP);
    c.stroke_rounded_rect(
        x as f32,
        y as f32,
        w as f32,
        h as f32,
        9.0 * s,
        if focused { (1.8 * s).max(1.5) } else { (1.0 * s).max(1.0) },
        if focused { ACCENT } else { BORDER_SUBTLE },
    );

    let tx = x + (12.0 * s).round() as i32;
    let cy = y + h / 2;

    let caret_x = if masked {
        let dot_r = (3.4 * s).max(2.4);
        let step = (10.5 * s).round() as i32;
        let max_dots = ((w - (28.0 * s).round() as i32) / step).max(1) as usize;
        let count = text.chars().count().min(max_dots);
        for i in 0..count {
            c.fill_circle(
                (tx + (i as i32) * step) as f32 + dot_r,
                cy as f32,
                dot_r,
                FG_PRIMARY,
            );
        }
        tx + (count as i32) * step + (2.0 * s).round() as i32
    } else {
        c.draw_text(fonts.sans.as_ref(), 14.0 * s, tx, cy, text, FG_PRIMARY);
        tx + Canvas::measure_text(fonts.sans.as_ref(), 14.0 * s, text) + (2.0 * s).round() as i32
    };

    if focused && caret_on {
        let ch = (18.0 * s).round() as i32;
        c.fill_rounded_rect(
            caret_x as f32,
            (cy - ch / 2) as f32,
            (1.6 * s).max(1.5),
            ch as f32,
            0.8,
            ACCENT,
        );
    }
}

fn draw_connecting_screen(
    c: &mut Canvas,
    fonts: &Fonts,
    s: f32,
    stage: &str,
    swap: f32,
    hovered: Option<HitTarget>,
    hits: &mut Vec<HitRect>,
) {
    let cx = c.w / 2;
    let cy = c.h / 2 - (26.0 * s).round() as i32;
    c.draw_echo_mark(cx as f32, cy as f32, 76.0 * s, false, swap, FG_PRIMARY);
    c.draw_text_semibold_centered(
        fonts.sans.as_ref(),
        15.5 * s,
        cx,
        cy + (56.0 * s).round() as i32,
        stage,
        FG_PRIMARY,
    );

    let btn_w = (96.0 * s).round() as i32;
    let btn_h = (34.0 * s).round() as i32;
    let btn_x = cx - btn_w / 2;
    let btn_y = c.h - (58.0 * s).round() as i32;
    draw_button(
        c,
        fonts,
        s,
        btn_x,
        btn_y,
        btn_w,
        btn_h,
        "Cancel",
        false,
        hovered == Some(HitTarget::ConnectCancel),
    );
    hits.push(HitRect {
        target: HitTarget::ConnectCancel,
        x: btn_x,
        y: btn_y,
        w: btn_w,
        h: btn_h,
    });
}

#[allow(clippy::too_many_arguments)]
fn draw_pairing_screen(
    c: &mut Canvas,
    fonts: &Fonts,
    s: f32,
    display_name: &str,
    code: &str,
    confirmed: bool,
    hovered: Option<HitTarget>,
    hits: &mut Vec<HitRect>,
) {
    let cx = c.w / 2;
    let pad = (28.0 * s).round() as i32;
    let block_h = (320.0 * s).round() as i32;
    let top_y = ((c.h - block_h) / 2).max(0);

    c.draw_echo_mark(cx as f32, top_y as f32 + 44.0 * s, 52.0 * s, false, 0.0, FG_PRIMARY);
    c.draw_text_semibold_centered(
        fonts.sans.as_ref(),
        18.0 * s,
        cx,
        top_y + (88.0 * s).round() as i32,
        &format!("Pair with {display_name}"),
        FG_PRIMARY,
    );
    c.draw_text_centered(
        fonts.sans.as_ref(),
        13.0 * s,
        cx,
        top_y + (116.0 * s).round() as i32,
        "Confirm this code matches on your Mac and click Allow there.",
        FG_SECONDARY,
    );

    // Code well (Echo's soft fill box + large spaced tabular digits)
    let box_w = (230.0 * s).round() as i32;
    let box_h = (74.0 * s).round() as i32;
    let box_x = cx - box_w / 2;
    let box_y = top_y + (152.0 * s).round() as i32;
    c.fill_rounded_rect(
        box_x as f32,
        box_y as f32,
        box_w as f32,
        box_h as f32,
        14.0 * s,
        SURFACE_GROUP,
    );
    c.stroke_rounded_rect(
        box_x as f32,
        box_y as f32,
        box_w as f32,
        box_h as f32,
        14.0 * s,
        (1.0 * s).max(1.0),
        BORDER_SUBTLE,
    );
    let grouped = if code.len() == 6 {
        format!("{}   {}", &code[..3], &code[3..])
    } else {
        code.to_owned()
    };
    c.draw_text_semibold_centered(
        fonts.mono.as_ref(),
        32.0 * s,
        cx,
        box_y + box_h / 2,
        &grouped,
        FG_PRIMARY,
    );

    let btn_h = (36.0 * s).round() as i32;
    let btn_y = (top_y + (266.0 * s).round() as i32).min(c.h - pad - btn_h);
    if confirmed {
        c.draw_text_centered(
            fonts.sans.as_ref(),
            13.0 * s,
            cx,
            btn_y - (18.0 * s).round() as i32,
            &format!("Waiting for approval on {display_name}..."),
            FG_SECONDARY,
        );
        let cancel_w = (96.0 * s).round() as i32;
        let cancel_x = cx - cancel_w / 2;
        draw_button(
            c,
            fonts,
            s,
            cancel_x,
            btn_y,
            cancel_w,
            btn_h,
            "Cancel",
            false,
            hovered == Some(HitTarget::PairCancel),
        );
        hits.push(HitRect {
            target: HitTarget::PairCancel,
            x: cancel_x,
            y: btn_y,
            w: cancel_w,
            h: btn_h,
        });
    } else {
        let ok_w = (128.0 * s).round() as i32;
        let cancel_w = (92.0 * s).round() as i32;
        let gap = (12.0 * s).round() as i32;
        let total = ok_w + gap + cancel_w;
        let cancel_x = cx - total / 2;
        let ok_x = cancel_x + cancel_w + gap;

        draw_button(
            c,
            fonts,
            s,
            cancel_x,
            btn_y,
            cancel_w,
            btn_h,
            "Cancel",
            false,
            hovered == Some(HitTarget::PairCancel),
        );
        hits.push(HitRect {
            target: HitTarget::PairCancel,
            x: cancel_x,
            y: btn_y,
            w: cancel_w,
            h: btn_h,
        });

        draw_button(
            c,
            fonts,
            s,
            ok_x,
            btn_y,
            ok_w,
            btn_h,
            "Code Matches",
            true,
            hovered == Some(HitTarget::PairConfirm),
        );
        hits.push(HitRect {
            target: HitTarget::PairConfirm,
            x: ok_x,
            y: btn_y,
            w: ok_w,
            h: btn_h,
        });
    }
}

fn draw_error_screen(
    c: &mut Canvas,
    fonts: &Fonts,
    s: f32,
    mac_name: &str,
    message: &str,
    hovered: Option<HitTarget>,
    hits: &mut Vec<HitRect>,
) {
    let cx = c.w / 2;
    let pad = (28.0 * s).round() as i32;
    let block_h = (300.0 * s).round() as i32;
    let top_y = ((c.h - block_h) / 2).max(0);

    c.draw_echo_mark(cx as f32, top_y as f32 + 48.0 * s, 52.0 * s, false, 0.0, FG_SECONDARY);
    c.draw_text_semibold_centered(
        fonts.sans.as_ref(),
        17.0 * s,
        cx,
        top_y + (98.0 * s).round() as i32,
        &format!("Could not open {mac_name}"),
        FG_PRIMARY,
    );

    // Wrap error message nicely across up to 4 lines
    let max_w = (c.w - pad * 2).min((440.0 * s).round() as i32).max(160);
    let mut lines = Vec::new();
    let mut cur = String::new();
    for word in message.split_whitespace() {
        let next = if cur.is_empty() {
            word.to_owned()
        } else {
            format!("{cur} {word}")
        };
        if Canvas::measure_text(fonts.sans.as_ref(), 13.0 * s, &next) > max_w && !cur.is_empty() {
            lines.push(cur);
            cur = word.to_owned();
        } else {
            cur = next;
        }
    }
    if !cur.is_empty() {
        lines.push(cur);
    }
    for (i, line) in lines.iter().take(5).enumerate() {
        c.draw_text_centered(
            fonts.sans.as_ref(),
            13.0 * s,
            cx,
            top_y + (134.0 * s).round() as i32 + (i as i32) * (20.0 * s).round() as i32,
            line,
            FG_SECONDARY,
        );
    }

    let btn_h = (36.0 * s).round() as i32;
    let btn_y = (top_y + (254.0 * s).round() as i32).min(c.h - pad - btn_h);
    let back_w = (88.0 * s).round() as i32;
    let retry_w = (96.0 * s).round() as i32;
    let gap = (12.0 * s).round() as i32;
    let total = back_w + gap + retry_w;
    let back_x = cx - total / 2;
    let retry_x = back_x + back_w + gap;

    draw_button(
        c,
        fonts,
        s,
        back_x,
        btn_y,
        back_w,
        btn_h,
        "Back",
        false,
        hovered == Some(HitTarget::ErrorBack),
    );
    hits.push(HitRect {
        target: HitTarget::ErrorBack,
        x: back_x,
        y: btn_y,
        w: back_w,
        h: btn_h,
    });

    draw_button(
        c,
        fonts,
        s,
        retry_x,
        btn_y,
        retry_w,
        btn_h,
        "Try Again",
        true,
        hovered == Some(HitTarget::ErrorRetry),
    );
    hits.push(HitRect {
        target: HitTarget::ErrorRetry,
        x: retry_x,
        y: btn_y,
        w: retry_w,
        h: btn_h,
    });
}

#[allow(clippy::too_many_arguments)]
fn draw_button(
    c: &mut Canvas,
    fonts: &Fonts,
    s: f32,
    x: i32,
    y: i32,
    w: i32,
    h: i32,
    label: &str,
    primary: bool,
    hovered: bool,
) {
    let bg = match (primary, hovered) {
        (true, false) => ACCENT,
        (true, true) => ACCENT_HOVER,
        (false, false) => SURFACE_GROUP,
        (false, true) => SURFACE_HOVER,
    };
    c.fill_rounded_rect(x as f32, y as f32, w as f32, h as f32, 9.0 * s, bg);
    if !primary {
        c.stroke_rounded_rect(
            x as f32,
            y as f32,
            w as f32,
            h as f32,
            9.0 * s,
            (1.0 * s).max(1.0),
            BORDER_SUBTLE,
        );
    }
    if primary {
        c.draw_text_semibold_centered(
            fonts.sans.as_ref(),
            13.5 * s,
            x + w / 2,
            y + h / 2,
            label,
            FG_PRIMARY,
        );
    } else {
        c.draw_text_centered(
            fonts.sans.as_ref(),
            13.5 * s,
            x + w / 2,
            y + h / 2,
            label,
            FG_PRIMARY,
        );
    }
}

fn wipe_string(mut s: String) {
    unsafe {
        for b in s.as_bytes_mut() {
            std::ptr::write_volatile(b, 0);
        }
    }
    s.clear();
}
