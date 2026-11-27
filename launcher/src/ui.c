#define _POSIX_C_SOURCE 200809L
#include "ui.h"

#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

#define BG UI_RGB(13, 20, 32)
#define PANEL UI_RGB(31, 45, 64)
#define SELECTED UI_RGB(77, 214, 255)
#define TEXT UI_RGB(238, 242, 247)
#define MUTED UI_RGB(155, 169, 187)

/* 每个字形为五行宽的七行点阵，界面统一转换为大写。 */
static const uint8_t font[128][7] = {
    ['0'] = {0x0e,0x11,0x13,0x15,0x19,0x11,0x0e},
    ['1'] = {0x04,0x0c,0x04,0x04,0x04,0x04,0x0e},
    ['2'] = {0x0e,0x11,0x01,0x02,0x04,0x08,0x1f},
    ['3'] = {0x1e,0x01,0x01,0x0e,0x01,0x01,0x1e},
    ['4'] = {0x02,0x06,0x0a,0x12,0x1f,0x02,0x02},
    ['5'] = {0x1f,0x10,0x10,0x1e,0x01,0x01,0x1e},
    ['6'] = {0x0e,0x10,0x10,0x1e,0x11,0x11,0x0e},
    ['7'] = {0x1f,0x01,0x02,0x04,0x08,0x08,0x08},
    ['8'] = {0x0e,0x11,0x11,0x0e,0x11,0x11,0x0e},
    ['9'] = {0x0e,0x11,0x11,0x0f,0x01,0x01,0x0e},
    ['A'] = {0x0e,0x11,0x11,0x1f,0x11,0x11,0x11},
    ['B'] = {0x1e,0x11,0x11,0x1e,0x11,0x11,0x1e},
    ['C'] = {0x0e,0x11,0x10,0x10,0x10,0x11,0x0e},
    ['D'] = {0x1e,0x11,0x11,0x11,0x11,0x11,0x1e},
    ['E'] = {0x1f,0x10,0x10,0x1e,0x10,0x10,0x1f},
    ['F'] = {0x1f,0x10,0x10,0x1e,0x10,0x10,0x10},
    ['G'] = {0x0e,0x11,0x10,0x17,0x11,0x11,0x0f},
    ['H'] = {0x11,0x11,0x11,0x1f,0x11,0x11,0x11},
    ['I'] = {0x0e,0x04,0x04,0x04,0x04,0x04,0x0e},
    ['J'] = {0x07,0x02,0x02,0x02,0x12,0x12,0x0c},
    ['K'] = {0x11,0x12,0x14,0x18,0x14,0x12,0x11},
    ['L'] = {0x10,0x10,0x10,0x10,0x10,0x10,0x1f},
    ['M'] = {0x11,0x1b,0x15,0x15,0x11,0x11,0x11},
    ['N'] = {0x11,0x19,0x15,0x13,0x11,0x11,0x11},
    ['O'] = {0x0e,0x11,0x11,0x11,0x11,0x11,0x0e},
    ['P'] = {0x1e,0x11,0x11,0x1e,0x10,0x10,0x10},
    ['Q'] = {0x0e,0x11,0x11,0x11,0x15,0x12,0x0d},
    ['R'] = {0x1e,0x11,0x11,0x1e,0x14,0x12,0x11},
    ['S'] = {0x0f,0x10,0x10,0x0e,0x01,0x01,0x1e},
    ['T'] = {0x1f,0x04,0x04,0x04,0x04,0x04,0x04},
    ['U'] = {0x11,0x11,0x11,0x11,0x11,0x11,0x0e},
    ['V'] = {0x11,0x11,0x11,0x11,0x11,0x0a,0x04},
    ['W'] = {0x11,0x11,0x11,0x15,0x15,0x15,0x0a},
    ['X'] = {0x11,0x11,0x0a,0x04,0x0a,0x11,0x11},
    ['Y'] = {0x11,0x11,0x0a,0x04,0x04,0x04,0x04},
    ['Z'] = {0x1f,0x01,0x02,0x04,0x08,0x10,0x1f},
    ['.'] = {0x00,0x00,0x00,0x00,0x00,0x0c,0x0c},
    [','] = {0x00,0x00,0x00,0x00,0x0c,0x04,0x08},
    ['-'] = {0x00,0x00,0x00,0x1f,0x00,0x00,0x00},
    ['_'] = {0x00,0x00,0x00,0x00,0x00,0x00,0x1f},
    [':'] = {0x00,0x0c,0x0c,0x00,0x0c,0x0c,0x00},
    ['/'] = {0x01,0x02,0x02,0x04,0x08,0x08,0x10},
    ['\\'] = {0x10,0x08,0x08,0x04,0x02,0x02,0x01},
    ['?'] = {0x0e,0x11,0x01,0x02,0x04,0x00,0x04},
    ['!'] = {0x04,0x04,0x04,0x04,0x04,0x00,0x04},
    ['['] = {0x0e,0x08,0x08,0x08,0x08,0x08,0x0e},
    [']'] = {0x0e,0x02,0x02,0x02,0x02,0x02,0x0e},
    ['('] = {0x02,0x04,0x08,0x08,0x08,0x04,0x02},
    [')'] = {0x08,0x04,0x02,0x02,0x02,0x04,0x08},
    ['='] = {0x00,0x00,0x1f,0x00,0x1f,0x00,0x00},
    ['+'] = {0x00,0x04,0x04,0x1f,0x04,0x04,0x00},
    ['%'] = {0x19,0x19,0x02,0x04,0x08,0x13,0x13},
    ['#'] = {0x0a,0x0a,0x1f,0x0a,0x1f,0x0a,0x0a},
    ['\''] = {0x04,0x04,0x08,0x00,0x00,0x00,0x00},
    ['"'] = {0x0a,0x0a,0x0a,0x00,0x00,0x00,0x00},
    ['*'] = {0x00,0x04,0x15,0x0e,0x15,0x04,0x00},
    ['<'] = {0x02,0x04,0x08,0x10,0x08,0x04,0x02},
    ['>'] = {0x08,0x04,0x02,0x01,0x02,0x04,0x08},
    ['@'] = {0x0e,0x11,0x01,0x0d,0x15,0x15,0x0e}
};

