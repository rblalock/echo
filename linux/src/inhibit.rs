//! Wayland `zwp_keyboard_shortcuts_inhibit_v1` wrapper so Hyprland/Omarchy forwards
//! Super/Alt/Ctrl shortcuts (⌘Space, ⌘C, ⌘V, ⌘W, ⌘Tab, etc.) straight to the Mac.

use raw_window_handle::{HasDisplayHandle, HasWindowHandle, RawDisplayHandle, RawWindowHandle};
use std::ffi::c_void;
use winit::window::Window;

unsafe extern "C" {
    fn echo_wl_inhibit_create(wl_display: *mut c_void, wl_surface: *mut c_void) -> *mut c_void;
    fn echo_wl_inhibit_set(handle: *mut c_void, enabled: i32) -> i32;
    fn echo_wl_inhibit_destroy(handle: *mut c_void);
}

pub struct ShortcutInhibitor {
    raw: *mut c_void,
    active: bool,
}

impl ShortcutInhibitor {
    /// Creates a Wayland shortcut inhibitor bound to `window`'s `wl_surface`, if running on Wayland
    /// and supported by the compositor (Hyprland, Sway, GNOME, KDE).
    pub fn for_window(window: &Window) -> Option<Self> {
        let RawDisplayHandle::Wayland(dh) = window.display_handle().ok()?.as_raw() else {
            return None;
        };
        let RawWindowHandle::Wayland(wh) = window.window_handle().ok()?.as_raw() else {
            return None;
        };
        let raw = unsafe { echo_wl_inhibit_create(dh.display.as_ptr(), wh.surface.as_ptr()) };
        if raw.is_null() {
            return None;
        }
        Some(Self { raw, active: false })
    }

    pub fn set_active(&mut self, enabled: bool) -> bool {
        let rc = unsafe { echo_wl_inhibit_set(self.raw, i32::from(enabled)) };
        self.active = rc != 0;
        self.active
    }

    pub fn is_active(&self) -> bool {
        self.active
    }
}

impl Drop for ShortcutInhibitor {
    fn drop(&mut self) {
        if !self.raw.is_null() {
            unsafe { echo_wl_inhibit_destroy(self.raw) };
            self.raw = std::ptr::null_mut();
        }
    }
}
