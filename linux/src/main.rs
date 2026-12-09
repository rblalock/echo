mod canvas;
mod clipboard;
mod decode;
mod files;
mod gui_launcher;
mod identity;
mod inhibit;
mod keymap;
mod keyring;
mod launcher;
mod overlay;
mod render;
mod session;
mod tailscale;
mod transport;
mod unlock;
mod wire;

use crate::gui_launcher::{LauncherController, LauncherEvent};
use crate::identity::{Identity, PairedStore, default_viewer_name};
use crate::inhibit::ShortcutInhibitor;
use crate::keymap::{
    CmdKeyMode, is_cmd_v, macos_keycode_for_modifier_bit, resolve_key, to_echo_modifiers,
};
use crate::overlay::{OverlayAction, OverlayView, TopOverlay};
use crate::render::{Renderer, ScaleMode};
use crate::session::{FrameSlot, SessionCommand, StatusInfo, UiEvent, spawn_session};
use crate::transport::EchoLink;
use crate::unlock::UnlockHold;
use crate::wire::{InputMessage, ScrollMomentum, ScrollPhase, modifiers, pointer_buttons};

pub(crate) enum AppEvent {
    Launcher(LauncherEvent),
    Ui(UiEvent),
}
use anyhow::{Context, Result};
use clap::{Parser, Subcommand, ValueEnum};
use std::io::{self, Write};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::sync::mpsc;
use tracing::{info, warn};
use winit::application::ApplicationHandler;
use winit::dpi::LogicalSize;
use winit::event::{ElementState, KeyEvent, MouseButton, MouseScrollDelta, WindowEvent};
use winit::event_loop::{ActiveEventLoop, ControlFlow, EventLoop};
use winit::keyboard::{ModifiersState, PhysicalKey};
use winit::platform::wayland::WindowAttributesExtWayland;
use winit::window::{CursorIcon, Fullscreen, Window, WindowAttributes, WindowId};

#[derive(Parser)]
#[command(
    name = "echo-linux",
    about = "Native Linux viewer for Echo — low-latency 4:4:4 Mac screen sharing over Tailscale/QUIC"
)]
struct Cli {
    #[command(subcommand)]
    command: Option<Commands>,
}

#[derive(Clone, Copy, ValueEnum)]
enum CmdArg {
    /// Map Alt -> macOS Command (recommended on Hyprland/Omarchy so Cmd shortcuts don't collide with Super)
    Alt,
    /// Map Super -> macOS Command (1:1 physical Mac layout)
    Super,
}

impl From<CmdArg> for CmdKeyMode {
    fn from(v: CmdArg) -> Self {
        match v {
            CmdArg::Alt => CmdKeyMode::Alt,
            CmdArg::Super => CmdKeyMode::Super,
        }
    }
}

#[derive(Subcommand)]
enum Commands {
    /// Open Echo's native Wayland launcher window (default when run with no args)
    Launch {
        /// Use the terminal TUI picker instead of the native Echo GUI window
        #[arg(long)]
        tui: bool,
    },
    /// List macOS peers on your tailnet and show pairing + saved keyring unlock status
    List,
    /// Connect to a Mac by Tailscale short name, DNS name, or IP (pairs automatically if new)
    Connect {
        /// Target Mac name, DNS name, or IP address
        target: String,
        /// Which Linux key acts as macOS Command (default: super when Wayland shortcut grab is on)
        #[arg(long, value_enum, default_value = "super")]
        cmd_key: CmdArg,
        /// Start without grabbing Wayland/Hyprland compositor shortcuts
        #[arg(long)]
        no_grab: bool,
        /// If the Mac is locked (or at LoginWindow), unlock it over Apple Screen Sharing (VNC/ARD) first
        #[arg(long)]
        unlock: bool,
        /// macOS username for --unlock (defaults to saved keyring user, $USER, or interactive prompt)
        #[arg(long)]
        user: Option<String>,
        /// Ignore saved keyring credentials and prompt interactively
        #[arg(long)]
        no_keyring: bool,
        /// Display name shown to the Mac during pairing/session (defaults to system hostname)
        #[arg(long)]
        name: Option<String>,
        /// Auto-confirm pairing code locally (you still must click Allow on the Mac)
        #[arg(long)]
        yes: bool,
        /// Stop right after pairing succeeds without opening the viewer window
        #[arg(long, hide = true)]
        pair_only: bool,
    },
    /// Unlock a locked Mac via Apple Screen Sharing (VNC/ARD port 5900), then open Echo
    Unlock {
        /// Target Mac name, DNS name, or IP address
        target: String,
        /// macOS username (defaults to saved keyring user, $USER, or interactive prompt)
        #[arg(long)]
        user: Option<String>,
        /// Ignore saved keyring credentials and prompt interactively
        #[arg(long)]
        no_keyring: bool,
        /// Only unlock the Mac; do not open the Echo viewer window afterward
        #[arg(long)]
        no_connect: bool,
        /// Skip the Echo lock-state check and force sending the unlock sequence over VNC/ARD
        #[arg(long)]
        force: bool,
        /// Which Linux key acts as macOS Command when opening Echo
        #[arg(long, value_enum, default_value = "super")]
        cmd_key: CmdArg,
        /// Start Echo without grabbing Wayland/Hyprland compositor shortcuts
        #[arg(long)]
        no_grab: bool,
        /// Display name shown to the Mac during pairing/session (defaults to system hostname)
        #[arg(long)]
        name: Option<String>,
        /// Auto-confirm pairing code locally
        #[arg(long)]
        yes: bool,
    },
    /// Manage saved macOS unlock credentials in the Linux system keyring (GNOME Keyring / Secret Service)
    Auth {
        #[command(subcommand)]
        action: AuthCommands,
    },
    /// Forget a previously paired Mac locally
    Forget {
        /// Mac name, address, or key hash prefix
        target: String,
    },
    /// Show this Linux machine's Echo identity key hash and data directory
    Identity,
}

#[derive(Subcommand)]
enum AuthCommands {
    /// Save macOS unlock username + password in your system keyring for a Mac
    Set {
        /// Target Mac name, DNS name, or IP address
        target: String,
        /// macOS username (defaults to interactive prompt with $USER)
        #[arg(long)]
        user: Option<String>,
    },
    /// Remove saved unlock credentials from your system keyring for a Mac
    Clear {
        /// Target Mac name, DNS name, or IP address
        target: String,
    },
}

