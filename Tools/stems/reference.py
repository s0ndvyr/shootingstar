"""Writes the reference the app's unit test checks the bundled model against.

The input is a synthetic spectrum with a voice-like, a drum-like and a bass-like part, so every
output of the network carries real energy. StemTests.swift builds the same input.
"""
import pathlib
import numpy as np
import torch
import convert as C

model = C.torch_model(C.variables(C.HERE / "work/weights/model"))
c, t, f = np.meshgrid(np.arange(2), np.arange(C.T), np.arange(C.F), indexing="ij")
hz = f * 44100 / 4096
f0 = 220 * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * t * 1024 / 44100)) * (1 + 0.12 * np.sin(0.021 * t))
k = np.round(hz / f0)
comb = np.exp(-((hz / f0 - k) * f0 / 12) ** 2) * (k > 0)
formants = np.exp(-((hz - 600) / 350) ** 2) + 0.7 * np.exp(-((hz - 1500) / 450) ** 2) + 0.35 * np.exp(-((hz - 2800) / 600) ** 2)
voice = 60 * comb * formants * np.sqrt(np.clip(np.sin(0.12 * t), 0, 1))
drums = 20 * np.exp(-(t % 22) / 3.0) * (3 * np.exp(-hz / 120) + 0.25)
bass = 120 * np.exp(-((hz - 65 - 18 * ((t // 43) % 3)) / 14) ** 2)
x = (voice + drums + bass).astype(np.float32)
with torch.no_grad():
    out = [a.numpy().ravel()[::257] for a in model(torch.from_numpy(x)[None])]
target = pathlib.Path(__file__).resolve().parents[2] / "App/ShootingStarTests/stem_reference.f32"
np.stack(out).astype("<f4").tofile(target)
