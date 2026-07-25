#!/usr/bin/env python3

import subprocess
import numpy as np
import matplotlib.pyplot as plt

HOST = "root@rp-f0766b.local"
REMOTE_FILE = "/root/input2_capture.csv"
LOCAL_FILE = "input2_capture.csv"

print("Downloading capture...")

subprocess.run(
    ["scp", f"{HOST}:{REMOTE_FILE}", LOCAL_FILE],
    check=True
)

print("Reading CSV...")

data = np.loadtxt(
    LOCAL_FILE,
    delimiter=",",
    skiprows=1
)

time_us = data[:, 2]      # time_from_window_start_us
signal = data[:, 3]       # channel2

plt.figure(figsize=(10,4))
plt.plot(time_us, signal, lw=1)
plt.grid(True)
plt.xlabel("Time (µs)")
plt.ylabel("ADC Counts")
plt.title("Red Pitaya Channel 2 Capture")
plt.tight_layout()
plt.show()