fn main() -> Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("info")),
        )
        .init();

    let cli = Cli::parse();

    match cli.command.unwrap_or(Commands::Launch { tui: false }) {
        Commands::Launch { tui: true } => launcher::run_launcher(),
        Commands::Launch { tui: false } => cmd_launch_gui(),
        Commands::List => cmd_list(),
        Commands::Identity => cmd_identity(),
        Commands::Forget { target } => cmd_forget(&target),
        Commands::Auth { action } => cmd_auth(action),
        Commands::Connect {
            target,
            cmd_key,
            no_grab,
            unlock,
            user,
            no_keyring,
            name,
            yes,
            pair_only,
        } => {
            if unlock {
                cmd_unlock(
                    &target,
                    user.as_deref(),
                    !no_keyring,
                    true,
                    false,
                    cmd_key.into(),
                    !no_grab,
                    name,
                    yes,
                )
            } else {
                cmd_connect(&target, cmd_key.into(), !no_grab, name, yes, false, pair_only, None)
            }
        }
        Commands::Unlock {
            target,
            user,
            no_keyring,
            no_connect,
            force,
            cmd_key,
            no_grab,
            name,
            yes,
        } => cmd_unlock(
            &target,
            user.as_deref(),
            !no_keyring,
            !no_connect,
            force,
            cmd_key.into(),
            !no_grab,
            name,
            yes,
        ),
    }
}

fn cmd_identity() -> Result<()> {
    let viewer_name = default_viewer_name();
    let id = Identity::load_or_create(&viewer_name)?;
    let dir = identity::data_dir()?;
    println!("Viewer name: {viewer_name}");
    println!("Key hash:    {}", id.key_hash.to_hex());
    println!("Data dir:    {}", dir.display());
    Ok(())
}

fn cmd_launch_gui() -> Result<()> {
    let rt = tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .build()
        .context("creating tokio runtime")?;

    let event_loop = EventLoop::<AppEvent>::with_user_event().build()?;
    event_loop.set_control_flow(ControlFlow::Wait);
    let proxy = event_loop.create_proxy();

    let launcher_ctrl = LauncherController::new(rt.handle().clone(), proxy.clone());
    let mut app = ViewerApp {
        rt_handle: rt.handle().clone(),
        launcher: Some(launcher_ctrl),
        pending_link: None,
        unlock_hold: None,
        mac_name: String::new(),
        cmd_mode: CmdKeyMode::Super,
        grab_enabled: true,
        inhibitor: None,
        renderer: None,
        window: None,
        rctrl_tap_candidate: false,
        frame_slot: Arc::new(FrameSlot::default()),
        proxy,
        cmd_tx: None,
        modifiers: ModifiersState::empty(),
        remote_modifiers: 0,
        cursor_pos: (0.0, 0.0),
        buttons_mask: 0,
        last_click: None,
        click_count: 1,
        focused: true,
        last_status: None,
        last_title_update: Instant::now() - Duration::from_secs(10),
        overlay: TopOverlay::new(),
        scale_mode: ScaleMode::Fit,
        show_detailed_stats: false,
        clip_flash: None,
        pointer_in_overlay: false,
    };

    event_loop.run_app(&mut app)?;
    app.unlock_hold = None;
    Ok(())
}

fn cmd_auth(action: AuthCommands) -> Result<()> {
    match action {
        AuthCommands::Set { target, user } => {
            let (_dial, stable) = tailscale::resolve_target(&target);
            let existing = user
                .or_else(|| keyring::saved_username(&stable));
            let (username, mut password) = unlock::prompt_credentials(&stable, existing.as_deref())?;
            let res = keyring::store(&stable, &username, &password);
            unsafe {
                for b in password.as_bytes_mut() {
                    std::ptr::write_volatile(b, 0);
                }
            }
            password.clear();
            res?;
            println!("Saved unlock login for {stable} ({username}) in system keyring.");
            Ok(())
        }
        AuthCommands::Clear { target } => {
            let (_dial, stable) = tailscale::resolve_target(&target);
            keyring::clear(&stable)?;
            println!("Cleared saved unlock login for {stable} from system keyring.");
            Ok(())
        }
    }
}

fn cmd_list() -> Result<()> {
    let store = PairedStore::load()?;
    let macs = tailscale::discover_macs()?;
    if macs.is_empty() {
        println!("No macOS peers found in `tailscale status --json`.");
        return Ok(());
    }
    println!(
        "{:<22} {:<8} {:<8} {:<16} {}",
        "NAME", "STATUS", "PAIRED", "UNLOCK LOGIN", "ADDRESS"
    );
    for m in macs {
        let status = if m.online { "online" } else { "offline" };
        let paired = if store.key_for_address(&m.dns_name).is_some()
            || m.tailscale_ip
                .as_deref()
                .and_then(|ip| store.key_for_address(ip))
                .is_some()
        {
            "yes"
        } else {
            "no"
        };
        let login = keyring::saved_username(&m.dns_name)
            .map(|u| format!("saved ({u})"))
            .unwrap_or_else(|| "—".to_owned());
        let addr = m.tailscale_ip.as_deref().unwrap_or(&m.dns_name);
        println!(
            "{:<22} {:<8} {:<8} {:<16} {}",
            m.name, status, paired, login, addr
        );
    }
    Ok(())
}

fn cmd_forget(target: &str) -> Result<()> {
    let mut store = PairedStore::load()?;
    let removed = store.forget(target)?;
    println!("Forgot {removed} paired Mac(s) matching '{target}'.");
    Ok(())
}

pub(crate) enum LockProbe {
    Unlocked,
    Locked(EchoLink),
    Unreachable,
}

