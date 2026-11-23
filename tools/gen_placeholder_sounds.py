"""仮の効果音を作るスクリプト（すべて雑音を加工した自作の音。再配布してよい）。
使い方: python tools/gen_placeholder_sounds.py <出力フォルダ>
  → rain_loop.wav（雨・切れ目なくくり返せる） water_rush.wav（水が流れる・くり返し）
     thunder.wav（雷） rumble.wav（土砂崩れの地鳴り）
本番では、ユーザーが自分で用意した音に差し替える。
"""
import os
import sys
import wave

import numpy as np

SR = 22050
rng = np.random.default_rng(3)


def lowpass(x, a):
    """1次のローパス（a が小さいほどこもった音）"""
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a * (x[i] - acc)
        y[i] = acc
    return y


def loopable(x, fade):
    """終わりと始まりを重ねて、つなぎ目が聞こえないようにする"""
    n = int(fade * SR)
    head = x[:n].copy()
    body = x[n:].copy()
    w = np.linspace(0, 1, n)
    body[-n:] = body[-n:] * (1 - w) + head * w
    return body


def save(path, x, vol=0.9):
    x = x / (np.max(np.abs(x)) + 1e-9) * vol
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(data.tobytes())


def rain(sec=4.0):
    n = int((sec + 0.5) * SR)
    hiss = lowpass(rng.standard_normal(n), 0.35) - lowpass(rng.standard_normal(n), 0.02) * 0.3
    # ぱらぱらと当たる粒の音
    drops = np.zeros(n)
    for _ in range(int(sec * 260)):
        i = rng.integers(0, n - 400)
        k = np.arange(300)
        drops[i:i + 300] += rng.uniform(0.2, 1.0) * np.exp(-k / rng.uniform(15, 60)) * rng.standard_normal(300)
    return loopable(hiss * 0.6 + lowpass(drops, 0.5) * 0.5, 0.5)


def water(sec=4.0):
    n = int((sec + 0.5) * SR)
    base = lowpass(rng.standard_normal(n), 0.06)
    t = np.arange(n) / SR
    wob = 0.7 + 0.3 * np.sin(t * 2 * np.pi * 0.7) * np.sin(t * 2 * np.pi * 0.23 + 1)
    gurgle = lowpass(rng.standard_normal(n), 0.18) * (0.5 + 0.5 * np.sin(t * 2 * np.pi * 3.1 + np.sin(t * 5)))
    return loopable(base * wob + gurgle * 0.35, 0.5)


def thunder(sec=4.5):
    n = int(sec * SR)
    t = np.arange(n) / SR
    crack = rng.standard_normal(n) * np.exp(-t / 0.08)
    roll = lowpass(rng.standard_normal(n), 0.012) * 6.0
    env = np.exp(-t / 1.4) * (1 + 0.6 * np.sin(t * 7.0) * np.exp(-t))
    return lowpass(crack, 0.5) * 0.7 + roll * env


def rumble(sec=5.0):
    n = int(sec * SR)
    t = np.arange(n) / SR
    env = np.clip(t / 0.4, 0, 1) * np.exp(-np.clip(t - 2.5, 0, None) / 0.9)
    low = lowpass(rng.standard_normal(n), 0.008) * 8.0
    grit = lowpass(rng.standard_normal(n), 0.12) * (0.4 + 0.6 * (rng.random(n) < 0.02).astype(float))
    return (low + grit * 0.6) * env


out = sys.argv[1]
os.makedirs(out, exist_ok=True)
save(os.path.join(out, "rain_loop.wav"), rain(), 0.6)
save(os.path.join(out, "water_rush.wav"), water(), 0.7)
save(os.path.join(out, "thunder.wav"), thunder(), 0.95)
save(os.path.join(out, "rumble.wav"), rumble(), 0.95)
print("ok", out)
