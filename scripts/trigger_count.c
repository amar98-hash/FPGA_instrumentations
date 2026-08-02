#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <math.h>


static char *format_hex32(int32_t value, char *buffer, size_t size) {
    snprintf(buffer, size, "0x%08X", (uint32_t)value);
    return buffer;
}

static char *format_hex64(uint64_t value, char *buffer, size_t size) {
    snprintf(buffer, size, "0x%016llX", (unsigned long long)value);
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

    /* Reject trailing non-whitespace characters. */
    while (*end == ' ' || *end == '\t' || *end == '\n') {
        end++;
    }

    if (*end != '\0') {
        return 0;
    }

    /*
     * Red Pitaya STEMlab 125-14, ±1 V input range:
     * 1000 mV corresponds to 8192 ADC counts.
     */
    double adc_counts = level_mv * 8192.0 / 1000.0;

    /* Clamp to signed 14-bit ADC range. */
    if (adc_counts < -8192.0) {
        adc_counts = -8192.0;
    }

    if (adc_counts > 8191.0) {
        adc_counts = 8191.0;
    }

    return (int32_t)(adc_counts >= 0.0
    ? adc_counts + 0.5
    : adc_counts - 0.5);
}

static int parse_milliseconds(const char *text) {
    char *end = NULL;
    double value = strtod(text, &end);
    if (end == text) {
        return 0;
    }
    return (int)value;
}

static int32_t convert_delay_to_clocks_ms(int milliseconds, int clock_hz) {
    return (int32_t)((int64_t)milliseconds * clock_hz / 1000);
}

static int32_t convert_window_to_clocks_ms(int milliseconds, int clock_hz) {
    return (int32_t)((int64_t)milliseconds * clock_hz / 1000);
}

static uint32_t convert_microseconds_to_clocks_us(uint32_t microseconds, int clock_hz) {
    return (uint32_t)((uint64_t)microseconds * (uint64_t)clock_hz / 1000000ULL);
}

static int g_running = 1;

static void handle_signal(int sig) {
    (void)sig;
    g_running = 0;
}

static void sleep_seconds(double seconds) {
    struct timespec ts;
    ts.tv_sec = (time_t)seconds;
    ts.tv_nsec = (long)((seconds - (double)ts.tv_sec) * 1000000000.0);
    while (nanosleep(&ts, &ts) == -1 && errno == EINTR) {
        continue;
    }
}

static int run_monitor(const char *reg, char *out, size_t out_size) {
    char cmd[256];
    FILE *fp;
    int rc;

    if (snprintf(cmd, sizeof(cmd), "monitor %s", reg) >= (int)sizeof(cmd)) {
        fprintf(stderr, "Command too long for register %s\n", reg);
        return -1;
    }

    fp = popen(cmd, "r");
    if (!fp) {
        fprintf(stderr, "Failed to run monitor for register %s: %s\n", reg, strerror(errno));
        return -1;
    }

    if (!fgets(out, (int)out_size, fp)) {
        pclose(fp);
        fprintf(stderr, "No output from monitor for register %s\n", reg);
        return -1;
    }

    rc = pclose(fp);
    if (rc != 0) {
        fprintf(stderr, "monitor command failed for register %s\n", reg);
        return -1;
    }

    return 0;
}

static unsigned long long parse_value(const char *text) {
    char *end = NULL;
    unsigned long long value;

    value = strtoull(text, &end, 0);
    if (end == text) {
        return 0;
    }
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
    int rc;

    if (snprintf(cmd, sizeof(cmd), "monitor %s %s >/dev/null", reg, value) >= (int)sizeof(cmd)) {
        fprintf(stderr, "Command too long for register write %s\n", reg);
        return -1;
    }

    rc = system(cmd);
    if (rc != 0) {
        fprintf(stderr, "Failed to write %s = %s\n", reg, value);
        return -1;
    }
    return 0;
}

static void cleanup(const char *out1_reg, const char *control_reg, const char *out1_low) {
    (void)set_register(out1_reg, out1_low);
    (void)set_register(control_reg, "0x0");
}