pub(crate) async fn probe_echo_lock_state(
    dial_addr: &str,
    identity: &Identity,
    pinned_key: crate::identity::KeyHash,
    viewer_name: &str,
) -> LockProbe {
    let Ok(mut link) =
        EchoLink::dial(dial_addr, identity, Some(pinned_key), Duration::from_secs(3)).await
    else {
        return LockProbe::Unreachable;
    };
    let admit_res = link
        .admit(viewer_name, true, |_, _| async { false })
        .await;
    if admit_res.is_err() {
        link.connection.close(0u32.into(), b"probe");
        return LockProbe::Unreachable;
    }

    // Echo's HostSession immediately sends Notice::Locked on connect if the Mac is locked;
    // when unlocked, it sends Displays and no Notice::Locked.
    let deadline = tokio::time::Instant::now() + Duration::from_millis(700);
    let mut locked = false;
    loop {
        let now = tokio::time::Instant::now();
        if now >= deadline {
            break;
        }
        match tokio::time::timeout(
            deadline - now,
            transport::recv_control(&mut link.control_rx, wire::Lane::Control.max_body_len()),
        )
        .await
        {
            Ok(Ok(wire::ControlMessage::Notice(wire::Notice::Locked))) => {
                locked = true;
                break;
            }
            Ok(Ok(_)) => continue,
            _ => break,
        }
    }
    if locked {
        // Keep the Echo link open so we receive Notice::Unlocked live the instant macOS unlocks!
        LockProbe::Locked(link)
    } else {
        link.connection.close(0u32.into(), b"probe done");
        LockProbe::Unlocked
    }
}

#[allow(clippy::too_many_arguments)]
fn cmd_unlock(
    target: &str,
    user: Option<&str>,
    use_keyring: bool,
    then_connect: bool,
    force: bool,
    cmd_mode: CmdKeyMode,
    grab_shortcuts: bool,
    name_override: Option<String>,
    auto_yes: bool,
) -> Result<()> {
    let viewer_name = name_override.clone().unwrap_or_else(default_viewer_name);
    let identity = Identity::load_or_create(&viewer_name)?;
    let store = PairedStore::load()?;
    let (dial_addr, stable_addr) = tailscale::resolve_target(target);
    let pinned_key = store
        .key_for_address(&stable_addr)
        .or_else(|| store.key_for_address(&dial_addr))
        .or_else(|| store.key_for_address(target));

    let rt = tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .build()
        .context("creating tokio runtime")?;

    let mut need_unlock = true;
    let mut wait_for_echo_startup = false;
    let mut watch_link: Option<EchoLink> = None;

    if !force && let Some(key) = pinned_key {
        info!("Checking whether {stable_addr} is locked before touching VNC...");
        match rt.block_on(probe_echo_lock_state(&dial_addr, &identity, key, &viewer_name)) {
            LockProbe::Unlocked => {
                info!("{stable_addr} is already unlocked — skipping VNC unlock.");
                need_unlock = false;
            }
            LockProbe::Locked(link) => {
                info!("{stable_addr} is locked — proceeding with Apple Screen Sharing (ARD) unlock.");
                watch_link = Some(link);
            }
            LockProbe::Unreachable => {
                info!(
                    "Echo is not reachable on {stable_addr}:7678 (Mac may be at LoginWindow) — proceeding with Apple Screen Sharing (ARD) unlock."
                );
                wait_for_echo_startup = true;
            }
        }
    }

    let mut unlock_hold: Option<(tokio::runtime::Runtime, unlock::UnlockHold)> = None;

    if need_unlock {
        let mut from_keyring = false;
        let (username, password) = if use_keyring
            && let Some((saved_user, saved_pass)) = keyring::lookup(&stable_addr)
        {
            info!("Using saved unlock login for {stable_addr} ({saved_user}) from system keyring.");
            from_keyring = true;
            let chosen_user = user.map(ToOwned::to_owned).unwrap_or(saved_user);
            (chosen_user, saved_pass)
        } else {
            unlock::prompt_credentials(&stable_addr, user)?
        };

        // Keep a copy only if we may offer to save interactively right after a successful unlock.
        let save_candidate = if !from_keyring && use_keyring && keyring::is_available() {
            Some((username.clone(), password.clone()))
        } else {
            None
        };

        let (unlocked, hold) = rt.block_on(async {
            if let Some(mut link) = watch_link.take() {
                let sig = unlock::UnlockSignal::default();
                let sig_bg = sig.clone();
                let conn = link.connection.clone();
                let watcher = tokio::spawn(async move {
                    while let Ok(msg) = transport::recv_control(
                        &mut link.control_rx,
                        wire::Lane::Control.max_body_len(),
                    )
                    .await
                    {
                        if matches!(msg, wire::ControlMessage::Notice(wire::Notice::Unlocked)) {
                            info!("Echo confirmed Mac is now UNLOCKED!");
                            sig_bg.mark_unlocked();
                            break;
                        }
                    }
                });
                let res =
                    unlock::unlock_via_ard(&dial_addr, &username, password, Some(sig), then_connect)
                        .await;
                watcher.abort();
                conn.close(0u32.into(), b"unlock done");
                res
            } else {
                unlock::unlock_via_ard(&dial_addr, &username, password, None, then_connect).await
            }
        })?;

        if let Some((u, mut p)) = save_candidate {
            if unlocked
                && launcher::prompt_yes_no(
                    &format!("Save unlock login for {stable_addr} in system keyring? [Y/n]: "),
                    true,
                )
            {
                if let Err(e) = keyring::store(&stable_addr, &u, &p) {
                    warn!("Could not save unlock login to keyring: {e:#}");
                } else {
                    info!("Saved unlock login for {stable_addr} in system keyring.");
                }
            }
            unsafe {
                for b in p.as_bytes_mut() {
                    std::ptr::write_volatile(b, 0);
                }
            }
            p.clear();
        }

        if !unlocked {
            warn!(
                "{stable_addr} still reported Locked after VNC unlock attempt (display may need a click into the password box or a slightly longer wake)."
            );
        }
        if let Some(h) = hold {
            unlock_hold = Some((rt, h));
        }
    }

    if then_connect {
        cmd_connect(
            target,
            cmd_mode,
            grab_shortcuts,
            name_override,
            auto_yes,
            wait_for_echo_startup,
            false,
            unlock_hold,
        )
    } else {
        Ok(())
    }
}

