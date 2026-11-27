#ifndef RGLINK_NETPLAY_H
#define RGLINK_NETPLAY_H

#include "ui.h"

int netplay_local_ipv4(char *out, size_t cap);
int netplay_host_flow(Ui *ui, const char *root, char *status, size_t status_cap);
int netplay_join_flow(Ui *ui, const char *root, char *status, size_t status_cap);

#endif
