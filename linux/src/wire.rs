//! EchoWire v3 binary codec — byte-for-byte compatible with Sources/EchoWire.
#![allow(dead_code)]

use std::fmt;

pub const WIRE_VERSION: u16 = 3;
pub const MAGIC: &[u8; 4] = b"ECHO";
pub const HEADER_SIZE: usize = 5;
pub const CLIPBOARD_MAX_BYTES: usize = 256 * 1024;
pub const VIDEO_MAX_BYTES: usize = 16 * 1024 * 1024;
pub const FILE_DATA_MAX_BYTES: usize = 64 * 1024;
pub const FILE_CREDIT_WINDOW: usize = 256 * 1024;
pub const FILE_OFFER_MAX_ITEMS: u32 = 100_000;
pub const DISPLAYS_MAX: usize = 16;
pub const DRAG_MAX_ITEMS: usize = 64;
pub const WIRE_PATH_MAX: usize = 32;
pub const WIRE_TEXT_MAX: usize = 255;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
#[repr(u8)]
pub enum Lane {
    Control = 1,
    Input = 2,
    Video = 3,
    File = 5,
}

impl Lane {
    #[allow(dead_code)]
    pub fn from_byte(b: u8) -> Result<Self, WireError> {
        match b {
            1 => Ok(Self::Control),
            2 => Ok(Self::Input),
            3 => Ok(Self::Video),
            5 => Ok(Self::File),
            other => Err(WireError::UnknownLane(other)),
        }
    }

    pub fn max_body_len(self) -> usize {
        match self {
            Self::Control | Self::Input => CLIPBOARD_MAX_BYTES + 64,
            Self::Video => VIDEO_MAX_BYTES,
            Self::File => FILE_DATA_MAX_BYTES,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum WireError {
    Truncated,
    Leftover(usize),
    UnknownKind(u8),
    #[allow(dead_code)]
    UnknownLane(u8),
    TooLong(usize),
    NotText,
    NotEcho,
    OtherVersion(u16),
    UnknownValue,
}

impl fmt::Display for WireError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Truncated => write!(f, "message truncated"),
            Self::Leftover(n) => write!(f, "message had {n} leftover bytes"),
            Self::UnknownKind(k) => write!(f, "unknown message kind {k}"),
            Self::UnknownLane(l) => write!(f, "unknown lane {l}"),
            Self::TooLong(n) => write!(f, "message too long ({n} bytes)"),
            Self::NotText => write!(f, "invalid UTF-8 or disallowed text characters"),
            Self::NotEcho => write!(f, "peer is not Echo"),
            Self::OtherVersion(v) => write!(f, "incompatible Echo wire version {v} (expected {WIRE_VERSION})"),
            Self::UnknownValue => write!(f, "unknown or out-of-range field value"),
        }
    }
}

impl std::error::Error for WireError {}

pub fn is_allowed_text_char(c: char) -> bool {
    if c.is_control() {
        return false;
    }
    matches!(
        c,
        '\u{00AD}'
            | '\u{061C}'
            | '\u{180E}'
            | '\u{200B}'..='\u{200F}'
            | '\u{2028}'..='\u{202E}'
            | '\u{2060}'..='\u{206F}'
            | '\u{FEFF}'
            | '\u{FFF9}'..='\u{FFFB}'
    ) == false
}

pub fn fit_wire_text(s: &str) -> String {
    let mut out: String = s.chars().filter(|&c| is_allowed_text_char(c)).collect();
    while out.len() > WIRE_TEXT_MAX {
        out.pop();
    }
    out
}

pub fn is_allowed_path_part(part: &str) -> bool {
    !part.is_empty() && part != "." && part != ".." && !part.as_bytes().contains(&b'/')
}

struct Reader<'a> {
    data: &'a [u8],
    offset: usize,
}

impl<'a> Reader<'a> {
    fn new(data: &'a [u8]) -> Self {
        Self { data, offset: 0 }
    }

    fn u8(&mut self) -> Result<u8, WireError> {
        if self.offset >= self.data.len() {
            return Err(WireError::Truncated);
        }
        let b = self.data[self.offset];
        self.offset += 1;
        Ok(b)
    }

    fn u16(&mut self) -> Result<u16, WireError> {
        let b = self.bytes(2)?;
        Ok(u16::from_le_bytes([b[0], b[1]]))
    }

    fn u32(&mut self) -> Result<u32, WireError> {
        let b = self.bytes(4)?;
        Ok(u32::from_le_bytes([b[0], b[1], b[2], b[3]]))
    }

    fn i32(&mut self) -> Result<i32, WireError> {
        Ok(self.u32()? as i32)
    }

    fn u64(&mut self) -> Result<u64, WireError> {
        let b = self.bytes(8)?;
        Ok(u64::from_le_bytes([
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
        ]))
    }

    fn flag(&mut self) -> Result<bool, WireError> {
        match self.u8()? {
            0 => Ok(false),
            1 => Ok(true),
            _ => Err(WireError::UnknownValue),
        }
    }

