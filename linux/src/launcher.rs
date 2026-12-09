//! Interactive Omarchy TUI launcher (`echo-linux` / `echo-linux launch`).
//!
//! Designed to run inside Omarchy's floating terminal (`xdg-terminal-exec --app-id=TUI.float`):
//! lets you pick a Mac on your tailnet, manage system-keyring unlock credentials, pair new Macs,
//! and then hands off cleanly to a detached native Wayland Echo window so the launcher terminal
//! closes automatically.

use crate::identity::{Identity, PairedStore, default_viewer_name};
use crate::keyring;
use crate::tailscale::{self, TailscaleMac};
use crate::unlock;
use anyhow::{Context, Result};
use std::fs::{self, OpenOptions};
use std::io::{self, BufRead, Write};
use std::os::unix::process::CommandExt;
use std::path::PathBuf;
use std::process::{Command, Stdio};

enum Action {
    Connect(TailscaleMac),
    SaveAuth(TailscaleMac),
    ClearAuth(TailscaleMac),
    Quit,
}

pub fn run_launcher() -> Result<()> {
    loop {
        let store = PairedStore::load()?;
        let macs = tailscale::discover_macs().unwrap_or_default();

        if macs.is_empty() {
            println!("No macOS peers found in `tailscale status --json`.");
            pause_before_exit();
            return Ok(());
        }

        let mut labels: Vec<String> = Vec::new();
        let mut choices: Vec<Action> = Vec::new();

        for m in &macs {
            let dot = if m.online { "●" } else { "○" };
            let paired = is_paired(&store, m);
            let saved_user = keyring::saved_username(&m.dns_name);

            let mut tags = Vec::new();
            tags.push(if m.online { "online" } else { "offline" }.to_owned());
            tags.push(if paired { "paired" } else { "new" }.to_owned());
            if let Some(u) = saved_user {
                tags.push(format!("login saved ({u})"));
            }

            labels.push(format!("{dot}  {:<22}  {}", m.name, tags.join(" · ")));
            choices.push(Action::Connect(m.clone()));
        }

        labels.push("────────────────────────────────────────────────".to_owned());
        choices.push(Action::Quit);

        for m in &macs {
            let label = if keyring::saved_username(&m.dns_name).is_some() {
                format!("🔑  Update saved login for {}", m.name)
            } else {
                format!("🔑  Save unlock login for {} (keyring)", m.name)
            };
            labels.push(label);
            choices.push(Action::SaveAuth(m.clone()));
        }

        for m in &macs {
            if keyring::saved_username(&m.dns_name).is_some() {
                labels.push(format!("✕   Clear saved login for {}", m.name));
                choices.push(Action::ClearAuth(m.clone()));
            }
        }

        labels.push("    Quit".to_owned());
        choices.push(Action::Quit);

        let Some(idx) = pick_item("Echo — Choose a Mac on your tailnet", &labels)? else {
            return Ok(());
        };

        match choices.remove(idx) {
            Action::Quit => return Ok(()),
            Action::SaveAuth(m) => {
                println!("\nSaving macOS unlock login for {} in system keyring...", m.name);
                let existing = keyring::saved_username(&m.dns_name);
                match unlock::prompt_credentials(&m.name, existing.as_deref()) {
                    Ok((user, mut pass)) => {
                        let res = keyring::store(&m.dns_name, &user, &pass);
                        wipe_string(&mut pass);
                        match res {
                            Ok(()) => println!("✓ Saved unlock login for {} ({user}) in system keyring.", m.name),
                            Err(e) => println!("✗ Failed to save in keyring: {e:#}"),
                        }
                    }
                    Err(e) => println!("Cancelled: {e:#}"),
                }
                std::thread::sleep(std::time::Duration::from_millis(800));
            }
            Action::ClearAuth(m) => {
                match keyring::clear(&m.dns_name) {
                    Ok(()) => println!("✓ Cleared saved login for {}.", m.name),
                    Err(e) => println!("✗ Failed to clear keyring entry: {e:#}"),
                }
                std::thread::sleep(std::time::Duration::from_millis(700));
            }
            Action::Connect(m) => {
                return launch_mac(&store, &m);
            }
        }
    }
}

