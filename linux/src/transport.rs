//! QUIC transport (UDP 7678, ALPN "echo", mTLS P-256) and Echo admission/pairing handshake.

use crate::identity::{Identity, KeyHash, pairing_code, pairing_commitment};
use crate::wire::{ControlMessage, FileMessage, HEADER_SIZE, InputMessage, Lane, VideoFrame, decode_header};
use anyhow::{Context, Result, bail};
use quinn::{ClientConfig, Connection, Endpoint, RecvStream, SendStream, TransportConfig, VarInt};
use rand::RngCore;
use rustls::client::danger::{HandshakeSignatureValid, ServerCertVerified, ServerCertVerifier};
use rustls::pki_types::{CertificateDer, PrivateKeyDer, PrivatePkcs8KeyDer, ServerName, UnixTime};
use rustls::{DigitallySignedStruct, Error as TlsError, SignatureScheme};
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr, ToSocketAddrs};
use std::sync::{Arc, Mutex};
use std::time::Duration;

pub const ECHO_PORT: u16 = 7678;
pub const ECHO_ALPN: &[u8] = b"echo";
pub const UNPAIRED_MAX_BODY: usize = 1024;

/// Verifies the Mac's self-signed P-256 certificate by checking its X9.63 public-key SHA-256 hash
/// and cryptographic TLS handshake signature, matching `LinkParameters.swift`.
#[derive(Debug)]
struct EchoServerCertVerifier {
    expected_key: Option<KeyHash>,
    observed_key: Arc<Mutex<Option<KeyHash>>>,
    provider: Arc<rustls::crypto::CryptoProvider>,
}

impl ServerCertVerifier for EchoServerCertVerifier {
    fn verify_server_cert(
        &self,
        end_entity: &CertificateDer<'_>,
        _intermediates: &[CertificateDer<'_>],
        _server_name: &ServerName<'_>,
        _ocsp_response: &[u8],
        _now: UnixTime,
    ) -> std::result::Result<ServerCertVerified, TlsError> {
        let key = KeyHash::from_x509_der(end_entity.as_ref())
            .map_err(|_| TlsError::InvalidCertificate(rustls::CertificateError::BadEncoding))?;

        if let Some(expected) = self.expected_key
            && key != expected
        {
            return Err(TlsError::InvalidCertificate(
                rustls::CertificateError::UnknownIssuer,
            ));
        }

        if let Ok(mut slot) = self.observed_key.lock() {
            *slot = Some(key);
        }

        Ok(ServerCertVerified::assertion())
    }

    fn verify_tls12_signature(
        &self,
        message: &[u8],
        cert: &CertificateDer<'_>,
        dss: &DigitallySignedStruct,
    ) -> std::result::Result<HandshakeSignatureValid, TlsError> {
        rustls::crypto::verify_tls12_signature(
            message,
            cert,
            dss,
            &self.provider.signature_verification_algorithms,
        )
    }

    fn verify_tls13_signature(
        &self,
        message: &[u8],
        cert: &CertificateDer<'_>,
        dss: &DigitallySignedStruct,
    ) -> std::result::Result<HandshakeSignatureValid, TlsError> {
        rustls::crypto::verify_tls13_signature(
            message,
            cert,
            dss,
            &self.provider.signature_verification_algorithms,
        )
    }

    fn supported_verify_schemes(&self) -> Vec<SignatureScheme> {
        self.provider
            .signature_verification_algorithms
            .supported_schemes()
    }
}

pub struct EchoLink {
    pub connection: Connection,
    pub local_key: KeyHash,
    pub peer_key: KeyHash,
    pub control_tx: SendStream,
    pub control_rx: RecvStream,
    pub input_tx: SendStream,
    pub _input_rx: RecvStream,
    pub _video_tx: SendStream,
    pub video_rx: RecvStream,
}

impl EchoLink {
    /// Connects to `host:7678` over QUIC/mTLS and opens Echo's three session lanes (control, input, video).
    pub async fn dial(
        dial_host: &str,
        identity: &Identity,
        expected_key: Option<KeyHash>,
        timeout: Duration,
    ) -> Result<Self> {
        let remote_addr = resolve_sockaddr(dial_host, ECHO_PORT)?;

        #[allow(deprecated)]
        let provider = Arc::new(rustls::crypto::ring::default_provider());
        let observed_key = Arc::new(Mutex::new(None));
        let verifier = Arc::new(EchoServerCertVerifier {
            expected_key,
            observed_key: observed_key.clone(),
            provider: provider.clone(),
        });

        let cert_chain = vec![CertificateDer::from(identity.cert_der.clone())];
        let priv_key = PrivateKeyDer::Pkcs8(PrivatePkcs8KeyDer::from(identity.key_pkcs8_der.clone()));

        let mut tls = rustls::ClientConfig::builder_with_provider(provider)
            .with_protocol_versions(&[&rustls::version::TLS13])
            .context("configuring TLS 1.3")?
            .dangerous()
            .with_custom_certificate_verifier(verifier)
            .with_client_auth_cert(cert_chain, priv_key)
            .context("configuring client P-256 certificate")?;
        tls.alpn_protocols = vec![ECHO_ALPN.to_vec()];

        let quic_crypto = quinn::crypto::rustls::QuicClientConfig::try_from(tls)
            .context("building QUIC TLS config")?;
        let mut client_cfg = ClientConfig::new(Arc::new(quic_crypto));

        let mut transport = TransportConfig::default();
        transport.max_concurrent_bidi_streams(VarInt::from_u32(16));
        transport.keep_alive_interval(Some(Duration::from_secs(5)));
        transport.max_idle_timeout(Some(Duration::from_secs(30).try_into()?));
        // Keep receive windows generous for high-res 4:4:4 Retina keyframes.
        transport.receive_window(VarInt::from_u32(32 * 1024 * 1024));
        transport.stream_receive_window(VarInt::from_u32(16 * 1024 * 1024));
        client_cfg.transport_config(Arc::new(transport));

        let bind_addr = match remote_addr {
            SocketAddr::V4(_) => SocketAddr::new(IpAddr::V4(Ipv4Addr::UNSPECIFIED), 0),
            SocketAddr::V6(_) => SocketAddr::new(IpAddr::V6(Ipv6Addr::UNSPECIFIED), 0),
        };
        let mut endpoint = Endpoint::client(bind_addr).context("creating QUIC UDP endpoint")?;
        endpoint.set_default_client_config(client_cfg);

        // Server name is ignored by both peers (identity is key hash), use a valid DNS stub.
        let connecting = endpoint
            .connect(remote_addr, "echo.local")
            .with_context(|| format!("starting QUIC connect to {remote_addr}"))?;

        let connection = tokio::time::timeout(timeout, connecting)
            .await
            .with_context(|| format!("timed out connecting to {dial_host}:{ECHO_PORT} (is Echo running and sharing on that Mac?)"))?
            .with_context(|| format!("QUIC handshake with {dial_host}:{ECHO_PORT} failed"))?;

        let (control_tx, control_rx) = open_lane(&connection, Lane::Control).await?;
        let (input_tx, input_rx) = open_lane(&connection, Lane::Input).await?;
        let (video_tx, video_rx) = open_lane(&connection, Lane::Video).await?;

        let peer_key = observed_key
            .lock()
            .ok()
            .and_then(|g| *g)
            .context("peer did not present a valid P-256 certificate")?;

        Ok(Self {
            connection,
            local_key: identity.key_hash,
            peer_key,
            control_tx,
            control_rx,
            input_tx,
            _input_rx: input_rx,
            _video_tx: video_tx,
            video_rx,
        })
    }

