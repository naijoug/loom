#include "LoomSystem.h"
#include <errno.h>
#include <fcntl.h>
#include <stddef.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>

static int configure(int fd, int peer) {
    if (fd < 0) return -1;
    int one = 1;
    struct timeval timeout = {90, 0};
    uid_t uid;
    gid_t gid;
    if (fcntl(fd, F_SETFD, FD_CLOEXEC) < 0 ||
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one) < 0 ||
        (peer && (getpeereid(fd, &uid, &gid) < 0 || uid != geteuid() ||
         setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof timeout) < 0 ||
         setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof timeout) < 0))) {
        close(fd);
        return -1;
    }
    return fd;
}

static int endpoint(const char *path, int server) {
    struct sockaddr_un addr = {.sun_family = AF_UNIX};
    if (strlcpy(addr.sun_path, path, sizeof addr.sun_path) >= sizeof addr.sun_path) {
        errno = ENAMETOOLONG;
        return -1;
    }
    addr.sun_len = (unsigned char)SUN_LEN(&addr);
    int fd = configure(socket(AF_UNIX, SOCK_STREAM, 0), 0);
    if (fd < 0) return -1;
    int result = server ? bind(fd, (struct sockaddr *)&addr, addr.sun_len)
                        : connect(fd, (struct sockaddr *)&addr, addr.sun_len);
    if (result < 0 || (server && (chmod(path, 0600) < 0 || listen(fd, 64) < 0))) {
        int e = errno;
        close(fd);
        errno = e;
        return -1;
    }
    return server ? fd : configure(fd, 1);
}
int loom_socket_connect(const char *path) { return endpoint(path, 0); }
int loom_socket_listen(const char *path) { return endpoint(path, 1); }
int loom_socket_accept(int listener) { return configure(accept(listener, NULL, NULL), 1); }