    fn bytes(&mut self, n: usize) -> Result<&'a [u8], WireError> {
        if self.data.len() - self.offset < n {
            return Err(WireError::Truncated);
        }
        let slice = &self.data[self.offset..self.offset + n];
        self.offset += n;
        Ok(slice)
    }

    fn text(&mut self) -> Result<String, WireError> {
        let len = self.u8()? as usize;
        let raw = self.bytes(len)?;
        let s = std::str::from_utf8(raw).map_err(|_| WireError::NotText)?;
        if !s.chars().all(is_allowed_text_char) {
            return Err(WireError::NotText);
        }
        Ok(s.to_owned())
    }

    fn wire_path(&mut self) -> Result<Vec<String>, WireError> {
        let count = self.u8()? as usize;
        if count == 0 || count > WIRE_PATH_MAX {
            return Err(WireError::UnknownValue);
        }
        let mut parts = Vec::with_capacity(count);
        for _ in 0..count {
            let p = self.text()?;
            if !is_allowed_path_part(&p) {
                return Err(WireError::UnknownValue);
            }
            parts.push(p);
        }
        Ok(parts)
    }

    fn rest(&mut self) -> &'a [u8] {
        let s = &self.data[self.offset..];
        self.offset = self.data.len();
        s
    }

    fn finish(self) -> Result<(), WireError> {
        let rem = self.data.len() - self.offset;
        if rem != 0 {
            Err(WireError::Leftover(rem))
        } else {
            Ok(())
        }
    }
}

struct Writer {
    buf: Vec<u8>,
}

impl Writer {
    fn new(kind: u8, cap: usize) -> Self {
        let mut buf = Vec::with_capacity(HEADER_SIZE + cap);
        buf.extend_from_slice(&0u32.to_le_bytes());
        buf.push(kind);
        Self { buf }
    }

    fn u8(&mut self, v: u8) {
        self.buf.push(v);
    }

    fn u16(&mut self, v: u16) {
        self.buf.extend_from_slice(&v.to_le_bytes());
    }

    fn u32(&mut self, v: u32) {
        self.buf.extend_from_slice(&v.to_le_bytes());
    }

    fn i32(&mut self, v: i32) {
        self.buf.extend_from_slice(&v.to_le_bytes());
    }

    fn u64(&mut self, v: u64) {
        self.buf.extend_from_slice(&v.to_le_bytes());
    }

    fn flag(&mut self, v: bool) {
        self.buf.push(u8::from(v));
    }

    fn bytes(&mut self, b: &[u8]) {
        self.buf.extend_from_slice(b);
    }

    fn text(&mut self, s: &str) {
        let fitted = fit_wire_text(s);
        self.u8(fitted.len() as u8);
        self.bytes(fitted.as_bytes());
    }

    fn wire_path(&mut self, parts: &[String]) {
        self.u8(parts.len() as u8);
        for p in parts {
            self.text(p);
        }
    }

    fn finish(mut self) -> Vec<u8> {
        let body_len = (self.buf.len() - HEADER_SIZE) as u32;
        self.buf[0..4].copy_from_slice(&body_len.to_le_bytes());
        self.buf
    }
}

pub fn decode_header(header: [u8; HEADER_SIZE], max_len: usize) -> Result<(usize, u8), WireError> {
    let len = u32::from_le_bytes([header[0], header[1], header[2], header[3]]) as usize;
    let kind = header[4];
    if len > max_len {
        return Err(WireError::TooLong(len));
    }
    Ok((len, kind))
}

fn check_version(r: &mut Reader<'_>) -> Result<(), WireError> {
    let m = r.bytes(4)?;
    if m != MAGIC {
        return Err(WireError::NotEcho);
    }
    let v = r.u16()?;
    if v != WIRE_VERSION {
        return Err(WireError::OtherVersion(v));
    }
    Ok(())
}

fn write_version(w: &mut Writer) {
    w.bytes(MAGIC);
    w.u16(WIRE_VERSION);
}

