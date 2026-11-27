#ifndef RGLINK_UI_H
#define RGLINK_UI_H

#include <stddef.h>
#include <stdint.h>
#include <linux/fb.h>

#define UI_WIDTH 640
#define UI_HEIGHT 480
#define UI_MAX_INPUTS 32
#define UI_RGB(r, g, b) (((uint32_t)(r) << 16) | ((uint32_t)(g) << 8) | (uint32_t)(b))

typedef enum {
    UI_NONE = 0,
    UI_UP,
    UI_DOWN,
    UI_LEFT,
    UI_RIGHT,
    UI_A,
    UI_B,
    UI_BACKSPACE
} UiEvent;

typedef struct {
    int fb_fd;
    int input_fds[UI_MAX_INPUTS];
    int input_count;
    void *fb_mem;
    size_t fb_size;
    struct fb_var_screeninfo var;
    struct fb_fix_screeninfo fix;
    uint32_t *pixels;
} Ui;

int ui_init(Ui *ui);
int ui_restore(Ui *ui);
void ui_release(Ui *ui);
void ui_close(Ui *ui);
UiEvent ui_wait_event(Ui *ui, int timeout_ms);

void ui_clear(Ui *ui, uint32_t color);
void ui_rect(Ui *ui, int x, int y, int width, int height, uint32_t color);
void ui_text(Ui *ui, int x, int y, const char *text, int scale, uint32_t color);
void ui_text_center(Ui *ui, int y, const char *text, int scale, uint32_t color);
void ui_text_wrap(Ui *ui, int x, int y, int columns, int max_lines,
                  const char *text, int scale, uint32_t color);
void ui_flush(Ui *ui);
void ui_notice(Ui *ui, const char *title, const char *line1, const char *line2);
int ui_keyboard(Ui *ui, const char *title, const char *allowed,
                char *value, size_t value_cap);

#endif
