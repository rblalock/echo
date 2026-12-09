//! Discovers macOS peers via `tailscale status --json` (mirroring FoundMac+Tailscale.swift).

use anyhow::{Context, Result};
use serde::Deserialize;
use std::collections::HashMap;
use std::process::Command;

#[derive(Debug, Clone)]
pub struct TailscaleMac {
    pub name: String,
    pub host_name: String,
    pub dns_name: String,
    pub tailscale_ip: Option<String>,
    pub online: bool,
}

#[derive(Deserialize)]
struct Status {
    #[serde(rename = "Peer")]
    peers: Option<HashMap<String, Peer>>,
}

#[derive(Deserialize)]
struct Peer {
    #[serde(rename = "HostName")]
    host_name: Option<String>,
    #[serde(rename = "DNSName")]
    dns_name: Option<String>,
    #[serde(rename = "OS")]
    os: Option<String>,
    #[serde(rename = "Online")]
    online: Option<bool>,
    #[serde(rename = "TailscaleIPs")]
    tailscale_ips: Option<Vec<String>>,
}

pub fn discover_macs() -> Result<Vec<TailscaleMac>> {
    let output = Command::new("tailscale")
        .args(["status", "--json"])
        .output()
        .context("failed to run `tailscale status --json`")?;
    if !output.status.success() {
        anyhow::bail!(
            "`tailscale status --json` failed: {}",
            String::from_utf8_lossy(&output.stderr).trim()
        );
    }
    parse_status(&output.stdout)
}

pub fn parse_status(json: &[u8]) -> Result<Vec<TailscaleMac>> {
    let status: Status = serde_json::from_slice(json).context("parsing tailscale status json")?;
    let Some(peers) = status.peers else {
        return Ok(Vec::new());
    };

    let mut macs: Vec<TailscaleMac> = peers
        .into_values()
        .filter(|p| p.os.as_deref() == Some("macOS"))
        .filter_map(|p| {
            let dns = p.dns_name?.trim_end_matches('.').to_owned();
            if dns.is_empty() {
                return None;
            }
            let short = dns.split('.').next().unwrap_or(&dns).to_owned();
            let host_name = p.host_name.unwrap_or_else(|| short.clone());
            let ip = p
                .tailscale_ips
                .and_then(|ips| ips.into_iter().find(|ip| ip.contains('.')));
            Some(TailscaleMac {
                name: short,
                host_name,
                dns_name: dns,
                tailscale_ip: ip,
                online: p.online.unwrap_or(false),
            })
        })
        .collect();

    macs.sort_by(|a, b| (!a.online, a.name.to_lowercase()).cmp(&(!b.online, b.name.to_lowercase())));
    Ok(macs)
}

/// Resolves a user-provided target (short name, hostname, DNS name, or IP) against Tailscale peers.
pub fn resolve_target(target: &str) -> (String, String) {
    let norm = target.trim_end_matches('.').to_ascii_lowercase();
    if let Ok(macs) = discover_macs() {
        for m in macs {
            if m.name.to_ascii_lowercase() == norm
                || m.host_name.to_ascii_lowercase() == norm
                || m.dns_name.to_ascii_lowercase() == norm
                || m.tailscale_ip.as_deref() == Some(target)
            {
                // Prefer IPv4 Tailscale IP when available to skip DNS lookup latency,
                // while keeping dns_name as the stable identifier for display/pinning.
                let dial_addr = m.tailscale_ip.unwrap_or_else(|| m.dns_name.clone());
                return (dial_addr, m.dns_name);
            }
        }
    }
    (target.to_owned(), target.to_owned())
}