fn launch_mac(store: &PairedStore, mac: &TailscaleMac) -> Result<()> {
    let paired = is_paired(store, mac);
    let has_keyring = keyring::saved_username(&mac.dns_name).is_some();

    // If not paired yet, run ONLY the 6-digit pairing handshake in this terminal, then hand off
    // to a detached native Echo window so this floating terminal closes immediately afterward!
    if !paired {
        println!(
            "\n{} is not paired yet — starting interactive pairing...\n",
            mac.name
        );
        let exe = std::env::current_exe().context("locating echo-linux binary")?;
        let status = Command::new(exe)
            .args(["connect", &mac.name, "--pair-only"])
            .status()?;
        if !status.success() {
            pause_before_exit();
            return Ok(());
        }
        println!("✓ Paired! Launching Echo...");
        spawn_detached_connect(&mac.name, has_keyring)?;
        return Ok(());
    }

    // Paired Mac: check quickly if it is locked AND lacks saved keyring credentials.
    // If locked without saved credentials, prompt right here in the floating terminal and offer to save!
    if !has_keyring {
        let viewer_name = default_viewer_name();
        if let Ok(identity) = Identity::load_or_create(&viewer_name)
            && let Some(pinned) = store
                .key_for_address(&mac.dns_name)
                .or_else(|| mac.tailscale_ip.as_deref().and_then(|ip| store.key_for_address(ip)))
        {
            let dial_addr = mac.tailscale_ip.as_deref().unwrap_or(&mac.dns_name);
            let rt = tokio::runtime::Builder::new_current_thread()
                .enable_all()
                .build()?;
            let probe = rt.block_on(crate::probe_echo_lock_state(
                dial_addr,
                &identity,
                pinned,
                &viewer_name,
            ));
            match probe {
                crate::LockProbe::Locked(link) => {
                    link.connection.close(0u32.into(), b"launcher probe");
                    println!("\n{} is currently locked.", mac.name);
                    if prompt_yes_no("Unlock it via Apple Screen Sharing? [Y/n]: ", true) {
                        let (user, mut pass) = unlock::prompt_credentials(&mac.name, None)?;
                        if keyring::is_available()
                            && prompt_yes_no(
                                &format!("Save login for {} in system keyring for next time? [Y/n]: ", mac.name),
                                true,
                            )
                        {
                            keyring::store(&mac.dns_name, &user, &pass)?;
                            wipe_string(&mut pass);
                            println!("✓ Saved in system keyring. Launching Echo...");
                            spawn_detached_connect(&mac.name, true)?;
                            return Ok(());
                        }
                        // User chose not to save in keyring: run in foreground so we don't pass password via argv.
                        drop(pass);
                        return run_foreground_connect(&mac.name, true);
                    }
                }
                crate::LockProbe::Unreachable => {
                    println!(
                        "\nEcho isn't reachable on {} yet (Mac may be at LoginWindow).",
                        mac.name
                    );
                    if prompt_yes_no("Unlock/log in via Apple Screen Sharing? [Y/n]: ", true) {
                        let (user, mut pass) = unlock::prompt_credentials(&mac.name, None)?;
                        if keyring::is_available()
                            && prompt_yes_no(
                                &format!("Save login for {} in system keyring for next time? [Y/n]: ", mac.name),
                                true,
                            )
                        {
                            keyring::store(&mac.dns_name, &user, &pass)?;
                            wipe_string(&mut pass);
                            println!("✓ Saved in system keyring. Launching Echo...");
                            spawn_detached_connect(&mac.name, true)?;
                            return Ok(());
                        }
                        drop(pass);
                        return run_foreground_connect(&mac.name, true);
                    }
                }
                crate::LockProbe::Unlocked => {}
            }
        }
    }

    println!("Launching Echo for {}...", mac.name);
    spawn_detached_connect(&mac.name, has_keyring)?;
    Ok(())
}

