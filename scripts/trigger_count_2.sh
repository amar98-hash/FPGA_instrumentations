cat > trigger_count.sh <<'EOF'
#!/bin/sh

###############################################################################
# External-trigger peak acquisition
#
# Output columns:
#   capture_number unix_time elapsed_seconds trigger_count peak_adc
#
# Usage:
#   ./trigger_count.sh LEVEL DELAY WINDOW RUNTIME_SECONDS
#
# Example for approximately 0.3 V threshold on ±1 V ADC range:
#   ./trigger_count.sh 0x0000099A 0x0001E848 0x000030D4 60
#
# Environment-variable example:
#   DATA_FILE=external_data.dat ./trigger_count.sh
###############################################################################

###############################################################################
# Acquisition registers
###############################################################################

CONTROL=0x40700000
TRIGGER_LEVEL=0x40700004
DELAY_COUNT=0x40700008
WINDOW_COUNT=0x4070000C
STATUS=0x40700010
DATA=0x40700014
COUNT=0x40700018

###############################################################################
# Default acquisition settings
###############################################################################

# Approximately 0.3 V for a signed 14-bit ADC in the ±1 V input range.
LEVEL=${LEVEL:-0x0000099A}

# Delay and acquisition-window counts.
DELAY=${DELAY:-0x0001E848}
WINDOW=${WINDOW:-0x000030D4}

# Output file and total acquisition runtime.
DATA_FILE=${DATA_FILE:-data.dat}
RUNTIME_SECONDS=${RUNTIME_SECONDS:-60}

###############################################################################
# Positional arguments
###############################################################################

if [ $# -ge 1 ]; then
    LEVEL=$1
fi

if [ $# -ge 2 ]; then
    DELAY=$2
fi

if [ $# -ge 3 ]; then
    WINDOW=$3
fi

if [ $# -ge 4 ]; then
    RUNTIME_SECONDS=$4
fi

###############################################################################
# Cleanup
###############################################################################

cleanup()
{
    echo
    echo "Stopping acquisition..."

    # Disable acquisition.
    monitor $CONTROL 0x00000000 >/dev/null

    echo "Captured $CAPTURE events."
    echo "Data saved to: $DATA_FILE"

    exit 0
}

trap cleanup INT TERM

###############################################################################
# Convert unsigned 32-bit register data to signed decimal
###############################################################################

read_signed_data()
{
    VALUE_HEX=$1
    VALUE_UNSIGNED=$((VALUE_HEX))

    if [ "$VALUE_UNSIGNED" -ge 2147483648 ]; then
        echo $((VALUE_UNSIGNED - 4294967296))
    else
        echo "$VALUE_UNSIGNED"
    fi
}

###############################################################################
# Display configuration
###############################################################################

echo "=============================================="
echo "External-trigger peak acquisition"
echo "=============================================="
echo
echo "Configuring acquisition..."

###############################################################################
# Initialize data file
###############################################################################

rm -f "$DATA_FILE"

echo "# capture unix_time elapsed_s trigger_count peak_adc" > "$DATA_FILE"

###############################################################################
# Reset and configure FPGA acquisition
###############################################################################

# Disable acquisition.
monitor $CONTROL 0x00000000 >/dev/null

# Pulse the clear-data-ready command while acquisition is disabled.
monitor $CONTROL 0x00000002 >/dev/null
monitor $CONTROL 0x00000000 >/dev/null

# Write acquisition parameters.
monitor $TRIGGER_LEVEL $LEVEL >/dev/null
monitor $DELAY_COUNT $DELAY >/dev/null
monitor $WINDOW_COUNT $WINDOW >/dev/null

echo "Using trigger level: $LEVEL"
echo "Using delay count:   $DELAY"
echo "Using window count:  $WINDOW"
echo "Using runtime:       $RUNTIME_SECONDS s"
echo "Using data file:     $DATA_FILE"
echo

###############################################################################
# Verify register readback
###############################################################################

echo -n "Trigger level readback: "
monitor $TRIGGER_LEVEL

echo -n "Delay count readback:   "
monitor $DELAY_COUNT

echo -n "Window count readback:  "
monitor $WINDOW_COUNT

echo -n "Initial status:         "
monitor $STATUS

echo -n "Initial count:          "
monitor $COUNT

###############################################################################
# Enable acquisition
###############################################################################

monitor $CONTROL 0x00000001 >/dev/null

echo
echo "Acquisition running..."
echo "Waiting for external triggers."
echo "Press Ctrl+C to stop."
echo

CAPTURE=0
START_TIME=$(date +%s)

###############################################################################
# Wait for external-triggered data
###############################################################################

while true
do
    CURRENT_TIME=$(date +%s)
    ELAPSED=$((CURRENT_TIME - START_TIME))

    if [ "$ELAPSED" -ge "$RUNTIME_SECONDS" ]; then
        break
    fi

    STATUS_HEX=$(monitor $STATUS | tr -d '\r\n ')
    STATUS_VALUE=$((STATUS_HEX))

    ###########################################################################
    # STATUS bit 0 = data_ready
    ###########################################################################

    if [ $((STATUS_VALUE & 1)) -ne 0 ]; then

        DATA_HEX=$(monitor $DATA | tr -d '\r\n ')
        COUNT_HEX=$(monitor $COUNT | tr -d '\r\n ')

        DATA_SIGNED=$(read_signed_data "$DATA_HEX")
        COUNT_DECIMAL=$((COUNT_HEX))

        CURRENT_TIME=$(date +%s)
        ELAPSED=$((CURRENT_TIME - START_TIME))

        CAPTURE=$((CAPTURE + 1))

        printf "%d %u %u %u %d\n" \
            "$CAPTURE" \
            "$CURRENT_TIME" \
            "$ELAPSED" \
            "$COUNT_DECIMAL" \
            "$DATA_SIGNED" >> "$DATA_FILE"

        printf "Capture %d: time=%u s  count=%u  peak=%d\n" \
            "$CAPTURE" \
            "$ELAPSED" \
            "$COUNT_DECIMAL" \
            "$DATA_SIGNED"

        #######################################################################
        # Clear data_ready while keeping acquisition enabled
        #
        # bit 0 = acquisition enable
        # bit 1 = clear data_ready
        #######################################################################

        monitor $CONTROL 0x00000003 >/dev/null

        # Return clear bit low while leaving acquisition enabled.
        monitor $CONTROL 0x00000001 >/dev/null

        #######################################################################
        # Confirm data_ready has cleared
        #######################################################################

        while true
        do
            STATUS_HEX=$(monitor $STATUS | tr -d '\r\n ')
            STATUS_VALUE=$((STATUS_HEX))

            if [ $((STATUS_VALUE & 1)) -eq 0 ]; then
                break
            fi

            sleep 0.001
        done
    else
        # Avoid continuously hammering the AXI bus while waiting.
        sleep 0.001
    fi
done

cleanup
EOF

chmod +x trigger_count.sh