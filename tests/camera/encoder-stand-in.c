// Stands in for the phone's video encoder (s5p-mfc) and for shared memory, by LD_PRELOAD: it holds a program to the
// order of calls the driver wants, and ffmpeg makes a real film of the pictures. STAND_IN_BREAK=quiet: it stops after 40.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/dma-buf.h>
#include <linux/dma-heap.h>
#include <linux/videodev2.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#define SAY(...) do { fprintf(stderr, "stand-in: " __VA_ARGS__); fputc('\n', stderr); abort(); } while (0)
extern char **environ;
enum { ROOM = 3 << 20, MOST = 64 };
typedef struct { int at[MOST], n; } List;
static void add(List *l, int v) { if (l->n == MOST) SAY("too many buffers"); l->at[l->n++] = v; }
static int first(List *l) { const int v = l->at[0]; memmove(l->at, l->at + 1, sizeof(int) * (size_t)--l->n); return v; }
static int device = -1, heap = -1, filmFormat, on[2], ending, closed, ended, w, h, fps = 30, stride, queued[2][MOST], fds[MOST], to = -1, from = -1, taken, made;
static uint32_t size, sizes[MOST], flags[MOST];
static List in, out, doneIn, doneOut;
static uint8_t *film, *got; static size_t have;

static int (*realOpen)(const char *, int, ...);
static int (*realPoll)(struct pollfd *, nfds_t, int);
static int (*realIoctl)(int, unsigned long, ...);
// On first use: other libraries open files before this one is set up.
static void find(void) { if (realIoctl) return; realOpen = dlsym(RTLD_NEXT, "open"); realPoll = dlsym(RTLD_NEXT, "poll"); realIoctl = dlsym(RTLD_NEXT, "ioctl"); }

static void begin(void)
{
    int a[2], b[2]; char wh[32], rate[16]; pid_t child;
    if (pipe2(a, O_CLOEXEC) || pipe2(b, O_CLOEXEC)) SAY("no pipes");
    snprintf(wh, sizeof wh, "%dx%d", w, h); snprintf(rate, sizeof rate, "%d", fps);
    char *argv[] = { "ffmpeg", "-v", "error", "-f", "rawvideo", "-pix_fmt", "nv12", "-s", wh, "-r", rate, "-i", "pipe:0", "-c:v", "libx265", "-preset", "ultrafast", "-tune", "zerolatency", "-crf", "18",
        "-x265-params", "aud=1:repeat-headers=1:keyint=30:frame-threads=1:log-level=error", "-f", "hevc", "-flush_packets", "1", "pipe:1", NULL };
    posix_spawn_file_actions_t f; posix_spawn_file_actions_init(&f); posix_spawn_file_actions_adddup2(&f, a[0], 0); posix_spawn_file_actions_adddup2(&f, b[1], 1);
    unsetenv("LD_PRELOAD");
    if (posix_spawnp(&child, "ffmpeg", &f, NULL, argv, environ)) SAY("no ffmpeg");
    close(a[0]); close(b[1]); to = a[1]; from = b[0];
    fcntl(from, F_SETFL, O_NONBLOCK); fcntl(to, F_SETPIPE_SZ, 1 << 20);
    got = malloc(16u << 20);
}
static void piece(size_t n, int whole)
{
    if (n > ROOM) SAY("a piece of %zu bytes", n);
    const int d = first(&out); memcpy(film + (size_t)d * ROOM, got, n); memmove(got, got + n, have -= n);
    sizes[d] = (uint32_t)n; flags[d] = whole ? V4L2_BUF_FLAG_KEYFRAME : V4L2_BUF_FLAG_PFRAME; add(&doneOut, d); made++;
}
// Each picture's piece begins with a mark (an access unit delimiter); the next one's shows where it ends.
static size_t next(size_t i) { for (; i + 4 < have; i++) if (!got[i] && !got[i + 1] && got[i + 2] == 1 && got[i + 3] == 0x46) return i && !got[i - 1] ? i - 1 : i; return 0; }
static int whole(size_t n) { for (size_t i = 0; i + 4 < n; i++) if (!got[i] && !got[i + 1] && got[i + 2] == 1 && ((got[i + 3] >> 1) == 19 || (got[i + 3] >> 1) == 20)) return 1; return 0; }
static void work(void)
{
    if (!on[0] || !on[1]) return;
    const char *b = getenv("STAND_IN_BREAK");
    while (in.n && taken - made < 2 && !(b && taken >= 40)) {
        const int s = first(&in); const uint8_t *p = mmap(NULL, size, PROT_READ, MAP_SHARED, fds[s], 0); if (p == MAP_FAILED) SAY("a picture that isn't there");
        for (int y = 0; y < h * 3 / 2; y++) for (int x = 0; x < w;) { const ssize_t n = write(to, p + (size_t)y * (size_t)stride + x, (size_t)(w - x)); if (n < 0) SAY("ffmpeg went"); x += (int)n; }
        munmap((void *)p, size); taken++; add(&doneIn, s);
    }
    if (ending && !in.n && !closed) { close(to); closed = 1; }
    ssize_t n; while ((n = read(from, got + have, (16u << 20) - have)) > 0) have += (size_t)n;
    for (size_t e; out.n && (e = next(4));) piece(e, whole(e));
    if (closed && !n && out.n && have && !next(4)) piece(have, whole(have));
    if (closed && !n && !have && out.n && !ended) { ended = 1; const int d = first(&out); sizes[d] = 0; flags[d] = V4L2_BUF_FLAG_LAST; add(&doneOut, d); }
}

