/*
 * mobile-touch-shim.c — a touchscreen for a headless wlroots compositor.
 *
 * wlroots' headless backend has no input devices, and Wayland has no protocol
 * for injecting touch (zwlr_virtual_pointer_v1 is a mouse). A phone shell
 * driven by a mouse proves nothing about touch: grabs, hit testing across layer
 * surfaces and the absence of hover are all different. So the phone suite
 * preloads this into labwc. It adds one wlr_touch device to the compositor's
 * own backend, and every event then takes the path a real panel's would:
 * wlr_touch -> labwc's seat -> wl_touch -> the client.
 *
 *   LD_PRELOAD=mobile-touch-shim.so RIME_TOUCH_FIFO=<fifo> labwc
 *
 * One command per line on the FIFO; positions are 0..1 of the output:
 *   down <id> <x> <y>    move <id> <x> <y>    up <id>
 *
 * What labwc starts does not get it: a nix-built one's libraries would stop
 * the host's own programs there.
 *
 * Test only: nothing in the shell or in any package loads it.
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <wayland-server-core.h>
#include <wlr/backend.h>
#include <wlr/interfaces/wlr_touch.h>
#include <wlr/types/wlr_touch.h>

static struct wlr_backend *backend;
static struct wlr_touch touch;
static const struct wlr_touch_impl impl = { .name = "rime-test-touch" };
static char buf[4096];
static size_t used;

static uint32_t now_msec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint32_t)(ts.tv_sec * 1000 + ts.tv_nsec / 1000000);
}

static void run_line(const char *line) {
    int id;
    double x, y;
    if (sscanf(line, "down %d %lf %lf", &id, &x, &y) == 3) {
        struct wlr_touch_down_event e = {
            .touch = &touch, .time_msec = now_msec(), .touch_id = id, .x = x, .y = y };
        wl_signal_emit_mutable(&touch.events.down, &e);
    } else if (sscanf(line, "move %d %lf %lf", &id, &x, &y) == 3) {
        struct wlr_touch_motion_event e = {
            .touch = &touch, .time_msec = now_msec(), .touch_id = id, .x = x, .y = y };
        wl_signal_emit_mutable(&touch.events.motion, &e);
    } else if (sscanf(line, "up %d", &id) == 1) {
        struct wlr_touch_up_event e = {
            .touch = &touch, .time_msec = now_msec(), .touch_id = id };
        wl_signal_emit_mutable(&touch.events.up, &e);
    } else {
        fprintf(stderr, "touch-shim: bad command: %s\n", line);
        return;
    }
    wl_signal_emit_mutable(&touch.events.frame, NULL);
}

static int on_readable(int fd, uint32_t mask, void *data) {
    (void)mask;
    (void)data;
    ssize_t n = read(fd, buf + used, sizeof(buf) - used - 1);
    if (n <= 0)
        return 0;
    used += (size_t)n;
    buf[used] = '\0';
    char *start = buf, *nl;
    while ((nl = strchr(start, '\n'))) {
        *nl = '\0';
        run_line(start);
        start = nl + 1;
    }
    used = strlen(start);
    memmove(buf, start, used + 1);
    if (used == sizeof(buf) - 1)
        used = 0; /* a line longer than the buffer is not one of ours */
    return 0;
}

/* After the compositor has started listening for input devices. */
static int on_ready(void *data) {
    (void)data;
    wlr_touch_init(&touch, &impl, "rime-test-touch");
    wl_signal_emit_mutable(&backend->events.new_input, &touch.base);
    fprintf(stderr, "touch-shim: touchscreen added\n");
    return 0;
}

struct wlr_backend *wlr_backend_autocreate(struct wl_event_loop *loop,
                                           struct wlr_session **session) {
    struct wlr_backend *(*real)(struct wl_event_loop *, struct wlr_session **) =
        dlsym(RTLD_NEXT, "wlr_backend_autocreate");
    backend = real(loop, session);
    unsetenv("LD_PRELOAD");
    const char *path = getenv("RIME_TOUCH_FIFO");
    if (!backend || !path)
        return backend;
    /* Read-write, so the FIFO never reads end-of-file between two writers. */
    int fd = open(path, O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) {
        fprintf(stderr, "touch-shim: %s: %s\n", path, strerror(errno));
        return backend;
    }
    wl_event_loop_add_fd(loop, fd, WL_EVENT_READABLE, on_readable, NULL);
    struct wl_event_source *t = wl_event_loop_add_timer(loop, on_ready, NULL);
    wl_event_source_timer_update(t, 300);
    return backend;
}
