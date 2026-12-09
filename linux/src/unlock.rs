//! One-shot macOS Lock Screen / LoginWindow unlocker over Apple Screen Sharing (RFB 3.8 + ARD type 30).
//!
//! Connects to port 5900 using Apple Remote Desktop Diffie-Hellman + AES-128-ECB authentication,
//! wakes the lock screen, types the password + Return, and immediately disconnects so Echo can
//! take over with low-latency HEVC 4:4:4 over QUIC.
//!
//! Passwords are read from the TTY with echo disabled, never logged, never stored on disk, and
//! wiped from memory before returning.

use aes::Aes128;
#[allow(deprecated)]
use aes::cipher::{BlockEncrypt, KeyInit, generic_array::GenericArray};
use anyhow::{Context, Result, bail};
use md5::{Digest as Md5Digest, Md5};
use num_bigint::BigUint;
use rand::RngCore;
use std::io::{self, BufRead, Write};
use std::net::{SocketAddr, ToSocketAddrs};
use std::os::unix::io::AsRawFd;
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;
use tracing::info;

const VNC_PORT: u16 = 5900;
const RFB_CLIENT_VERSION: &[u8; 12] = b"RFB 003.008\n";
const SEC_APPLE_ARD: u8 = 30;
const KEYSYM_SHIFT_L: u32 = 0xFFE1;
const KEYSYM_RETURN: u32 = 0xFF0D;

/// Prompts for macOS username (defaulting to `$USER` or `default_user`) and password with TTY echo disabled.
pub fn prompt_credentials(mac_label: &str, default_user: Option<&str>) -> Result<(String, String)> {
    let fallback_user = default_user
        .map(ToOwned::to_owned)
        .or_else(|| std::env::var("USER").ok())
        .unwrap_or_default();

    let username = if let Some(u) = default_user {
        u.to_owned()
    } else {
        print!("macOS username for {mac_label} [{fallback_user}]: ");
        io::stdout().flush()?;
        let mut line = String::new();
        io::stdin().lock().read_line(&mut line)?;
        let trimmed = line.trim();
        if trimmed.is_empty() {
            fallback_user
        } else {
            trimmed.to_owned()
        }
    };

    if username.is_empty() {
        bail!("macOS username cannot be empty");
    }

    let password = read_password_hidden(&format!("macOS password for {username}@{mac_label}: "))?;
    if password.is_empty() {
        bail!("macOS password cannot be empty");
    }

    Ok((username, password))
}

fn read_password_hidden(prompt: &str) -> Result<String> {
    print!("{prompt}");
    io::stdout().flush()?;

    let stdin = io::stdin();
    let fd = stdin.as_raw_fd();

    let mut orig: libc::termios = unsafe { std::mem::zeroed() };
    let is_tty = unsafe { libc::tcgetattr(fd, &mut orig) } == 0;
    if is_tty {
        let mut noecho = orig;
        noecho.c_lflag &= !libc::ECHO;
        unsafe { libc::tcsetattr(fd, libc::TCSANOW, &noecho) };
    }

    let mut line = String::new();
    let res = stdin.lock().read_line(&mut line);

    if is_tty {
        unsafe { libc::tcsetattr(fd, libc::TCSANOW, &orig) };
        println!();
    }

    res.context("reading password")?;
    while line.ends_with('\n') || line.ends_with('\r') {
        line.pop();
    }
    Ok(line)
}

/// Connects to Apple Screen Sharing (`host:5900`), authenticates with ARD (security type 30),
/// wakes the screen, types `password` + Return, waits briefly, and closes the VNC session.
pub async fn unlock_via_ard(dial_host: &str, username: &str, mut password: String) -> Result<()> {
    let result = unlock_inner(dial_host, username, &password).await;
    // Wipe password bytes from heap memory regardless of outcome.
    unsafe {
        for b in password.as_bytes_mut() {
            std::ptr::write_volatile(b, 0);
        }
    }
    password.clear();
    result
}