#[allow(clippy::too_many_arguments)]
fn cmd_connect(
    target: &str,
    cmd_mode: CmdKeyMode,
    grab_shortcuts: bool,
    name_override: Option<String>,
    auto_yes: bool,
    retry_for_startup: bool,
    pair_only: bool,
    unlock_hold: Option<(tokio::runtime::Runtime, unlock::UnlockHold)>,
) -> Result<()> {
    let viewer_name = name_override.unwrap_or_else(default_viewer_name);
    let identity = Identity::load_or_create(&viewer_name)?;
    let mut store = PairedStore::load()?;

    let (dial_addr, stable_addr) = tailscale::resolve_target(target);
    let pinned_key = store
        .key_for_address(&stable_addr)
        .or_else(|| store.key_for_address(&dial_addr))
        .or_else(|| store.key_for_address(target));

    info!(
        "Connecting to {} (dial={}:7678, pinned={})",
        stable_addr,
        dial_addr,
        pinned_key.is_some()
    );

    let rt = tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .build()
        .context("creating tokio runtime")?;

    let (link, mac_name) = rt.block_on(async {
        let mut link = if retry_for_startup {
            let mut last_err = None;
            let mut connected = None;
            for attempt in 1..=15 {
                match EchoLink::dial(&dial_addr, &identity, pinned_key, Duration::from_secs(3)).await {
                    Ok(l) => {
                        connected = Some(l);
                        break;
                    }
                    Err(e) => {
                        last_err = Some(e);
                        info!("Waiting for Echo to start on {stable_addr} (attempt {attempt}/15)...");
                        tokio::time::sleep(Duration::from_secs(1)).await;
                    }
                }
            }
            match connected {
                Some(l) => l,
                None => return Err(last_err.unwrap()),
            }
        } else {
            EchoLink::dial(&dial_addr, &identity, pinned_key, Duration::from_secs(6)).await?
        };
        let knows_mac = store.contains_key(link.peer_key);

        let mac_name = link
            .admit(&viewer_name, knows_mac, |mac_name, code| async move {
                let grouped = format!("{} {}", &code[..3], &code[3..]);
                println!("\n=== Pair with {mac_name} ===");
                println!("Code:  {grouped}");
                println!("Confirm this code matches on {mac_name} and click Allow there.");
                if auto_yes {
                    println!("(--yes set: confirmed locally, waiting for {mac_name}...)");
                    return true;
                }
                tokio::task::spawn_blocking(move || {
                    print!("Does the code match? [Y/n]: ");
                    let _ = io::stdout().flush();
                    let mut line = String::new();
                    if io::stdin().read_line(&mut line).is_err() {
                        return false;
                    }
                    let trimmed = line.trim().to_ascii_lowercase();
                    trimmed.is_empty() || trimmed == "y" || trimmed == "yes"
                })
                .await
                .unwrap_or(false)
            })
            .await?;

        store.remember(mac_name.clone(), stable_addr.clone(), link.peer_key)?;
        Ok::<_, anyhow::Error>((link, mac_name))
    })?;

    if pair_only {
        link.connection.close(0u32.into(), b"paired");
        info!("Paired with '{mac_name}'!");
        return Ok(());
    }

    info!(
        "Admitted to '{mac_name}'! Starting viewer window (Command key = {:?})...",
        cmd_mode
    );

    let event_loop = EventLoop::<AppEvent>::with_user_event().build()?;
    event_loop.set_control_flow(ControlFlow::Wait);
    let proxy = event_loop.create_proxy();

    let mut app = ViewerApp {
        rt_handle: rt.handle().clone(),
        launcher: None,
        pending_link: Some(link),
        unlock_hold: None,
        mac_name,
        cmd_mode,
        grab_enabled: grab_shortcuts,
        inhibitor: None,
        renderer: None,
        window: None,
        rctrl_tap_candidate: false,
        frame_slot: Arc::new(FrameSlot::default()),
        proxy,
        cmd_tx: None,
        modifiers: ModifiersState::empty(),
        remote_modifiers: 0,
        cursor_pos: (0.0, 0.0),
        buttons_mask: 0,
        last_click: None,
        click_count: 1,
        focused: true,
        last_status: None,
        last_title_update: Instant::now() - Duration::from_secs(10),
        overlay: TopOverlay::new(),
        scale_mode: ScaleMode::Fit,
        show_detailed_stats: false,
        clip_flash: None,
        pointer_in_overlay: false,
    };

    event_loop.run_app(&mut app)?;
    // Explicitly drop the VNC unlock hold on exit (letting macOS re-lock if it was locked).
    app.unlock_hold = None;
    drop(unlock_hold);
    Ok(())
}

struct ViewerApp {
    rt_handle: tokio::runtime::Handle,
    launcher: Option<LauncherController>,
    pending_link: Option<EchoLink>,
    unlock_hold: Option<UnlockHold>,
    mac_name: String,
    cmd_mode: CmdKeyMode,
    grab_enabled: bool,
    // Drop Wayland-bound resources (inhibitor, GPU surface) strictly before `window` and `EventLoop`.
    inhibitor: Option<ShortcutInhibitor>,
    renderer: Option<Renderer>,
    window: Option<Arc<Window>>,
    rctrl_tap_candidate: bool,
    frame_slot: Arc<FrameSlot>,
    proxy: winit::event_loop::EventLoopProxy<AppEvent>,
    cmd_tx: Option<mpsc::UnboundedSender<SessionCommand>>,
    modifiers: ModifiersState,
    remote_modifiers: u8,
    cursor_pos: (f64, f64),
    buttons_mask: u8,
    last_click: Option<(Instant, u8, (f64, f64))>,
    click_count: u8,
    focused: bool,
    last_status: Option<StatusInfo>,
    last_title_update: Instant,
    overlay: TopOverlay,
    scale_mode: ScaleMode,
    show_detailed_stats: bool,
    clip_flash: Option<(String, Instant)>,
    pointer_in_overlay: bool,
}

impl ViewerApp {
    /// Tears down all Wayland-bound objects (shortcut inhibitor, wgpu surface, window) while
    /// `EventLoop`'s `wl_display` is still alive, preventing Wayland use-after-free on exit.
    fn teardown_wayland(&mut self) {
        self.inhibitor = None;
        self.renderer = None;
        self.window = None;
    }

    fn send_current_viewport(&self) {
        if let Some(tx) = &self.cmd_tx {
            let (width, height) = match self.scale_mode {
                ScaleMode::Fit => self
                    .renderer
                    .as_ref()
                    .map(|r| r.surface_size())
                    .unwrap_or((1440, 900)),
                // 0x0 asks EchoHost's StreamSize for full native display pixels.
                ScaleMode::Native1to1 => (0, 0),
            };
            let _ = tx.send(SessionCommand::Resize { width, height });
        }
    }

    fn toggle_scale_mode(&mut self) {
        self.scale_mode = match self.scale_mode {
            ScaleMode::Fit => ScaleMode::Native1to1,
            ScaleMode::Native1to1 => ScaleMode::Fit,
        };
        if let Some(renderer) = &mut self.renderer {
            renderer.set_scale_mode(self.scale_mode);
        }
        self.send_current_viewport();
        self.overlay.flash_toast(Duration::from_millis(1800));
        self.sync_overlay_and_draw();
    }