static int open_framebuffer(Ui *ui)
{
    size_t height;

    ui->fb_fd = open("/dev/fb0", O_RDWR | O_CLOEXEC);
    if (ui->fb_fd < 0)
        return -1;
    if (ioctl(ui->fb_fd, FBIOGET_FSCREENINFO, &ui->fix) < 0 ||
        ioctl(ui->fb_fd, FBIOGET_VSCREENINFO, &ui->var) < 0)
        return -1;
    if ((ui->var.bits_per_pixel != 16 && ui->var.bits_per_pixel != 32) ||
        ui->var.xres < UI_WIDTH || ui->var.yres < UI_HEIGHT ||
        ui->var.xres_virtual < ui->var.xoffset + UI_WIDTH) {
        errno = ENOTSUP;
        return -1;
    }
    height = ui->var.yres_virtual != 0 ? ui->var.yres_virtual : ui->var.yres;
    if (height < ui->var.yoffset + UI_HEIGHT || ui->fix.line_length == 0) {
        errno = ENOTSUP;
        return -1;
    }
    if (ui->var.red.offset + ui->var.red.length > ui->var.bits_per_pixel ||
        ui->var.green.offset + ui->var.green.length > ui->var.bits_per_pixel ||
        ui->var.blue.offset + ui->var.blue.length > ui->var.bits_per_pixel ||
        ui->var.red.length == 0 || ui->var.green.length == 0 ||
        ui->var.blue.length == 0) {
        errno = ENOTSUP;
        return -1;
    }
    ui->fb_size = (size_t)ui->fix.line_length * height;
    ui->fb_mem = mmap(NULL, ui->fb_size, PROT_READ | PROT_WRITE,
                      MAP_SHARED, ui->fb_fd, 0);
    if (ui->fb_mem == MAP_FAILED) {
        ui->fb_mem = NULL;
        return -1;
    }
    return 0;
}

static void open_inputs(Ui *ui)
{
    int i;

    ui->input_count = 0;
    for (i = 0; i < UI_MAX_INPUTS; ++i) {
        char path[64];
        int fd;

        snprintf(path, sizeof(path), "/dev/input/event%d", i);
        fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (fd >= 0)
            ui->input_fds[ui->input_count++] = fd;
    }
}

