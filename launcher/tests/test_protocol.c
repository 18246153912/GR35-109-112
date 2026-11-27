#include "protocol.h"

#include <stdio.h>
#include <string.h>

static int checks;
static int failures;

#define CHECK(expression) do { \
    ++checks; \
    if (!(expression)) { \
        ++failures; \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #expression); \
    } \
} while (0)

static void test_ipv4(void)
{
    static const char *valid[] = {
        "0.0.0.0", "192.168.1.20", "255.255.255.255", "192.168.001.010"
    };
    static const char *invalid[] = {
        "", "1.1.1", "1.1.1.1.1", ".1.2.3.4", "1..2.3", "1.2.3.",
        "256.1.1.1", "1.2.3.999", "-1.2.3.4", "+1.2.3.4", "1.2.3.4a",
        "1.2.3.4\n", " 1.2.3.4", "0000.1.1.1", "0x1.2.3.4"
    };
    size_t i;

    for (i = 0; i < sizeof(valid) / sizeof(valid[0]); ++i)
        CHECK(rg_valid_ipv4(valid[i]));
    for (i = 0; i < sizeof(invalid) / sizeof(invalid[0]); ++i)
        CHECK(!rg_valid_ipv4(invalid[i]));
    CHECK(!rg_valid_ipv4(NULL));
}

static void test_fingerprint(void)
{
    CHECK(rg_valid_fingerprint("0123456789ab"));
    CHECK(rg_valid_fingerprint("ffffffffffff"));
    CHECK(!rg_valid_fingerprint("0123456789a"));
    CHECK(!rg_valid_fingerprint("0123456789abc"));
    CHECK(!rg_valid_fingerprint("0123456789AB"));
    CHECK(!rg_valid_fingerprint("0123456789ag"));
    CHECK(!rg_valid_fingerprint("0123456789a\n"));
    CHECK(!rg_valid_fingerprint(""));
    CHECK(!rg_valid_fingerprint(NULL));
}

static void test_host_code(void)
{
    char ip[16];
    char fingerprint[13];
    static const char *valid[] = {
        "192.168.1.20-0123456789ab", "0.0.0.0-ffffffffffff",
        "255.255.255.255-000000000000"
    };
    static const char *invalid[] = {
        "", "192.168.1.20", "192.168.1.20-", "-0123456789ab",
        "192.168.1.20-0123456789a", "192.168.1.20-0123456789abc",
        "192.168.1.20-0123456789AB", "999.168.1.20-0123456789ab",
        "192.168.1.20-0123456789ab-extra", "192.168.1.20_0123456789ab",
        "192.168.1.20-0123456789ab\n"
    };
    size_t i;

    for (i = 0; i < sizeof(valid) / sizeof(valid[0]); ++i)
        CHECK(rg_valid_host_code(valid[i]));
    for (i = 0; i < sizeof(invalid) / sizeof(invalid[0]); ++i)
        CHECK(!rg_valid_host_code(invalid[i]));
    CHECK(!rg_valid_host_code(NULL));
    CHECK(rg_split_host_code(valid[0], ip, sizeof(ip), fingerprint, sizeof(fingerprint)));
    CHECK(strcmp(ip, "192.168.1.20") == 0);
    CHECK(strcmp(fingerprint, "0123456789ab") == 0);
    CHECK(!rg_split_host_code(valid[0], ip, 4, fingerprint, sizeof(fingerprint)));
}

static void test_stream_host(void)
{
    CHECK(rg_valid_stream_host("pc"));
    CHECK(rg_valid_stream_host("gaming-pc.local"));
    CHECK(rg_valid_stream_host("192.168.1.2"));
    CHECK(rg_valid_stream_host("pc_2"));
    CHECK(!rg_valid_stream_host("GAMING-PC"));
    CHECK(!rg_valid_stream_host("-pc"));
    CHECK(!rg_valid_stream_host("pc name"));
    CHECK(!rg_valid_stream_host("pc/name"));
    CHECK(!rg_valid_stream_host("pc:40000"));
    CHECK(!rg_valid_stream_host(""));
    CHECK(!rg_valid_stream_host(NULL));
}

int main(void)
{
    test_ipv4();
    test_fingerprint();
    test_host_code();
    test_stream_host();
    if (failures != 0) {
        fprintf(stderr, "%d/%d protocol checks failed\n", failures, checks);
        return 1;
    }
    printf("protocol: %d checks passed\n", checks);
    return 0;
}
