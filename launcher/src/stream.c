#define _POSIX_C_SOURCE 200809L
#include "stream.h"
#include "process.h"
#include "protocol.h"

#include <errno.h>
#include <stdio.h>
#include <string.h>

#define BG UI_RGB(13, 20, 32)
#define TEXT UI_RGB(238, 242, 247)
#define MUTED UI_RGB(155, 169, 187)
#define ACCENT UI_RGB(77, 214, 255)

static int script_path(const char *root, char *out, size_t cap)
{
    int length = snprintf(out, cap, "%s/adapter/moonlight.sh", root);
    if (length < 0 || (size_t)length >= cap) {
        errno = ENAMETOOLONG;
        return -1;
    }
    return 0;
}

static int ask_host(Ui *ui, const char *root, const char *title,
                    char *host, size_t host_cap, char *status, size_t status_cap)
{
    (void)runtime_load(root, "last-stream-host", host, host_cap);
    for (;;) {
        if (!ui_keyboard(ui, title, "0123456789abcdefghijklmnopqrstuvwxyz._-",
                         host, host_cap)) {
            snprintf(status, status_cap, "STREAM HOST INPUT CANCELLED");
            return 0;
        }
        if (!rg_valid_stream_host(host)) {
            ui_notice(ui, "INVALID PC HOST", "USE LOWERCASE LETTERS/DIGITS . _ -", "HOST CANNOT START WITH HYPHEN");
            continue;
        }
        if (runtime_save(root, "last-stream-host", host) < 0) {
            snprintf(status, status_cap, "CANNOT SAVE RECENT STREAM HOST");
            ui_notice(ui, "RUNTIME WRITE FAILED", "CHECK RGLINK_ROOT/RUNTIME", "COMMAND WAS NOT STARTED");
            return 0;
        }
        return 1;
    }
}

static void draw_log_tail(Ui *ui, char *text)
{
    char *lines[12];
    int total = 0;
    int count;
    int start;
    int i;
    char *p = text;

    if (*p == '\0') {
        ui_text(ui, 24, 150, "WAITING FOR PAIR OUTPUT...", 2, MUTED);
        return;
    }
    for (; *p != '\0'; ++p) {
        if (*p == '\r')
            *p = '\n';
    }
    p = text;
    while (*p != '\0') {
        char *newline;
        while (*p == '\n')
            ++p;
        if (*p == '\0')
            break;
        /* 环形保留最后十二行，确保 PIN 不会被较早输出挤出屏幕。 */
        lines[total++ % 12] = p;
        newline = strchr(p, '\n');
        if (newline == NULL)
            break;
        *newline = '\0';
        p = newline + 1;
    }
    count = total < 12 ? total : 12;
    start = total > 12 ? total % 12 : 0;
    for (i = 0; i < count; ++i) {
        char clipped[51];
        strncpy(clipped, lines[(start + i) % 12], 50);
        clipped[50] = '\0';
        ui_text(ui, 24, 132 + i * 20, clipped, 2, TEXT);
    }
}

static int run_moonlight_foreground(Ui *ui, const char *root, const char *host,
                                    int *status)
{
    char script[4096];
    char *argv[] = {(char *)"/bin/sh", script, (char *)"stream", (char *)host, NULL};
    int result;
    int saved_errno;

    if (script_path(root, script, sizeof(script)) < 0)
        return -1;
    ui_release(ui);
    result = process_run(root, "stream.log", argv, NULL, 0, status);
    saved_errno = errno;
    if (ui_restore(ui) < 0)
        return -2;
    errno = saved_errno;
    return result;
}

