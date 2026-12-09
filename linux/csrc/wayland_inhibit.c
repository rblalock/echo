#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef ECHO_HAVE_WAYLAND_INHIBIT
#include <wayland-client.h>
#include "keyboard-shortcuts-inhibit-unstable-v1-client-protocol.h"

typedef struct EchoWlInhibitor {
    struct wl_display *display;
    struct wl_surface *surface;
    struct wl_seat *seat;
    struct zwp_keyboard_shortcuts_inhibit_manager_v1 *manager;
    struct zwp_keyboard_shortcuts_inhibitor_v1 *inhibitor;
} EchoWlInhibitor;

static void registry_global(
    void *data,
    struct wl_registry *registry,
    uint32_t name,
    const char *interface,
    uint32_t version
) {
    EchoWlInhibitor *st = (EchoWlInhibitor *)data;
    (void)version;
    if (!st->manager && strcmp(interface, zwp_keyboard_shortcuts_inhibit_manager_v1_interface.name) == 0) {
        st->manager = wl_registry_bind(
            registry,
            name,
            &zwp_keyboard_shortcuts_inhibit_manager_v1_interface,
            1
        );
    } else if (!st->seat && strcmp(interface, wl_seat_interface.name) == 0) {
        st->seat = wl_registry_bind(registry, name, &wl_seat_interface, 1);
    }
}

static void registry_global_remove(void *data, struct wl_registry *registry, uint32_t name) {
    (void)data;
    (void)registry;
    (void)name;
}

static const struct wl_registry_listener g_registry_listener = {
    .global = registry_global,
    .global_remove = registry_global_remove,
};

EchoWlInhibitor *echo_wl_inhibit_create(void *wl_display_ptr, void *wl_surface_ptr) {
    if (!wl_display_ptr || !wl_surface_ptr) {
        return NULL;
    }

    EchoWlInhibitor *st = calloc(1, sizeof(EchoWlInhibitor));
    if (!st) {
        return NULL;
    }
    st->display = (struct wl_display *)wl_display_ptr;
    st->surface = (struct wl_surface *)wl_surface_ptr;

    // Bind globals on a private queue so winit's own Wayland event queue is never touched.
    struct wl_event_queue *queue = wl_display_create_queue(st->display);
    if (!queue) {
        free(st);
        return NULL;
    }

    struct wl_display *wrapped = wl_proxy_create_wrapper(st->display);
    wl_proxy_set_queue((struct wl_proxy *)wrapped, queue);
    struct wl_registry *registry = wl_display_get_registry(wrapped);
    wl_registry_add_listener(registry, &g_registry_listener, st);
    wl_display_roundtrip_queue(st->display, queue);

    if (st->manager) {
        wl_proxy_set_queue((struct wl_proxy *)st->manager, NULL);
    }
    if (st->seat) {
        wl_proxy_set_queue((struct wl_proxy *)st->seat, NULL);
    }

    wl_registry_destroy(registry);
    wl_proxy_wrapper_destroy(wrapped);
    wl_event_queue_destroy(queue);

    if (!st->manager || !st->seat) {
        if (st->manager) zwp_keyboard_shortcuts_inhibit_manager_v1_destroy(st->manager);
        if (st->seat) wl_seat_destroy(st->seat);
        free(st);
        return NULL;
    }

    return st;
}

int32_t echo_wl_inhibit_set(EchoWlInhibitor *st, int32_t enabled) {
    if (!st || !st->manager || !st->seat || !st->surface) {
        return 0;
    }
    if (enabled) {
        if (!st->inhibitor) {
            st->inhibitor = zwp_keyboard_shortcuts_inhibit_manager_v1_inhibit_shortcuts(
                st->manager,
                st->surface,
                st->seat
            );
            wl_display_flush(st->display);
        }
        return st->inhibitor != NULL ? 1 : 0;
    } else {
        if (st->inhibitor) {
            zwp_keyboard_shortcuts_inhibitor_v1_destroy(st->inhibitor);
            st->inhibitor = NULL;
            wl_display_flush(st->display);
        }
        return 0;
    }
}

void echo_wl_inhibit_destroy(EchoWlInhibitor *st) {
    if (!st) return;
    if (st->inhibitor) {
        zwp_keyboard_shortcuts_inhibitor_v1_destroy(st->inhibitor);
        st->inhibitor = NULL;
    }
    if (st->manager) {
        zwp_keyboard_shortcuts_inhibit_manager_v1_destroy(st->manager);
        st->manager = NULL;
    }
    if (st->seat) {
        wl_seat_destroy(st->seat);
        st->seat = NULL;
    }
    if (st->display) {
        wl_display_flush(st->display);
    }
    free(st);
}
#else
typedef struct EchoWlInhibitor { int dummy; } EchoWlInhibitor;
EchoWlInhibitor *echo_wl_inhibit_create(void *d, void *s) { (void)d; (void)s; return NULL; }
int32_t echo_wl_inhibit_set(EchoWlInhibitor *st, int32_t e) { (void)st; (void)e; return 0; }
void echo_wl_inhibit_destroy(EchoWlInhibitor *st) { (void)st; }
#endif