    fn sync_overlay_and_draw(&mut self) {
        let Some(win) = &self.window else {
            return;
        };
        if self.clip_flash.as_ref().is_some_and(|(_, until)| Instant::now() >= *until) {
            self.clip_flash = None;
        }
        let scale = win.scale_factor();
        let is_fs = win.fullscreen().is_some();
        let grab_supported = self.inhibitor.is_some();
        let grab_active = self.inhibitor.as_ref().is_some_and(|i| i.is_active());
        let clip_msg = self.clip_flash.as_ref().map(|(s, _)| s.as_str());
        let view = OverlayView::from_state(
            &self.mac_name,
            self.last_status.as_ref(),
            grab_active,
            grab_supported,
            is_fs,
            self.scale_mode,
            self.cmd_mode,
            self.show_detailed_stats,
            clip_msg,
            scale,
        );
        if let Some(pill) = self.overlay.prepare_texture(&view)
            && let Some(renderer) = &mut self.renderer
        {
            renderer.upload_overlay(&pill);
        }
        if let Some(renderer) = &mut self.renderer {
            let (sw, _sh) = renderer.surface_size();
            let (px, py) = self.overlay.pill_origin(sw, scale);
            let (pw, ph) = self.overlay.pill_size();
            renderer.set_overlay_layout(px, py, pw, ph, self.overlay.eased_opacity());
            if let Err(e) = renderer.draw() {
                warn!("render error: {e:#}");
            }
        }
    }

    fn update_control_flow(&self, event_loop: &ActiveEventLoop) {
        let overlay_wake = self.overlay.next_wake();
        let clip_wake = self.clip_flash.as_ref().map(|(_, t)| *t);
        let next = match (overlay_wake, clip_wake) {
            (Some(a), Some(b)) => Some(a.min(b)),
            (Some(a), None) => Some(a),
            (None, Some(b)) => Some(b),
            (None, None) => None,
        };
        if let Some(wake) = next {
            event_loop.set_control_flow(ControlFlow::WaitUntil(wake));
        } else {
            event_loop.set_control_flow(ControlFlow::Wait);
        }
    }

    fn toggle_fullscreen(&mut self) {
        if let Some(win) = &self.window {
            if win.fullscreen().is_some() {
                win.set_fullscreen(None);
            } else {
                win.set_fullscreen(Some(Fullscreen::Borderless(None)));
            }
        }
        self.overlay.flash_toast(Duration::from_millis(1800));
        self.sync_overlay_and_draw();
    }

    fn toggle_cmd_key(&mut self) {
        self.cmd_mode = match self.cmd_mode {
            CmdKeyMode::Super => CmdKeyMode::Alt,
            CmdKeyMode::Alt => CmdKeyMode::Super,
        };
        self.send_input(InputMessage::LetGo);
        self.overlay.flash_toast(Duration::from_millis(1800));
        self.last_title_update = Instant::now() - Duration::from_secs(10);
        if let Some(status) = self.last_status.clone() {
            self.update_title(&status);
        }
        self.sync_overlay_and_draw();
    }

    fn sync_inhibitor(&mut self) {
        let want = self.grab_enabled && self.focused;
        if let Some(inh) = &mut self.inhibitor {
            inh.set_active(want);
        }
    }

    fn toggle_grab(&mut self) {
        self.grab_enabled = !self.grab_enabled;
        self.sync_inhibitor();
        if !self.grab_enabled {
            self.send_input(InputMessage::LetGo);
        }
        info!(
            "Wayland shortcut grab: {}",
            if self.grab_enabled { "ON (shortcuts -> Mac)" } else { "OFF (shortcuts -> Linux)" }
        );
        self.overlay.flash_toast(Duration::from_millis(2000));
        self.last_title_update = Instant::now() - Duration::from_secs(10);
        if let Some(status) = self.last_status.clone() {
            self.update_title(&status);
        }
        self.sync_overlay_and_draw();
    }
    fn normalized_pointer(&self) -> (u16, u16) {
        let Some(renderer) = &self.renderer else {
            return (0, 0);
        };
        let rect = renderer.picture_rect();
        if rect.width <= 0.0 || rect.height <= 0.0 {
            return (0, 0);
        }
        let fx = ((self.cursor_pos.0 - rect.x) / rect.width).clamp(0.0, 1.0);
        let fy = ((self.cursor_pos.1 - rect.y) / rect.height).clamp(0.0, 1.0);
        ((fx * 65535.0).round() as u16, (fy * 65535.0).round() as u16)
    }

    fn send_input(&mut self, msg: InputMessage) {
        match &msg {
            InputMessage::Key { modifiers, .. } => self.remote_modifiers = *modifiers,
            InputMessage::LetGo => self.remote_modifiers = 0,
            _ => {}
        }
        if let Some(tx) = &self.cmd_tx {
            let _ = tx.send(SessionCommand::Input(msg));
        }
    }

    /// Reconciles the Mac's held modifier state (`EchoHost`'s `InputState.modifiers`) with Linux's
    /// actual `ModifiersState`, so modifiers can never stick across XKB remaps (`altwin:swap_lalt_lwin`,
    /// `ctrl:nocaps`) or compositor-intercepted key releases.
    fn sync_remote_modifiers(&mut self, allow_press: bool) {
        let mut target = to_echo_modifiers(self.modifiers, self.cmd_mode);
        if self.rctrl_tap_candidate {
            target &= !modifiers::CONTROL;
        }
        let bits = [
            modifiers::COMMAND,
            modifiers::OPTION,
            modifiers::CONTROL,
            modifiers::SHIFT,
        ];
        // Always release modifiers that Linux says are no longer held.
        let released = self.remote_modifiers & !target;
        if released != 0 {
            for bit in bits {
                if released & bit != 0
                    && let Some(code) = macos_keycode_for_modifier_bit(bit)
                {
                    let next = self.remote_modifiers & !bit;
                    self.send_input(InputMessage::Key {
                        code,
                        down: false,
                        modifiers: next,
                        sent: 0,
                    });
                }
            }
        }
        if allow_press {
            let pressed = target & !self.remote_modifiers;
            if pressed != 0 {
                for bit in bits {
                    if pressed & bit != 0
                        && let Some(code) = macos_keycode_for_modifier_bit(bit)
                    {
                        let next = self.remote_modifiers | bit;
                        self.send_input(InputMessage::Key {
                            code,
                            down: true,
                            modifiers: next,
                            sent: 0,
                        });
                    }
                }
            }
        }
    }

