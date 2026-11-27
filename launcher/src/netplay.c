#define _DEFAULT_SOURCE
#define _POSIX_C_SOURCE 200809L
#include "netplay.h"
#include "process.h"
#include "protocol.h"

#include <arpa/inet.h>
#include <errno.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int script_path(const char *root, char *out, size_t cap)
{
    int length = snprintf(out, cap, "%s/adapter/retroarch.sh", root);
    if (length < 0 || (size_t)length >= cap) {
        errno = ENAMETOOLONG;
        return -1;
    }
    return 0;
}

int netplay_local_ipv4(char *out, size_t cap)
{
    const char *override = getenv("HOST_ADDRESS_OVERRIDE");
    struct ifaddrs *addresses = NULL;
    struct ifaddrs *item;
    char fallback[INET_ADDRSTRLEN] = "";
    int found = 0;

    if (override != NULL && rg_valid_ipv4(override)) {
        if (strlen(override) >= cap)
            return -1;
        strcpy(out, override);
        return 0;
    }
    if (getifaddrs(&addresses) < 0)
        return -1;
    for (item = addresses; item != NULL; item = item->ifa_next) {
        char address[INET_ADDRSTRLEN];
        const struct sockaddr_in *sin;

        if (item->ifa_addr == NULL || item->ifa_addr->sa_family != AF_INET ||
            !(item->ifa_flags & IFF_UP) || (item->ifa_flags & IFF_LOOPBACK))
            continue;
        sin = (const struct sockaddr_in *)item->ifa_addr;
        if (inet_ntop(AF_INET, &sin->sin_addr, address, sizeof(address)) == NULL)
            continue;
        if (strncmp(item->ifa_name, "wlan", 4) == 0) {
            if (strlen(address) < cap) {
                strcpy(out, address);
                found = 1;
            }
            break;
        }
        if (fallback[0] == '\0')
            strcpy(fallback, address);
    }
    if (!found && fallback[0] != '\0' && strlen(fallback) < cap) {
        strcpy(out, fallback);
        found = 1;
    }
    freeifaddrs(addresses);
    if (!found) {
        errno = ENODEV;
        return -1;
    }
    return 0;
}

static void trim_host_code(char *text)
{
    size_t length = strlen(text);
    while (length > 0 && (text[length - 1] == '\n' || text[length - 1] == '\r'))
        text[--length] = '\0';
}

static int run_retroarch(Ui *ui, const char *root, const char *action,
                         const char *argument, const char *log_name, int *status)
{
    char script[4096];
    char *argv[5];
    int result;
    int saved_errno;

    if (script_path(root, script, sizeof(script)) < 0)
        return -1;
    argv[0] = (char *)"/bin/sh";
    argv[1] = script;
    argv[2] = (char *)action;
    argv[3] = (char *)argument;
    argv[4] = NULL;
    if (argument == NULL)
        argv[3] = NULL;

    ui_release(ui);
    result = process_run(root, log_name, argv, NULL, 0, status);
    saved_errno = errno;
    if (ui_restore(ui) < 0)
        return -2;
    errno = saved_errno;
    return result;
}

