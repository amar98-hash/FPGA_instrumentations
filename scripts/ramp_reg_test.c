#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <errno.h>
#include <string.h>

static char *format_hex32(uint32_t value, char *buffer, size_t size) {
    snprintf(buffer, size, "0x%08X", value);
    return buffer;
}

static int32_t parse_signed_level(const char *text)
{
    char *end = NULL;
    double level_mv;

    errno = 0;
    level_mv = strtod(text, &end);

    if (end == text || errno == ERANGE) {
        return 0;
    }

    while (*end == ' ' || *end == '\t' || *end == '\n') {
        end++;
    }

    if (*end != '\0') {
        return 0;
    }

    double adc_counts = level_mv * 8192.0 / 1000.0;

    if (adc_counts < -8192.0) adc_counts = -8192.0;
    if (adc_counts > 8191.0) adc_counts = 8191.0;

    return (int32_t)(adc_counts >= 0.0 ? adc_counts + 0.5 : adc_counts - 0.5);
}

static uint32_t convert_microseconds_to_clocks_us(uint32_t microseconds, int clock_hz) {
    return (uint32_t)((uint64_t)microseconds * (uint64_t)clock_hz / 1000000ULL);
}

static int run_monitor(const char *reg, char *out, size_t out_size) {
    char cmd[256];
    FILE *fp;

    if (snprintf(cmd, sizeof(cmd), "monitor %s", reg) >= (int)sizeof(cmd)) {
        return -1;
    }

    fp = popen(cmd, "r");
    if (!fp) return -1;

    if (!fgets(out, (int)out_size, fp)) {
        pclose(fp);
        return -1;
    }

    int rc = pclose(fp);
    if (rc != 0) return -1;
    return 0;
}

static unsigned long long parse_value(const char *text) {
    char *end = NULL;
    unsigned long long value = strtoull(text, &end, 0);
    if (end == text) return 0;
    return value;
}

static int32_t signed_value_from_hex(unsigned long long value) {
    uint32_t u = (uint32_t)value;
    if (u & 0x80000000u) {
        return (int32_t)(u - 0x100000000ULL);
    }
    return (int32_t)u;
}

static int set_register(const char *reg, const char *value) {
    char cmd[256];
    if (snprintf(cmd, sizeof(cmd), "monitor %s %s >/dev/null", reg, value) >= (int)sizeof(cmd)) {
        return -1;
    }
    int rc = system(cmd);
    return rc == 0 ? 0 : -1;
}

int main(int argc, char **argv) {
    const char *ramp_period_reg = "0x40700020";
    const char *ramp_vmax_reg = "0x40700024";
    const int clock_hz = 125000000;

    const char *ramp_period_str = argc >= 2 ? argv[1] : "1000"; /* us */
    const char *ramp_vmax_str = argc >= 3 ? argv[2] : "1000";   /* mV */

    uint32_t ramp_period_us = (uint32_t)strtoul(ramp_period_str, NULL, 0);
    uint32_t ramp_period_clocks = convert_microseconds_to_clocks_us(ramp_period_us, clock_hz);
    int32_t ramp_vmax_counts = parse_signed_level(ramp_vmax_str);

    char ramp_period_hex[24];
    char ramp_vmax_hex[24];

    format_hex32(ramp_period_clocks, ramp_period_hex, sizeof(ramp_period_hex));
    format_hex32((uint32_t)ramp_vmax_counts, ramp_vmax_hex, sizeof(ramp_vmax_hex));

    printf("Writing ramp period: %s us -> %s\n", ramp_period_str, ramp_period_hex);
    if (set_register(ramp_period_reg, ramp_period_hex) != 0) {
        fprintf(stderr, "Failed to write %s\n", ramp_period_reg);
        return 1;
    }

    printf("Writing ramp vmax:   %s mV -> %s\n", ramp_vmax_str, ramp_vmax_hex);
    if (set_register(ramp_vmax_reg, ramp_vmax_hex) != 0) {
        fprintf(stderr, "Failed to write %s\n", ramp_vmax_reg);
        return 1;
    }

    /* Read back ramp_period */
    char readbuf[128];
    if (run_monitor(ramp_period_reg, readbuf, sizeof(readbuf)) == 0) {
        unsigned long long val = parse_value(readbuf);
        uint32_t cycles = (uint32_t)val;
        double us_back = (double)cycles * 1e6 / (double)clock_hz;
        printf("Read %s -> 0x%08X -> %u cycles -> %.3f us\n", ramp_period_reg, (unsigned int)cycles, cycles, us_back);
    } else {
        fprintf(stderr, "Failed to read back %s\n", ramp_period_reg);
    }

    /* Read back ramp_vmax */
    if (run_monitor(ramp_vmax_reg, readbuf, sizeof(readbuf)) == 0) {
        unsigned long long val = parse_value(readbuf);
        int32_t counts = signed_value_from_hex(val);
        double mv_back = (double)counts * 1000.0 / 8192.0;
        printf("Read %s -> 0x%08X -> %d counts -> %.3f mV\n", ramp_vmax_reg, (unsigned int)(uint32_t)val, counts, mv_back);
    } else {
        fprintf(stderr, "Failed to read back %s\n", ramp_vmax_reg);
    }

    return 0;
}
