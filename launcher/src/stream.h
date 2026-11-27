#ifndef RGLINK_STREAM_H
#define RGLINK_STREAM_H

#include "ui.h"

int stream_pair_flow(Ui *ui, const char *root, char *status, size_t status_cap);
int stream_play_flow(Ui *ui, const char *root, char *status, size_t status_cap);

#endif
