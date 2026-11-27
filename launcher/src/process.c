#define _POSIX_C_SOURCE 200809L
#include "process.h"

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

int runtime_path(const char *root, const char *name, char *out, size_t cap)
{
    int length = snprintf(out, cap, "%s/runtime/%s", root, name);

    if (length < 0 || (size_t)length >= cap) {
        errno = ENAMETOOLONG;
        return -1;
    }
    return 0;
}

static int ensure_runtime(const char *root)
{
    char path[4096];
    int length = snprintf(path, sizeof(path), "%s/runtime", root);

    if (length < 0 || (size_t)length >= sizeof(path)) {
        errno = ENAMETOOLONG;
        return -1;
    }
    if (mkdir(path, 0755) < 0 && errno != EEXIST)
        return -1;
    return 0;
}

int runtime_save(const char *root, const char *name, const char *text)
{
    char path[4096];
    const char *p = text;
    size_t left = strlen(text);
    int fd;

    if (ensure_runtime(root) < 0 || runtime_path(root, name, path, sizeof(path)) < 0)
        return -1;
    fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (fd < 0)
        return -1;
    while (left > 0) {
        ssize_t written = write(fd, p, left);
        if (written < 0) {
            if (errno == EINTR)
                continue;
            close(fd);
            return -1;
        }
        p += written;
        left -= (size_t)written;
    }
    return close(fd);
}

/* 最近输入直接读取；日志只保留末尾，避免屏幕查看器消耗过多内存。 */
int runtime_load(const char *root, const char *name, char *out, size_t cap)
{
    char path[4096];
    size_t used = 0;
    int fd;

    if (cap == 0 || out == NULL) {
        errno = EINVAL;
        return -1;
    }
    if (runtime_path(root, name, path, sizeof(path)) < 0)
        return -1;
    out[0] = '\0';
    fd = open(path, O_RDONLY);
    if (fd < 0)
        return -1;
    {
        off_t end = lseek(fd, 0, SEEK_END);
        if (end > (off_t)(cap - 1)) {
            if (lseek(fd, end - (off_t)(cap - 1), SEEK_SET) < 0) {
                close(fd);
                return -1;
            }
        } else if (lseek(fd, 0, SEEK_SET) < 0) {
            close(fd);
            return -1;
        }
    }
    while (used + 1 < cap) {
        ssize_t got = read(fd, out + used, cap - 1 - used);
        if (got < 0) {
            if (errno == EINTR)
                continue;
            close(fd);
            return -1;
        }
        if (got == 0)
            break;
        used += (size_t)got;
    }
    out[used] = '\0';
    return close(fd);
}

static int decode_status(int wait_status)
{
    if (WIFEXITED(wait_status))
        return WEXITSTATUS(wait_status);
    if (WIFSIGNALED(wait_status))
        return 128 + WTERMSIG(wait_status);
    return 125;
}

int process_start(const char *root, const char *log_name,
                  char *const argv[], int capture_stdout, Process *process)
{
    int pipe_fds[2] = {-1, -1};
    int log_fd;
    pid_t pid;

    process->pid = -1;
    process->stdout_fd = -1;
    if (ensure_runtime(root) < 0 ||
        runtime_path(root, log_name, process->log_path, sizeof(process->log_path)) < 0)
        return -1;
    /* 在 fork 前清空日志，异步配对界面不会短暂显示上一次的 PIN。 */
    log_fd = open(process->log_path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (log_fd < 0)
        return -1;
    if (capture_stdout && pipe(pipe_fds) < 0) {
        close(log_fd);
        return -1;
    }

    pid = fork();
    if (pid < 0) {
        close(log_fd);
        if (pipe_fds[0] >= 0) {
            close(pipe_fds[0]);
            close(pipe_fds[1]);
        }
        return -1;
    }
    if (pid == 0) {
        int null_fd = open("/dev/null", O_RDONLY);

        if (null_fd < 0)
            _exit(127);
        if (dup2(null_fd, STDIN_FILENO) < 0 ||
            dup2(log_fd, STDERR_FILENO) < 0)
            _exit(127);
        if (capture_stdout) {
            if (dup2(pipe_fds[1], STDOUT_FILENO) < 0)
                _exit(127);
        } else if (dup2(log_fd, STDOUT_FILENO) < 0) {
            _exit(127);
        }
        close(log_fd);
        close(null_fd);
        if (capture_stdout) {
            close(pipe_fds[0]);
            close(pipe_fds[1]);
        }
        /* 独立进程组让取消配对时也能通知脚本当前执行的程序。 */
        (void)setpgid(0, 0);
        execv(argv[0], argv);
        (void)write(STDERR_FILENO, "execv failed\n", 13);
        _exit(127);
    }

    close(log_fd);
    (void)setpgid(pid, pid);
    process->pid = pid;
    if (capture_stdout) {
        close(pipe_fds[1]);
        process->stdout_fd = pipe_fds[0];
    }
    return 0;
}

int process_poll(Process *process, int *done, int *status)
{
    pid_t result;
    int wait_status;

    *done = 0;
    *status = 125;
    if (process->pid <= 0) {
        *done = 1;
        return 0;
    }
    do {
        result = waitpid(process->pid, &wait_status, WNOHANG);
    } while (result < 0 && errno == EINTR);
    if (result < 0)
        return -1;
    if (result == 0)
        return 0;
    process->pid = -1;
    *done = 1;
    *status = decode_status(wait_status);
    return 0;
}

int process_wait(Process *process, int *status)
{
    pid_t result;
    int wait_status;

    if (process->pid <= 0) {
        *status = 125;
        return 0;
    }
    do {
        result = waitpid(process->pid, &wait_status, 0);
    } while (result < 0 && errno == EINTR);
    if (result < 0)
        return -1;
    process->pid = -1;
    *status = decode_status(wait_status);
    return 0;
}

int process_run(const char *root, const char *log_name,
                char *const argv[], char *output, size_t output_cap,
                int *status)
{
    Process process;
    size_t used = 0;
    int failed = 0;

    if (output != NULL) {
        if (output_cap == 0) {
            errno = EINVAL;
            return -1;
        }
        output[0] = '\0';
    }
    if (process_start(root, log_name, argv, output != NULL, &process) < 0)
        return -1;
    if (output != NULL) {
        for (;;) {
            char discard[512];
            void *target = used + 1 < output_cap ? output + used : discard;
            size_t amount = used + 1 < output_cap ? output_cap - 1 - used : sizeof(discard);
            ssize_t got = read(process.stdout_fd, target, amount);

            if (got < 0) {
                if (errno == EINTR)
                    continue;
                failed = 1;
                break;
            }
            if (got == 0)
                break;
            if (used + 1 < output_cap)
                used += (size_t)got;
            else
                failed = 1;
        }
        close(process.stdout_fd);
        process.stdout_fd = -1;
        output[used] = '\0';
    }
    if (process_wait(&process, status) < 0)
        return -1;
    if (failed) {
        errno = EOVERFLOW;
        return -1;
    }
    return 0;
}

void process_cancel(Process *process)
{
    if (process->pid <= 0)
        return;
    if (kill(-process->pid, SIGTERM) < 0 && errno == ESRCH)
        (void)kill(process->pid, SIGTERM);
}
