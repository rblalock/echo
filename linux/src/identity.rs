//! P-256 device identity, X.509 self-signed certificate (matching Echo's SelfSignedCertificate.swift),
//! pairing code derivation, and persistent paired-Mac store under XDG data dir.

use anyhow::{Context, Result, bail};
use p256::ecdsa::{DerSignature, SigningKey, signature::Signer};
use p256::pkcs8::{DecodePrivateKey, EncodePrivateKey};
use rand::rngs::OsRng;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use x509_parser::prelude::{FromDer, X509Certificate};

/// SHA-256 of an uncompressed X9.63 P-256 public key (0x04 || X || Y).
#[derive(Clone, Copy, PartialEq, Eq, Hash)]
pub struct KeyHash(pub [u8; 32]);

impl KeyHash {
    pub fn from_x963_point(point: &[u8]) -> Self {
        let mut h = Sha256::new();
        h.update(point);
        let digest = h.finalize();
        let mut out = [0u8; 32];
        out.copy_from_slice(&digest);
        Self(out)
    }

    pub fn from_x509_der(cert_der: &[u8]) -> Result<Self> {
        let (_, cert) = X509Certificate::from_der(cert_der)
            .map_err(|e| anyhow::anyhow!("invalid X.509 certificate: {e}"))?;
        let spki = cert.public_key();
        let raw = &spki.subject_public_key.data;
        if raw.len() != 65 || raw[0] != 0x04 {
            bail!(
                "peer certificate does not contain an uncompressed P-256 public key (len={})",
                raw.len()
            );
        }
        Ok(Self::from_x963_point(raw))
    }

    pub fn to_hex(&self) -> String {
        let mut s = String::with_capacity(64);
        for b in self.0 {
            use std::fmt::Write;
            let _ = write!(&mut s, "{b:02x}");
        }
        s
    }

    pub fn from_hex(hex: &str) -> Result<Self> {
        if hex.len() != 64 {
            bail!("invalid key hash length {}", hex.len());
        }
        let mut out = [0u8; 32];
        for i in 0..32 {
            out[i] = u8::from_str_radix(&hex[i * 2..i * 2 + 2], 16)
                .with_context(|| format!("invalid hex byte at {i}"))?;
        }
        Ok(Self(out))
    }
}

impl std::fmt::Debug for KeyHash {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "KeyHash({})", &self.to_hex()[..12])
    }
}

/// Derives the 6-digit pairing code identically to `Sources/EchoLink/Trust/PairingCode.swift`.
pub fn pairing_code(
    host: KeyHash,
    viewer: KeyHash,
    host_value: &[u8; 32],
    viewer_value: &[u8; 32],
) -> String {
    let mut h = Sha256::new();
    h.update(b"echo pairing v1");
    h.update(host.0);
    h.update(viewer.0);
    h.update(host_value);
    h.update(viewer_value);
    let digest = h.finalize();
    let number = u32::from_be_bytes([digest[0], digest[1], digest[2], digest[3]]);
    format!("{:06}", number % 1_000_000)
}

pub fn pairing_commitment(value: &[u8; 32]) -> [u8; 32] {
    let digest = Sha256::digest(value);
    let mut out = [0u8; 32];
    out.copy_from_slice(&digest);
    out
}

pub struct Identity {
    pub key_hash: KeyHash,
    pub cert_der: Vec<u8>,
    pub key_pkcs8_der: Vec<u8>,
}

pub fn data_dir() -> Result<PathBuf> {
    let base = if let Ok(xdg) = std::env::var("XDG_DATA_HOME")
        && !xdg.is_empty()
    {
        PathBuf::from(xdg)
    } else if let Ok(home) = std::env::var("HOME") {
        PathBuf::from(home).join(".local/share")
    } else {
        bail!("neither XDG_DATA_HOME nor HOME is set");
    };
    let dir = base.join("echo");
    fs::create_dir_all(&dir)?;
    Ok(dir)
}

pub fn default_viewer_name() -> String {
    if let Ok(name) = fs::read_to_string("/etc/hostname") {
        let trimmed = name.trim();
        if !trimmed.is_empty() {
            return trimmed.to_owned();
        }
    }
    "Linux".to_owned()
}

impl Identity {
    /// Loads existing P-256 key from `$XDG_DATA_HOME/echo/identity.p8` or creates one with `0600` perms.
    pub fn load_or_create(common_name: &str) -> Result<Self> {
        let dir = data_dir()?;
        let key_path = dir.join("identity.p8");

        let signing_key = if key_path.exists() {
            let der = fs::read(&key_path)
                .with_context(|| format!("reading identity key {}", key_path.display()))?;
            SigningKey::from_pkcs8_der(&der).context("parsing stored PKCS#8 P-256 key")?
        } else {
            let key = SigningKey::random(&mut OsRng);
            let der = key
                .to_pkcs8_der()
                .context("encoding PKCS#8 P-256 key")?;
            write_private_file(&key_path, der.as_bytes())?;
            key
        };

        Self::from_signing_key(&signing_key, common_name)
    }

