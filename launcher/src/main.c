#define _POSIX_C_SOURCE 200809L
#include "netplay.h"
#include "process.h"
#include "stream.h"
#include "ui.h"

#include <errno.h>
#include <arpa/inet.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define BG UI_RGB(13, 20, 32)
#define PANEL UI_RGB(31, 45, 64)
#define TEXT UI_RGB(238, 242, 247)
#define MUTED UI_RGB(155, 169, 187)
#define ACCENT UI_RGB(77, 214, 255)
#define ERROR_COLOR UI_RGB(255, 126, 110)

static const struct {
    const char *label;
    const char *file;
} log_files[] = {
    {"HOST-CODE LOG", "host-code.log"},
    {"RETROARCH HOST LOG", "host.log"},
    {"RETROARCH JOIN LOG", "join.log"},
    {"MOONLIGHT PAIR LOG", "pair.log"},
    {"MOONLIGHT STREAM LOG", "stream.log"}
};

static void view_log(Ui *ui, const char *root, int which)
{
    char buffer[16384];
    char *lines[256];
    int count = 0;
    int top = 0;
    char *p;

    buffer[0] = '\0';
    (void)runtime_load(root, log_files[which].file, buffer, sizeof(buffer));
    for (p = buffer; *p != '\0'; ++p) {
        if (*p == '\r')
            *p = '\n';
    }
    p = buffer;
    while (*p != '\0') {
        char *newline;
        while (*p == '\n')
            ++p;
        if (*p == '\0')
            break;
        if (count == 256)
            memmove(lines, lines + 1, 255 * sizeof(lines[0]));
        else
            ++count;
        lines[count - 1] = p;
        newline = strchr(p, '\n');
        if (newline == NULL)
            break;
        *newline = '\0';
        p = newline + 1;
    }
    top = count > 18 ? count - 18 : 0;

    for (;;) {
        UiEvent event;
        int i;
        ui_clear(ui, BG);
        ui_text_center(ui, 14, log_files[which].label, 3, TEXT);
        if (count == 0)
            ui_text_center(ui, 210, "NO LOG DATA", 3, MUTED);
        for (i = 0; i < 18 && top + i < count; ++i) {
            char clipped[51];
            strncpy(clipped, lines[top + i], 50);
            clipped[50] = '\0';
            ui_text(ui, 20, 58 + i * 21, clipped, 2, TEXT);
        }
        ui_text_center(ui, 456, "UP/DOWN SCROLL  LEFT/RIGHT PAGE  A/B BACK", 1, MUTED);
        ui_flush(ui);
        event = ui_wait_event(ui, -1);
        if (event == UI_A || event == UI_B)
            return;
        if (event == UI_UP && top > 0)
            --top;
        if (event == UI_DOWN && top + 18 < count)
            ++top;
        if (event == UI_LEFT)
            top = top > 18 ? top - 18 : 0;
        if (event == UI_RIGHT && top + 18 < count) {
            top += 18;
            if (top + 18 > count)
                top = count - 18;
        }
    }
}

static void logs_flow(Ui *ui, const char *root)
{
    int selected = 0;

    for (;;) {
        size_t i;
        UiEvent event;
        ui_clear(ui, BG);
        ui_text_center(ui, 20, "RUNTIME LOGS", 3, TEXT);
        for (i = 0; i < sizeof(log_files) / sizeof(log_files[0]); ++i) {
            int y = 100 + (int)i * 58;
            int active = selected == (int)i;
            ui_rect(ui, 70, y, 500, 44, active ? ACCENT : PANEL);
            ui_text(ui, 94, y + 15, log_files[i].label, 2, active ? BG : TEXT);
        }
        ui_text_center(ui, 432, "A VIEW   B BACK", 2, MUTED);
        ui_flush(ui);
        event = ui_wait_event(ui, -1);
        if (event == UI_B)
            return;
        if (event == UI_UP)
            selected = (selected + 4) % 5;
        if (event == UI_DOWN)
            selected = (selected + 1) % 5;
        if (event == UI_A)
            view_log(ui, root, selected);
    }
}

static void draw_menu(Ui *ui, int selected, const char *address, const char *status)
{
    static const char *items[] = {
        "HOST GBA", "JOIN GBA", "PAIR PC", "STREAM PC", "LOGS", "EXIT"
    };
    char address_line[80];
    int i;

    ui_clear(ui, BG);
    ui_text_center(ui, 14, "RGLINK P2", 3, ACCENT);
    snprintf(address_line, sizeof(address_line), "LAN IPV4: %s", address);
    ui_text_center(ui, 56, address_line, 2, MUTED);
    for (i = 0; i < 6; ++i) {
        int y = 96 + i * 48;
        int active = selected == i;
        ui_rect(ui, 120, y, 400, 40, active ? ACCENT : PANEL);
        ui_text(ui, 148, y + 13, items[i], 2, active ? BG : TEXT);
    }
    if (status != NULL && status[0] != '\0')
        ui_text(ui, 18, 398, status, 1, ERROR_COLOR);
    ui_text_center(ui, 458, "DPAD MOVE   A SELECT", 2, MUTED);
    ui_flush(ui);
}

int main(void)
{
    static char root[4096];
    const char *configured_root = getenv("RGLINK_ROOT");
    char address[INET_ADDRSTRLEN] = "UNAVAILABLE";
    char status[256] = "";
    Ui ui;
    int selected = 0;
    int running = 1;

    if (configured_root == NULL || configured_root[0] == '\0') {
        if (getcwd(root, sizeof(root)) == NULL) {
            fprintf(stderr, "RGLINK: getcwd failed: %s\n", strerror(errno));
            return 1;
        }
    } else {
        if (strlen(configured_root) >= sizeof(root)) {
            fprintf(stderr, "RGLINK: RGLINK_ROOT is too long\n");
            return 1;
        }
        strcpy(root, configured_root);
    }
    (void)setenv("RGLINK_ROOT", root, 0);
    (void)netplay_local_ipv4(address, sizeof(address));
    if (ui_init(&ui) < 0) {
        fprintf(stderr, "RGLINK: framebuffer/evdev init failed: %s\n", strerror(errno));
        return 1;
    }

    while (running) {
        UiEvent event;
        int result = 0;
        draw_menu(&ui, selected, address, status);
        event = ui_wait_event(&ui, -1);
        if (event == UI_UP) {
            selected = (selected + 5) % 6;
            continue;
        }
        if (event == UI_DOWN) {
            selected = (selected + 1) % 6;
            continue;
        }
        if (event != UI_A)
            continue;
        switch (selected) {
        case 0:
            result = netplay_host_flow(&ui, root, status, sizeof(status));
            break;
        case 1:
            result = netplay_join_flow(&ui, root, status, sizeof(status));
            break;
        case 2:
            result = stream_pair_flow(&ui, root, status, sizeof(status));
            break;
        case 3:
            result = stream_play_flow(&ui, root, status, sizeof(status));
            break;
        case 4:
            logs_flow(&ui, root);
            status[0] = '\0';
            break;
        case 5:
            running = 0;
            break;
        default:
            break;
        }
        if (result < 0) {
            fprintf(stderr, "RGLINK: %s\n", status);
            running = 0;
        }
    }
    ui_close(&ui);
    return 0;
}
