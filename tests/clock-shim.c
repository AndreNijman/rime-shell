/*
 * clock-shim.c: a wall clock that a test can move.
 *
 * Over a sleep the time of day goes on and a program's timers do not. A test
 * can't sleep the machine, so this moves the time of day alone:
 *   LD_PRELOAD=clock-shim.so RIME_CLOCK_SHIFT=<file> quickshell ...
 * The file holds the seconds to add, as text. Test only: nothing loads it.
 */
#define _GNU_SOURCE
#include <fcntl.h>
#include <stdlib.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

int clock_gettime(clockid_t id, struct timespec *ts) {
    int r = (int)syscall(SYS_clock_gettime, id, ts);
    const char *path;
    if (r == 0 && id == CLOCK_REALTIME && (path = getenv("RIME_CLOCK_SHIFT"))) {
        char b[24] = {0};
        int fd = open(path, O_RDONLY | O_CLOEXEC);
        if (fd >= 0) {
            if (read(fd, b, sizeof b - 1) > 0) ts->tv_sec += atol(b);
            close(fd);
        }
    }
    return r;
}
