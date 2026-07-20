#!/usr/bin/env python

import mmap
import os
import struct
import sys
import time


ACQ_BASE_ADDR = 0x40700000
MAP_SIZE = 0x1000

REG_CONTROL = 0x00
REG_TRIGGER_LEVEL = 0x04
REG_DELAY_COUNT = 0x08
REG_WINDOW_COUNT = 0x0C
REG_STATUS = 0x10
REG_DATA = 0x14

CONTROL_ENABLE = 0x01
CONTROL_CLEAR_READY = 0x02

STATUS_DATA_READY = 0x01
STATUS_BUSY = 0x02
STATUS_ARMED = 0x04
STATUS_TRIGGER = 0x08
STATUS_WINDOW = 0x10

ADC_CLOCK_HZ = 125000000

TRIGGER_LEVEL = 100
DELAY_US = 0
WINDOW_US = 100

POLL_INTERVAL_SECONDS = 0.001


class AcquisitionRegisters(object):

    def __init__(self, base_address):
        self.base_address = base_address
        self.fd = None
        self.mem = None
        self.page_offset = 0

    def open(self):
        page_size = mmap.PAGESIZE
        page_base = self.base_address & ~(page_size - 1)

        self.page_offset = self.base_address - page_base

        map_length = self.page_offset + MAP_SIZE
        map_length = (
            (map_length + page_size - 1) // page_size
        ) * page_size

        self.fd = os.open(
            "/dev/mem",
            os.O_RDWR | os.O_SYNC
        )

        self.mem = mmap.mmap(
            self.fd,
            map_length,
            mmap.MAP_SHARED,
            mmap.PROT_READ | mmap.PROT_WRITE,
            offset=page_base
        )

    def close(self):
        if self.mem is not None:
            self.mem.close()
            self.mem = None

        if self.fd is not None:
            os.close(self.fd)
            self.fd = None

    def read_u32(self, register_offset):
        address = self.page_offset + register_offset

        self.mem.seek(address)
        raw_data = self.mem.read(4)

        return struct.unpack("<I", raw_data)[0]

    def read_s32(self, register_offset):
        address = self.page_offset + register_offset

        self.mem.seek(address)
        raw_data = self.mem.read(4)

        return struct.unpack("<i", raw_data)[0]

    def write_u32(self, register_offset, value):
        address = self.page_offset + register_offset

        self.mem.seek(address)
        self.mem.write(
            struct.pack("<I", value & 0xFFFFFFFF)
        )

    def write_s32(self, register_offset, value):
        address = self.page_offset + register_offset

        self.mem.seek(address)
        self.mem.write(
            struct.pack("<i", value)
        )

    def enable(self):
        self.write_u32(
            REG_CONTROL,
            CONTROL_ENABLE
        )

    def disable(self):
        self.write_u32(
            REG_CONTROL,
            0
        )

    def clear_ready(self, keep_enabled):
        value = CONTROL_CLEAR_READY

        if keep_enabled:
            value |= CONTROL_ENABLE

        self.write_u32(
            REG_CONTROL,
            value
        )

        if keep_enabled:
            self.write_u32(
                REG_CONTROL,
                CONTROL_ENABLE
            )
        else:
            self.write_u32(
                REG_CONTROL,
                0
            )


def microseconds_to_count(time_us):
    return int(
        (ADC_CLOCK_HZ * time_us) / 1000000.0
    )


def print_status(status):
    print(
        "STATUS=0x%08X ready=%d busy=%d armed=%d "
        "trigger=%d window=%d"
        % (
            status,
            1 if status & STATUS_DATA_READY else 0,
            1 if status & STATUS_BUSY else 0,
            1 if status & STATUS_ARMED else 0,
            1 if status & STATUS_TRIGGER else 0,
            1 if status & STATUS_WINDOW else 0
        )
    )


def main():
    delay_count = microseconds_to_count(
        DELAY_US
    )

    window_count = microseconds_to_count(
        WINDOW_US
    )

    registers = AcquisitionRegisters(
        ACQ_BASE_ADDR
    )

    acquisition_number = 0

    try:
        registers.open()

        print("Red Pitaya acquisition test")
        print("----------------------------")
        print(
            "Base address  = 0x%08X"
            % ACQ_BASE_ADDR
        )
        print(
            "Trigger level = %d"
            % TRIGGER_LEVEL
        )
        print(
            "Delay count   = %d"
            % delay_count
        )
        print(
            "Window count  = %d"
            % window_count
        )

        registers.disable()
        registers.clear_ready(False)

        registers.write_s32(
            REG_TRIGGER_LEVEL,
            TRIGGER_LEVEL
        )

        registers.write_u32(
            REG_DELAY_COUNT,
            delay_count
        )

        registers.write_u32(
            REG_WINDOW_COUNT,
            window_count
        )

        print("")
        print("Register readback")
        print("-----------------")

        print(
            "CONTROL       = 0x%08X"
            % registers.read_u32(
                REG_CONTROL
            )
        )

        print(
            "TRIGGER_LEVEL = %d"
            % registers.read_s32(
                REG_TRIGGER_LEVEL
            )
        )

        print(
            "DELAY_COUNT   = %d"
            % registers.read_u32(
                REG_DELAY_COUNT
            )
        )

        print(
            "WINDOW_COUNT  = %d"
            % registers.read_u32(
                REG_WINDOW_COUNT
            )
        )

        print("")
        print("Enabling acquisition")

        registers.enable()

        print("")
        print(
            "Waiting continuously for accumulated data"
        )

        print(
            "Press Ctrl+C to stop"
        )

        while True:
            status = registers.read_u32(
                REG_STATUS
            )

            if status & STATUS_DATA_READY:
                accumulated_data = (
                    registers.read_s32(
                        REG_DATA
                    )
                )

                acquisition_number += 1

                print("")
                print(
                    "Acquisition %d"
                    % acquisition_number
                )

                print_status(status)

                print(
                    "Accumulated data = %d"
                    % accumulated_data
                )

                print(
                    "Accumulated hex  = 0x%08X"
                    % (
                        accumulated_data
                        & 0xFFFFFFFF
                    )
                )

                registers.clear_ready(True)

            time.sleep(
                POLL_INTERVAL_SECONDS
            )

    except KeyboardInterrupt:
        print("")
        print("Stopped by user")

    except IOError as error:
        print("")
        print(
            "I/O error: %s"
            % str(error)
        )

        print(
            "Run with: sudo python acquisition_test.py"
        )

        return 1

    except Exception as error:
        print("")
        print(
            "Error: %s"
            % str(error)
        )

        return 1

    finally:
        if registers.mem is not None:
            try:
                registers.disable()
            except Exception:
                pass

        registers.close()

    return 0


if __name__ == "__main__":
    sys.exit(main())