int stream_pair_flow(Ui *ui, const char *root, char *status, size_t status_cap)
{
    char host[256] = "";
    char script[4096];
    char log[4096];
    Process process;
    char *argv[] = {(char *)"/bin/sh", script, (char *)"pair", host, NULL};
    int done = 0;
    int command_status = 125;

    status[0] = '\0';
    if (!ask_host(ui, root, "PAIR PC", host, sizeof(host), status, status_cap))
        return 0;
    if (script_path(root, script, sizeof(script)) < 0 ||
        process_start(root, "pair.log", argv, 0, &process) < 0) {
        snprintf(status, status_cap, "PAIR START ERROR: %s", strerror(errno));
        ui_notice(ui, "PAIR START FAILED", "CHECK MOONLIGHT CONFIG", "OPEN PAIR LOG");
        return 0;
    }

    while (!done) {
        UiEvent event;
        ui_clear(ui, BG);
        ui_text_center(ui, 12, "PAIR PC - READ PIN BELOW", 3, TEXT);
        ui_text(ui, 24, 58, host, 2, ACCENT);
        ui_text(ui, 24, 88, "ENTER PIN ON PC; B CANCELS PAIR COMMAND", 2, MUTED);
        log[0] = '\0';
        (void)runtime_load(root, "pair.log", log, sizeof(log));
        draw_log_tail(ui, log);
        ui_text_center(ui, 396, "PAIR COMMAND IS RUNNING", 2, ACCENT);
        ui_text_center(ui, 444, "B CANCEL   LOG REFRESHES EVERY 0.5S", 1, MUTED);
        ui_flush(ui);

        event = ui_wait_event(ui, 500);
        if (process_poll(&process, &done, &command_status) < 0) {
            process_cancel(&process);
            (void)process_wait(&process, &command_status);
            snprintf(status, status_cap, "PAIR WAIT ERROR - SEE PAIR LOG");
            ui_notice(ui, "PAIR WAIT FAILED", "PROCESS STATUS UNAVAILABLE", "OPEN PAIR LOG");
            return 0;
        }
        if (!done && event == UI_B) {
            process_cancel(&process);
            if (process_wait(&process, &command_status) < 0)
                command_status = 125;
            snprintf(status, status_cap, "PAIR CANCELLED (%d) - SEE PAIR LOG", command_status);
            ui_notice(ui, "PAIR CANCELLED", "NO PAIRING SUCCESS ASSUMED", "CHECK PC AND PAIR LOG");
            return 0;
        }
    }

    if (command_status == 0) {
        snprintf(status, status_cap, "PAIR COMMAND EXITED 0 - VERIFY ON PC");
        ui_notice(ui, "PAIR COMMAND FINISHED", "VERIFY RESULT ON PC", "NO AUTOMATIC SUCCESS CLAIM");
    } else {
        snprintf(status, status_cap, "PAIR FAILED %d - SEE PAIR LOG", command_status);
        ui_notice(ui, "PAIR FAILED", "MOONLIGHT RETURNED AN ERROR", "OPEN PAIR LOG");
    }
    return 0;
}

int stream_play_flow(Ui *ui, const char *root, char *status, size_t status_cap)
{
    char host[256] = "";
    int command_status;
    int result;

    status[0] = '\0';
    if (!ask_host(ui, root, "STREAM PC", host, sizeof(host), status, status_cap))
        return 0;
    ui_clear(ui, BG);
    ui_text_center(ui, 190, "STARTING MOONLIGHT", 3, TEXT);
    ui_text_center(ui, 250, "RELEASING DISPLAY AND INPUT", 2, MUTED);
    ui_flush(ui);
    result = run_moonlight_foreground(ui, root, host, &command_status);
    if (result == -2) {
        snprintf(status, status_cap, "FATAL: CANNOT RESTORE FRAMEBUFFER/INPUT");
        return -1;
    }
    if (result < 0)
        snprintf(status, status_cap, "STREAM START ERROR: %s", strerror(errno));
    else if (command_status != 0)
        snprintf(status, status_cap, "STREAM EXITED %d - SEE STREAM LOG", command_status);
    else
        snprintf(status, status_cap, "MOONLIGHT STREAM CLOSED");
    return 0;
}
