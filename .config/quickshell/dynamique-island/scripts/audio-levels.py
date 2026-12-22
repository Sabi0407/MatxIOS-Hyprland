#!/usr/bin/env python3
# audio-levels.py — niveaux du son en cours (moniteur de la sortie par défaut, via pw-record) pour l'égaliseur de l'île : une ligne « b0 b1 b2 b3 » (4 bandes, 0 à 1) toutes les ~60 ms. S'arrête quand l'île le termine ; ne garde rien sur le disque.
import signal
import subprocess
import sys

import numpy as np

RATE = 8000
N = 512  # 64 ms par image
EDGES = [(60, 250), (250, 800), (800, 2000), (2000, 4000)]

proc = subprocess.Popen(
    ["pw-record", "-P", "{ stream.capture.sink=true }", "--rate", str(RATE), "--channels", "1",
     "--format", "s16", "-"],
    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)


def stop(*_):
    proc.terminate()
    sys.exit(0)


signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)

win = np.hanning(N)
freqs = np.fft.rfftfreq(N, 1 / RATE)
masks = [(freqs >= lo) & (freqs < hi) for lo, hi in EDGES]
peak = [1e-3] * len(EDGES)
smooth = [0.0] * len(EDGES)
buf = b""
try:
    while True:
        chunk = proc.stdout.read1(4096) if hasattr(proc.stdout, "read1") else proc.stdout.read(4096)
        if not chunk:
            break
        buf += chunk
        while len(buf) >= N * 2:
            x = np.frombuffer(buf[:N * 2], dtype=np.int16).astype(np.float32) / 32768.0
            buf = buf[N * 2:]
            mag = np.abs(np.fft.rfft(x * win)) / N
            out = []
            for i, m in enumerate(masks):
                v = float(np.sqrt(np.mean(mag[m] ** 2))) if m.any() else 0.0
                # gain automatique par bande : le pic redescend lentement, plancher pour le silence
                peak[i] = max(v, peak[i] * 0.995, 2e-4)
                level = min(1.0, (v / peak[i]) ** 0.8) if v > 1e-5 else 0.0
                smooth[i] = level if level > smooth[i] else smooth[i] * 0.78 + level * 0.22
                out.append(smooth[i])
            sys.stdout.write("%.2f %.2f %.2f %.2f\n" % tuple(out))
            sys.stdout.flush()
except (BrokenPipeError, KeyboardInterrupt):
    pass
finally:
    proc.terminate()
