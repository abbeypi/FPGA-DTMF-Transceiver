import numpy as np
import matplotlib.pyplot as plt
print(plt.get_backend())
#hardware parameters
fs = 8000.0            # Sample rate (8 kHz)
ACC_BITS = 16          # Phase accumulator width (N = 16 bits)
LUT_BITS = 8           # LUT address width (2^8 = 256 entries)
LUT_SIZE = 2**LUT_BITS

# precompute the Sine LUT (one full 0..2*pi cycle)
lut_sample_indices = np.arange(LUT_SIZE)
lut = np.sin(2 * np.pi * lut_sample_indices / LUT_SIZE)


plt.plot(lut_sample_indices, lut)
plt.show()


#Calculate tuning word M for a target DTMF frequency
#exact frequency values to be synthesized:
#low:   697, 770, 852, 941 Hz
#high:  1209, 1336, 1477, 1633 Hz

f_target = 697.0
M = int(round((f_target * (2**ACC_BITS)) / fs))  #M = 5710

#Run the DDS phase accumulator for 1000 samples
num_samples = 1000
t = np.arange(num_samples) / fs     #sample time: to record 1000 samples at 8000 samples/sec, require 1/8 seconds of sample time
y = np.zeros(num_samples)

phase_acc = 0
for i in range(num_samples):
    lut_addr = phase_acc >> (ACC_BITS - LUT_BITS)  #Take top 8 bits as LUT index
    y[i] = lut[lut_addr]
    phase_acc = (phase_acc + M) & ((1 << ACC_BITS) - 1)  #Add M with 16-bit wrap-around

print(f"Target: {f_target} Hz | Tuning word M: {M} | Actual freq: {M * fs / 2**ACC_BITS:.2f} Hz")
plt.plot(t[:100] * 1000, y[:100])  #Plot first 100 samples (12.5 ms)
plt.xlabel("Time (ms)")
plt.ylabel("Amplitude")
plt.title(f"DDS Output ({f_target} Hz)")
plt.grid(True)
plt.show()