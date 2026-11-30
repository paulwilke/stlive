/*
 * stl - the stlive launcher. Speaks STL1 with the Pharo control image (see StlConnection's class comment):
 * sends the command line, prints what comes back, exits with the image's exit code. Nothing else.
 *
 * Build: cc -O2 -o stl stl.c
 * State: $STL_HOME/ctl.json (default ~/.stl) holds port, token and pid. When the control image is not running,
 * $STL_HOME/start-control.sh starts it (that script serialises concurrent starts with a lock).
 *
 * Exit codes: the image's code (its low 8 bits, as exit(2) keeps them); 3 = control image unreachable or protocol
 * error. SIGINT/SIGTERM/SIGHUP, and a reader that closed stdout (SIGPIPE): a cancel is sent to the image, then the
 * launcher dies from that signal itself (default disposition), as the Rust CLI does, so a shell loop stops on Ctrl-C.
 * A command that sent 'h' handles SIGINT/SIGTERM itself (`test run --fresh`, as the Rust CLI does): they are
 * forwarded as 'C<n>' and the launcher keeps printing until the image's exit code; further SIGINT/SIGTERM are ignored.
 * From the 'h' on they are caught even when they were ignored on entry (a background job of a script), as Rust's
 * signal_hook does. Output errors as Rust's std: EBADF is a sink, EPIPE dies from SIGPIPE, any other error is the
 * println! panic (exit 101). Without a working directory (removed) an empty 'd' record is sent.
 *
 * Files named on the command line are opened here, in the caller's process and cwd (so /dev/stdin, /dev/fd/N,
 * <(...) and FIFOs work, and only this process waits): 'r<hex path>' asks for a file's bytes (answer '<count>' LF
 * <bytes>, or '!' <io::Error text> LF), 'l<hex path> <line>' appends a line to a call log (create_dir_all of the
 * parent, then append; errors ignored, as in Rust's write_log).
 */
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <arpa/inet.h>
#include <pthread.h>
#if defined(__linux__)
#include <sys/syscall.h>
#endif

extern char **environ;
static volatile sig_atomic_t got_signal = 0;
static int sock = -1;
static int graceful = 0;  /* the command handles SIGINT/SIGTERM itself ('h') */
static int forwarded = 0; /* a SIGINT/SIGTERM has been forwarded to it */

static void on_signal(int sig) { got_signal = sig; }

static void die(int code, const char *msg) {
    fprintf(stderr, "stl: %s\n", msg);
    exit(code);
}