int netplay_host_flow(Ui *ui, const char *root, char *status, size_t status_cap)
{
    char script[4096];
    char output[256];
    char *argv[] = {(char *)"/bin/sh", script, (char *)"host-code", NULL};
    int command_status;
    int result;

    status[0] = '\0';
    ui_clear(ui, UI_RGB(13, 20, 32));
    ui_text_center(ui, 180, "PREPARING GBA HOST", 3, UI_RGB(238, 242, 247));
    ui_text_center(ui, 240, "READING HOST CODE...", 2, UI_RGB(155, 169, 187));
    ui_flush(ui);
    if (script_path(root, script, sizeof(script)) < 0) {
        snprintf(status, status_cap, "RETROARCH ADAPTER PATH IS TOO LONG");
        ui_notice(ui, "HOST-CODE FAILED", "ADAPTER PATH IS TOO LONG", NULL);
        return 0;
    }
    result = process_run(root, "host-code.log", argv, output, sizeof(output),
                         &command_status);
    if (result < 0 || command_status != 0) {
        snprintf(status, status_cap, "HOST-CODE FAILED (%d) - SEE HOST-CODE LOG",
                 result < 0 ? -1 : command_status);
        ui_notice(ui, "HOST-CODE FAILED", "CHECK ROM/CORE/NETWORK CONFIG", "OPEN HOST-CODE LOG");
        return 0;
    }
    trim_host_code(output);
    if (strchr(output, '\n') != NULL || strchr(output, '\r') != NULL ||
        !rg_valid_host_code(output)) {
        snprintf(status, status_cap, "ADAPTER RETURNED INVALID HOST CODE");
        ui_notice(ui, "INVALID HOST CODE", "ADAPTER OUTPUT WAS NOT IPV4-HEX", "OPEN HOST-CODE LOG");
        return 0;
    }

    for (;;) {
        UiEvent event;
        ui_clear(ui, UI_RGB(13, 20, 32));
        ui_text_center(ui, 72, "GBA HOST READY", 3, UI_RGB(238, 242, 247));
        ui_text_center(ui, 150, "SHARE THIS CODE", 2, UI_RGB(155, 169, 187));
        ui_text_center(ui, 205, output, 3, UI_RGB(77, 214, 255));
        ui_text_center(ui, 330, "A START HOST", 3, UI_RGB(238, 242, 247));
        ui_text_center(ui, 390, "B BACK", 2, UI_RGB(155, 169, 187));
        ui_flush(ui);
        event = ui_wait_event(ui, -1);
        if (event == UI_B)
            return 0;
        if (event != UI_A)
            continue;
        result = run_retroarch(ui, root, "host", NULL, "host.log", &command_status);
        if (result == -2) {
            snprintf(status, status_cap, "FATAL: CANNOT RESTORE FRAMEBUFFER/INPUT");
            return -1;
        }
        if (result < 0)
            snprintf(status, status_cap, "HOST START ERROR: %s", strerror(errno));
        else if (command_status != 0)
            snprintf(status, status_cap, "HOST EXITED %d - SEE HOST LOG", command_status);
        else
            snprintf(status, status_cap, "RETROARCH HOST CLOSED");
        return 0;
    }
}

int netplay_join_flow(Ui *ui, const char *root, char *status, size_t status_cap)
{
    char code[256] = "";
    int command_status;
    int result;

    status[0] = '\0';
    (void)runtime_load(root, "last-join", code, sizeof(code));
    for (;;) {
        if (!ui_keyboard(ui, "JOIN GBA", "0123456789abcdef.-", code, sizeof(code))) {
            snprintf(status, status_cap, "JOIN CANCELLED");
            return 0;
        }
        if (!rg_valid_host_code(code)) {
            ui_notice(ui, "INVALID HOST CODE", "USE IPV4-12 LOWERCASE HEX", "EXAMPLE: 192.168.1.2-A1B2C3D4E5F6");
            continue;
        }
        if (runtime_save(root, "last-join", code) < 0) {
            snprintf(status, status_cap, "CANNOT SAVE RECENT JOIN CODE");
            ui_notice(ui, "RUNTIME WRITE FAILED", "CHECK RGLINK_ROOT/RUNTIME", "JOIN WAS NOT STARTED");
            return 0;
        }
        result = run_retroarch(ui, root, "join", code, "join.log", &command_status);
        if (result == -2) {
            snprintf(status, status_cap, "FATAL: CANNOT RESTORE FRAMEBUFFER/INPUT");
            return -1;
        }
        if (result < 0)
            snprintf(status, status_cap, "JOIN START ERROR: %s", strerror(errno));
        else if (command_status != 0)
            snprintf(status, status_cap, "JOIN FAILED %d - CHECK JOIN LOG", command_status);
        else
            snprintf(status, status_cap, "RETROARCH JOIN CLOSED");
        return 0;
    }
}