    pub fn from_signing_key(signing_key: &SigningKey, common_name: &str) -> Result<Self> {
        let verifying = signing_key.verifying_key();
        let point = verifying.to_encoded_point(false);
        let point_bytes = point.as_bytes();
        let key_hash = KeyHash::from_x963_point(point_bytes);
        let cert_der = build_self_signed_cert(signing_key, point_bytes, key_hash, common_name);
        let key_pkcs8_der = signing_key
            .to_pkcs8_der()
            .context("encoding PKCS#8 P-256 key")?
            .as_bytes()
            .to_vec();

        Ok(Self {
            key_hash,
            cert_der,
            key_pkcs8_der,
        })
    }
}

fn write_private_file(path: &Path, data: &[u8]) -> Result<()> {
    fs::write(path, data)?;
    fs::set_permissions(path, fs::Permissions::from_mode(0o600))?;
    Ok(())
}

/// Port of `Sources/EchoLink/Identity/SelfSignedCertificate.swift` + `DER.swift`.
/// Produces the exact X.509 v3 P-256 self-signed cert shape Apple Security.framework expects.
fn build_self_signed_cert(
    signing_key: &SigningKey,
    uncompressed_point: &[u8],
    hash: KeyHash,
    common_name: &str,
) -> Vec<u8> {
    let ecdsa_with_sha256: &[u64] = &[1, 2, 840, 10_045, 4, 3, 2];
    let ec_public_key: &[u64] = &[1, 2, 840, 10_045, 2, 1];
    let prime256v1: &[u64] = &[1, 2, 840, 10_045, 3, 1, 7];
    let oid_cn: &[u64] = &[2, 5, 4, 3];

    let algorithm = der_sequence(&[der_oid(ecdsa_with_sha256)]);
    let subject = der_sequence(&[der_set(&[der_sequence(&[
        der_oid(oid_cn),
        der_utf8_string(common_name),
    ])])]);

    let mut serial = hash.0[..16].to_vec();
    serial[0] &= 0x7F;

    let tbs = der_sequence(&[
        der_explicit(0, &der_integer(&[2])), // v3
        der_integer(&serial),
        algorithm.clone(),
        subject.clone(),
        der_sequence(&[
            der_utc_time("250101000000Z"),
            der_generalized_time("99991231235959Z"),
        ]),
        subject,
        der_sequence(&[
            der_sequence(&[der_oid(ec_public_key), der_oid(prime256v1)]),
            der_bit_string(uncompressed_point),
        ]),
    ]);

    let sig: DerSignature = signing_key.sign(&tbs);
    der_sequence(&[tbs, algorithm, der_bit_string(sig.as_bytes())])
}

fn der_element(tag: u8, content: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(1 + 5 + content.len());
    out.push(tag);
    let len = content.len();
    if len < 0x80 {
        out.push(len as u8);
    } else {
        let mut bytes = Vec::new();
        let mut rest = len;
        while rest > 0 {
            bytes.push((rest & 0xFF) as u8);
            rest >>= 8;
        }
        bytes.reverse();
        out.push(0x80 | (bytes.len() as u8));
        out.extend_from_slice(&bytes);
    }
    out.extend_from_slice(content);
    out
}

fn der_sequence(items: &[Vec<u8>]) -> Vec<u8> {
    let total: usize = items.iter().map(Vec::len).sum();
    let mut content = Vec::with_capacity(total);
    for item in items {
        content.extend_from_slice(item);
    }
    der_element(0x30, &content)
}

fn der_set(items: &[Vec<u8>]) -> Vec<u8> {
    let total: usize = items.iter().map(Vec::len).sum();
    let mut content = Vec::with_capacity(total);
    for item in items {
        content.extend_from_slice(item);
    }
    der_element(0x31, &content)
}

fn der_explicit(number: u8, content: &[u8]) -> Vec<u8> {
    der_element(0xA0 | number, content)
}

fn der_integer(bytes: &[u8]) -> Vec<u8> {
    let stripped = match bytes.iter().position(|&b| b != 0) {
        Some(idx) => &bytes[idx..],
        None => &[],
    };
    let mut val = Vec::with_capacity(stripped.len() + 1);
    if stripped.is_empty() || (stripped[0] & 0x80 != 0) {
        val.push(0);
    }
    val.extend_from_slice(stripped);
    der_element(0x02, &val)
}

