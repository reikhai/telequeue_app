"""Makes assets/ringtone.wav, the iPhone's incoming call sound.

Made from plain sine waves, so it needs no licence. It lasts 3 seconds with a
pause at the end, because the app starts it again every 3 seconds.
"""
import math
import struct
import wave
from pathlib import Path

RATE = 22050
SECONDS = 3
# Start time and pitch: the same rising four notes, twice.
NOTES = [
    (start + step * 0.16, pitch)
    for start in (0, 0.85)
    for step, pitch in enumerate((659.26, 830.61, 987.77, 1318.51))
]

samples = [0.0] * (RATE * SECONDS)
for start, pitch in NOTES:
    first = round(start * RATE)
    for i in range(round(0.7 * RATE)):
        time = i / RATE
        volume = min(time / 0.005, 1) * math.exp(-6 * time)
        samples[first + i] += volume * (
            math.sin(2 * math.pi * pitch * time)
            + 0.25 * math.sin(4 * math.pi * pitch * time)
        )
peak = max(map(abs, samples))
with wave.open(str(Path(__file__).parent.parent / 'assets/ringtone.wav'), 'wb') as out:
    out.setnchannels(1)
    out.setsampwidth(2)
    out.setframerate(RATE)
    out.writeframes(
        b''.join(struct.pack('<h', round(s / peak * 0.8 * 32767)) for s in samples)
    )