    fn update_title(&mut self, info: &StatusInfo) {
        if self.last_title_update.elapsed() < Duration::from_millis(400) && info.notice.is_none() {
            return;
        }
        self.last_title_update = Instant::now();
        let Some(win) = &self.window else {
            return;
        };
        let cmd_hint = match self.cmd_mode {
            CmdKeyMode::Alt => "⌘=Alt",
            CmdKeyMode::Super => "⌘=Super",
        };
        let mut parts = vec![format!("Echo — {}", info.mac_name)];
        if let Some((w, h)) = info.display_size {
            parts.push(format!("{w}x{h}"));
        }
        if info.fps > 0.0 {
            parts.push(format!("{:.0} fps", info.fps));
        }
        if let Some(rtt) = info.rtt_ms {
            parts.push(format!("rtt {rtt:.1}ms"));
        }
        if let Some(dec) = info.decode_ms {
            parts.push(format!("dec {dec:.1}ms"));
        }
        parts.push(cmd_hint.to_owned());
        if let Some(inh) = &self.inhibitor {
            if inh.is_active() {
                parts.push("Keys→Mac (RightCtrl to release)".to_owned());
            } else {
                parts.push("Keys→Linux (RightCtrl to grab)".to_owned());
            }
        }
        if let Some(notice) = &info.notice {
            parts.push(format!("[{notice}]"));
        }
        win.set_title(&parts.join(" · "));
    }
}

impl ApplicationHandler<AppEvent> for ViewerApp {
    fn resumed(&mut self, event_loop: &ActiveEventLoop) {
        if self.window.is_some() {
            return;
        }
        let in_launcher = self.launcher.is_some();
        let (title, init_logical) = if in_launcher {
            ("Echo".to_owned(), LogicalSize::new(460.0, 440.0))
        } else {
            (
                format!("Echo — {} (connecting...)", self.mac_name),
                LogicalSize::new(1440.0, 900.0),
            )
        };
        let attrs = WindowAttributes::default()
            .with_title(title)
            .with_inner_size(init_logical)
            .with_name("echo-linux", "echo-linux");
        let window = match event_loop.create_window(attrs) {
            Ok(w) => Arc::new(w),
            Err(e) => {
                warn!("failed to create window: {e}");
                event_loop.exit();
                return;
            }
        };

        let mut renderer = match Renderer::new(window.clone()) {
            Ok(r) => r,
            Err(e) => {
                warn!("failed to initialize GPU renderer: {e:#}");
                event_loop.exit();
                return;
            }
        };

        let init_size = renderer.surface_size();
        if let Some(launcher) = &mut self.launcher {
            launcher.draw(&mut renderer, window.scale_factor());
            self.window = Some(window);
            self.renderer = Some(renderer);
            if let Some(l) = &self.launcher {
                l.update_control_flow(event_loop);
            }
            return;
        }

        self.inhibitor = ShortcutInhibitor::for_window(&window);
        if self.inhibitor.is_some() {
            self.sync_inhibitor();
            info!(
                "Wayland keyboard shortcut inhibitor ready (grab={}; tap Right Ctrl or Ctrl+Alt+Shift+G to toggle)",
                self.grab_enabled
            );
        }
        self.window = Some(window);
        self.renderer = Some(renderer);
        self.sync_overlay_and_draw();
        self.update_control_flow(event_loop);

        if let Some(link) = self.pending_link.take() {
            let tx = spawn_session(
                link,
                self.mac_name.clone(),
                init_size,
                self.frame_slot.clone(),
                self.proxy.clone(),
                &self.rt_handle,
            );
            self.cmd_tx = Some(tx);
        }
    }

    fn exiting(&mut self, _event_loop: &ActiveEventLoop) {
        if let Some(l) = &mut self.launcher {
            l.cancel_inflight();
        }
        if let Some(tx) = &self.cmd_tx {
            let _ = tx.send(SessionCommand::Disconnect);
        }
        self.teardown_wayland();
        self.unlock_hold = None;
    }

    fn about_to_wait(&mut self, event_loop: &ActiveEventLoop) {
        if let Some(launcher) = &mut self.launcher {
            if launcher.on_about_to_wait()
                && let (Some(r), Some(w)) = (&mut self.renderer, &self.window)
            {
                launcher.draw(r, w.scale_factor());
            }
            launcher.update_control_flow(event_loop);
            return;
        }
        let clip_expired = self
            .clip_flash
            .as_ref()
            .is_some_and(|(_, until)| Instant::now() >= *until);
        if clip_expired {
            self.clip_flash = None;
        }
        let anim_changed = self.overlay.is_animating() && self.overlay.tick();
        if anim_changed || clip_expired {
            self.sync_overlay_and_draw();
        }
        self.update_control_flow(event_loop);
    }

