// This small child of the UI/CLI owns the agent process group even if its host dies.
#include "LoomSystem.h"
#include <spawn.h>
#include <libproc.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <signal.h>
#include <unistd.h>
#include <errno.h>
#include <sys/wait.h>
extern char **environ;
static volatile sig_atomic_t stopping;
static void stop(int sig) { stopping = sig; }

// A TUI may create extra foreground/background job-control groups. Only signal
// processes still in the PTY supervisor's own session; shared services that
// have their own session belong to the provider.
static void signal_terminal_jobs(dev_t tty, int sig) {
    int bytes = proc_listpids(PROC_TTY_ONLY, (uint32_t)tty, NULL, 0);
    if (bytes <= 0) return;
    bytes += 32 * sizeof(pid_t);
    pid_t *pids = malloc(bytes);
    if (!pids) return;
    int found = proc_listpids(PROC_TTY_ONLY, (uint32_t)tty, pids, bytes);
    pid_t self = getpid();
    for (int i = 0; i < found / (int)sizeof(pid_t); ++i) {
        pid_t pid = pids[i];
        if (pid > 1 && pid != self && getsid(pid) == self) kill(pid, sig);
    }
    free(pids);
}

static int supervise(int owner, char *const argv[], int terminal) {
    if (owner < 2 || getppid() != owner || !argv[0]) return 1;
    if (terminal) {
        if (setsid() < 0 || ioctl(0, TIOCSCTTY, 0) < 0) return 126;
        signal(SIGHUP, stop);
    }
    signal(SIGTERM, stop);
    signal(SIGINT, stop);
    posix_spawnattr_t attr;
    if (posix_spawnattr_init(&attr)) return 1;
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
    posix_spawnattr_setpgroup(&attr, 0);
    pid_t child;
    int error = posix_spawn(&child, argv[0], NULL, &attr, argv, environ);
    posix_spawnattr_destroy(&attr);
    if (error) return 126;
    if (terminal) {
        if (tcsetpgrp(0, child) < 0) stopping = SIGTERM;
        kill(-child, SIGCONT);
    } else close(0);
    close(1); close(2);
    int status = 0, reaped = 0;
    while (!stopping && getppid() == owner) {
        int result = waitpid(child, &status, WNOHANG);
        if (result == child) { reaped = 1; break; }
        if (result < 0 && errno != EINTR) break;
        usleep(30000);
    }
    struct stat tty;
    int has_tty = terminal && fstat(0, &tty) == 0;
    if (has_tty) signal_terminal_jobs(tty.st_rdev, SIGTERM);
    if (kill(-child, SIGTERM) == 0) {
        for (int i=0; i<20 && kill(-child,0)==0; ++i) {
            if (!reaped && waitpid(child,&status,WNOHANG)==child) reaped=1;
            usleep(25000);
        }
        kill(-child, SIGKILL);
    }
    if (has_tty) signal_terminal_jobs(tty.st_rdev, SIGKILL);
    if (terminal) close(0);
    if (!reaped) while (waitpid(child,&status,0)<0 && errno==EINTR) {}
    return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
}

int loom_supervise(int owner, char *const argv[]) { return supervise(owner, argv, 0); }
int loom_terminal_supervise(int owner, char *const argv[]) { return supervise(owner, argv, 1); }