    #[allow(dead_code)]
    pub async fn open_file_lane(&self) -> Result<(SendStream, RecvStream)> {
        open_lane(&self.connection, Lane::File).await
    }

    /// Runs Echo's viewer admission + commit-reveal pairing handshake on the control lane.
    /// Returns the shared Mac's display name once admitted.
    pub async fn admit<F, Fut>(
        &mut self,
        viewer_name: &str,
        knows_mac: bool,
        confirm_pairing: F,
    ) -> Result<String>
    where
        F: FnOnce(String, String) -> Fut,
        Fut: std::future::Future<Output = bool>,
    {
        send_control(
            &mut self.control_tx,
            &ControlMessage::Hello {
                name: viewer_name.to_owned(),
            },
        )
        .await?;

        let welcome = tokio::time::timeout(
            Duration::from_secs(10),
            recv_control(&mut self.control_rx, UNPAIRED_MAX_BODY),
        )
        .await
        .context("timed out waiting for Welcome from Mac")??;

        let (mac_name, paired) = match welcome {
            ControlMessage::Welcome { name, paired } => {
                let display = if name.is_empty() {
                    "Mac".to_owned()
                } else {
                    name
                };
                (display, paired)
            }
            other => bail!("expected Welcome, received {other:?}"),
        };

        if paired {
            if !knows_mac {
                bail!(
                    "{mac_name} thinks we are already paired, but this Linux machine has no saved key for it; forget this device in Echo on {mac_name} and pair again"
                );
            }
            return Ok(mac_name);
        }

        // First-time commit-reveal pairing
        let mut viewer_value = [0u8; 32];
        rand::thread_rng().fill_bytes(&mut viewer_value);
        let commitment = pairing_commitment(&viewer_value);

        send_control(&mut self.control_tx, &ControlMessage::PairCommit { commitment }).await?;

        let host_value = match tokio::time::timeout(
            Duration::from_secs(10),
            recv_control(&mut self.control_rx, UNPAIRED_MAX_BODY),
        )
        .await
        .context("timed out waiting for PairValue from Mac")??
        {
            ControlMessage::PairValue { value } => value,
            ControlMessage::PairResult { allowed: false } => {
                bail!("{mac_name} is busy or declined pairing");
            }
            other => bail!("expected PairValue, received {other:?}"),
        };

        send_control(
            &mut self.control_tx,
            &ControlMessage::PairReveal {
                value: viewer_value,
            },
        )
        .await?;

        let code = pairing_code(self.peer_key, self.local_key, &host_value, &viewer_value);

        // Wait concurrently for both local confirmation and remote PairResult (up to 65s).
        let remote_fut = async {
            match tokio::time::timeout(
                Duration::from_secs(70),
                recv_control(&mut self.control_rx, UNPAIRED_MAX_BODY),
            )
            .await
            {
                Ok(Ok(ControlMessage::PairResult { allowed })) => Ok(allowed),
                Ok(Ok(other)) => bail!("unexpected message during pairing: {other:?}"),
                Ok(Err(e)) => Err(e),
                Err(_) => bail!("pairing timed out waiting for approval on {mac_name}"),
            }
        };

        let local_fut = confirm_pairing(mac_name.clone(), code);

        let (local_ok, remote_res) = tokio::join!(local_fut, remote_fut);
        if !local_ok {
            self.connection.close(0u32.into(), b"pairing cancelled");
            bail!("pairing cancelled locally");
        }
        if !remote_res? {
            bail!("{mac_name} declined pairing");
        }

        Ok(mac_name)
    }
}

async fn open_lane(conn: &Connection, lane: Lane) -> Result<(SendStream, RecvStream)> {
    let (mut tx, rx) = conn
        .open_bi()
        .await
        .with_context(|| format!("opening QUIC stream for lane {lane:?}"))?;
    tx.write_all(&[lane as u8])
        .await
        .with_context(|| format!("writing lane byte for {lane:?}"))?;
    Ok((tx, rx))
}

fn resolve_sockaddr(host: &str, port: u16) -> Result<SocketAddr> {
    if let Ok(ip) = host.parse::<IpAddr>() {
        return Ok(SocketAddr::new(ip, port));
    }
    let mut addrs: Vec<SocketAddr> = (host, port)
        .to_socket_addrs()
        .with_context(|| format!("resolving {host}:{port}"))?
        .collect();
    // Prefer IPv4 first (Tailscale 100.x.y.z) for lowest-hassle connectivity.
    addrs.sort_by_key(|a| if a.is_ipv4() { 0 } else { 1 });
    addrs
        .into_iter()
        .next()
        .with_context(|| format!("no addresses resolved for {host}:{port}"))
}

pub async fn send_control(tx: &mut SendStream, msg: &ControlMessage) -> Result<()> {
    tx.write_all(&msg.encode()).await.context("sending control message")
}

pub async fn recv_control(rx: &mut RecvStream, max_len: usize) -> Result<ControlMessage> {
    let (kind, body) = read_framed(rx, max_len).await?;
    ControlMessage::decode(kind, &body).context("decoding control message")
}

pub async fn send_input(tx: &mut SendStream, msg: &InputMessage) -> Result<()> {
    tx.write_all(&msg.encode()).await.context("sending input message")
}

pub async fn recv_video(rx: &mut RecvStream) -> Result<VideoFrame> {
    let (kind, body) = read_framed(rx, Lane::Video.max_body_len()).await?;
    VideoFrame::decode(kind, &body).context("decoding video frame")
}

pub async fn send_file(tx: &mut SendStream, msg: &FileMessage) -> Result<()> {
    tx.write_all(&msg.encode()).await.context("sending file message")
}

pub async fn recv_file(rx: &mut RecvStream) -> Result<FileMessage> {
    let (kind, body) = read_framed(rx, Lane::File.max_body_len()).await?;
    FileMessage::decode(kind, &body).context("decoding file message")
}

async fn read_framed(rx: &mut RecvStream, max_len: usize) -> Result<(u8, Vec<u8>)> {
    let mut hdr = [0u8; HEADER_SIZE];
    rx.read_exact(&mut hdr).await.context("reading message header")?;
    let (len, kind) = decode_header(hdr, max_len)?;
    let mut body = vec![0u8; len];
    if len > 0 {
        rx.read_exact(&mut body).await.context("reading message body")?;
    }
    Ok((kind, body))
}
