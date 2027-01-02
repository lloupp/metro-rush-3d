#!/usr/bin/env python3
"""Gera SFX e música em loop para Metro Rush 3D (tudo sintetizado, sem assets externos)."""
import math, os, random, struct, wave

SR = 22050
SFX_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
MUSIC_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "music")
os.makedirs(SFX_DIR, exist_ok=True)
os.makedirs(MUSIC_DIR, exist_ok=True)


def write_wav(path, samples, volume=0.9):
    peak = max(1e-9, max(abs(s) for s in samples))
    samples = [max(-1.0, min(1.0, s * volume / peak)) for s in samples]
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in samples))
    print("wrote", path)


def env(i, n, attack=0.01, release=0.3):
    """Envelope simples: ataque linear, decaimento exponencial."""
    t = i / n
    a = attack
    if t < a:
        return t / a
    return max(0.0, (1.0 - (t - a) / (1.0 - a)) ** release * 0 + math.exp(-3.5 * (t - a)))


def tone(freq, dur, vol=0.8, sweep=None, noise=0.0):
    n = int(SR * dur)
    out = []
    phase = 0.0
    rnd = random.Random(42)
    for i in range(n):
        t = i / SR
        f = freq if sweep is None else freq + (sweep - freq) * (i / n)
        phase += 2 * math.pi * f / SR
        s = math.sin(phase)
        if noise > 0:
            s = s * (1 - noise) + rnd.uniform(-1, 1) * noise
        out.append(s * env(i, n) * vol)
    return out


def coin():
    # dois tons rápidos ascendentes (clássico "ding-ding")
    a = tone(988, 0.06, 0.7)
    b = tone(1319, 0.18, 0.7)
    return a + b


def jump():
    return tone(300, 0.22, 0.6, sweep=700)


def roll():
    n = int(SR * 0.25)
    rnd = random.Random(7)
    out = []
    for i in range(n):
        s = rnd.uniform(-1, 1) * 0.5
        # filtro "whoosh": envelope suave
        t = i / n
        out.append(s * math.sin(math.pi * t) * 0.9)
    return out


def crash():
    # explosão de ruído + tom grave
    n = int(SR * 0.4)
    rnd = random.Random(3)
    out = []
    for i in range(n):
        t = i / n
        low = math.sin(2 * math.pi * 80 * i / SR) * 0.6
        out.append((rnd.uniform(-1, 1) * 0.8 + low) * (1 - t) ** 2)
    return out


def powerup():
    # arpejo ascendente
    out = []
    for f in [523, 659, 784, 1047]:
        out += tone(f, 0.09, 0.6)
    return out


def click():
    return tone(1200, 0.05, 0.5, sweep=800)


def gameover():
    # descida de 3 notas
    out = []
    for f in [523, 415, 311]:
        out += tone(f, 0.22, 0.7)
    return out + tone(233, 0.4, 0.7)


def board():
    return tone(400, 0.15, 0.7, sweep=900)


def buy():
    # "ka-ching": dois tons harmônicos
    return tone(784, 0.1, 0.6) + tone(988, 0.1, 0.6) + tone(1319, 0.25, 0.6)


def levelup():
    # fanfarra curta de subida (Dó-Mi-Sol-Dó)
    out = []
    for f in [523, 659, 784, 1047, 1319]:
        out += tone(f, 0.12, 0.65)
    return out + tone(1568, 0.35, 0.7)


def revive():
    # varredura ascendente + brilho
    return tone(220, 0.3, 0.7, sweep=880) + tone(1760, 0.2, 0.4)


def mystery():
    # abertura de caixa: ruído curto + arpejo aleatório brilhante
    rnd = random.Random(5)
    out = [rnd.uniform(-1, 1) * (1 - i / int(SR * 0.1)) * 0.4 for i in range(int(SR * 0.1))]
    for f in [880, 1109, 1319, 1760]:
        out += tone(f, 0.08, 0.55)
    return out


def near():
    # "quase!": dois tons de alerta (subida rápida)
    return tone(880, 0.08, 0.6) + tone(1320, 0.12, 0.6)


SFX = {"coin": coin, "jump": jump, "roll": roll, "crash": crash,
       "powerup": powerup, "click": click, "gameover": gameover,
       "board": board, "buy": buy, "levelup": levelup,
       "revive": revive, "mystery": mystery, "near": near}
for name, fn in SFX.items():
    write_wav(os.path.join(SFX_DIR, name + ".wav"), fn(), volume=0.8)


# ---------------- música: loop de ~16s, estilo synthwave leve ----------------
def music():
    bpm = 128
    beat = 60.0 / bpm          # 0.469 s
    bars = 8
    total = int(SR * beat * 4 * bars)
    out = [0.0] * total
    rnd = random.Random(11)

    # progressão: Am - F - C - G (2 bars cada, repetindo)
    chords = [
        [220.0, 261.63, 329.63],   # Am
        [174.61, 220.0, 261.63],   # F
        [196.0, 261.63, 329.63],   # C/G-ish
        [196.0, 246.94, 293.66],   # G
    ]
    bass_root = [110.0, 87.31, 130.81, 98.0]
    # melodia pentatônica (A minor pentatonic)
    scale = [440.0, 523.25, 587.33, 659.25, 783.99]

    def add(start, samples, vol=1.0):
        i0 = int(start * SR)
        for j, s in enumerate(samples):
            i = i0 + j
            if i < total:
                out[i] += s * vol

    for bar in range(bars):
        ch = chords[bar % 4]
        t0 = bar * 4 * beat
        # pad: acorde suave contínuo
        pad = []
        n_pad = int(4 * beat * SR)
        for i in range(n_pad):
            t = i / SR
            s = sum(math.sin(2 * math.pi * f * t) for f in ch) / len(ch)
            fade = min(1.0, i / (0.3 * SR), (n_pad - i) / (0.3 * SR))
            pad.append(s * 0.35 * fade)
        add(t0, pad, 0.5)
        # baixo: oitavas em colcheias
        for b in range(8):
            note = tone(bass_root[bar % 4], 0.2, 0.5)
            add(t0 + b * beat * 0.5, note, 0.55)
        # hi-hat: ruído curto a cada colcheia
        for b in range(8):
            n_hat = int(0.03 * SR)
            hat = [rnd.uniform(-1, 1) * (1 - i / n_hat) for i in range(n_hat)]
            add(t0 + b * beat * 0.5, hat, 0.12)
        # kick nos tempos 1 e 3
        for b in [0, 2]:
            add(t0 + b * beat, tone(150, 0.12, 0.9, sweep=50), 0.8)
        # melodia: 4 notas por bar (a partir do bar 2)
        if bar >= 2:
            for k in range(4):
                f = scale[rnd.randrange(len(scale))]
                add(t0 + k * beat, tone(f, 0.28, 0.4), 0.35)
    # normaliza e corta clicks nas extremidades (loop perfeito: volume constante)
    peak = max(abs(s) for s in out)
    out = [s * 0.85 / peak for s in out]
    edge = int(0.005 * SR)
    for i in range(edge):
        out[i] *= i / edge
        out[total - 1 - i] *= i / edge
    write_wav(os.path.join(MUSIC_DIR, "loop.wav"), out, volume=0.8)


music()
print("OK")