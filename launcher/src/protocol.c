#include "protocol.h"

#include <string.h>

int rg_valid_ipv4(const char *text)
{
    int parts = 0;

    if (text == NULL || *text == '\0')
        return 0;
    while (*text != '\0') {
        unsigned value = 0;
        int digits = 0;

        while (*text >= '0' && *text <= '9') {
            if (++digits > 3)
                return 0;
            value = value * 10U + (unsigned)(*text - '0');
            ++text;
        }
        if (digits == 0 || value > 255U)
            return 0;
        ++parts;
        if (*text == '\0')
            break;
        if (*text != '.')
            return 0;
        ++text;
        if (*text == '\0')
            return 0;
    }
    return parts == 4;
}

int rg_valid_fingerprint(const char *text)
{
    int i;

    if (text == NULL || strlen(text) != 12)
        return 0;
    for (i = 0; i < 12; ++i) {
        if (!((text[i] >= '0' && text[i] <= '9') ||
              (text[i] >= 'a' && text[i] <= 'f')))
            return 0;
    }
    return 1;
}

int rg_split_host_code(const char *text, char *ip, size_t ip_cap,
                       char *fingerprint, size_t fingerprint_cap)
{
    const char *dash;
    size_t ip_len;

    if (text == NULL || ip == NULL || fingerprint == NULL ||
        ip_cap < 16 || fingerprint_cap < 13)
        return 0;
    dash = strchr(text, '-');
    if (dash == NULL || dash == text || strchr(dash + 1, '-') != NULL)
        return 0;
    ip_len = (size_t)(dash - text);
    if (ip_len >= ip_cap || strlen(dash + 1) >= fingerprint_cap)
        return 0;
    memcpy(ip, text, ip_len);
    ip[ip_len] = '\0';
    memcpy(fingerprint, dash + 1, strlen(dash + 1) + 1);
    return rg_valid_ipv4(ip) && rg_valid_fingerprint(fingerprint);
}

int rg_valid_host_code(const char *text)
{
    char ip[16];
    char fingerprint[13];

    return rg_split_host_code(text, ip, sizeof(ip),
                              fingerprint, sizeof(fingerprint));
}

int rg_valid_stream_host(const char *text)
{
    const unsigned char *p = (const unsigned char *)text;

    if (p == NULL || *p == '\0' || *p == '-')
        return 0;
    for (; *p != '\0'; ++p) {
        if (!((*p >= 'a' && *p <= 'z') ||
              (*p >= '0' && *p <= '9') ||
              *p == '.' || *p == '_' || *p == '-'))
            return 0;
    }
    return 1;
}
