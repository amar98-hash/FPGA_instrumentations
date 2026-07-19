#!/usr/bin/env python

import mmap
import os
import struct
import time

BASE = 0x40600000
MAP_SIZE = 4096
ROM_DATA = 0x00
SIGNATURE = 0x04


def read32(mem, offset):
    return struct.unpack_from("<I", mem, offset)[0]


fd = os.open("/dev/mem", os.O_RDONLY | os.O_SYNC)

try:
    mem = mmap.mmap(
        fd,
        MAP_SIZE,
        flags=mmap.MAP_SHARED,
        prot=mmap.PROT_READ,
        offset=BASE
    )

    try:
        signature = read32(mem, SIGNATURE)
        print("Signature: 0x{:08X}".format(signature))

        previous = None
        captured = []

        while len(captured) < 16:
            value = read32(mem, ROM_DATA) & 0xFF

            if value != previous:
                print("{:02d}: 0x{:02X}".format(len(captured), value))
                captured.append(value)
                previous = value

            time.sleep(0.01)

        print("Captured: " + " ".join(
            "{:02X}".format(x) for x in captured
        ))

    finally:
        mem.close()

finally:
    os.close(fd)