int ui_restore(Ui *ui)
{
    ui->fb_fd = -1;
    ui->fb_mem = NULL;
    if (open_framebuffer(ui) < 0) {
        ui_release(ui);
        return -1;
    }
    open_inputs(ui);
    if (ui->input_count == 0) {
        errno = ENODEV;
        ui_release(ui);
        return -1;
    }
    return 0;
}

int ui_init(Ui *ui)
{
    memset(ui, 0, sizeof(*ui));
    ui->fb_fd = -1;
    ui->pixels = calloc(UI_WIDTH * UI_HEIGHT, sizeof(*ui->pixels));
    if (ui->pixels == NULL)
        return -1;
    if (ui_restore(ui) < 0) {
        free(ui->pixels);
        ui->pixels = NULL;
        return -1;
    }
    return 0;
}

void ui_release(Ui *ui)
{
    int i;

    for (i = 0; i < ui->input_count; ++i) {
        if (ui->input_fds[i] >= 0)
            close(ui->input_fds[i]);
        ui->input_fds[i] = -1;
    }
    ui->input_count = 0;
    if (ui->fb_mem != NULL) {
        munmap(ui->fb_mem, ui->fb_size);
        ui->fb_mem = NULL;
    }
    if (ui->fb_fd >= 0) {
        close(ui->fb_fd);
        ui->fb_fd = -1;
    }
}

void ui_close(Ui *ui)
{
    ui_release(ui);
    free(ui->pixels);
    ui->pixels = NULL;
}

static UiEvent translate_event(const struct input_event *event)
{
    if (event->type == EV_KEY && event->value == 1) {
        switch (event->code) {
        case KEY_UP: case BTN_DPAD_UP: return UI_UP;
        case KEY_DOWN: case BTN_DPAD_DOWN: return UI_DOWN;
        case KEY_LEFT: case BTN_DPAD_LEFT: return UI_LEFT;
        case KEY_RIGHT: case BTN_DPAD_RIGHT: return UI_RIGHT;
        case KEY_ENTER: case KEY_SPACE: case BTN_SOUTH: case BTN_START: return UI_A;
        case KEY_ESC: case BTN_EAST: case BTN_SELECT: return UI_B;
        case KEY_BACKSPACE: return UI_BACKSPACE;
        default: return UI_NONE;
        }
    }
    if (event->type == EV_ABS) {
        if (event->code == ABS_HAT0Y && event->value != 0)
            return event->value < 0 ? UI_UP : UI_DOWN;
        if (event->code == ABS_HAT0X && event->value != 0)
            return event->value < 0 ? UI_LEFT : UI_RIGHT;
    }
    return UI_NONE;
}

UiEvent ui_wait_event(Ui *ui, int timeout_ms)
{
    struct pollfd fds[UI_MAX_INPUTS];
    int i;

    for (i = 0; i < ui->input_count; ++i) {
        fds[i].fd = ui->input_fds[i];
        fds[i].events = POLLIN;
        fds[i].revents = 0;
    }
    for (;;) {
        int ready = poll(fds, (nfds_t)ui->input_count, timeout_ms);
        if (ready < 0) {
            if (errno == EINTR)
                continue;
            return UI_NONE;
        }
        if (ready == 0)
            return UI_NONE;
        for (i = 0; i < ui->input_count; ++i) {
            if (fds[i].revents & POLLIN) {
                struct input_event events[16];
                ssize_t bytes = read(fds[i].fd, events, sizeof(events));
                size_t j;

                if (bytes <= 0)
                    continue;
                for (j = 0; j < (size_t)bytes / sizeof(events[0]); ++j) {
                    UiEvent translated = translate_event(&events[j]);
                    if (translated != UI_NONE)
                        return translated;
                }
            }
        }
    }
}

void ui_rect(Ui *ui, int x, int y, int width, int height, uint32_t color)
{
    int row;

    if (width <= 0 || height <= 0 || x >= UI_WIDTH || y >= UI_HEIGHT)
        return;
    if (x < 0) { width += x; x = 0; }
    if (y < 0) { height += y; y = 0; }
    if (x + width > UI_WIDTH) width = UI_WIDTH - x;
    if (y + height > UI_HEIGHT) height = UI_HEIGHT - y;
    for (row = y; row < y + height; ++row) {
        uint32_t *out = ui->pixels + (size_t)row * UI_WIDTH + x;
        int col;
        for (col = 0; col < width; ++col)
            out[col] = color;
    }
}