static int write_all(int fd, const void *buf, size_t n) {
    const char *p = buf;
    while (n > 0) {
        ssize_t w = write(fd, p, n);
        if (w < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        p += w;
        n -= (size_t)w;
    }
    return 0;
}

/* Cancel the running command in the image and die from the signal itself (as the Rust CLI, which keeps the default
 * dispositions): a parent sees WIFSIGNALED, and bash ends a loop or script on Ctrl-C only then. */
static void die_by_signal(int sig) {
    if (sock >= 0) write_all(sock, "c\n", 2);
    signal(sig, SIG_DFL);
    sigset_t s;
    sigemptyset(&s);
    sigaddset(&s, sig);
    sigprocmask(SIG_UNBLOCK, &s, NULL);
    raise(sig);
    _exit(128 + sig); /* not reached */
}

/* Cancel the running command in the image and leave with the given code. */
static void cancel_and_exit(int code, const char *msg) {
    if (sock >= 0) write_all(sock, "c\n", 2);
    if (msg) fprintf(stderr, "stl: %s\n", msg);
    exit(code);
}

static void check_signal(void);

/* write_all for what the caller sees (stdout, stderr, a call log): a signal that interrupts a blocked write (a full
 * pipe, a FIFO) is acted on at once, as the Rust CLI blocked in the same write() dies from it. A graceful SIGINT/SIGTERM
 * is only forwarded, then the write goes on. Never used for the socket (die_by_signal writes the cancel to it). */
static int write_out(int fd, const void *buf, size_t n) {
    const char *p = buf;
    while (n > 0) {
        ssize_t w = write(fd, p, n);
        if (w < 0) {
            if (errno == EINTR) { check_signal(); continue; }
            return -1;
        }
        p += w;
        n -= (size_t)w;
    }
    return 0;
}

static void check_signal(void) {
    if (!got_signal) return;
    int sig = got_signal;
    if (graceful && (sig == SIGINT || sig == SIGTERM)) {
        got_signal = 0;
        if (!forwarded) {
            char c[16];
            int n = snprintf(c, sizeof c, "C%d\n", sig);
            forwarded = 1;
            if (write_all(sock, c, (size_t)n) < 0) exit(128 + sig);
        }
        return;
    }
    /* silent, like the Rust CLI killed by the signal (`changes watch` ends this way) */
    die_by_signal(sig);
}

/* The OS thread id that Rust's panic message shows ("thread 'main' (<tid>) panicked at ..."). */
static unsigned long long os_thread_id(void) {
#if defined(__APPLE__)
    uint64_t t = 0;
    pthread_threadid_np(NULL, &t);
    return (unsigned long long)t;
#elif defined(__linux__)
    return (unsigned long long)syscall(SYS_gettid);
#else
    return (unsigned long long)getpid();
#endif
}

/* Our own output: unbuffered writes through write_out, so a closed reader or a signal is seen at once. */
static void out(int fd, const char *p, size_t n) {
    if (write_out(fd, p, n) < 0) {
        int e = errno;
        if (e == EPIPE) die_by_signal(SIGPIPE); /* the reader is gone (e.g. `| head`): Rust dies from SIGPIPE */
        if (e != EBADF) {
            /* println!/eprintln! panic on any other error (e.g. EAGAIN on a non-blocking pipe): message, exit 101,
             * no call log line */
            char m[600];
            int k = snprintf(m, sizeof m,
                "\nthread 'main' (%llu) panicked at library/std/src/io/stdio.rs:1165:9:\n"
                "failed printing to %s: %s (os error %d)\n"
                "note: run with `RUST_BACKTRACE=1` environment variable to display a backtrace\n",
                os_thread_id(), fd == 1 ? "stdout" : "stderr", strerror(e), e);
            if (k > 0) write_all(2, m, (size_t)k < sizeof m ? (size_t)k : sizeof m - 1);
            cancel_and_exit(101, NULL);
        }
        /* EBADF (e.g. stdout opened read-only): Rust's std treats it as a sink; the command goes on */
    }
    check_signal();
}

/* --- request buffer ------------------------------------------------------------------------------------ */
static char *req;
static size_t req_len, req_cap;

static void req_add(char tag, const char *s) {
    size_t sl = strlen(s), n = sl + (tag ? 1 : 0) + 1;
    if (req_len + n > req_cap) {
        req_cap = (req_len + n) * 2 + 4096;
        req = realloc(req, req_cap);
        if (!req) die(3, "out of memory");
    }
    if (tag) req[req_len++] = tag;
    memcpy(req + req_len, s, sl);
    req_len += sl;
    req[req_len++] = '\0';
}

/* --- state file ---------------------------------------------------------------------------------------- */
static char home[1024], state_path[1100];
static int port;
static long state_pid;
static char token[256];

static int read_state(void) {
    struct stat st;
    if (stat(state_path, &st) != 0) return 0;
    if (st.st_uid != getuid() || (st.st_mode & 077)) die(3, "ctl.json is not private to this user; refusing to use it");
    FILE *f = fopen(state_path, "r");
    if (!f) return 0;
    char buf[1024];
    size_t n = fread(buf, 1, sizeof buf - 1, f);
    fclose(f);
    buf[n] = 0;
    char *p = strstr(buf, "\"port\":");
    char *t = strstr(buf, "\"token\":\"");
    char *d = strstr(buf, "\"pid\":");
    if (!p || !t || !d) return 0;
    port = atoi(p + 7);
    state_pid = atol(d + 6);
    t += 9;
    char *e = strchr(t, '"');
    if (!e || (size_t)(e - t) >= sizeof token) return 0;
    memcpy(token, t, (size_t)(e - t));
    token[e - t] = 0;
    return port > 0 && state_pid > 0;
}

/* Read the image's greeting 'g<pid>\n' (with a timeout) and check it against ctl.json. */
static int check_greeting(int s) {
    char g[64];
    size_t len = 0;
    while (len < sizeof g - 1) {
        struct pollfd pf = {s, POLLIN, 0};
        int r = poll(&pf, 1, 3000);
        if (r <= 0) return 0;
        ssize_t k = read(s, g + len, 1);
        if (k <= 0) return 0;
        if (g[len] == '\n') break;
        len++;
    }
    g[len] = 0;
    return g[0] == 'g' && atol(g + 1) == state_pid;
}

static int try_connect(void) {
    if (!read_state()) return -1;
    if (kill((pid_t)state_pid, 0) != 0 && errno == ESRCH) return -1; /* stale state file */
    int s = socket(AF_INET, SOCK_STREAM, 0);
    if (s < 0) return -1;
    struct sockaddr_in a;
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET;
    a.sin_port = htons((unsigned short)port);
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(s, (struct sockaddr *)&a, sizeof a) < 0 || !check_greeting(s)) {
        close(s);
        return -1;
    }
    int one = 1;
    setsockopt(s, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
    return s;
}

static void start_control(void) {
    char script[1200];
    snprintf(script, sizeof script, "%s/start-control.sh", home);
    pid_t pid = fork();
    if (pid < 0) die(3, "fork failed");
    if (pid == 0) {
        dup2(2, 1); /* the script's messages go to our stderr, never into stdout */
        char d[8];
        if (!getcwd(d, sizeof d) && errno != ERANGE && chdir("/") != 0) _exit(127); /* no cwd: no shell-init noise */
        execl("/bin/bash", "bash", script, (char *)NULL);
        _exit(127);
    }
    int st;
    while (waitpid(pid, &st, 0) < 0 && errno == EINTR) {}
    if (!WIFEXITED(st) || WEXITSTATUS(st) != 0) die(3, "the control image did not start (see $STL_HOME/control.log)");
}

/* --- stdin on request ---------------------------------------------------------------------------------- */
static void send_stdin(void) {
    size_t cap = 65536, len = 0;
    char *buf = malloc(cap);
    if (!buf) die(3, "out of memory");
    for (;;) {
        check_signal();
        if (len == cap) {
            cap *= 2;
            buf = realloc(buf, cap);
            if (!buf) die(3, "out of memory");
        }
        ssize_t r = read(0, buf + len, cap - len);
        if (r < 0) {
            if (errno == EINTR) continue;
            /* Rust's read_stdin ignores the error: a closed stdin (EBADF) reads as empty, otherwise what was read so far */
            break;
        }
        if (r == 0) break;
        len += (size_t)r;
    }
    char head[32];
    int hn = snprintf(head, sizeof head, "%zu\n", len);
    if (write_all(sock, head, (size_t)hn) < 0 || write_all(sock, buf, len) < 0) die(3, "connection lost");
    free(buf);
}

/* --- files named on the command line ------------------------------------------------------------------ */
static int hexval(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

/* The path of an 'r'/'l' record (hex, so it may hold any byte but NUL); NULL when malformed. */
static char *hex_path(const char *hex, size_t n) {
    if (n % 2) return NULL;
    char *p = malloc(n / 2 + 1);
    if (!p) die(3, "out of memory");
    for (size_t i = 0; i < n / 2; i++) {
        int a = hexval(hex[2 * i]), b = hexval(hex[2 * i + 1]);
        if (a < 0 || b < 0 || (a == 0 && b == 0)) { free(p); return NULL; }
        p[i] = (char)(a * 16 + b);
    }
    p[n / 2] = 0;
    return p;
}

/* Rust's io::Error Display for an OS error: "<strerror> (os error <n>)". */
static void send_io_error(int e) {
    char m[512];
    int n = snprintf(m, sizeof m, "!%s (os error %d)\n", strerror(e), e);
    if (n < 0 || (size_t)n >= sizeof m) n = (int)strlen(m);
    if (write_all(sock, m, (size_t)n) < 0) die(3, "connection lost");
}

/* fs::read_to_string's I/O part: open and read to the end (the image checks UTF-8). */
static void send_file(const char *hex, size_t hlen) {
    char *path = hex_path(hex, hlen);
    if (!path) { send_io_error(EINVAL); return; }
    int fd;
    for (;;) {
        check_signal();
        fd = open(path, O_RDONLY | O_CLOEXEC); /* a FIFO blocks here: only this process waits, Ctrl-C works */
        if (fd >= 0) break;
        if (errno != EINTR) { int e = errno; free(path); send_io_error(e); return; }
    }
    free(path);
    size_t cap = 65536, len = 0;
    char *buf = malloc(cap);
    if (!buf) die(3, "out of memory");
    for (;;) {
        check_signal();
        if (len == cap) {
            cap *= 2;
            buf = realloc(buf, cap);
            if (!buf) die(3, "out of memory");
        }
        ssize_t r = read(fd, buf + len, cap - len);
        if (r < 0) {
            if (errno == EINTR) continue;
            int e = errno; /* EISDIR for a directory, as Rust reports it */
            close(fd);
            free(buf);
            send_io_error(e);
            return;
        }
        if (r == 0) break;
        len += (size_t)r;
    }
    close(fd);
    char head[32];
    int hn = snprintf(head, sizeof head, "%zu\n", len);
    if (write_all(sock, head, (size_t)hn) < 0 || write_all(sock, buf, len) < 0) die(3, "connection lost");
    free(buf);
}

/* fs::create_dir_all: missing folders get 0777 & ~umask; errors are left to the open that follows. */
static void create_dir_all(char *dir) {
    struct stat st;
    if (!*dir || (stat(dir, &st) == 0 && S_ISDIR(st.st_mode))) return;
    if (mkdir(dir, 0777) == 0 || errno == EEXIST) return;
    if (errno != ENOENT) return;
    char *slash = strrchr(dir, '/');
    if (slash && slash != dir) {
        *slash = 0;
        create_dir_all(dir);
        *slash = '/';
    }
    mkdir(dir, 0777);
}

/* main::write_log's file part: create the parent, append the line; every error is ignored. */
static void append_log(const char *body, size_t blen) {
    const char *sp = memchr(body, ' ', blen);
    if (!sp) return;
    char *path = hex_path(body, (size_t)(sp - body));
    if (!path) return;
    char *slash = strrchr(path, '/');
    if (slash && slash != path) {
        *slash = 0;
        create_dir_all(path);
        *slash = '/';
    }
    int fd;
    for (;;) { /* a FIFO without a reader blocks here: a signal must still end the launcher, as it ends Rust */
        check_signal();
        fd = open(path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0666);
        if (fd >= 0 || errno != EINTR) break;
    }
    free(path);
    if (fd < 0) return;
    const char *text = sp + 1;
    size_t tlen = blen - (size_t)(sp + 1 - body);
    /* the line buffer has one spare byte holding LF after the record: one write, like a short writeln! */
    int failed = write_out(fd, text, tlen + 1) < 0 && errno == EPIPE;
    close(fd);
    if (failed) die_by_signal(SIGPIPE); /* e.g. --log /dev/stdout into a closed pipe: Rust dies from SIGPIPE */
}

/* --- response records ---------------------------------------------------------------------------------- */
static char *line;
static size_t line_len, line_cap;

static void handle_record(void) {
    if (line_len == 0) return;
    char tag = line[0];
    const char *body = line + 1;
    size_t blen = line_len - 1;
    line[line_len] = '\n'; /* line has one spare byte: a full line is written in one call */
    switch (tag) {
    case 'o': out(1, body, blen + 1); break;
    case 'p': out(1, body, blen); break;
    case 'e': out(2, body, blen + 1); break;
    case 'E': out(2, body, blen); break;
    case 'i': send_stdin(); break;
    case 'r': send_file(body, blen); break;
    case 'l': append_log(body, blen); break;
    case 'h': { /* as signal_hook::flag::register: the handler is installed even over an inherited SIG_IGN */
        graceful = 1;
        struct sigaction sa;
        memset(&sa, 0, sizeof sa);
        sa.sa_handler = on_signal;
        sigaction(SIGINT, &sa, NULL);
        sigaction(SIGTERM, &sa, NULL);
        break;
    }
    case 'x': {
        line[line_len] = 0;
        long code = atol(body);
        exit((int)(code & 0xff)); /* std::process::exit(code): the OS keeps the low 8 bits (256 -> 0, -1 -> 255) */
    }
    default: break; /* unknown records are ignored: a newer image may send more */
    }
}

static int is_ctl_stop(int argc, char **argv) {
    return argc == 3 && strcmp(argv[1], "ctl") == 0 && strcmp(argv[2], "stop") == 0;
}

int main(int argc, char **argv) {
    const char *h = getenv("STL_HOME");
    if (h && *h) snprintf(home, sizeof home, "%s", h);
    else snprintf(home, sizeof home, "%s/.stl", getenv("HOME") ? getenv("HOME") : ".");
    snprintf(state_path, sizeof state_path, "%s/ctl.json", home);

    /* A closed 0, 1 or 2 would become our socket: give it /dev/null. Reads then see EOF and writes vanish, which is
     * what the Rust CLI does with a closed descriptor (std treats EBADF on stdin/stdout/stderr as empty/sink). */
    for (int fd = 0; fd <= 2; fd++)
        if (fcntl(fd, F_GETFD) < 0 && errno == EBADF) {
            int n = open("/dev/null", fd == 0 ? O_RDONLY : O_WRONLY);
            if (n >= 0 && n != fd) { dup2(n, fd); close(n); }
        }
    signal(SIGPIPE, SIG_IGN); /* write errors are handled where they happen */
    sock = try_connect();
    if (sock < 0) {
        if (is_ctl_stop(argc, argv)) { /* nothing to stop: do not start an image only to stop it */
            printf("{\"ok\":true,\"result\":{\"stopping\":false,\"running\":false}}\n");
            return 0;
        }
        start_control();
        sock = try_connect();
        if (sock < 0) die(3, "cannot reach the control image");
    }

    /* Signals: no SA_RESTART, so a blocked read returns EINTR. An inherited SIG_IGN (nohup, background job) stays. */
    struct sigaction sa, old;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = on_signal;
    int sigs[] = {SIGINT, SIGTERM, SIGHUP};
    for (int i = 0; i < 3; i++) {
        sigaction(sigs[i], NULL, &old);
        if (old.sa_handler != SIG_IGN) sigaction(sigs[i], &sa, NULL);
    }

    /* No working directory (it was removed): an empty 'd' record. The image then follows Rust's
     * current_dir().unwrap_or(...) fallbacks; --version, --help and absolute paths work as with the Rust CLI. */
    char cwd[4096];
    if (!getcwd(cwd, sizeof cwd)) cwd[0] = 0;
    req_add(0, "STL1");
    req_add('t', token);
    for (int i = 1; i < argc; i++) req_add('a', argv[i]);
    req_add('d', cwd);
    /* The whole environment: the commands read STLIVE_* like the Rust CLI does, and the processes the control image
     * starts for us (work images, `run`, `init`) get our environment, as they would from the Rust CLI. */
    for (char **e = environ; *e; e++) {
        if (strncmp(*e, "STL_UMASK=", 10) == 0 || strncmp(*e, "STL_CLIENT_PID=", 15) == 0) continue;
        req_add('e', *e);
    }
    { /* the caller's umask: files the image creates get the modes the user's own tools would give them */
        mode_t m = umask(0);
        umask(m);
        char um[32];
        snprintf(um, sizeof um, "STL_UMASK=%03o", (unsigned)m);
        req_add('e', um);
    }
    { /* who asked: the owner of a temporary instance (`test run --fresh`) */
        char cp[48];
        snprintf(cp, sizeof cp, "STL_CLIENT_PID=%ld", (long)getpid());
        req_add('e', cp);
    }
    req_add(0, ""); /* the empty record ends the request */
    if (write_all(sock, req, req_len) < 0) die(3, "connection lost while sending");
    check_signal();

    /* Records may be any length: the line buffer grows (one spare byte for the newline). */
    line_cap = 65536;
    line = malloc(line_cap + 1);
    if (!line) die(3, "out of memory");
    char buf[65536];
    for (;;) {
        check_signal();
        ssize_t r = read(sock, buf, sizeof buf);
        if (r < 0) {
            if (errno == EINTR) continue; /* check_signal at the top of the loop */
            die(3, "connection lost");
        }
        if (r == 0) die(3, "the control image closed the connection before the exit code");
        for (ssize_t i = 0; i < r; i++) {
            if (buf[i] == '\n') {
                handle_record();
                line_len = 0;
            } else {
                if (line_len == line_cap) {
                    line_cap *= 2;
                    line = realloc(line, line_cap + 1);
                    if (!line) die(3, "out of memory");
                }
                line[line_len++] = buf[i];
            }
        }
    }
}