fn der_oid(arcs: &[u64]) -> Vec<u8> {
    let mut content = vec![(arcs[0] * 40 + arcs[1]) as u8];
    for &arc in &arcs[2..] {
        let mut groups = vec![(arc & 0x7F) as u8];
        let mut rest = arc >> 7;
        while rest > 0 {
            groups.push(((rest & 0x7F) as u8) | 0x80);
            rest >>= 7;
        }
        groups.reverse();
        content.extend_from_slice(&groups);
    }
    der_element(0x06, &content)
}

fn der_utf8_string(s: &str) -> Vec<u8> {
    der_element(0x0C, s.as_bytes())
}

fn der_utc_time(s: &str) -> Vec<u8> {
    der_element(0x17, s.as_bytes())
}

fn der_generalized_time(s: &str) -> Vec<u8> {
    der_element(0x18, s.as_bytes())
}

fn der_bit_string(bytes: &[u8]) -> Vec<u8> {
    let mut content = Vec::with_capacity(1 + bytes.len());
    content.push(0);
    content.extend_from_slice(bytes);
    der_element(0x03, &content)
}

// ============================================================================
// Persistent Paired Macs Store (lives in $XDG_DATA_HOME/echo/paired.json)
// ============================================================================

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PairedMac {
    pub name: String,
    pub address: String,
    pub key_hash: String,
}

#[derive(Debug, Default, Serialize, Deserialize)]
pub struct PairedStore {
    pub macs: BTreeMap<String, PairedMac>, // keyed by hex key_hash
}

impl PairedStore {
    fn path() -> Result<PathBuf> {
        Ok(data_dir()?.join("paired.json"))
    }

    pub fn load() -> Result<Self> {
        let p = Self::path()?;
        if !p.exists() {
            return Ok(Self::default());
        }
        let raw = fs::read_to_string(&p)
            .with_context(|| format!("reading paired Macs from {}", p.display()))?;
        let store: Self = serde_json::from_str(&raw).context("parsing paired.json")?;
        Ok(store)
    }

    pub fn save(&self) -> Result<()> {
        let p = Self::path()?;
        let json = serde_json::to_string_pretty(self)?;
        write_private_file(&p, json.as_bytes())?;
        Ok(())
    }

    pub fn key_for_address(&self, address: &str) -> Option<KeyHash> {
        let norm = address.trim_end_matches('.').to_ascii_lowercase();
        self.macs
            .values()
            .find(|m| {
                let ma = m.address.trim_end_matches('.').to_ascii_lowercase();
                ma == norm || ma.split('.').next() == Some(norm.as_str())
            })
            .and_then(|m| KeyHash::from_hex(&m.key_hash).ok())
    }

    pub fn contains_key(&self, key: KeyHash) -> bool {
        self.macs.contains_key(&key.to_hex())
    }

    pub fn remember(&mut self, name: String, address: String, key: KeyHash) -> Result<()> {
        let hex = key.to_hex();
        self.macs.insert(
            hex.clone(),
            PairedMac {
                name,
                address,
                key_hash: hex,
            },
        );
        self.save()
    }

    pub fn forget(&mut self, query: &str) -> Result<usize> {
        let q = query.trim_end_matches('.').to_ascii_lowercase();
        let before = self.macs.len();
        self.macs.retain(|k, m| {
            let addr = m.address.trim_end_matches('.').to_ascii_lowercase();
            let name = m.name.to_ascii_lowercase();
            !(k.starts_with(&q)
                || addr == q
                || addr.split('.').next() == Some(q.as_str())
                || name == q)
        });
        let removed = before - self.macs.len();
        if removed > 0 {
            self.save()?;
        }
        Ok(removed)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn self_signed_cert_extracts_matching_key_hash() {
        let key = SigningKey::random(&mut OsRng);
        let id = Identity::from_signing_key(&key, "test-linux").unwrap();
        let parsed = KeyHash::from_x509_der(&id.cert_der).unwrap();
        assert_eq!(parsed, id.key_hash);
    }

    #[test]
    fn pairing_code_matches_echo_spec_vector() {
        let host = KeyHash::from_x963_point(b"host key");
        let viewer = KeyHash::from_x963_point(b"viewer key");
        let host_val: [u8; 32] = std::array::from_fn(|i| i as u8);
        let viewer_val: [u8; 32] = std::array::from_fn(|i| (32 + i) as u8);
        assert_eq!(pairing_code(host, viewer, &host_val, &viewer_val), "599397");
        assert_ne!(pairing_code(viewer, host, &host_val, &viewer_val), "599397");
    }
}
