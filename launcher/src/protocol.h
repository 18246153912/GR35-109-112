#ifndef RGLINK_PROTOCOL_H
#define RGLINK_PROTOCOL_H

#include <stddef.h>

int rg_valid_ipv4(const char *text);
int rg_valid_fingerprint(const char *text);
int rg_valid_host_code(const char *text);
int rg_split_host_code(const char *text, char *ip, size_t ip_cap,
                       char *fingerprint, size_t fingerprint_cap);
int rg_valid_stream_host(const char *text);

#endif
