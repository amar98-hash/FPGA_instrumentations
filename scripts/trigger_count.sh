#!/bin/sh

###############################################################################
# Red Pitaya PWM / arbitrary-output registers
###############################################################################

PWM_CFG=0x40200000
OUT1=0x40200004

OUT1_HIGH=0x10000000
OUT1_LOW=0x00000000

# Default timing values in seconds. These can be overridden with environment
# variables or positional arguments, for example:
#   HIGH_TIME=0.05 LOW_TIME=0.50 ./trigger_count.sh
#   ./trigger_count.sh 0x00003000 0x0001E848 0x000030D4 0.05 0.50 100
HIGH_TIME=${HIGH_TIME:-0.10}
LOW_TIME=${LOW_TIME:-1.00}
DATA_FILE=${DATA_FILE:-data.dat}
RUNTIME_SECONDS=${RUNTIME_SECONDS:-60}

if [ $# -ge 4 ]; then
    HIGH_TIME=$4
fi

if [ $# -ge 5 ]; then
    LOW_TIME=$5
fi

if [ $# -ge 6 ]; then
    RUNTIME_SECONDS=$6
fi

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
# Acquisition configuration
###############################################################################

# Default values (hex). These can be overridden with environment variables
# or positional arguments, for example:
#   LEVEL=0x00003000 DELAY=0x0001E848 WINDOW=0x000030D4 ./trigger_count.sh
#   ./trigger_count.sh 0x00003000 0x0001E848 0x000030D4
LEVEL=${LEVEL:-0x00003000}   # 12288
DELAY=${DELAY:-0x0001E848}
WINDOW=${WINDOW:-0x000030D4}

if [ $# -ge 1 ]; then
    LEVEL=$1
fi

if [ $# -ge 2 ]; then
    DELAY=$2
fi

if [ $# -ge 3 ]; then
    WINDOW=$3
fi

###############################################################################

cleanup()
{
    echo
    echo "Stopping..."

    monitor $OUT1 $OUT1_LOW >/dev/null
    monitor $CONTROL 0x0 >/dev/null

    exit 0
}

trap cleanup INT TERM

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

echo "=============================================="
echo "Peak and trigger-count acquisition"
echo "=============================================="

###############################################################################
# Initialize OUT1 generator
###############################################################################

echo "Initializing OUT1 generator..."

monitor $PWM_CFG 0x00000051 >/dev/null
monitor $PWM_CFG 0x00000011 >/dev/null
monitor $OUT1 $OUT1_LOW >/dev/null

###############################################################################
# Configure acquisition
###############################################################################

echo "Configuring acquisition..."

rm -f "$DATA_FILE"

# Disable acquisition first.
monitor $CONTROL 0x0 >/dev/null

# Clear any previous data_ready flag.
monitor $CONTROL 0x2 >/dev/null

monitor $TRIGGER_LEVEL $LEVEL >/dev/null
monitor $DELAY_COUNT $DELAY >/dev/null
monitor $WINDOW_COUNT $WINDOW >/dev/null

echo "Using trigger level:   $LEVEL"
echo "Using delay count:     $DELAY"
echo "Using window count:    $WINDOW"
echo "Using high time:       $HIGH_TIME"
echo "Using low time:        $LOW_TIME"
echo "Using runtime:         $RUNTIME_SECONDS s"

echo -n "Trigger level: "
monitor $TRIGGER_LEVEL

echo -n "Delay count:   "
monitor $DELAY_COUNT

echo -n "Window count:  "
monitor $WINDOW_COUNT

# Enable acquisition.
monitor $CONTROL 0x1 >/dev/null

echo
echo "Acquisition running..."
echo "Press Ctrl+C to stop."
echo

CAPTURE=0
START_TIME=$(date +%s)

###############################################################################
# Repeated PWM trigger and readout
###############################################################################

while true
do
    CURRENT_TIME=$(date +%s)
    ELAPSED=$((CURRENT_TIME - START_TIME))

    if [ "$ELAPSED" -ge "$RUNTIME_SECONDS" ]; then
        break
    fi
    # Make sure OUT1 is low before generating a rising edge.
    monitor $OUT1 $OUT1_LOW >/dev/null
    sleep 0.05

    # Generate rising edge.
    monitor $OUT1 $OUT1_HIGH >/dev/null
    sleep $HIGH_TIME
    #usleep 100
    # Return output low so trigger detector can re-arm.
    monitor $OUT1 $OUT1_LOW >/dev/null

    ###########################################################################
    # Wait for data_ready
    ###########################################################################

    TIMEOUT=0

    while true
    do
        STATUS_HEX=$(monitor $STATUS | tr -d '\r\n ')
        STATUS_VALUE=$((STATUS_HEX))

        if [ $((STATUS_VALUE & 1)) -ne 0 ]; then
            break
        fi

        TIMEOUT=$((TIMEOUT + 1))

        if [ "$TIMEOUT" -ge 1000 ]; then
            echo "ERROR: Timed out waiting for data_ready"
            break
        fi

        sleep 0.001
    done

    if [ "$TIMEOUT" -lt 1000 ]; then
        DATA_HEX=$(monitor $DATA | tr -d '\r\n ')
        COUNT_HEX=$(monitor $COUNT | tr -d '\r\n ')

        DATA_SIGNED=$(read_signed_data "$DATA_HEX")
        COUNT_DECIMAL=$((COUNT_HEX))

        CAPTURE=$((CAPTURE + 1))

        printf "%d %u %d\n" "$CAPTURE" "$COUNT_DECIMAL" "$DATA_SIGNED" >> "$DATA_FILE"

        # bit0 = keep acquisition enabled
        # bit1 = clear data_ready
        monitor $CONTROL 0x3 >/dev/null

        # Wait until data_ready has actually cleared.
        while true
        do
            STATUS_HEX=$(monitor $STATUS | tr -d '\r\n ')
            STATUS_VALUE=$((STATUS_HEX))

            if [ $((STATUS_VALUE & 1)) -eq 0 ]; then
                break
            fi

            sleep 0.001
        done
    fi

    sleep $LOW_TIME
done