    fn user_event(&mut self, event_loop: &ActiveEventLoop, event: AppEvent) {
        match event {
            AppEvent::Launcher(lev) => {
                let connected = self.launcher.as_mut().and_then(|l| l.on_event(lev));
                if let Some(conn) = connected {
                    // Transition seamlessly from launcher -> live 4:4:4 Echo viewer in the SAME window!
                    self.launcher = None;
                    self.modifiers = ModifiersState::empty();
                    self.remote_modifiers = 0;
                    self.mac_name = conn.mac_name;
                    self.unlock_hold = conn.unlock_hold;
                    if let Some(win) = &self.window {
                        win.set_cursor(CursorIcon::Default);
                        win.set_title(&format!("Echo — {}", self.mac_name));
                        let _ = win.request_inner_size(LogicalSize::new(1440.0, 900.0));
                        self.inhibitor = ShortcutInhibitor::for_window(win);
                        self.sync_inhibitor();
                    }
                    let init_size = self
                        .renderer
                        .as_ref()
                        .map(|r| r.surface_size())
                        .unwrap_or((1440, 900));
                    let tx = spawn_session(
                        conn.link,
                        self.mac_name.clone(),
                        init_size,
                        self.frame_slot.clone(),
                        self.proxy.clone(),
                        &self.rt_handle,
                    );
                    self.cmd_tx = Some(tx);
                    self.overlay = TopOverlay::new();
                    self.sync_overlay_and_draw();
                    self.update_control_flow(event_loop);
                } else if let Some(launcher) = &mut self.launcher {
                    if let (Some(r), Some(w)) = (&mut self.renderer, &self.window) {
                        launcher.draw(r, w.scale_factor());
                    }
                    launcher.update_control_flow(event_loop);
                }
            }
            AppEvent::Ui(event) => {
                match event {
                    UiEvent::PictureReady => {
                        if let Some(pic) = self.frame_slot.take()
                            && let Some(renderer) = &mut self.renderer
                        {
                            renderer.upload_picture(&pic);
                            self.sync_overlay_and_draw();
                        }
                    }
                    UiEvent::StatusUpdate(info) => {
                        self.last_status = Some(info.clone());
                        self.update_title(&info);
                        if self.overlay.opacity() > 0.01 {
                            self.sync_overlay_and_draw();
                        }
                    }
                    UiEvent::ClipboardSynced(msg) => {
                        info!("{msg}");
                        self.clip_flash = Some((
                            "Clip Synced".to_owned(),
                            Instant::now() + Duration::from_millis(1400),
                        ));
                        if self.overlay.opacity() > 0.01 {
                            self.sync_overlay_and_draw();
                        }
                    }
                    UiEvent::Disconnected(reason) => {
                        info!("Disconnected: {reason}");
                        self.teardown_wayland();
                        event_loop.exit();
                    }
                }
                self.update_control_flow(event_loop);
            }
        }
    }