async fn unlock_inner(dial_host: &str, username: &str, password: &str) -> Result<()> {
    let addr = resolve_vnc_addr(dial_host)?;
    info!("Connecting to Apple Screen Sharing at {addr} to unlock...");

    let mut stream = tokio::time::timeout(Duration::from_secs(6), TcpStream::connect(addr))
        .await
        .with_context(|| {
            format!(
                "timed out connecting to {addr} (is Screen Sharing or Remote Management enabled in macOS System Settings -> General -> Sharing?)"
            )
        })?
        .with_context(|| format!("failed to connect to Apple Screen Sharing at {addr}"))?;
    let _ = stream.set_nodelay(true);

    // 1. RFB protocol version handshake
    let mut server_ver = [0u8; 12];
    stream
        .read_exact(&mut server_ver)
        .await
        .context("reading RFB server version")?;
    if !server_ver.starts_with(b"RFB ") {
        bail!("peer at {addr} is not an RFB/VNC server");
    }
    stream
        .write_all(RFB_CLIENT_VERSION)
        .await
        .context("sending RFB client version")?;

    // 2. Security types negotiation — select Apple Remote Desktop (30)
    let count = stream
        .read_u8()
        .await
        .context("reading RFB security type count")?;
    if count == 0 {
        let reason = read_rfb_string(&mut stream).await.unwrap_or_default();
        bail!("Apple Screen Sharing refused connection: {reason}");
    }
    let mut types = vec![0u8; count as usize];
    stream
        .read_exact(&mut types)
        .await
        .context("reading RFB security types")?;

    if !types.contains(&SEC_APPLE_ARD) {
        bail!(
            "Mac Screen Sharing did not offer Apple Remote Desktop auth (type 30); offered types: {types:?}"
        );
    }
    stream
        .write_all(&[SEC_APPLE_ARD])
        .await
        .context("selecting Apple ARD security type")?;

    // 3. Apple ARD Diffie-Hellman + AES-128-ECB credential exchange
    let generator = stream.read_u16().await.context("reading ARD generator")?;
    let key_len = stream.read_u16().await.context("reading ARD key length")? as usize;
    if key_len == 0 || key_len > 1024 {
        bail!("unexpected ARD DH key length {key_len}");
    }
    let mut prime_bytes = vec![0u8; key_len];
    let mut server_pub_bytes = vec![0u8; key_len];
    stream
        .read_exact(&mut prime_bytes)
        .await
        .context("reading ARD prime")?;
    stream
        .read_exact(&mut server_pub_bytes)
        .await
        .context("reading ARD server public key")?;

    let (ciphertext, client_pub) =
        build_ard_response(generator, &prime_bytes, &server_pub_bytes, username, password)?;

    let mut auth_payload = Vec::with_capacity(ciphertext.len() + client_pub.len());
    auth_payload.extend_from_slice(&ciphertext);
    auth_payload.extend_from_slice(&client_pub);
    stream
        .write_all(&auth_payload)
        .await
        .context("sending ARD authentication payload")?;

    // 4. SecurityResult
    let sec_result = stream
        .read_u32()
        .await
        .context("reading ARD SecurityResult")?;
    if sec_result != 0 {
        let reason = read_rfb_string(&mut stream).await.unwrap_or_default();
        if reason.is_empty() {
            bail!("Apple Screen Sharing authentication failed (check macOS username/password)");
        }
        bail!("Apple Screen Sharing authentication failed: {reason}");
    }

    // 5. ClientInit (shared = 1) + ServerInit
    stream.write_all(&[1u8]).await.context("sending ClientInit")?;
    let width = stream.read_u16().await.context("reading ServerInit width")?;
    let height = stream
        .read_u16()
        .await
        .context("reading ServerInit height")?;
    let mut pixel_format = [0u8; 16];
    stream
        .read_exact(&mut pixel_format)
        .await
        .context("reading ServerInit pixel format")?;
    let _desktop_name = read_rfb_string(&mut stream).await.unwrap_or_default();

    info!(
        "Authenticated to Apple Screen Sharing ({width}x{height}); waking and unlocking lock screen..."
    );

    // 6. Wake display gently with a pointer move + Shift tap (never inserts characters).
    send_rfb_pointer(&mut stream, width / 2, height / 2).await?;
    send_rfb_key(&mut stream, KEYSYM_SHIFT_L, true).await?;
    tokio::time::sleep(Duration::from_millis(20)).await;
    send_rfb_key(&mut stream, KEYSYM_SHIFT_L, false).await?;
    tokio::time::sleep(Duration::from_millis(600)).await;

    // 7. Type password characters + Return into the Lock Screen / LoginWindow.
    for ch in password.chars() {
        let keysym = char_to_keysym(ch);
        let needs_shift = needs_shift_for_char(ch);
        if needs_shift {
            send_rfb_key(&mut stream, KEYSYM_SHIFT_L, true).await?;
            tokio::time::sleep(Duration::from_millis(8)).await;
        }
        send_rfb_key(&mut stream, keysym, true).await?;
        tokio::time::sleep(Duration::from_millis(12)).await;
        send_rfb_key(&mut stream, keysym, false).await?;
        if needs_shift {
            tokio::time::sleep(Duration::from_millis(8)).await;
            send_rfb_key(&mut stream, KEYSYM_SHIFT_L, false).await?;
        }
        tokio::time::sleep(Duration::from_millis(15)).await;
    }

    tokio::time::sleep(Duration::from_millis(40)).await;
    send_rfb_key(&mut stream, KEYSYM_RETURN, true).await?;
    tokio::time::sleep(Duration::from_millis(20)).await;
    send_rfb_key(&mut stream, KEYSYM_RETURN, false).await?;
    stream.flush().await?;

    // Give macOS a moment to unlock before closing VNC.
    tokio::time::sleep(Duration::from_millis(1500)).await;
    let _ = stream.shutdown().await;
    info!("Unlock sequence sent and Apple Screen Sharing disconnected.");
    Ok(())
}

