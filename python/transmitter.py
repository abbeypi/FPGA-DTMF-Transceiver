import numpy as np
import matplotlib.pyplot as plt
import sounddevice as sd
import soundfile as sf

#goal of this script is to merge the DDS with the superposition of the low and high frequency combination for a particular input "button" press
#1. user presses key
#2. transmitter determines which low and high frequency combination is associated with that key (what tuning words are to be calculated)
#3. DDS is used to create the associated high and low frequency from an LUT stored in ROM
#4. the DDS outputs are combined via superposition
#5. the output is heard on the laptop speaker

#a python dictionary acts as a software equivalent of a ROM LUT
#the dictionary key stores the low frequency and high frequency associated with the button/key
keys_lut = {
    '1': (697, 1209), '2': (697, 1336), '3': (697, 1477), 'A': (697, 1633),
    '4': (770, 1209), '5': (770, 1336), '6': (770, 1477), 'B': (770, 1633),
    '7': (852, 1209), '8': (852, 1336), '9': (852, 1477), 'C': (852, 1633),
    '*': (941, 1209), '0': (941, 1336), '#': (941, 1477), 'D': (941, 1633),
}

#user input
key = input("Press a keypad button (0-9, A-D, *, #): ").strip().upper()
print(f"You pressed: {key}")

#associating each key with a low frequency and a high frequency using a python dictionary:
if key in keys_lut:
    low_frequency, high_frequency = keys_lut[key]
    print(f"Low: {low_frequency} Hz, High: {high_frequency} Hz")
else:
    print("invalid input")

#using DDS to obtain the tuning words required to create the associated low frequency and high frequency from a ROM LUT

#hardware parameters
duration = 1
fs = 8000.0            # Sample rate (8 kHz)
ACC_BITS = 16          # Phase accumulator width (N = 16 bits)
LUT_BITS = 8           # LUT address width (2^8 = 256 entries)
LUT_SIZE = 2**LUT_BITS

# precompute the Sine LUT (one full 0..2*pi cycle)
lut_sample_indices = np.arange(LUT_SIZE)
lut = np.sin(2 * np.pi * lut_sample_indices / LUT_SIZE)

#Calculate tuning word M for a target DTMF frequency
#exact frequency values to be synthesized:
#low:   697, 770, 852, 941 Hz
#high:  1209, 1336, 1477, 1633 Hz

M_low = int(round((low_frequency * (2**ACC_BITS)) / fs))  
M_high = int(round((high_frequency * (2**ACC_BITS)) / fs))  

#Run the DDS phase accumulator for 1s of duration = 8000 samples
num_samples = int(fs * duration)
t = np.arange(num_samples) / fs     #sample time: to record 8000 samples at 8000 samples/sec, require 1 seconds of sample time
y_low = np.zeros(num_samples)
y_high = np.zeros(num_samples)


#obtaining the low frequency:
phase_acc = 0
for i in range(num_samples):
    lut_addr = phase_acc >> (ACC_BITS - LUT_BITS)  #Take top 8 bits as LUT index
    y_low[i] = lut[lut_addr]
    phase_acc = (phase_acc + M_low) & ((1 << ACC_BITS) - 1)  #Add M with 16-bit wrap-around

print(f"Target low frequency: {low_frequency} Hz | Tuning word M: {M_low} | Actual freq: {M_low * fs / 2**ACC_BITS:.2f} Hz")

#obtaining the high frequency:
phase_acc = 0
for i in range(num_samples):
    lut_addr = phase_acc >> (ACC_BITS - LUT_BITS)  #Take top 8 bits as LUT index
    y_high[i] = lut[lut_addr]
    phase_acc = (phase_acc + M_high) & ((1 << ACC_BITS) - 1)  #Add M with 16-bit wrap-around



print(f"Target high frequency: {high_frequency} Hz | Tuning word M: {M_high} | Actual freq: {M_high * fs / 2**ACC_BITS:.2f} Hz")

#superimposing the high and low frequencies:
output_frequency = y_low + y_high

#plt.plot(t[:100] * 1000, output_frequency[:100])
#plt.show()

sd.play(output_frequency, fs)
sd.wait()



