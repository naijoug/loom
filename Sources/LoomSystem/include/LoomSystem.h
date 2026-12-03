#include <sqlite3.h>
int loom_supervise(int owner, char *const argv[]);
// Bounded login-shell probe. Returns stdout size, or negative on failure.
int loom_capture_shell(const char *shell, char *const argv[], char *const envp[],
                       const char *cwd, char *out, int capacity, int timeout_ms);
