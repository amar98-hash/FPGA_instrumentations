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

static uint32_t convert_milliseconds_to_clocks_ms(uint32_t milliseconds, int clock_hz) {
    return (uint32_t)((uint64_t)milliseconds * (uint64_t)clock_hz / 1000ULL);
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
    return rc == 0 ? 0 : -1;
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

static int read_register(const char *reg, unsigned long long *value_out) {
    char buf[128];
    if (run_monitor(reg, buf, sizeof(buf)) != 0) return -1;
    *value_out = parse_value(buf);
    return 0;
}

int main(int argc, char **argv) {
    const char *control_reg = "0x40700000";
    const char *trigger_level_reg = "0x40700004";
    const char *delay_count_reg = "0x40700008";
    const char *window_count_reg = "0x4070000C";
    const char *status_reg = "0x40700010";
    const char *data_reg = "0x40700014";
    const char *count_reg = "0x40700018";
    const char *trigger_count_reg = "0x4070001C";
    const char *ramp_period_reg = "0x40700020";
    const char *ramp_vmax_reg = "0x40700024";

    const int clock_hz = 125000000;
    const char *trigger_level_mv_str = argc >= 2 ? argv[1] : "1000";
    const char *delay_ms_str = argc >= 3 ? argv[2] : "1000";
    const char *window_ms_str = argc >= 4 ? argv[3] : "100";
    const char *ramp_period_us_str = argc >= 5 ? argv[4] : "1000";
    const char *ramp_vmax_mv_str = argc >= 6 ? argv[5] : "1000";
    const char *trigger_count_str = argc >= 7 ? argv[6] : "1000";

    uint32_t trigger_level_counts = (uint32_t)parse_signed_level(trigger_level_mv_str);
    uint32_t delay_clocks = convert_milliseconds_to_clocks_ms((uint32_t)strtoul(delay_ms_str, NULL, 0), clock_hz);
    uint32_t window_clocks = convert_milliseconds_to_clocks_ms((uint32_t)strtoul(window_ms_str, NULL, 0), clock_hz);
    uint32_t ramp_period_clocks = convert_microseconds_to_clocks_us((uint32_t)strtoul(ramp_period_us_str, NULL, 0), clock_hz);
    int32_t ramp_vmax_counts = parse_signed_level(ramp_vmax_mv_str);
    uint32_t trigger_count = (uint32_t)strtoul(trigger_count_str, NULL, 0);

    char control_hex[24];
    char trigger_level_hex[24];
    char delay_hex[24];
    char window_hex[24];
    char trigger_count_hex[24];
    char ramp_period_hex[24];
    char ramp_vmax_hex[24];

    format_hex32(0x1, control_hex, sizeof(control_hex));
    format_hex32(trigger_level_counts, trigger_level_hex, sizeof(trigger_level_hex));
    format_hex32(delay_clocks, delay_hex, sizeof(delay_hex));
    format_hex32(window_clocks, window_hex, sizeof(window_hex));
    format_hex32(trigger_count, trigger_count_hex, sizeof(trigger_count_hex));
    format_hex32(ramp_period_clocks, ramp_period_hex, sizeof(ramp_period_hex));
    format_hex32((uint32_t)ramp_vmax_counts, ramp_vmax_hex, sizeof(ramp_vmax_hex));

    printf("Writing control      -> %s\n", control_hex);
    if (set_register(control_reg, control_hex) != 0) return 1;

    printf("Writing trigger lvl  -> %s mV -> %s\n", trigger_level_mv_str, trigger_level_hex);
    if (set_register(trigger_level_reg, trigger_level_hex) != 0) return 1;

    printf("Writing delay count  -> %s ms -> %s\n", delay_ms_str, delay_hex);
    if (set_register(delay_count_reg, delay_hex) != 0) return 1;

    printf("Writing window count -> %s ms -> %s\n", window_ms_str, window_hex);
    if (set_register(window_count_reg, window_hex) != 0) return 1;

    printf("Writing trigger cnt  -> %s -> %s\n", trigger_count_str, trigger_count_hex);
    if (set_register(trigger_count_reg, trigger_count_hex) != 0) return 1;

    printf("Writing ramp period  -> %s us -> %s\n", ramp_period_us_str, ramp_period_hex);
    if (set_register(ramp_period_reg, ramp_period_hex) != 0) return 1;

    printf("Writing ramp vmax    -> %s mV -> %s\n", ramp_vmax_mv_str, ramp_vmax_hex);
    if (set_register(ramp_vmax_reg, ramp_vmax_hex) != 0) return 1;

    printf("\nReading back registers...\n");

    unsigned long long value;
    if (read_register(control_reg, &value) == 0) {
        printf("CONTROL       (%s) = 0x%08X\n", control_reg, (unsigned int)value);
    }
    if (read_register(trigger_level_reg, &value) == 0) {
        int32_t signed_level = signed_value_from_hex(value);
        printf("TRIG_LEVEL    (%s) = 0x%08X -> %d counts\n", trigger_level_reg, (unsigned int)value, signed_level);
    }
    if (read_register(delay_count_reg, &value) == 0) {
        printf("DELAY_COUNT   (%s) = 0x%08X -> %u cycles\n", delay_count_reg, (unsigned int)value, (unsigned int)value);
    }
    if (read_register(window_count_reg, &value) == 0) {
        printf("WINDOW_COUNT  (%s) = 0x%08X -> %u cycles\n", window_count_reg, (unsigned int)value, (unsigned int)value);
    }
    if (read_register(status_reg, &value) == 0) {
        printf("STATUS        (%s) = 0x%08X\n", status_reg, (unsigned int)value);
    }
    if (read_register(data_reg, &value) == 0) {
        int32_t signed_data = signed_value_from_hex(value);
        printf("DATA          (%s) = 0x%08X -> %d\n", data_reg, (unsigned int)value, signed_data);
    }
    if (read_register(count_reg, &value) == 0) {
        printf("COUNT         (%s) = 0x%08X -> %u\n", count_reg, (unsigned int)value, (unsigned int)value);
    }
    if (read_register(trigger_count_reg, &value) == 0) {
        printf("TRIG_COUNT    (%s) = 0x%08X -> %u\n", trigger_count_reg, (unsigned int)value, (unsigned int)value);
    }
    if (read_register(ramp_period_reg, &value) == 0) {
        uint32_t cycles = (uint32_t)value;
        double us_back = (double)cycles * 1e6 / (double)clock_hz;
        printf("RAMP_PERIOD   (%s) = 0x%08X -> %u cycles -> %.3f us\n", ramp_period_reg, (unsigned int)value, (unsigned int)value, us_back);
    }
    if (read_register(ramp_vmax_reg, &value) == 0) {
        int32_t signed_vmax = signed_value_from_hex(value);
        double mv_back = (double)signed_vmax * 1000.0 / 8192.0;
        printf("RAMP_VMAX     (%s) = 0x%08X -> %d counts -> %.3f mV\n", ramp_vmax_reg, (unsigned int)value, signed_vmax, mv_back);
    }

    return 0;
}
