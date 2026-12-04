#include <sqlite3.h>
int loom_supervise(int owner, char *const argv[]);
// Bounded login-shell probe. Returns stdout size, or negative on failure.
int loom_capture_shell(const char *shell, char *const argv[], char *const envp[],
                       const char *cwd, char *out, int capacity, int timeout_ms);
int loom_socket_connect(const char *path);
int loom_socket_listen(const char *path);
int loom_socket_accept(int listener);
int loom_terminal_spawn(const char *cwd, char *const argv[], char *const envp[],
                        int columns, int rows, int *master, int *pid);
int loom_terminal_supervise(int owner, char *const argv[]);
int loom_terminal_resize(int master, int columns, int rows);
