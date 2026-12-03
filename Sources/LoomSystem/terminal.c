#include "LoomSystem.h"
#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <signal.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>
#include <util.h>

// Start a fresh copy of the helper, without forking into Swift/Foundation in
// the daemon. The helper becomes a session leader and acquires the slave tty.
int loom_terminal_spawn(const char *cwd, char *const argv[], char *const envp[],
                        int columns, int rows, int *master, int *pid) {
    struct winsize size = {.ws_col = columns, .ws_row = rows};
    int slave;
    if (openpty(master, &slave, NULL, NULL, &size) < 0) return errno;
    posix_spawn_file_actions_t files;
    posix_spawnattr_t attr;
    int e = posix_spawn_file_actions_init(&files);
    if (e) goto cleanup;
    e = posix_spawnattr_init(&attr);
    if (e) goto free_files;
    // A libdispatch worker may block signals on its own thread. A long-lived
    // tty supervisor must start with an independent, unblocked signal mask.
    sigset_t empty, defaults;
    sigemptyset(&empty);
    sigemptyset(&defaults);
    sigaddset(&defaults, SIGTERM);
    sigaddset(&defaults, SIGINT);
    sigaddset(&defaults, SIGHUP);
    sigaddset(&defaults, SIGPIPE);
    e = posix_spawnattr_setflags(&attr, POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF);
    if (!e) e = posix_spawnattr_setsigmask(&attr, &empty);
    if (!e) e = posix_spawnattr_setsigdefault(&attr, &defaults);
    for (int fd = 0; fd < 3 && !e; fd++)
        e = posix_spawn_file_actions_adddup2(&files, slave, fd);
    if (!e) e = posix_spawn_file_actions_addchdir_np(&files, cwd);
    if (!e && (fcntl(*master, F_SETFD, FD_CLOEXEC) < 0 ||
               fcntl(*master, F_SETFL, O_NONBLOCK) < 0)) e = errno;
    if (!e) e = posix_spawn(pid, argv[0], &files, &attr, argv, envp);
    posix_spawnattr_destroy(&attr);
free_files:
    posix_spawn_file_actions_destroy(&files);
cleanup:
    close(slave);
    if (e) close(*master);
    return e;
}

int loom_terminal_resize(int master, int columns, int rows) {
    struct winsize size = {.ws_col = columns, .ws_row = rows};
    return ioctl(master, TIOCSWINSZ, &size);
}
