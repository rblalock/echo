//! Secure macOS unlock credential storage backed by the Linux system keyring
//! (`org.freedesktop.secrets` / GNOME Keyring via `secret-tool`).
//!
//! Passwords are passed strictly over stdin to `secret-tool`, never via command-line arguments,
//! never written to plain-text files, and never logged.

use anyhow::{Context, Result, bail};
use std::io::Write;
use std::process::{Command, Stdio};

const SERVICE: &str = "echo-linux";

fn norm_account(account: &str) -> String {
    account.trim().trim_end_matches('.').to_ascii_lowercase()
}

pub fn is_available() -> bool {
    Command::new("secret-tool")
        .arg("--version")
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok()
}

/// Stores `(username, password)` for `account` in the system keyring.
pub fn store(account: &str, username: &str, password: &str) -> Result<()> {
    let acct = norm_account(account);
    let label = format!("Echo Mac Unlock ({acct})");

    let mut child = Command::new("secret-tool")
        .args([
            "store",
            "--label",
            &label,
            "service",
            SERVICE,
            "account",
            &acct,
            "username",
            username,
        ])
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .spawn()
        .context("failed to run `secret-tool` (install libsecret to persist unlock credentials)")?;

    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(password.as_bytes())
            .context("writing password to secret-tool stdin")?;
    }

    let out = child.wait_with_output()?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        bail!("secret-tool store failed: {}", err.trim());
    }
    Ok(())
}

/// Returns the saved macOS username for `account` without reading the secret password.
pub fn saved_username(account: &str) -> Option<String> {
    let acct = norm_account(account);
    let out = Command::new("secret-tool")
        .args(["search", "service", SERVICE, "account", &acct])
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    // `secret-tool search` writes attributes to stderr on some versions and stdout on others.
    let combined = format!(
        "{}\n{}",
        String::from_utf8_lossy(&out.stdout),
        String::from_utf8_lossy(&out.stderr)
    );
    parse_username_from_search(&combined)
}

/// Looks up `(username, password)` from the system keyring for `account`.
pub fn lookup(account: &str) -> Option<(String, String)> {
    let username = saved_username(account)?;
    let acct = norm_account(account);
    let out = Command::new("secret-tool")
        .args(["lookup", "service", SERVICE, "account", &acct])
        .stderr(Stdio::null())
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let mut password = String::from_utf8(out.stdout).ok()?;
    while password.ends_with('\n') || password.ends_with('\r') {
        password.pop();
    }
    if password.is_empty() {
        return None;
    }
    Some((username, password))
}

/// Deletes saved credentials for `account` from the system keyring.
pub fn clear(account: &str) -> Result<()> {
    let acct = norm_account(account);
    let out = Command::new("secret-tool")
        .args(["clear", "service", SERVICE, "account", &acct])
        .output()
        .context("failed to run `secret-tool clear`")?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        bail!("secret-tool clear failed: {}", err.trim());
    }
    Ok(())
}

fn parse_username_from_search(output: &str) -> Option<String> {
    for line in output.lines() {
        let trimmed = line.trim();
        if let Some(rest) = trimmed.strip_prefix("attribute.username")
            && let Some(val) = rest.trim_start().strip_prefix('=')
        {
            let user = val.trim();
            if !user.is_empty() {
                return Some(user.to_owned());
            }
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_username_attribute_from_secret_tool_search() {
        let sample = r#"
[/org/freedesktop/secrets/collection/login/42]
label = Echo Mac Unlock (mac-mini.example.ts.net)
secret = <hidden>
attribute.account = mac-mini.example.ts.net
attribute.service = echo-linux
attribute.username = alice
"#;
        assert_eq!(
            parse_username_from_search(sample).as_deref(),
            Some("alice")
        );
    }
}
