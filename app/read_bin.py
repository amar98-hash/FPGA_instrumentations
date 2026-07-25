import numpy as np

Fs = 15.625e6          # example sample rate after decimation 8
dt = 1/Fs

samples = np.fromfile("capture2.bin", dtype=np.int16)
t = np.arange(len(samples))*dt

np.savetxt(
    "capture.csv",
    np.column_stack((t, samples)),
    delimiter=",",
    header="time_s,adc",
    comments=""
)