fn spawn_detached_connect(target: &str, with_unlock: bool) -> Result<()> {
    let exe = std::env::current_exe().context("locating echo-linux binary")?;
    let log_path = state_log_path()?;
    let log_file = OpenOptions::new()
        .create(true)
        .append(true)
        .open(&log_path)
        .with_context(|| format!("opening log file {}", log_path.display()))?;
    let log_err = log_file.try_clone()?;

    let mut cmd = Command::new(exe);
    cmd.arg("connect").arg(target);
    if with_unlock {
        cmd.arg("--unlock");
    }
    cmd.stdin(Stdio::null())
        .stdout(Stdio::from(log_file))
        .stderr(Stdio::from(log_err));

    // Start in its own session so closing Omarchy's floating launcher terminal never SIGHUPs Echo.
    unsafe {
        cmd.pre_exec(|| {
            libc::setsid();
            Ok(())
        });
    }

    cmd.spawn().context("spawning detached echo-linux viewer")?;
    Ok(())
}

fn run_foreground_connect(target: &str, with_unlock: bool) -> Result<()> {
    let exe = std::env::current_exe().context("locating echo-linux binary")?;
    let mut cmd = Command::new(exe);
    cmd.arg("connect").arg(target);
    if with_unlock {
        cmd.arg("--unlock");
    }
    let status = cmd.status()?;
    if !status.success() {
        pause_before_exit();
    }
    Ok(())
}

fn pick_item(header: &str, items: &[String]) -> Result<Option<usize>> {
    // Prefer Omarchy's built-in `gum choose` for a crisp themed picker.
    if Command::new("gum")
        .arg("--version")
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok()
    {
        let mut child = Command::new("gum")
            .args([
                "choose",
                "--header",
                header,
                "--height",
                "16",
                "--cursor",
                "❯ ",
            ])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .context("running gum choose")?;

        if let Some(mut stdin) = child.stdin.take() {
            for item in items {
                writeln!(stdin, "{item}")?;
            }
        }
        let out = child.wait_with_output()?;
        if !out.status.success() {
            return Ok(None);
        }
        let chosen = String::from_utf8_lossy(&out.stdout).trim_end_matches(['\r', '\n']).to_owned();
        return Ok(items.iter().position(|x| x == &chosen));
    }

    // Fallback plain numbered menu
    println!("\n{header}\n");
    for (i, item) in items.iter().enumerate() {
        println!("  {:>2}. {item}", i + 1);
    }
    print!("\nSelect [1-{}]: ", items.len());
    io::stdout().flush()?;
    let mut line = String::new();
    io::stdin().lock().read_line(&mut line)?;
    let trimmed = line.trim();
    if trimmed.is_empty() {
        return Ok(None);
    }
    let num: usize = trimmed.parse().unwrap_or(0);
    if num >= 1 && num <= items.len() {
        Ok(Some(num - 1))
    } else {
        Ok(None)
    }
}

fn is_paired(store: &PairedStore, m: &TailscaleMac) -> bool {
    store.key_for_address(&m.dns_name).is_some()
        || m.tailscale_ip
            .as_deref()
            .and_then(|ip| store.key_for_address(ip))
            .is_some()
}

pub fn prompt_yes_no(prompt: &str, default_yes: bool) -> bool {
    print!("{prompt}");
    let _ = io::stdout().flush();
    let mut line = String::new();
    if io::stdin().lock().read_line(&mut line).is_err() {
        return false;
    }
    let t = line.trim().to_ascii_lowercase();
    if t.is_empty() {
        default_yes
    } else {
        t == "y" || t == "yes"
    }
}

fn pause_before_exit() {
    print!("\nPress Enter to close...");
    let _ = io::stdout().flush();
    let mut line = String::new();
    let _ = io::stdin().lock().read_line(&mut line);
}

fn state_log_path() -> Result<PathBuf> {
    let base = if let Ok(xdg) = std::env::var("XDG_STATE_HOME")
        && !xdg.is_empty()
    {
        PathBuf::from(xdg)
    } else if let Ok(home) = std::env::var("HOME") {
        PathBuf::from(home).join(".local/state")
    } else {
        PathBuf::from("/tmp")
    };
    let dir = base.join("echo");
    fs::create_dir_all(&dir)?;
    Ok(dir.join("echo.log"))
}

fn wipe_string(s: &mut String) {
    unsafe {
        for b in s.as_bytes_mut() {
            std::ptr::write_volatile(b, 0);
        }
    }
    s.clear();
}