void ui_clear(Ui *ui, uint32_t color)
{
    ui_rect(ui, 0, 0, UI_WIDTH, UI_HEIGHT, color);
}

static unsigned char printable(unsigned char c)
{
    if (c >= 'a' && c <= 'z')
        c = (unsigned char)(c - 'a' + 'A');
    if (c >= 128 || (c != ' ' && font[c][0] == 0 && font[c][1] == 0 &&
                     font[c][2] == 0 && font[c][3] == 0 && font[c][4] == 0 &&
                     font[c][5] == 0 && font[c][6] == 0))
        return '?';
    return c;
}

void ui_text(Ui *ui, int x, int y, const char *text, int scale, uint32_t color)
{
    const unsigned char *p = (const unsigned char *)text;

    if (scale < 1)
        scale = 1;
    while (*p != '\0') {
        unsigned char c = printable(*p++);
        int row, col;
        for (row = 0; row < 7; ++row) {
            for (col = 0; col < 5; ++col) {
                if (font[c][row] & (uint8_t)(1U << (4 - col)))
                    ui_rect(ui, x + col * scale, y + row * scale,
                            scale, scale, color);
            }
        }
        x += 6 * scale;
        if (x >= UI_WIDTH)
            break;
    }
}

void ui_text_center(Ui *ui, int y, const char *text, int scale, uint32_t color)
{
    int width = (int)strlen(text) * 6 * scale;
    ui_text(ui, (UI_WIDTH - width) / 2, y, text, scale, color);
}

void ui_text_wrap(Ui *ui, int x, int y, int columns, int max_lines,
                  const char *text, int scale, uint32_t color)
{
    const char *p = text;
    int line;

    for (line = 0; line < max_lines && *p != '\0'; ++line) {
        char buffer[256];
        size_t length = strlen(p);
        if (length > (size_t)columns)
            length = (size_t)columns;
        if (length >= sizeof(buffer))
            length = sizeof(buffer) - 1;
        memcpy(buffer, p, length);
        buffer[length] = '\0';
        ui_text(ui, x, y + line * 8 * scale, buffer, scale, color);
        p += length;
    }
}

static uint32_t pack_channel(uint32_t value, struct fb_bitfield field)
{
    uint32_t scaled = field.length >= 8 ? value << (field.length - 8)
                                        : value >> (8 - field.length);
    uint64_t mask = field.length == 32 ? 0xffffffffULL : ((1ULL << field.length) - 1ULL);
    return (uint32_t)(((uint64_t)scaled & mask) << field.offset);
}

void ui_flush(Ui *ui)
{
    int x, y;

    if (ui->fb_mem == NULL)
        return;
    for (y = 0; y < UI_HEIGHT; ++y) {
        for (x = 0; x < UI_WIDTH; ++x) {
            uint32_t color = ui->pixels[(size_t)y * UI_WIDTH + x];
            uint32_t packed = pack_channel((color >> 16) & 0xff, ui->var.red) |
                              pack_channel((color >> 8) & 0xff, ui->var.green) |
                              pack_channel(color & 0xff, ui->var.blue);
            uint8_t *out = (uint8_t *)ui->fb_mem +
                (size_t)(y + ui->var.yoffset) * ui->fix.line_length +
                (size_t)(x + ui->var.xoffset) * (ui->var.bits_per_pixel / 8);
            if (ui->var.bits_per_pixel == 16) {
                uint16_t value = (uint16_t)packed;
                memcpy(out, &value, sizeof(value));
            } else {
                memcpy(out, &packed, sizeof(packed));
            }
        }
    }
}

void ui_notice(Ui *ui, const char *title, const char *line1, const char *line2)
{
    ui_clear(ui, BG);
    ui_text_center(ui, 90, title, 3, TEXT);
    ui_text_center(ui, 180, line1, 2, TEXT);
    if (line2 != NULL)
        ui_text_center(ui, 216, line2, 2, MUTED);
    ui_text_center(ui, 410, "A/B BACK   LOGS AVAILABLE IN MAIN MENU", 1, MUTED);
    ui_flush(ui);
    for (;;) {
        UiEvent event = ui_wait_event(ui, -1);
        if (event == UI_A || event == UI_B)
            return;
    }
}

