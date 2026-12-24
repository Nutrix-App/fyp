"""Builds the workout audio from the user's recordings.

  music-only.mp3                 -> workout_bed.mp3 (a beat-aligned seamless loop, ~2 min)
  coach-english-{female,male}.mp3 -> coach/<voice>/<cue>.mp3 (the coach's voice alone)

The coach tracks are the same music plus a voice, with the music ducked under
the voice. Subtracting the music with a gain that follows the ducking leaves
the voice. Cue times come from the speech-to-text word timestamps.

usage: python build_coach_assets.py <repo root> <out dir>
"""
import json
import sys
from pathlib import Path

import av
import numpy as np

SR = 44100
ROOT = Path(sys.argv[1])
OUT = Path(sys.argv[2])


def load(path, layout="mono"):
    c = av.open(str(path))
    rs = av.AudioResampler(format="fltp", layout=layout, rate=SR)
    chunks = []
    for frame in c.decode(c.streams.audio[0]):
        for f in rs.resample(frame):
            chunks.append(f.to_ndarray())
    for f in rs.resample(None):
        chunks.append(f.to_ndarray())
    return np.concatenate(chunks, axis=1).astype(np.float64)  # (channels, n)


def write_mp3(path, data, bitrate):
    """data: (channels, n) float in [-1, 1]."""
    path.parent.mkdir(parents=True, exist_ok=True)
    channels = data.shape[0]
    out = av.open(str(path), "w")
    st = out.add_stream("libmp3lame", rate=SR)
    st.layout = "stereo" if channels == 2 else "mono"
    st.bit_rate = bitrate
    data = np.clip(data, -1, 1).astype(np.float32)
    step = 1152
    for i in range(0, data.shape[1], step):
        frame = av.AudioFrame.from_ndarray(np.ascontiguousarray(data[:, i:i + step]), format="fltp", layout=st.layout.name)
        frame.sample_rate = SR
        for p in st.encode(frame):
            out.mux(p)
    for p in st.encode(None):
        out.mux(p)
    out.close()


def best_lag(a, b, lo=-2000, hi=2000):
    seg = SR * 6
    best = None
    for lag in range(lo, hi + 1):
        x = a[max(0, lag):max(0, lag) + seg]
        y = b[max(0, -lag):max(0, -lag) + seg]
        m = min(len(x), len(y))
        v = float(np.dot(x[:m], y[:m]))
        if best is None or v > best[0]:
            best = (v, lag)
    return best[1]


# ---------------------------------------------------------------- music bed
music_st = load(ROOT / "music-only.mp3", "stereo")
music = music_st.mean(axis=0)
# A 24 s stretch (12 bars at 120 bpm) from the steady middle, cut where it
# repeats best, then crossfaded into itself.
start = 4 * SR
target = 24 * SR
probe = music[start:start + SR]
best = None
for L in range(target - 2000, target + 2001):
    seg = music[start + L:start + L + SR]
    if len(seg) < SR:
        continue
    v = float(np.dot(probe, seg) / (np.linalg.norm(seg) + 1e-9))
    if best is None or v > best[0]:
        best = (v, L)
L = best[1]
loop = music_st[:, start:start + L].copy()
xf = int(0.03 * SR)
fade = np.linspace(0, 1, xf)
# The loop's end flows into its start: blend the tail with the audio that
# comes just before the loop's start in the original.
loop[:, -xf:] = music_st[:, start + L - xf:start + L] * (1 - fade) + music_st[:, start - xf:start] * fade
reps = 5  # 5 x ~24 s = ~2 min
bed = np.concatenate([loop] * reps, axis=1)
peak = np.abs(bed).max()
bed = bed / peak * 0.89
write_mp3(OUT / "workout_bed.mp3", bed, 160_000)
report = {"bed": {"loop_seconds": L / SR, "match": best[0], "total_seconds": bed.shape[1] / SR}}

# ---------------------------------------------------------------- voices
words = json.loads((OUT.parent / "words.json").read_text())
CUES = {
    "go": ("", "this"),  # "All right" / "Alright", let's go, you've got this
    "rhythm": ("that's", "going"),
    "halfway": ("halfway", "now"),
    "last_stretch": ("last", "stretch"),
    "five": ("five", "five"),
    "four": ("four", "four"),
    "three": ("three", "three"),
    "two": ("two", "two"),
    "one": ("one", "one"),
    "rest": ("and", "job"),
}


def norm(w):
    return "".join(ch for ch in w.lower() if ch.isalpha() or ch == "'")


for voice in ("female", "male"):
    coach = load(ROOT / f"coach-english-{voice}.mp3").mean(axis=0)
    lag = best_lag(coach, music)
    a = coach[max(0, lag):]
    b = music[max(0, -lag):][:len(a)]
    a = a[:len(b)]
    # Gain of the music inside the coach track, every 100 ms, smoothed.
    win = SR // 10
    centers, gains = [], []
    for i in range(0, len(a) - win, win // 2):
        x, y = a[i:i + win], b[i:i + win]
        yy = np.dot(y, y)
        if yy < 1e-6:
            continue
        centers.append(i + win // 2)
        gains.append(np.dot(x, y) / yy)
    gains = np.array(gains)
    k = 7
    smooth = np.array([np.median(gains[max(0, j - k):j + k + 1]) for j in range(len(gains))])
    g = np.interp(np.arange(len(a)), centers, smooth)
    voice_sig = a - g * b

    wlist = [w for w in words[voice]]
    texts = [norm(w["w"]) for w in wlist]
    clips = {}
    for cue, (first, last) in CUES.items():
        i0 = 0 if first == "" else texts.index(first)
        i1 = i0 + texts[i0:].index(last)
        t0 = max(0.0, wlist[i0]["s"] - 0.08)
        t1 = wlist[i1]["e"] + 0.18
        s0, s1 = int(t0 * SR), int(t1 * SR)
        clip = voice_sig[s0:s1].copy()
        fi, fo = int(0.012 * SR), int(0.06 * SR)
        clip[:fi] *= np.linspace(0, 1, fi)
        clip[-fo:] *= np.linspace(1, 0, fo)
        clips[cue] = clip
    peak = max(np.abs(c).max() for c in clips.values())
    for cue, clip in clips.items():
        clip = clip / peak * 0.89
        write_mp3(OUT / "coach" / voice / f"{cue}.mp3", clip[None, :], 96_000)
    # How much music is left in the voice (quiet parts and under the voice).
    quiet = np.concatenate([voice_sig[3 * SR:9 * SR], voice_sig[18 * SR:22 * SR]])
    speech = voice_sig[int(15.0 * SR):int(17.2 * SR)]
    yb = b[int(15.0 * SR):int(17.2 * SR)]
    report[voice] = {
        "lag": lag,
        "quiet_dB": round(20 * np.log10(np.sqrt(np.mean(quiet ** 2)) + 1e-12), 1),
        "speech_dB": round(20 * np.log10(np.sqrt(np.mean(speech ** 2)) + 1e-12), 1),
        "music_left_under_voice": round(float(np.dot(speech, yb) / np.dot(yb, yb)), 3),
        "clips": {c: round(len(v) / SR, 2) for c, v in clips.items()},
    }

print(json.dumps(report, indent=1))
