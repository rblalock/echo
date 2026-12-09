//! Maps Linux/winit physical KeyCodes and modifiers to macOS Carbon virtual keycodes (`kVK_*`).

use crate::wire::modifiers;
use winit::keyboard::{KeyCode, ModifiersState};

/// How Linux modifiers map to macOS Command / Option.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CmdKeyMode {
    /// Alt -> macOS Command, Super -> macOS Option (recommended on Hyprland/Omarchy so
    /// Cmd+C / Cmd+V / Cmd+W / Cmd+Space / Cmd+Tab never collide with Hyprland Super bindings).
    Alt,
    /// Super -> macOS Command, Alt -> macOS Option (1:1 physical Mac layout).
    Super,
}

/// Converts a `winit::keyboard::KeyCode` to macOS virtual keycode (`CGKeyCode` / Carbon `kVK_*`).
pub fn to_macos_keycode(code: KeyCode, cmd_mode: CmdKeyMode) -> Option<u16> {
    let kvk = match code {
        // Letters (ANSI layout physical positions)
        KeyCode::KeyA => 0x00,
        KeyCode::KeyS => 0x01,
        KeyCode::KeyD => 0x02,
        KeyCode::KeyF => 0x03,
        KeyCode::KeyH => 0x04,
        KeyCode::KeyG => 0x05,
        KeyCode::KeyZ => 0x06,
        KeyCode::KeyX => 0x07,
        KeyCode::KeyC => 0x08,
        KeyCode::KeyV => 0x09,
        KeyCode::KeyB => 0x0B,
        KeyCode::KeyQ => 0x0C,
        KeyCode::KeyW => 0x0D,
        KeyCode::KeyE => 0x0E,
        KeyCode::KeyR => 0x0F,
        KeyCode::KeyY => 0x10,
        KeyCode::KeyT => 0x11,
        KeyCode::KeyO => 0x1F,
        KeyCode::KeyU => 0x20,
        KeyCode::KeyI => 0x22,
        KeyCode::KeyP => 0x23,
        KeyCode::KeyL => 0x25,
        KeyCode::KeyJ => 0x26,
        KeyCode::KeyK => 0x28,
        KeyCode::KeyN => 0x2D,
        KeyCode::KeyM => 0x2E,

        // Digits & symbols
        KeyCode::Digit1 => 0x12,
        KeyCode::Digit2 => 0x13,
        KeyCode::Digit3 => 0x14,
        KeyCode::Digit4 => 0x15,
        KeyCode::Digit6 => 0x16,
        KeyCode::Digit5 => 0x17,
        KeyCode::Equal => 0x18,
        KeyCode::Digit9 => 0x19,
        KeyCode::Digit7 => 0x1A,
        KeyCode::Minus => 0x1B,
        KeyCode::Digit8 => 0x1C,
        KeyCode::Digit0 => 0x1D,
        KeyCode::BracketRight => 0x1E,
        KeyCode::BracketLeft => 0x21,
        KeyCode::Quote => 0x27,
        KeyCode::Semicolon => 0x29,
        KeyCode::Backslash => 0x2A,
        KeyCode::Comma => 0x2B,
        KeyCode::Slash => 0x2C,
        KeyCode::Period => 0x2F,
        KeyCode::Backquote => 0x32,
        KeyCode::IntlBackslash => 0x0A,

        // Editing / whitespace
        KeyCode::Enter => 0x24,
        KeyCode::Tab => 0x30,
        KeyCode::Space => 0x31,
        KeyCode::Backspace => 0x33,
        KeyCode::Escape => 0x35,
        KeyCode::Delete => 0x75,
        KeyCode::Home => 0x73,
        KeyCode::End => 0x77,
        KeyCode::PageUp => 0x74,
        KeyCode::PageDown => 0x79,

        // Arrows
        KeyCode::ArrowLeft => 0x7B,
        KeyCode::ArrowRight => 0x7C,
        KeyCode::ArrowDown => 0x7D,
        KeyCode::ArrowUp => 0x7E,

        // Modifiers
        KeyCode::ShiftLeft => 0x38,
        KeyCode::ShiftRight => 0x3C,
        KeyCode::ControlLeft => 0x3B,
        KeyCode::ControlRight => 0x3E,
        KeyCode::CapsLock => 0x39,
        KeyCode::Fn => 0x3F,
        KeyCode::AltLeft => match cmd_mode {
            CmdKeyMode::Alt => 0x37,   // kVK_Command
            CmdKeyMode::Super => 0x3A, // kVK_Option
        },
        KeyCode::AltRight => match cmd_mode {
            CmdKeyMode::Alt => 0x36,   // kVK_RightCommand
            CmdKeyMode::Super => 0x3D, // kVK_RightOption
        },
        KeyCode::SuperLeft => match cmd_mode {
            CmdKeyMode::Alt => 0x3A,   // kVK_Option
            CmdKeyMode::Super => 0x37, // kVK_Command
        },
        KeyCode::SuperRight => match cmd_mode {
            CmdKeyMode::Alt => 0x3D,   // kVK_RightOption
            CmdKeyMode::Super => 0x36, // kVK_RightCommand
        },

        // Function keys
        KeyCode::F1 => 0x7A,
        KeyCode::F2 => 0x78,
        KeyCode::F3 => 0x63,
        KeyCode::F4 => 0x76,
        KeyCode::F5 => 0x60,
        KeyCode::F6 => 0x61,
        KeyCode::F7 => 0x62,
        KeyCode::F8 => 0x64,
        KeyCode::F9 => 0x65,
        KeyCode::F10 => 0x6D,
        KeyCode::F11 => 0x67,
        KeyCode::F12 => 0x6F,
        KeyCode::F13 => 0x69,
        KeyCode::F14 => 0x6B,
        KeyCode::F15 => 0x71,
        KeyCode::F16 => 0x6A,
        KeyCode::F17 => 0x40,
        KeyCode::F18 => 0x4F,
        KeyCode::F19 => 0x50,
        KeyCode::F20 => 0x5A,

        // Numpad
        KeyCode::NumpadDecimal => 0x41,
        KeyCode::NumpadMultiply => 0x43,
        KeyCode::NumpadAdd => 0x45,
        KeyCode::NumLock => 0x47,
        KeyCode::NumpadDivide => 0x4B,
        KeyCode::NumpadEnter => 0x4C,
        KeyCode::NumpadSubtract => 0x4E,
        KeyCode::NumpadEqual => 0x51,
        KeyCode::Numpad0 => 0x52,
        KeyCode::Numpad1 => 0x53,
        KeyCode::Numpad2 => 0x54,
        KeyCode::Numpad3 => 0x55,
        KeyCode::Numpad4 => 0x56,
        KeyCode::Numpad5 => 0x57,
        KeyCode::Numpad6 => 0x58,
        KeyCode::Numpad7 => 0x59,
        KeyCode::Numpad8 => 0x5B,
        KeyCode::Numpad9 => 0x5C,

        _ => return None,
    };
    Some(kvk)
}