static int keyboard_move(int index, int count, UiEvent event)
{
    int rows = (count + 9) / 10;

    if (index < count && (event == UI_LEFT || event == UI_RIGHT)) {
        int start = index / 10 * 10;
        int length = count - start < 10 ? count - start : 10;
        int col = index - start;
        col = (col + (event == UI_RIGHT ? 1 : length - 1)) % length;
        return start + col;
    }
    if (index >= count && (event == UI_LEFT || event == UI_RIGHT))
        return count + (index - count + (event == UI_RIGHT ? 1 : 2)) % 3;
    if (event == UI_UP || event == UI_DOWN) {
        if (index >= count) {
            int col = (index - count) * 4 + 2;
            int row = event == UI_DOWN ? 0 : rows - 1;
            int next = row * 10 + col;
            return next < count ? next : count - 1;
        }
        {
            int row = index / 10;
            int col = index % 10;
            if (event == UI_UP && row > 0)
                return index - 10;
            if (event == UI_DOWN && row + 1 < rows) {
                int next = index + 10;
                return next < count ? next : count - 1;
            }
            return count + (col < 4 ? 0 : (col < 8 ? 1 : 2));
        }
    }
    return index;
}

int ui_keyboard(Ui *ui, const char *title, const char *allowed,
                char *value, size_t value_cap)
{
    static const char master[] = "1234567890abcdefghijklmnopqrstuvwxyz.-_";
    char keys[64];
    int count = 0;
    int selected = 0;
    size_t i;

    for (i = 0; master[i] != '\0'; ++i) {
        if (strchr(allowed, master[i]) != NULL)
            keys[count++] = master[i];
    }
    for (;;) {
        int rows = (count + 9) / 10;
        int row;
        UiEvent event;

        ui_clear(ui, BG);
        ui_text_center(ui, 12, title, 3, TEXT);
        ui_text_wrap(ui, 20, 50, 50, 6, value, 2, SELECTED);
        ui_rect(ui, 20, 166, 600, 2, PANEL);
        for (row = 0; row < rows; ++row) {
            int col;
            int length = count - row * 10 < 10 ? count - row * 10 : 10;
            for (col = 0; col < length; ++col) {
                int index = row * 10 + col;
                int x = 22 + col * 60;
                int y = 190 + row * 42;
                char label[2] = {keys[index], '\0'};
                ui_rect(ui, x, y, 56, 38, selected == index ? SELECTED : PANEL);
                ui_text(ui, x + 20, y + 12, label, 2,
                        selected == index ? BG : TEXT);
            }
        }
        for (i = 0; i < 3; ++i) {
            static const char *labels[] = {"DEL", "DONE", "CANCEL"};
            int x = 30 + (int)i * 200;
            int active = selected == count + (int)i;
            ui_rect(ui, x, 402, 180, 44, active ? SELECTED : PANEL);
            ui_text(ui, x + (180 - (int)strlen(labels[i]) * 12) / 2,
                    416, labels[i], 2, active ? BG : TEXT);
        }
        ui_text_center(ui, 462, "DPAD MOVE  A EDIT/OK  B CANCEL  BACKSPACE DEL", 1, MUTED);
        ui_flush(ui);

        event = ui_wait_event(ui, -1);
        if (event == UI_B)
            return 0;
        if (event == UI_BACKSPACE) {
            size_t length = strlen(value);
            if (length > 0)
                value[length - 1] = '\0';
            continue;
        }
        if (event == UI_UP || event == UI_DOWN || event == UI_LEFT || event == UI_RIGHT) {
            selected = keyboard_move(selected, count, event);
            continue;
        }
        if (event != UI_A)
            continue;
        if (selected < count) {
            size_t length = strlen(value);
            if (length + 1 < value_cap) {
                value[length] = keys[selected];
                value[length + 1] = '\0';
            }
        } else if (selected == count) {
            size_t length = strlen(value);
            if (length > 0)
                value[length - 1] = '\0';
        } else if (selected == count + 1) {
            return 1;
        } else {
            return 0;
        }
    }
}