int main(int argc, char **argv) {
    const char *level = getenv("LEVEL");
    const char *delay = getenv("DELAY");
    const char *window = getenv("WINDOW");
    const char *runtime_str = getenv("RUNTIME_SECONDS");
    const char *data_file = getenv("DATA_FILE");
    const char *trigger_mode = getenv("TRIGGER_MODE");
    const char *high_time_str = getenv("HIGH_TIME");
    const char *low_time_str = getenv("LOW_TIME");
    const char *trigger_count_str = getenv("TRIGGER_COUNT");
    const char *ramp_period_str = getenv("RAMP_PERIOD");
    const char *ramp_vmax_str = getenv("RAMP_VMAX");

    const char *pwm_cfg = "0x40200000";
    const char *out1_reg = "0x40200004";
    const char *out1_low = "0x00000000";

    const char *control_reg = "0x40700000";
    const char *trigger_level_reg = "0x40700004";
    const char *delay_count_reg = "0x40700008";
    const char *window_count_reg = "0x4070000C";
    const char *status_reg = "0x40700010";
    const char *data_reg = "0x40700014";
    const char *count_reg = "0x40700018";

    const char *trigger_count_reg = "0x4070001c";
    const char *ramp_period_reg = "0x40700020";
    const char *ramp_vmax_reg = "0x40700024";

    double high_time = 0.005;
    double low_time = 0.045;
    int32_t ramp_period = 1000;
    double ramp_vmax = 1000.0;
    int32_t trigger_count = 1000;
    int runtime_seconds = 60;
    int use_out1_trigger = 0;
    FILE *fp;
    unsigned long long status_value;
    unsigned long long data_hex;
    unsigned long long count_hex;
    int capture = 0;
    time_t start_time;

    if (!level) level = "12288";
    if (!delay) delay = "1000";
    if (!window) window = "100";
    if (!runtime_str) runtime_str = "60";
    if (!data_file) data_file = "data.dat";
    if (!high_time_str) high_time_str = "0.005";
    if (!low_time_str) low_time_str = "0.045";
    if (!trigger_mode) trigger_mode = "out1";
    if (!trigger_count_str) trigger_count_str = "1000";
    if (!ramp_period_str) ramp_period_str = "1000";
    if (!ramp_vmax_str) ramp_vmax_str = "1000";
    if (strcmp(trigger_mode, "out1") == 0 || strcmp(trigger_mode, "1") == 0 || strcmp(trigger_mode, "true") == 0) {
        use_out1_trigger = 0;
    }

    if (argc >= 2) level = argv[1];
    if (argc >= 3) delay = argv[2];
    if (argc >= 4) window = argv[3];
    if (argc >= 5) ramp_period_str = argv[4];
    if (argc >= 6) ramp_vmax_str = argv[5];
    if (argc >= 7) trigger_count_str = argv[6];

    high_time = strtod(high_time_str, NULL);
    low_time = strtod(low_time_str, NULL);
    ramp_period = strtol(ramp_period_str, NULL, 0);
    ramp_vmax = strtol(ramp_vmax_str, NULL, 0);
    trigger_count = strtol(trigger_count_str, NULL, 0);
    runtime_seconds = (int)strtol(runtime_str, NULL, 0);

    signal(SIGINT, handle_signal);
    signal(SIGTERM, handle_signal);

    printf("==============================================\n");
    printf("Peak and trigger-count acquisition\n");
    printf("==============================================\n");
    printf("Initializing acquisition path...\n");

    if (set_register(pwm_cfg, "0x00000051") != 0) return 1;
    if (set_register(pwm_cfg, "0x00000011") != 0) return 1;
    if (set_register(out1_reg, out1_low) != 0) return 1;

    printf("Configuring acquisition...\n");
    remove(data_file);

    {
        int32_t signed_level = parse_signed_level(level);
        int32_t delay_clocks = convert_delay_to_clocks_ms(parse_milliseconds(delay), 125000000);
        int32_t window_clocks = convert_window_to_clocks_ms(parse_milliseconds(window), 125000000);
        char level_hex[24];
        char delay_hex[24];
        char window_hex[24];

        format_hex32(signed_level, level_hex, sizeof(level_hex));
        format_hex32(delay_clocks, delay_hex, sizeof(delay_hex));
        format_hex32(window_clocks, window_hex, sizeof(window_hex));

        if (set_register(control_reg, "0x0") != 0) return 1;
        if (set_register(control_reg, "0x2") != 0) return 1;
        if (set_register(trigger_level_reg, level_hex) != 0) return 1;
        if (set_register(delay_count_reg, delay_hex) != 0) return 1;
        if (set_register(window_count_reg, window_hex) != 0) return 1;

        printf("Using trigger level:   %s -> %s\n", level, level_hex);
        printf("Using delay count:     %s ms -> %s\n", delay, delay_hex);
        printf("Using window count:    %s ms -> %s\n", window, window_hex);
        printf("Using runtime:         %d s\n", runtime_seconds);
        printf("Using high time:       %s\n", high_time_str);
        printf("Using low time:        %s\n", low_time_str);
        printf("Using trigger mode:   %s\n", use_out1_trigger ? "out1" : "external");
    }

    {
        uint32_t ramp_period_us_val = (uint32_t)strtoul(ramp_period_str, NULL, 0);
        uint32_t ramp_period_clocks = convert_microseconds_to_clocks_us(ramp_period_us_val, 125000000);
        int32_t ramp_vmax_counts = parse_signed_level(ramp_vmax_str);

        char ramp_period_hex[24];
        char ramp_vmax_hex[24];

        format_hex32((int32_t)ramp_period_clocks, ramp_period_hex, sizeof(ramp_period_hex));
        format_hex32(ramp_vmax_counts, ramp_vmax_hex, sizeof(ramp_vmax_hex));

        if (set_register(ramp_period_reg, ramp_period_hex) != 0) return 1;
        if (set_register(ramp_vmax_reg, ramp_vmax_hex) != 0) return 1;

        printf("Using ramp period:    %s us -> %s (clock cycles)\n", ramp_period_str, ramp_period_hex);
        printf("Using ramp vmax:      %s mV -> %s (signed 14-bit counts)\n", ramp_vmax_str, ramp_vmax_hex);
        
        /* Probe ADC in1 at data_reg to verify mapping */
        {
            char adc_text[64];
            if (run_monitor(data_reg, adc_text, sizeof(adc_text)) == 0) {
                unsigned long long adc_hex = parse_value(adc_text);
                int32_t adc_signed = signed_value_from_hex(adc_hex);
                double adc_mv = (double)adc_signed * 1000.0 / 8192.0;
                char adc_hex_buf[24];
                format_hex32(adc_signed, adc_hex_buf, sizeof(adc_hex_buf));
                printf("ADC probe %s -> %s -> %d counts -> %.3f mV\n", data_reg, adc_hex_buf, adc_signed, adc_mv);
            } else {
                fprintf(stderr, "ADC probe failed for %s\n", data_reg);
            }
        }
    }

    if (set_register(control_reg, "0x1") != 0) return 1;

    printf("\nAcquisition enabled.\nPress Ctrl+C to stop.\n\n");

    fp = fopen(data_file, "a");
    if (!fp) {
        fprintf(stderr, "Unable to open output file %s: %s\n", data_file, strerror(errno));
        cleanup(out1_reg, control_reg, out1_low);
        return 1;
    }

    start_time = time(NULL);
    while (g_running) {
        time_t now = time(NULL);
        if (now - start_time >= runtime_seconds) {
            break;
        }

        if (use_out1_trigger) {
            if (set_register(out1_reg, out1_low) != 0) return 1;
            sleep_seconds(0.001);
            if (set_register(out1_reg, "0x10000000") != 0) return 1;
            sleep_seconds(high_time);
            if (set_register(out1_reg, out1_low) != 0) return 1;
            sleep_seconds(low_time);
        }

        int timeout = 0;
        while (g_running) {
            char status_text[64];
            if (run_monitor(status_reg, status_text, sizeof(status_text)) != 0) return 1;
            status_value = parse_value(status_text);
            if ((status_value & 1ULL) != 0) {
                break;
            }
            timeout++;
            if (timeout >= 1000) {
                printf("ERROR: Timed out waiting for data_ready (poll=%d, status=0x%llX)\n", timeout, (unsigned long long)status_value);
                break;
            }
            sleep_seconds(0.001);
        }

        if (g_running && timeout < 1000) {
            char data_text[64];
            char count_text[64];
            int32_t peak_signed;
            unsigned int count_unsigned;

            if (run_monitor(data_reg, data_text, sizeof(data_text)) != 0) return 1;
            if (run_monitor(count_reg, count_text, sizeof(count_text)) != 0) return 1;

            data_hex = parse_value(data_text);
            count_hex = parse_value(count_text);
            peak_signed = signed_value_from_hex(data_hex);
            count_unsigned = (unsigned int)count_hex;

            capture++;
            fprintf(fp, "%d %u %d\n", capture, count_unsigned, peak_signed);
            fflush(fp);

            if (set_register(control_reg, "0x3") != 0) return 1;

            while (g_running) {
                char status_text[64];
                if (run_monitor(status_reg, status_text, sizeof(status_text)) != 0) return 1;
                status_value = parse_value(status_text);
                if ((status_value & 1ULL) == 0) {
                    break;
                }
                sleep_seconds(0.001);
            }
        }

    }

    fclose(fp);
    cleanup(out1_reg, control_reg, out1_low);

    printf("Wrote %d captures to %s\n", capture, data_file);
    return 0;
}
