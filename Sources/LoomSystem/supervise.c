// This small child of the UI/CLI owns the agent process group even if its host dies.
#include "LoomSystem.h"
#include <spawn.h>
#include <signal.h>
#include <unistd.h>
#include <errno.h>
#include <sys/wait.h>
extern char **environ;
static volatile sig_atomic_t stopping;
static void stop(int sig) { stopping = sig; }

int loom_supervise(int owner, char *const argv[]) {
    if (owner < 2 || getppid() != owner || !argv[0]) return 1;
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
    close(0); close(1); close(2);
    int status = 0, reaped = 0;
    while (!stopping && getppid() == owner) {
        int result = waitpid(child, &status, WNOHANG);
        if (result == child) { reaped = 1; break; }
        if (result < 0 && errno != EINTR) break;
        usleep(30000);
    }
    if (kill(-child, SIGTERM) == 0) {
        for (int i=0; i<20 && kill(-child,0)==0; ++i) {
            if (!reaped && waitpid(child,&status,WNOHANG)==child) reaped=1;
            usleep(25000);
        }
        kill(-child, SIGKILL);
    }
    if (!reaped) while (waitpid(child,&status,0)<0 && errno==EINTR) {}
    return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
}