pub fn to_echo_modifiers(state: ModifiersState, cmd_mode: CmdKeyMode) -> u8 {
    let mut out = 0u8;
    if state.shift_key() {
        out |= modifiers::SHIFT;
    }
    if state.control_key() {
        out |= modifiers::CONTROL;
    }
    match cmd_mode {
        CmdKeyMode::Alt => {
            if state.alt_key() {
                out |= modifiers::COMMAND;
            }
            if state.super_key() {
                out |= modifiers::OPTION;
            }
        }
        CmdKeyMode::Super => {
            if state.super_key() {
                out |= modifiers::COMMAND;
            }
            if state.alt_key() {
                out |= modifiers::OPTION;
            }
        }
    }
    out
}

/// Returns true if this key press is a macOS Paste chord (⌘V).
pub fn is_cmd_v(mac_code: u16, echo_mods: u8) -> bool {
    mac_code == 0x09 && (echo_mods & modifiers::COMMAND != 0)
}

/// Returns the Echo modifier bit corresponding to a physical modifier key, so modifier key
/// press/release events carry exact flags even before `winit`'s `ModifiersChanged` fires.
pub fn modifier_bit_for_key(code: KeyCode, cmd_mode: CmdKeyMode) -> Option<u8> {
    match code {
        KeyCode::ShiftLeft | KeyCode::ShiftRight => Some(modifiers::SHIFT),
        KeyCode::ControlLeft | KeyCode::ControlRight => Some(modifiers::CONTROL),
        KeyCode::CapsLock => Some(modifiers::CAPS_LOCK),
        KeyCode::Fn => Some(modifiers::FUNCTION),
        KeyCode::AltLeft | KeyCode::AltRight => Some(match cmd_mode {
            CmdKeyMode::Alt => modifiers::COMMAND,
            CmdKeyMode::Super => modifiers::OPTION,
        }),
        KeyCode::SuperLeft | KeyCode::SuperRight => Some(match cmd_mode {
            CmdKeyMode::Alt => modifiers::OPTION,
            CmdKeyMode::Super => modifiers::COMMAND,
        }),
        _ => None,
    }
}