// ============================================================================
// Control Lane (Lane 1)
// ============================================================================

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DisplayInfo {
    pub id: u32,
    pub name: String,
    pub pixel_width: u32,
    pub pixel_height: u32,
    pub point_width: u32,
    pub point_height: u32,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum Notice {
    Locked = 1,
    Unlocked = 2,
    ScreenRecordingOff = 3,
    AccessibilityOff = 4,
    Ended = 5,
    PictureFailed = 6,
    WatchOnly = 7,
    ControlBack = 8,
    ClipboardNotAllowed = 9,
    FilesUnreadable = 10,
}

impl Notice {
    fn from_u8(v: u8) -> Result<Self, WireError> {
        match v {
            1 => Ok(Self::Locked),
            2 => Ok(Self::Unlocked),
            3 => Ok(Self::ScreenRecordingOff),
            4 => Ok(Self::AccessibilityOff),
            5 => Ok(Self::Ended),
            6 => Ok(Self::PictureFailed),
            7 => Ok(Self::WatchOnly),
            8 => Ok(Self::ControlBack),
            9 => Ok(Self::ClipboardNotAllowed),
            10 => Ok(Self::FilesUnreadable),
            _ => Err(WireError::UnknownValue),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum FilePurpose {
    Dropped = 1,
    PastedFiles = 2,
    PastedPicture = 3,
    Dragged = 4,
}

impl FilePurpose {
    fn from_u8(v: u8) -> Result<Self, WireError> {
        match v {
            1 => Ok(Self::Dropped),
            2 => Ok(Self::PastedFiles),
            3 => Ok(Self::PastedPicture),
            4 => Ok(Self::Dragged),
            _ => Err(WireError::UnknownValue),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum DragItemKind {
    File = 1,
    Folder = 2,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DragItem {
    pub kind: DragItemKind,
    pub name: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ControlMessage {
    Hello {
        name: String,
    },
    Welcome {
        name: String,
        paired: bool,
    },
    PairCommit {
        commitment: [u8; 32],
    },
    PairValue {
        value: [u8; 32],
    },
    PairReveal {
        value: [u8; 32],
    },
    PairResult {
        allowed: bool,
    },
    Displays(Vec<DisplayInfo>),
    Viewport {
        display: u32,
        width: u32,
        height: u32,
    },
    StreamStarted {
        generation: u32,
        display: u32,
        width: u32,
        height: u32,
    },
    KeyFrameRequest {
        generation: u32,
    },
    Notice(Notice),
    ClockProbe {
        id: u32,
        sent: u64,
    },
    ClockReply {
        id: u32,
        sent: u64,
        received: u64,
        replied: u64,
    },
    Clipboard(String),
    FilesOffered {
        id: u32,
        purpose: FilePurpose,
        items: u32,
        bytes: u64,
        name: String,
    },
    DragOffered {
        id: u32,
        items: Vec<DragItem>,
    },
}

impl ControlMessage {
    pub fn encode(&self) -> Vec<u8> {
        match self {
            Self::Hello { name } => {
                let mut w = Writer::new(1, 6 + 1 + name.len());
                write_version(&mut w);
                w.text(name);
                w.finish()
            }
            Self::Welcome { name, paired } => {
                let mut w = Writer::new(2, 6 + 1 + name.len() + 1);
                write_version(&mut w);
                w.text(name);
                w.flag(*paired);
                w.finish()
            }
            Self::PairCommit { commitment } => {
                let mut w = Writer::new(3, 32);
                w.bytes(commitment);
                w.finish()
            }
            Self::PairValue { value } => {
                let mut w = Writer::new(4, 32);
                w.bytes(value);
                w.finish()
            }
            Self::PairReveal { value } => {
                let mut w = Writer::new(5, 32);
                w.bytes(value);
                w.finish()
            }
            Self::PairResult { allowed } => {
                let mut w = Writer::new(6, 1);
                w.flag(*allowed);
                w.finish()
            }
            Self::Displays(list) => {
                let mut w = Writer::new(7, 1 + list.len() * 32);
                w.u8(list.len().min(DISPLAYS_MAX) as u8);
                for d in list.iter().take(DISPLAYS_MAX) {
                    w.u32(d.id);
                    w.text(&d.name);
                    w.u32(d.pixel_width);
                    w.u32(d.pixel_height);
                    w.u32(d.point_width);
                    w.u32(d.point_height);
                }
                w.finish()
            }
            Self::Viewport {
                display,
                width,
                height,
            } => {
                let mut w = Writer::new(8, 12);
                w.u32(*display);
                w.u32(*width);
                w.u32(*height);
                w.finish()
            }
            Self::StreamStarted {
                generation,
                display,
                width,
                height,
            } => {
                let mut w = Writer::new(9, 16);
                w.u32(*generation);
                w.u32(*display);
                w.u32(*width);
                w.u32(*height);
                w.finish()
            }
            Self::KeyFrameRequest { generation } => {
                let mut w = Writer::new(10, 4);
                w.u32(*generation);
                w.finish()
            }
            Self::Notice(n) => {
                let mut w = Writer::new(11, 1);
                w.u8(*n as u8);
                w.finish()
            }
            Self::ClockProbe { id, sent } => {
                let mut w = Writer::new(12, 12);
                w.u32(*id);
                w.u64(*sent);
                w.finish()
            }
            Self::ClockReply {
                id,
                sent,
                received,
                replied,
            } => {
                let mut w = Writer::new(13, 28);
                w.u32(*id);
                w.u64(*sent);
                w.u64(*received);
                w.u64(*replied);
                w.finish()
            }
            Self::Clipboard(text) => encode_clipboard(text),
            Self::FilesOffered {
                id,
                purpose,
                items,
                bytes,
                name,
            } => {
                let mut w = Writer::new(18, 18 + name.len());
                w.u32(*id);
                w.u8(*purpose as u8);
                w.u32(*items);
                w.u64(*bytes);
                w.text(name);
                w.finish()
            }
            Self::DragOffered { id, items } => {
                let mut w = Writer::new(19, 5 + items.len() * 16);
                w.u32(*id);
                w.u8(items.len() as u8);
                for item in items {
                    w.u8(item.kind as u8);
                    w.text(&item.name);
                }
                w.finish()
            }
        }
    }

    pub fn decode(kind: u8, body: &[u8]) -> Result<Self, WireError> {
        let mut r = Reader::new(body);
        let msg = match kind {
            1 => {
                check_version(&mut r)?;
                Self::Hello { name: r.text()? }
            }
            2 => {
                check_version(&mut r)?;
                let name = r.text()?;
                let paired = r.flag()?;
                Self::Welcome { name, paired }
            }
            3 => {
                let mut commitment = [0u8; 32];
                commitment.copy_from_slice(r.bytes(32)?);
                Self::PairCommit { commitment }
            }
            4 => {
                let mut value = [0u8; 32];
                value.copy_from_slice(r.bytes(32)?);
                Self::PairValue { value }
            }
            5 => {
                let mut value = [0u8; 32];
                value.copy_from_slice(r.bytes(32)?);
                Self::PairReveal { value }
            }
            6 => Self::PairResult { allowed: r.flag()? },
            7 => {
                let count = r.u8()? as usize;
                if count > DISPLAYS_MAX {
                    return Err(WireError::UnknownValue);
                }
                let mut list = Vec::with_capacity(count);
                for _ in 0..count {
                    list.push(DisplayInfo {
                        id: r.u32()?,
                        name: r.text()?,
                        pixel_width: r.u32()?,
                        pixel_height: r.u32()?,
                        point_width: r.u32()?,
                        point_height: r.u32()?,
                    });
                }
                Self::Displays(list)
            }
            8 => Self::Viewport {
                display: r.u32()?,
                width: r.u32()?,
                height: r.u32()?,
            },
            9 => Self::StreamStarted {
                generation: r.u32()?,
                display: r.u32()?,
                width: r.u32()?,
                height: r.u32()?,
            },
            10 => Self::KeyFrameRequest {
                generation: r.u32()?,
            },
            11 => Self::Notice(Notice::from_u8(r.u8()?)?),
            12 => Self::ClockProbe {
                id: r.u32()?,
                sent: r.u64()?,
            },
            13 => Self::ClockReply {
                id: r.u32()?,
                sent: r.u64()?,
                received: r.u64()?,
                replied: r.u64()?,
            },
            32 => Self::Clipboard(decode_clipboard(&mut r)?),
            18 => {
                let id = r.u32()?;
                let purpose = FilePurpose::from_u8(r.u8()?)?;
                let items = r.u32()?;
                let bytes = r.u64()?;
                let name = r.text()?;
                let ok = match purpose {
                    FilePurpose::PastedFiles => id > 0 && items > 0 && items <= FILE_OFFER_MAX_ITEMS,
                    FilePurpose::PastedPicture => id > 0 && items == 1,
                    FilePurpose::Dropped | FilePurpose::Dragged => false,
                };
                if !ok {
                    return Err(WireError::UnknownValue);
                }
                Self::FilesOffered {
                    id,
                    purpose,
                    items,
                    bytes,
                    name,
                }
            }
            19 => {
                let id = r.u32()?;
                let count = r.u8()? as usize;
                if id == 0 || count == 0 || count > DRAG_MAX_ITEMS {
                    return Err(WireError::UnknownValue);
                }
                let mut items = Vec::with_capacity(count);
                for _ in 0..count {
                    let kind = match r.u8()? {
                        1 => DragItemKind::File,
                        2 => DragItemKind::Folder,
                        _ => return Err(WireError::UnknownValue),
                    };
                    let name = r.text()?;
                    if !is_allowed_path_part(&name) {
                        return Err(WireError::UnknownValue);
                    }
                    items.push(DragItem { kind, name });
                }
                Self::DragOffered { id, items }
            }
            other => return Err(WireError::UnknownKind(other)),
        };
        r.finish()?;
        Ok(msg)
    }
}

fn encode_clipboard(text: &str) -> Vec<u8> {
    let mut w = Writer::new(32, 4 + text.len());
    w.u32(text.len() as u32);
    w.bytes(text.as_bytes());
    w.finish()
}

fn decode_clipboard(r: &mut Reader<'_>) -> Result<String, WireError> {
    let len = r.u32()? as usize;
    if len > CLIPBOARD_MAX_BYTES {
        return Err(WireError::TooLong(len));
    }
    let raw = r.bytes(len)?;
    std::str::from_utf8(raw)
        .map(ToOwned::to_owned)
        .map_err(|_| WireError::NotText)
}

// ============================================================================
// Input Lane (Lane 2)
// ============================================================================

pub mod modifiers {
    pub const SHIFT: u8 = 1;
    pub const CONTROL: u8 = 2;
    pub const OPTION: u8 = 4;
    pub const COMMAND: u8 = 8;
    pub const CAPS_LOCK: u8 = 16;
    pub const FUNCTION: u8 = 32;
    pub const KNOWN: u8 = SHIFT | CONTROL | OPTION | COMMAND | CAPS_LOCK | FUNCTION;
}

pub mod pointer_buttons {
    pub const LEFT: u8 = 1;
    pub const RIGHT: u8 = 2;
    pub const OTHER: u8 = 4;
    pub const KNOWN: u8 = LEFT | RIGHT | OTHER;
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum ScrollPhase {
    None = 0,
    Began = 1,
    Changed = 2,
    Ended = 3,
    Cancelled = 4,
    MayBegin = 5,
}

impl ScrollPhase {
    fn from_u8(v: u8) -> Result<Self, WireError> {
        match v {
            0 => Ok(Self::None),
            1 => Ok(Self::Began),
            2 => Ok(Self::Changed),
            3 => Ok(Self::Ended),
            4 => Ok(Self::Cancelled),
            5 => Ok(Self::MayBegin),
            _ => Err(WireError::UnknownValue),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum ScrollMomentum {
    None = 0,
    Began = 1,
    Changed = 2,
    Ended = 3,
}

impl ScrollMomentum {
    fn from_u8(v: u8) -> Result<Self, WireError> {
        match v {
            0 => Ok(Self::None),
            1 => Ok(Self::Began),
            2 => Ok(Self::Changed),
            3 => Ok(Self::Ended),
            _ => Err(WireError::UnknownValue),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum InputMessage {
    FrameAck {
        id: u32,
        received: u64,
    },
    Key {
        code: u16,
        down: bool,
        modifiers: u8,
        sent: u64,
    },
    Pointer {
        x: u16,
        y: u16,
        buttons: u8,
        sent: u64,
    },
    Click {
        button: u8,
        down: bool,
        count: u8,
        x: u16,
        y: u16,
        sent: u64,
    },
    Scroll {
        dx: i32,
        dy: i32,
        lines: bool,
        phase: ScrollPhase,
        momentum: ScrollMomentum,
        sent: u64,
    },
    LetGo,
    DraggedOut,
    Clipboard(String),
}

impl InputMessage {
    pub fn stamp(self, now: u64) -> Self {
        match self {
            Self::Key {
                code,
                down,
                modifiers,
                ..
            } => Self::Key {
                code,
                down,
                modifiers,
                sent: now,
            },
            Self::Pointer { x, y, buttons, .. } => Self::Pointer {
                x,
                y,
                buttons,
                sent: now,
            },
            Self::Click {
                button,
                down,
                count,
                x,
                y,
                ..
            } => Self::Click {
                button,
                down,
                count,
                x,
                y,
                sent: now,
            },
            Self::Scroll {
                dx,
                dy,
                lines,
                phase,
                momentum,
                ..
            } => Self::Scroll {
                dx,
                dy,
                lines,
                phase,
                momentum,
                sent: now,
            },
            other => other,
        }
    }

    pub fn encode(&self) -> Vec<u8> {
        match self {
            Self::FrameAck { id, received } => {
                let mut w = Writer::new(1, 28);
                w.u32(*id);
                w.u64(*received);
                w.u64(0);
                w.u64(0);
                w.finish()
            }
            Self::Key {
                code,
                down,
                modifiers,
                sent,
            } => {
                let mut w = Writer::new(2, 12);
                w.u16(*code);
                w.flag(*down);
                w.u8(*modifiers);
                w.u64(*sent);
                w.finish()
            }
            Self::Pointer { x, y, buttons, sent } => {
                let mut w = Writer::new(3, 13);
                w.u16(*x);
                w.u16(*y);
                w.u8(*buttons);
                w.u64(*sent);
                w.finish()
            }
            Self::Click {
                button,
                down,
                count,
                x,
                y,
                sent,
            } => {
                let mut w = Writer::new(4, 15);
                w.u8(*button);
                w.flag(*down);
                w.u8(*count);
                w.u16(*x);
                w.u16(*y);
                w.u64(*sent);
                w.finish()
            }
            Self::Scroll {
                dx,
                dy,
                lines,
                phase,
                momentum,
                sent,
            } => {
                let mut w = Writer::new(5, 19);
                w.i32(*dx);
                w.i32(*dy);
                w.flag(*lines);
                w.u8(*phase as u8);
                w.u8(*momentum as u8);
                w.u64(*sent);
                w.finish()
            }
            Self::LetGo => Writer::new(6, 0).finish(),
            Self::DraggedOut => Writer::new(7, 0).finish(),
            Self::Clipboard(text) => encode_clipboard(text),
        }
    }

    pub fn decode(kind: u8, body: &[u8]) -> Result<Self, WireError> {
        let mut r = Reader::new(body);
        let msg = match kind {
            1 => {
                let id = r.u32()?;
                let received = r.u64()?;
                let r1 = r.u64()?;
                let r2 = r.u64()?;
                if r1 != 0 || r2 != 0 {
                    return Err(WireError::UnknownValue);
                }
                Self::FrameAck { id, received }
            }
            2 => {
                let code = r.u16()?;
                let down = r.flag()?;
                let mods = r.u8()?;
                let sent = r.u64()?;
                if mods & !modifiers::KNOWN != 0 {
                    return Err(WireError::UnknownValue);
                }
                Self::Key {
                    code,
                    down,
                    modifiers: mods,
                    sent,
                }
            }
            3 => {
                let x = r.u16()?;
                let y = r.u16()?;
                let buttons = r.u8()?;
                let sent = r.u64()?;
                if buttons & !pointer_buttons::KNOWN != 0 {
                    return Err(WireError::UnknownValue);
                }
                Self::Pointer { x, y, buttons, sent }
            }
            4 => {
                let button = r.u8()?;
                let down = r.flag()?;
                let count = r.u8()?;
                let x = r.u16()?;
                let y = r.u16()?;
                let sent = r.u64()?;
                if button > 31 || count == 0 {
                    return Err(WireError::UnknownValue);
                }
                Self::Click {
                    button,
                    down,
                    count,
                    x,
                    y,
                    sent,
                }
            }
            5 => {
                let dx = r.i32()?;
                let dy = r.i32()?;
                let lines = r.flag()?;
                let phase = ScrollPhase::from_u8(r.u8()?)?;
                let momentum = ScrollMomentum::from_u8(r.u8()?)?;
                let sent = r.u64()?;
                Self::Scroll {
                    dx,
                    dy,
                    lines,
                    phase,
                    momentum,
                    sent,
                }
            }
            6 => Self::LetGo,
            7 => Self::DraggedOut,
            32 => Self::Clipboard(decode_clipboard(&mut r)?),
            other => return Err(WireError::UnknownKind(other)),
        };
        r.finish()?;
        Ok(msg)
    }
}

// ============================================================================
// Video Lane (Lane 3)
// ============================================================================

pub mod frame_flags {
    pub const KEY_FRAME: u8 = 1;
    pub const SHARPENING: u8 = 2;
    pub const KNOWN: u8 = KEY_FRAME | SHARPENING;
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VideoFrame {
    pub id: u32,
    pub generation: u32,
    pub flags: u8,
    pub qp: u8,
    pub captured_at: u64,
    pub encoded_at: u64,
    pub parameter_sets: Vec<Vec<u8>>,
    pub units: Vec<u8>,
}

impl VideoFrame {
    pub fn is_key_frame(&self) -> bool {
        self.flags & frame_flags::KEY_FRAME != 0
    }

    pub fn encode(&self) -> Vec<u8> {
        let ps_size: usize = self.parameter_sets.iter().map(|s| 2 + s.len()).sum();
        let mut w = Writer::new(1, 27 + ps_size + self.units.len());
        w.u32(self.id);
        w.u32(self.generation);
        w.u8(self.flags);
        w.u8(self.qp);
        w.u64(self.captured_at);
        w.u64(self.encoded_at);
        w.u8(self.parameter_sets.len() as u8);
        for ps in &self.parameter_sets {
            w.u16(ps.len() as u16);
            w.bytes(ps);
        }
        w.bytes(&self.units);
        w.finish()
    }

    pub fn decode(kind: u8, body: &[u8]) -> Result<Self, WireError> {
        if kind != 1 {
            return Err(WireError::UnknownKind(kind));
        }
        let mut r = Reader::new(body);
        let id = r.u32()?;
        let generation = r.u32()?;
        let flags = r.u8()?;
        let qp = r.u8()?;
        if flags & !frame_flags::KNOWN != 0 || qp > 51 {
            return Err(WireError::UnknownValue);
        }
        let captured_at = r.u64()?;
        let encoded_at = r.u64()?;
        let ps_count = r.u8()? as usize;
        let mut parameter_sets = Vec::with_capacity(ps_count);
        for _ in 0..ps_count {
            let len = r.u16()? as usize;
            parameter_sets.push(r.bytes(len)?.to_vec());
        }
        if !parameter_sets.is_empty() && (flags & frame_flags::KEY_FRAME == 0) {
            return Err(WireError::UnknownValue);
        }
        let units = r.rest().to_vec();
        r.finish()?;
        Ok(Self {
            id,
            generation,
            flags,
            qp,
            captured_at,
            encoded_at,
            parameter_sets,
            units,
        })
    }
}

// ============================================================================
// File Side Lane (Lane 5)
// ============================================================================

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum FileOutcome {
    Saved = 1,
    Opened = 2,
    Dropped = 3,
    OnClipboard = 4,
    Shown = 5,
}

impl FileOutcome {
    fn from_u8(v: u8) -> Result<Self, WireError> {
        match v {
            1 => Ok(Self::Saved),
            2 => Ok(Self::Opened),
            3 => Ok(Self::Dropped),
            4 => Ok(Self::OnClipboard),
            5 => Ok(Self::Shown),
            _ => Err(WireError::UnknownValue),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum FileRefusal {
    NotAllowed = 1,
    Locked = 2,
    NoRoom = 3,
    CantUseFolder = 4,
    TooManyItems = 5,
    Gone = 6,
}

impl FileRefusal {
    fn from_u8(v: u8) -> Result<Self, WireError> {
        match v {
            1 => Ok(Self::NotAllowed),
            2 => Ok(Self::Locked),
            3 => Ok(Self::NoRoom),
            4 => Ok(Self::CantUseFolder),
            5 => Ok(Self::TooManyItems),
            6 => Ok(Self::Gone),
            _ => Err(WireError::UnknownValue),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum FileFailure {
    Cancelled = 1,
    CouldntRead = 2,
    CouldntWrite = 3,
    NoRoom = 4,
    BadEntry = 5,
}

impl FileFailure {
    fn from_u8(v: u8) -> Result<Self, WireError> {
        match v {
            1 => Ok(Self::Cancelled),
            2 => Ok(Self::CouldntRead),
            3 => Ok(Self::CouldntWrite),
            4 => Ok(Self::NoRoom),
            5 => Ok(Self::BadEntry),
            _ => Err(WireError::UnknownValue),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum FileItem {
    File { size: u64, runs: bool },
    Folder,
    Link { up: u8, path: Vec<String> },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum FileMessage {
    Offer {
        purpose: FilePurpose,
        x: u16,
        y: u16,
        items: u32,
        bytes: u64,
        name: String,
    },
    Accept,
    Refuse(FileRefusal),
    Entry {
        path: Vec<String>,
        changed: u64,
        item: FileItem,
    },
    Data(Vec<u8>),
    Done,
    Landed {
        outcome: FileOutcome,
        name: String,
    },
    Failed(FileFailure),
    Fetch {
        id: u32,
    },
    Credit {
        bytes: u32,
    },
}

impl FileMessage {
    pub fn encode(&self) -> Vec<u8> {
        match self {
            Self::Offer {
                purpose,
                x,
                y,
                items,
                bytes,
                name,
            } => {
                let mut w = Writer::new(1, 18 + name.len());
                w.u8(*purpose as u8);
                w.u16(*x);
                w.u16(*y);
                w.u32(*items);
                w.u64(*bytes);
                w.text(name);
                w.finish()
            }
            Self::Accept => Writer::new(2, 0).finish(),
            Self::Refuse(r) => {
                let mut w = Writer::new(3, 1);
                w.u8(*r as u8);
                w.finish()
            }
            Self::Entry {
                path,
                changed,
                item,
            } => {
                let mut w = Writer::new(4, 64);
                match item {
                    FileItem::File { size, runs } => {
                        w.u8(1);
                        w.flag(*runs);
                        w.u64(*changed);
                        w.u64(*size);
                        w.wire_path(path);
                    }
                    FileItem::Folder => {
                        w.u8(2);
                        w.flag(false);
                        w.u64(*changed);
                        w.u64(0);
                        w.wire_path(path);
                    }
                    FileItem::Link { up, path: target } => {
                        w.u8(3);
                        w.flag(false);
                        w.u64(*changed);
                        w.u64(0);
                        w.wire_path(path);
                        w.u8(*up);
                        w.wire_path(target);
                    }
                }
                w.finish()
            }
            Self::Data(data) => {
                let mut w = Writer::new(5, data.len());
                w.bytes(data);
                w.finish()
            }
            Self::Done => Writer::new(6, 0).finish(),
            Self::Landed { outcome, name } => {
                let mut w = Writer::new(7, 2 + name.len());
                w.u8(*outcome as u8);
                w.text(name);
                w.finish()
            }
            Self::Failed(f) => {
                let mut w = Writer::new(8, 1);
                w.u8(*f as u8);
                w.finish()
            }
            Self::Fetch { id } => {
                let mut w = Writer::new(9, 4);
                w.u32(*id);
                w.finish()
            }
            Self::Credit { bytes } => {
                let mut w = Writer::new(10, 4);
                w.u32(*bytes);
                w.finish()
            }
        }
    }

    pub fn decode(kind: u8, body: &[u8]) -> Result<Self, WireError> {
        let mut r = Reader::new(body);
        let msg = match kind {
            1 => {
                let purpose = FilePurpose::from_u8(r.u8()?)?;
                let x = r.u16()?;
                let y = r.u16()?;
                let items = r.u32()?;
                let bytes = r.u64()?;
                let name = r.text()?;
                Self::Offer {
                    purpose,
                    x,
                    y,
                    items,
                    bytes,
                    name,
                }
            }
            2 => Self::Accept,
            3 => Self::Refuse(FileRefusal::from_u8(r.u8()?)?),
            4 => {
                let what = r.u8()?;
                let runs = r.flag()?;
                let changed = r.u64()?;
                let size = r.u64()?;
                let path = r.wire_path()?;
                let item = match what {
                    1 => FileItem::File { size, runs },
                    2 if !runs && size == 0 => FileItem::Folder,
                    3 if !runs && size == 0 => {
                        let up = r.u8()?;
                        let target = r.wire_path()?;
                        FileItem::Link { up, path: target }
                    }
                    _ => return Err(WireError::UnknownValue),
                };
                Self::Entry {
                    path,
                    changed,
                    item,
                }
            }
            5 => {
                let data = r.rest().to_vec();
                if data.is_empty() || data.len() > FILE_DATA_MAX_BYTES {
                    return Err(WireError::UnknownValue);
                }
                Self::Data(data)
            }
            6 => Self::Done,
            7 => Self::Landed {
                outcome: FileOutcome::from_u8(r.u8()?)?,
                name: r.text()?,
            },
            8 => Self::Failed(FileFailure::from_u8(r.u8()?)?),
            9 => Self::Fetch { id: r.u32()? },
            10 => {
                let bytes = r.u32()?;
                if bytes == 0 || bytes as usize > FILE_CREDIT_WINDOW {
                    return Err(WireError::UnknownValue);
                }
                Self::Credit { bytes }
            }
            other => return Err(WireError::UnknownKind(other)),
        };
        r.finish()?;
        Ok(msg)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    fn fixture(name: &str) -> Vec<u8> {
        let mut p = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        p.push("../Tests/EchoWireTests/Fixtures/v3");
        p.push(name);
        std::fs::read(&p).unwrap_or_else(|e| panic!("failed reading fixture {}: {e}", p.display()))
    }

    fn roundtrip_control(name: &str) -> ControlMessage {
        let bytes = fixture(name);
        let hdr: [u8; 5] = bytes[0..5].try_into().unwrap();
        let (len, kind) = decode_header(hdr, Lane::Control.max_body_len()).unwrap();
        assert_eq!(len, bytes.len() - 5, "length mismatch in {name}");
        let msg = ControlMessage::decode(kind, &bytes[5..]).unwrap();
        assert_eq!(msg.encode(), bytes, "re-encode mismatch in {name}");
        msg
    }

    fn roundtrip_input(name: &str) -> InputMessage {
        let bytes = fixture(name);
        let hdr: [u8; 5] = bytes[0..5].try_into().unwrap();
        let (len, kind) = decode_header(hdr, Lane::Input.max_body_len()).unwrap();
        assert_eq!(len, bytes.len() - 5, "length mismatch in {name}");
        let msg = InputMessage::decode(kind, &bytes[5..]).unwrap();
        assert_eq!(msg.encode(), bytes, "re-encode mismatch in {name}");
        msg
    }

    fn roundtrip_file(name: &str) -> FileMessage {
        let bytes = fixture(name);
        let hdr: [u8; 5] = bytes[0..5].try_into().unwrap();
        let (len, kind) = decode_header(hdr, Lane::File.max_body_len()).unwrap();
        assert_eq!(len, bytes.len() - 5, "length mismatch in {name}");
        let msg = FileMessage::decode(kind, &bytes[5..]).unwrap();
        assert_eq!(msg.encode(), bytes, "re-encode mismatch in {name}");
        msg
    }

    #[test]
    fn control_v3_fixtures_roundtrip() {
        for f in [
            "control-hello.bin",
            "control-welcome.bin",
            "control-pair-commit.bin",
            "control-pair-value.bin",
            "control-pair-reveal.bin",
            "control-pair-result.bin",
            "control-displays.bin",
            "control-viewport.bin",
            "control-stream-started.bin",
            "control-key-frame-request.bin",
            "control-notice.bin",
            "control-clock-probe.bin",
            "control-clock-reply.bin",
            "control-clipboard.bin",
            "control-files-offered.bin",
            "control-drag-offered.bin",
        ] {
            roundtrip_control(f);
        }
    }

    #[test]
    fn input_v3_fixtures_roundtrip() {
        for f in [
            "input-frame-ack.bin",
            "input-key.bin",
            "input-pointer.bin",
            "input-click.bin",
            "input-scroll.bin",
            "input-let-go.bin",
            "input-dragged-out.bin",
            "input-clipboard.bin",
        ] {
            roundtrip_input(f);
        }
    }

    #[test]
    fn video_v3_fixture_roundtrip() {
        let bytes = fixture("video-frame.bin");
        let hdr: [u8; 5] = bytes[0..5].try_into().unwrap();
        let (len, kind) = decode_header(hdr, Lane::Video.max_body_len()).unwrap();
        assert_eq!(len, bytes.len() - 5);
        let frame = VideoFrame::decode(kind, &bytes[5..]).unwrap();
        assert_eq!(frame.id, 42);
        assert_eq!(frame.generation, 7);
        assert!(frame.is_key_frame());
        assert_eq!(frame.parameter_sets.len(), 2);
        assert_eq!(frame.encode(), bytes);
    }

    #[test]
    fn file_v3_fixtures_roundtrip() {
        for f in [
            "file-offer.bin",
            "file-offer-dragged.bin",
            "file-accept.bin",
            "file-refuse.bin",
            "file-entry-file.bin",
            "file-entry-folder.bin",
            "file-entry-link.bin",
            "file-data.bin",
            "file-done.bin",
            "file-landed.bin",
            "file-failed.bin",
            "file-fetch.bin",
            "file-credit.bin",
        ] {
            roundtrip_file(f);
        }
    }
}
