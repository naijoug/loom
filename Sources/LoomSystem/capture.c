#include "LoomSystem.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static long long now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000LL + t.tv_nsec / 1000000;
}

// Capture stdout only. Login scripts may block, print banners or leave descendants
// holding the pipe. Give the whole group one deadline, including after shell exit.
int loom_capture_shell(const char *shell, char *const argv[], char *const envp[],
                       const char *cwd, char *out, int capacity, int timeout_ms) {
    int fd[2];
    if (pipe(fd) != 0) return -1;
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attr;
    if (posix_spawn_file_actions_init(&actions)) { close(fd[0]); close(fd[1]); return -1; }
    if (posix_spawnattr_init(&attr)) {
        posix_spawn_file_actions_destroy(&actions);
        close(fd[0]); close(fd[1]); return -1;
    }
    int setup = posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT)
        || posix_spawnattr_setpgroup(&attr, 0)
        || posix_spawn_file_actions_addchdir_np(&actions, cwd)
        || posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        || posix_spawn_file_actions_adddup2(&actions, fd[1], 1)
        || posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0);
    pid_t pid = -1;
    int error = setup ? EINVAL : posix_spawn(&pid, shell, &actions, &attr, argv, envp);
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&actions);
    close(fd[1]);
    if (error) { close(fd[0]); return -1; }
    long long end = now_ms() + timeout_ms;
    int used = 0, result = -2, status = 0, eof = 0;
    while (now_ms() < end) {
        if (eof) {
            siginfo_t info = {0};
            if (waitid(P_PID, (id_t)pid, &info, WEXITED | WNOHANG | WNOWAIT) == 0 && info.si_pid == pid) {
                result = info.si_code == CLD_EXITED && info.si_status == 0 ? used : -1;
                break;
            }
        }
        struct pollfd readfd = {eof ? -1 : fd[0], POLLIN, 0};
        if (poll(&readfd, 1, 20) <= 0) continue;
        if (used == capacity) { result = -3; break; }
        ssize_t n = read(fd[0], out + used, (size_t)(capacity - used));
        if (n == 0) eof = 1;
        else if (n > 0) used += (int)n;
        else if (errno != EINTR) { result = -1; break; }
    }
    close(fd[0]);
    // The unreaped leader reserves this PGID until its startup-script children are signalled.
    kill(-pid, SIGKILL);
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
    return result;
}