    fn window_event(
        &mut self,
        event_loop: &ActiveEventLoop,
        _id: WindowId,
        event: WindowEvent,
    ) {
        if let Some(launcher) = &mut self.launcher {
            match event {
                WindowEvent::CloseRequested => {
                    launcher.cancel_inflight();
                    self.teardown_wayland();
                    event_loop.exit();
                }
                WindowEvent::Resized(sz) => {
                    if sz.width > 0 && sz.height > 0 {
                        if let (Some(r), Some(w)) = (&mut self.renderer, &self.window) {
                            r.resize(sz.width, sz.height);
                            launcher.draw(r, w.scale_factor());
                        }
                    }
                }
                WindowEvent::RedrawRequested => {
                    if let (Some(r), Some(w)) = (&mut self.renderer, &self.window) {
                        launcher.draw(r, w.scale_factor());
                    }
                }
                other => {
                    let (redraw, exit) = if let Some(w) = &self.window {
                        launcher.on_window_event(&other, w)
                    } else {
                        (false, false)
                    };
                    if exit {
                        launcher.cancel_inflight();
                        self.teardown_wayland();
                        event_loop.exit();
                        return;
                    }
                    if redraw
                        && let (Some(r), Some(w)) = (&mut self.renderer, &self.window)
                    {
                        launcher.draw(r, w.scale_factor());
                    }
                    launcher.update_control_flow(event_loop);
                }
            }
            return;
        }
        match event {
            WindowEvent::CloseRequested => {
                if let Some(tx) = &self.cmd_tx {
                    let _ = tx.send(SessionCommand::Disconnect);
                }
                self.teardown_wayland();
                event_loop.exit();
            }
            WindowEvent::Resized(new_size) => {
                if new_size.width > 0 && new_size.height > 0 {
                    if let Some(renderer) = &mut self.renderer {
                        renderer.resize(new_size.width, new_size.height);
                    }
                    self.sync_overlay_and_draw();
                    if self.scale_mode == ScaleMode::Fit {
                        self.send_current_viewport();
                    }
                }
            }
            WindowEvent::RedrawRequested => {
                self.sync_overlay_and_draw();
            }
            WindowEvent::CursorLeft { .. } => {
                self.pointer_in_overlay = false;
                self.overlay.on_cursor_left();
                if let Some(win) = &self.window {
                    win.set_cursor(CursorIcon::Default);
                }
                self.update_control_flow(event_loop);
            }
            WindowEvent::Focused(focused) => {
                self.focused = focused;
                self.rctrl_tap_candidate = false;
                self.sync_inhibitor();
                if !focused {
                    // Release all held keys/buttons on Mac AND trigger Mac clipboard sync back to Linux!
                    self.buttons_mask = 0;
                    self.pointer_in_overlay = false;
                    self.overlay.on_cursor_left();
                    self.send_input(InputMessage::LetGo);
                }
                self.last_title_update = Instant::now() - Duration::from_secs(10);
                if let Some(status) = self.last_status.clone() {
                    self.update_title(&status);
                }
                self.sync_overlay_and_draw();
                self.update_control_flow(event_loop);
            }
            WindowEvent::ModifiersChanged(mods) => {
                self.modifiers = mods.state();
                self.sync_remote_modifiers(false);
            }
            WindowEvent::CursorMoved { position, .. } => {
                self.cursor_pos = (position.x, position.y);
                let (win_w, scale) = match (&self.renderer, &self.window) {
                    (Some(r), Some(w)) => (r.surface_size().0, w.scale_factor()),
                    _ => (0, 1.0),
                };
                let (in_pill, changed) =
                    self.overlay
                        .on_cursor_moved(position.x, position.y, win_w, scale);
                self.pointer_in_overlay = in_pill;
                if let Some(win) = &self.window {
                    let hit_btn = in_pill
                        && self
                            .overlay
                            .hit_test_click(position.x, position.y, win_w, scale)
                            .flatten()
                            .is_some();
                    win.set_cursor(if hit_btn {
                        CursorIcon::Pointer
                    } else {
                        CursorIcon::Default
                    });
                }
                let mut panned = false;
                if (!in_pill || self.buttons_mask != 0)
                    && let Some(renderer) = &mut self.renderer
                {
                    panned = renderer.update_pan_for_cursor(position.x, position.y);
                }
                if changed || panned {
                    self.sync_overlay_and_draw();
                    self.update_control_flow(event_loop);
                }
                // Don't forward mouse moves to the Mac while hovering the Echo control pill
                // (unless mid-drag from the Mac).
                if !in_pill || self.buttons_mask != 0 {
                    let (x, y) = self.normalized_pointer();
                    self.send_input(InputMessage::Pointer {
                        x,
                        y,
                        buttons: self.buttons_mask,
                        sent: 0,
                    });
                }
            }
            WindowEvent::MouseInput { state, button, .. } => {
                let down = state == ElementState::Pressed;
                if button == MouseButton::Left
                    && self.buttons_mask == 0
                    && let (Some(r), Some(w)) = (&self.renderer, &self.window)
                    && let Some(hit) = self.overlay.hit_test_click(
                        self.cursor_pos.0,
                        self.cursor_pos.1,
                        r.surface_size().0,
                        w.scale_factor(),
                    )
                {
                    if down && let Some(action) = hit {
                        match action {
                            OverlayAction::ToggleGrab => self.toggle_grab(),
                            OverlayAction::ToggleFullscreen => self.toggle_fullscreen(),
                            OverlayAction::ToggleScaleMode => self.toggle_scale_mode(),
                            OverlayAction::ToggleCmdKey => self.toggle_cmd_key(),
                            OverlayAction::ToggleStats => {
                                self.show_detailed_stats = !self.show_detailed_stats;
                                self.sync_overlay_and_draw();
                            }
                            OverlayAction::NextDisplay => {
                                if let Some(tx) = &self.cmd_tx {
                                    let _ = tx.send(SessionCommand::NextDisplay);
                                }
                                self.overlay.flash_toast(Duration::from_millis(1800));
                                self.sync_overlay_and_draw();
                            }
                            OverlayAction::SyncClipboard => {
                                if let Some(tx) = &self.cmd_tx {
                                    let _ = tx.send(SessionCommand::SyncClipboard);
                                }
                                self.overlay.flash_toast(Duration::from_millis(1500));
                                self.sync_overlay_and_draw();
                            }
                            OverlayAction::Close => {
                                if let Some(tx) = &self.cmd_tx {
                                    let _ = tx.send(SessionCommand::Disconnect);
                                }
                                self.teardown_wayland();
                                event_loop.exit();
                            }
                        }
                    }
                    self.update_control_flow(event_loop);
                    return;
                }
                let (btn_num, mask) = match button {
                    MouseButton::Left => (0u8, pointer_buttons::LEFT),
                    MouseButton::Right => (1u8, pointer_buttons::RIGHT),
                    MouseButton::Middle => (2u8, pointer_buttons::OTHER),
                    MouseButton::Back => (3u8, pointer_buttons::OTHER),
                    MouseButton::Forward => (4u8, pointer_buttons::OTHER),
                    MouseButton::Other(n) => ((n as u8).min(31), pointer_buttons::OTHER),
                };
                if down {
                    self.buttons_mask |= mask;
                    let now = Instant::now();
                    if let Some((prev_t, prev_btn, (px, py))) = self.last_click
                        && prev_btn == btn_num
                        && now.duration_since(prev_t) < Duration::from_millis(400)
                        && (self.cursor_pos.0 - px).hypot(self.cursor_pos.1 - py) < 8.0
                    {
                        self.click_count = self.click_count.saturating_add(1).min(3);
                    } else {
                        self.click_count = 1;
                    }
                    self.last_click = Some((now, btn_num, self.cursor_pos));
                } else {
                    self.buttons_mask &= !mask;
                }
                self.sync_remote_modifiers(true);
                let (x, y) = self.normalized_pointer();
                self.send_input(InputMessage::Click {
                    button: btn_num,
                    down,
                    count: self.click_count.max(1),
                    x,
                    y,
                    sent: 0,
                });
            }
            WindowEvent::MouseWheel { delta, .. } => {
                if self.pointer_in_overlay {
                    return;
                }
                self.sync_remote_modifiers(true);
                let (dx, dy, lines) = match delta {
                    MouseScrollDelta::LineDelta(x, y) => {
                        ((x * 100.0).round() as i32, (y * 100.0).round() as i32, true)
                    }
                    MouseScrollDelta::PixelDelta(p) => (
                        (p.x * 100.0).round() as i32,
                        (p.y * 100.0).round() as i32,
                        false,
                    ),
                };
                self.send_input(InputMessage::Scroll {
                    dx,
                    dy,
                    lines,
                    phase: ScrollPhase::None,
                    momentum: ScrollMomentum::None,
                    sent: 0,
                });
            }
            WindowEvent::KeyboardInput {
                event:
                    KeyEvent {
                        physical_key: PhysicalKey::Code(code),
                        logical_key,
                        location,
                        state,
                        repeat,
                        ..
                    },
                ..
            } => {
                use winit::keyboard::KeyCode;
                let down = state == ElementState::Pressed;

                // Instant grab toggle #1: tapping Right Ctrl alone (never sends stray Ctrl to Mac).
                if code == KeyCode::ControlRight {
                    if down {
                        if !repeat {
                            self.rctrl_tap_candidate = true;
                        }
                    } else if self.rctrl_tap_candidate {
                        self.rctrl_tap_candidate = false;
                        self.toggle_grab();
                    }
                    return;
                } else if down {
                    self.rctrl_tap_candidate = false;
                }

                // Instant grab toggle #2: Ctrl + Alt + Shift + G (for keyboards without Right Ctrl).
                if down
                    && !repeat
                    && code == KeyCode::KeyG
                    && self.modifiers.control_key()
                    && self.modifiers.alt_key()
                    && self.modifiers.shift_key()
                {
                    self.toggle_grab();
                    return;
                }

                if let Some((mac_code, mod_bit)) =
                    resolve_key(code, &logical_key, location, self.cmd_mode)
                {
                    let mut echo_mods = to_echo_modifiers(self.modifiers, self.cmd_mode);
                    if let Some(bit) = mod_bit {
                        if down {
                            echo_mods |= bit;
                        } else {
                            echo_mods &= !bit;
                        }
                    }

                    // Push local Linux Wayland clipboard to Mac right before ⌘V so paste is seamless!
                    if down
                        && is_cmd_v(mac_code, echo_mods)
                        && let Some(text) = clipboard::read_text()
                    {
                        self.send_input(InputMessage::Clipboard(text));
                    }

                    self.send_input(InputMessage::Key {
                        code: mac_code,
                        down,
                        modifiers: echo_mods,
                        sent: 0,
                    });
                }
            }
            WindowEvent::DroppedFile(path) => {
                let (x, y) = self.normalized_pointer();
                if let Some(tx) = &self.cmd_tx {
                    let _ = tx.send(SessionCommand::DropFile { path, x, y });
                }
            }
            _ => {}
        }
    }
}