int open(const char *p, int f, ...)
{
    va_list a; va_start(a, f); const int m = va_arg(a, int); va_end(a);
    find();
    if (!strcmp(p, "/dev/video3")) {
        // One film after the other.
        in.n = out.n = doneIn.n = doneOut.n = filmFormat = on[0] = on[1] = ending = closed = ended = taken = made = 0; have = 0; memset(queued, 0, sizeof queued);
        device = memfd_create("film", MFD_CLOEXEC); if (ftruncate(device, (off_t)ROOM * 6)) SAY("no memory"); film = mmap(NULL, (size_t)ROOM * 6, PROT_READ | PROT_WRITE, MAP_SHARED, device, 0); return device; }
    if (!strcmp(p, "/dev/dma_heap/system")) return heap = realOpen("/dev/null", O_RDWR | O_CLOEXEC);
    return realOpen(p, f, m);
}
int open64(const char *p, int f, ...) { va_list a; va_start(a, f); const int m = va_arg(a, int); va_end(a); return open(p, f, m); }
int __open_2(const char *p, int f) { return open(p, f); }
int __open64_2(const char *p, int f) { return open(p, f); }

int poll(struct pollfd *p, nfds_t n, int ms)
{
    find();
    int mine = -1; for (nfds_t i = 0; i < n; i++) if (device >= 0 && p[i].fd == device) mine = (int)i;
    if (mine < 0) return realPoll(p, n, ms);
    for (int waited = 0;; waited += 2) {
        work();
        p[mine].fd = -1; int r = realPoll(p, n, 0); p[mine].fd = device;
        p[mine].revents = (short)(((doneIn.n ? POLLOUT : 0) | (doneOut.n ? POLLIN : 0)) & p[mine].events);
        r += p[mine].revents != 0;
        if (r || (ms >= 0 && waited >= ms)) return r;
        nanosleep(&(struct timespec) { 0, 2000000 }, NULL);
    }
}
int __poll_chk(struct pollfd *p, nfds_t n, int ms, size_t room) { (void)room; return poll(p, n, ms); }

int ioctl(int fd, unsigned long what, ...)
{
    va_list va; va_start(va, what); void *arg = va_arg(va, void *); va_end(va);
    find();
    if (heap >= 0 && what == DMA_HEAP_IOCTL_ALLOC) { struct dma_heap_allocation_data *a = arg; a->fd = (uint32_t)memfd_create("picture", MFD_CLOEXEC); return ftruncate((int)a->fd, (off_t)a->len); }
    if (what == DMA_BUF_IOCTL_SYNC) return 0;
    if (device < 0 || fd != device) return realIoctl(fd, what, arg);
    struct v4l2_buffer *b = arg; const uint32_t FILM = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
    switch (what) {
    case VIDIOC_QUERYCAP: ((struct v4l2_capability *)arg)->device_caps = V4L2_CAP_VIDEO_M2M_MPLANE; return 0;
    case VIDIOC_ENUM_FMT: { struct v4l2_fmtdesc *d = arg; if (d->index) break; d->pixelformat = V4L2_PIX_FMT_HEVC; return 0; }
    case VIDIOC_S_FMT: {
        struct v4l2_format *f = arg; struct v4l2_pix_format_mplane *m = &f->fmt.pix_mp;
        if (f->type == FILM) { filmFormat = 1; return 0; }
        if (!filmFormat) SAY("the film's format comes first");
        w = (int)m->width; h = (int)m->height; stride = (w + 63) / 64 * 64; size = (uint32_t)(stride * h * 3 / 2 + 8 * stride + 256);
        m->plane_fmt[0].bytesperline = (uint32_t)stride; m->plane_fmt[0].sizeimage = size; return 0; }
    case VIDIOC_S_PARM: fps = (int)((struct v4l2_streamparm *)arg)->parm.output.timeperframe.denominator; return 0;
    case VIDIOC_REQBUFS: return 0;
    case VIDIOC_QUERYBUF: b->m.planes[0].length = ROOM; b->m.planes[0].m.mem_offset = b->index * ROOM; return 0;
    case VIDIOC_QBUF: {
        const int f = b->type == FILM; if (queued[f][b->index]++) SAY("%s %u is there already", f ? "film buffer" : "picture", b->index);
        if (f) { add(&out, (int)b->index); return 0; }
        if (ending) SAY("a picture after the end");
        if (b->m.planes[0].bytesused != size) SAY("a picture of %u bytes, not %u", b->m.planes[0].bytesused, size);
        fds[b->index] = b->m.planes[0].m.fd; add(&in, (int)b->index); return 0; }
    case VIDIOC_DQBUF: {
        const int f = b->type == FILM; List *l = f ? &doneOut : &doneIn; if (!l->n) { errno = EAGAIN; return -1; }
        const int i = first(l); queued[f][i] = 0; b->index = (uint32_t)i; b->flags = f ? flags[i] : 0; b->m.planes[0].bytesused = f ? sizes[i] : size; return 0; }
    case VIDIOC_STREAMON: {
        const int f = *(uint32_t *)arg == FILM; if (f && in.n < 8) { errno = ENOBUFS; return -1; }
        if (!f && !on[1]) SAY("the film's side starts first");
        on[f] = 1; if (!f) begin(); return 0; }
    case VIDIOC_ENCODER_CMD: if (((struct v4l2_encoder_cmd *)arg)->cmd != V4L2_ENC_CMD_STOP) break; ending = 1; return 0;
    case VIDIOC_S_EXT_CTRLS: errno = EINVAL; return -1;      // it lacks every wish
    default: break; }
    errno = EINVAL; return -1;
}
