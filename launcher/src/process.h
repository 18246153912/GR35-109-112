#ifndef RGLINK_PROCESS_H
#define RGLINK_PROCESS_H

#include <stddef.h>
#include <sys/types.h>

typedef struct {
    pid_t pid;
    int stdout_fd;
    char log_path[4096];
} Process;

int runtime_path(const char *root, const char *name, char *out, size_t cap);
int runtime_save(const char *root, const char *name, const char *text);
int runtime_load(const char *root, const char *name, char *out, size_t cap);

int process_start(const char *root, const char *log_name,
                  char *const argv[], int capture_stdout, Process *process);
int process_run(const char *root, const char *log_name,
                char *const argv[], char *output, size_t output_cap,
                int *status);
int process_poll(Process *process, int *done, int *status);
int process_wait(Process *process, int *status);
void process_cancel(Process *process);

#endif