fn build_ard_response(
    generator: u16,
    prime_bytes: &[u8],
    server_pub_bytes: &[u8],
    username: &str,
    password: &str,
) -> Result<([u8; 128], Vec<u8>)> {
    let key_len = prime_bytes.len();
    let prime = BigUint::from_bytes_be(prime_bytes);
    let server_pub = BigUint::from_bytes_be(server_pub_bytes);
    let g = BigUint::from(generator);

    let mut priv_bytes = vec![0u8; key_len];
    rand::thread_rng().fill_bytes(&mut priv_bytes);
    let priv_key = BigUint::from_bytes_be(&priv_bytes);

    let client_pub = pad_be(&g.modpow(&priv_key, &prime), key_len);
    let shared = pad_be(&server_pub.modpow(&priv_key, &prime), key_len);

    let aes_key = Md5::digest(&shared);

    let mut plain = [0u8; 128];
    rand::thread_rng().fill_bytes(&mut plain);

    let u_bytes = username.as_bytes();
    let u_len = u_bytes.len().min(63);
    plain[..u_len].copy_from_slice(&u_bytes[..u_len]);
    plain[u_len] = 0;

    let p_bytes = password.as_bytes();
    let p_len = p_bytes.len().min(63);
    plain[64..64 + p_len].copy_from_slice(&p_bytes[..p_len]);
    plain[64 + p_len] = 0;

    #[allow(deprecated)]
    let cipher = Aes128::new(GenericArray::from_slice(&aes_key));
    let mut encrypted = plain;
    for chunk in encrypted.chunks_exact_mut(16) {
        #[allow(deprecated)]
        cipher.encrypt_block(GenericArray::from_mut_slice(chunk));
    }

    // Wipe plaintext credential block on stack.
    for b in &mut plain {
        unsafe { std::ptr::write_volatile(b, 0) };
    }

    Ok((encrypted, client_pub))
}

fn pad_be(n: &BigUint, len: usize) -> Vec<u8> {
    let raw = n.to_bytes_be();
    if raw.len() >= len {
        raw[raw.len() - len..].to_vec()
    } else {
        let mut out = vec![0u8; len];
        out[len - raw.len()..].copy_from_slice(&raw);
        out
    }
}

fn char_to_keysym(ch: char) -> u32 {
    let cp = ch as u32;
    if (0x20..=0x7E).contains(&cp) {
        cp
    } else {
        0x0100_0000 | cp
    }
}

fn needs_shift_for_char(ch: char) -> bool {
    ch.is_ascii_uppercase() || matches!(ch, '~' | '!' | '@' | '#' | '$' | '%' | '^' | '&' | '*' | '(' | ')' | '_' | '+' | '{' | '}' | '|' | ':' | '"' | '<' | '>' | '?')
}

async fn send_rfb_key(stream: &mut TcpStream, keysym: u32, down: bool) -> Result<()> {
    let mut msg = [0u8; 8];
    msg[0] = 4; // RFB KeyEvent
    msg[1] = u8::from(down);
    msg[4..8].copy_from_slice(&keysym.to_be_bytes());
    stream.write_all(&msg).await.context("sending RFB KeyEvent")
}

async fn send_rfb_pointer(stream: &mut TcpStream, x: u16, y: u16) -> Result<()> {
    let mut msg = [0u8; 6];
    msg[0] = 5; // RFB PointerEvent
    msg[1] = 0; // no buttons
    msg[2..4].copy_from_slice(&x.to_be_bytes());
    msg[4..6].copy_from_slice(&y.to_be_bytes());
    stream
        .write_all(&msg)
        .await
        .context("sending RFB PointerEvent")
}

async fn read_rfb_string(stream: &mut TcpStream) -> Result<String> {
    let len = stream.read_u32().await? as usize;
    if len > 4096 {
        bail!("RFB string too long ({len})");
    }
    let mut buf = vec![0u8; len];
    if len > 0 {
        stream.read_exact(&mut buf).await?;
    }
    Ok(String::from_utf8_lossy(&buf).into_owned())
}

fn resolve_vnc_addr(host: &str) -> Result<SocketAddr> {
    if let Ok(ip) = host.parse::<std::net::IpAddr>() {
        return Ok(SocketAddr::new(ip, VNC_PORT));
    }
    let mut addrs: Vec<SocketAddr> = (host, VNC_PORT)
        .to_socket_addrs()
        .with_context(|| format!("resolving {host}:{VNC_PORT}"))?
        .collect();
    addrs.sort_by_key(|a| if a.is_ipv4() { 0 } else { 1 });
    addrs
        .into_iter()
        .next()
        .with_context(|| format!("no addresses resolved for {host}:{VNC_PORT}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pad_be_preserves_exact_width() {
        let n = BigUint::from(0x1234u32);
        assert_eq!(pad_be(&n, 4), vec![0x00, 0x00, 0x12, 0x34]);
        assert_eq!(pad_be(&n, 2), vec![0x12, 0x34]);
    }

    #[test]
    fn ard_response_produces_128_byte_ciphertext_and_key_len_pub() {
        let prime = vec![0xFF; 128];
        let server_pub = vec![0x02; 128];
        let (ct, pub_key) = build_ard_response(2, &prime, &server_pub, "alice", "secret").unwrap();
        assert_eq!(ct.len(), 128);
        assert_eq!(pub_key.len(), 128);
    }
}
