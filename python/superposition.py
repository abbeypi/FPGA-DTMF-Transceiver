import numpy as np
import matplotlib.pyplot as plt
import sounddevice as sd
import soundfile as sf

#goal: move through the 16 'buttons' by looping through the rows and cols
#each row/col combination will result in the combined frequency being output on the laptop speaker

#rows (low frequencies) : 697 770 852 941 Hz
#cols (high frequencies) : 1209 1336 1477 1633 Hz

fs = 8000
duration = 1
t = np.arange(int(fs * duration)) / fs
rows = [697, 770, 852, 941]
cols = [1209, 1336, 1477, 1633]
row_wave = np.zeros((len(rows), len(t)))
col_wave = np.zeros((len(cols), len(t)))
output_wave = np.zeros(len(t))

#generating the row wave list:
for i in range(len(rows)):
    row_wave[i] = np.sin(2 * np.pi * rows[i] * t)

#generating the col wave list:
for i in range(len(cols)):
    col_wave[i] = np.sin(2 * np.pi * cols[i] * t)

keys = [['1', '2', '3', 'A'],
        ['4', '5', '6', 'B'],
        ['7', '8', '9', 'C'],
        ['*', '0', '#', 'D']]

for i in range(len(rows)):
    for j in range(len(cols)):
        output_wave = row_wave[i] + col_wave[j]
        print(f"key being pressed: {keys[i][j]}")
        sd.play(output_wave, fs)
        sd.wait()



