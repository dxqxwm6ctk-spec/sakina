#!/usr/bin/env python3
"""Can an on-device Whisper model count adhkar said aloud?

For each clip (a dhikr said N times, or other speech) each model transcribes it,
with and without the dhikr given as the decoding prompt, and the dhikr is counted
in the transcript the way the app would. Prints a Markdown table and writes
results.json.

Usage: dhikr_eval.py <whisper-cli> <clips.json> <out dir> <model.bin>...
clips.json: [{"wav": path, "dhikr": text, "n": true count}, ...]
"""
import json
import os
import re
import subprocess
import sys
import time

TASHKEEL = re.compile("[\u0610-\u061a\u064b-\u065f\u0670\u06d6-\u06ed\u0640]")


def norm(s: str) -> str:
    s = TASHKEEL.sub("", s)
    s = re.sub("[ٱأإآ]", "ا", s).replace("ى", "ي").replace("ة", "ه").replace("ؤ", "و").replace("ئ", "ي").replace("ء", "")
    s = re.sub(r"[^\u0621-\u064a\s]", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def skel(w: str) -> str:
    return w.replace("ا", "")


def similar(a: str, b: str) -> float:
    if a == b:
        return 1.0
    if not a or not b:
        return 0.0
    prev = list(range(len(b) + 1))
    for i in range(1, len(a) + 1):
        cur = [i] + [0] * len(b)
        for j in range(1, len(b) + 1):
            cur[j] = min(cur[j - 1] + 1, prev[j] + 1, prev[j - 1] + (a[i - 1] != b[j - 1]))
        prev = cur
    return 1 - prev[-1] / max(len(a), len(b))


def sim(a: str, b: str) -> float:
    return max(similar(a, b), similar(skel(a), skel(b)))


def count(transcript: str, dhikr: str, need: float = 0.7) -> int:
    """Times the dhikr is said in the transcript. A pass starts on one of the
    dhikr's first two words and must match, in order, at least [need] of its
    words (a word lost or misheard still counts)."""
    w = norm(transcript).split()
    d = norm(dhikr).split()
    m = len(d)
    want = max(1, -(-int(need * m * 100) // 100)) if m > 1 else 1
    want = max(want, min(m, 2))
    i = n = 0
    while i < len(w):
        k0 = next((k for k in range(min(2, m)) if sim(w[i], d[k]) >= 0.7), None)
        if k0 is None:
            i += 1
            continue
        j, k, got, last = i, k0, 0, i
        while k < m and j < min(len(w), i + m + 3):
            # The heard word against this dhikr word or, past words that were lost, one of the next three.
            hit = next((q for q in range(k, min(m, k + 4)) if sim(w[j], d[q]) >= 0.7), None)
            if hit is not None:
                got, last, j, k = got + 1, j, j + 1, hit + 1
            else:
                j += 1
        if got >= want:
            n += 1
            i = last + 1
        else:
            i += 1
    return n


def segments(wav: str, out_dir: str, min_gap: float = 0.25, min_speech: float = 0.3) -> list[str]:
    """Splits a 16 kHz mono wav at pauses (frame energy against the clip's noise
    floor), the way the app will cut the microphone stream; writes each piece."""
    import array
    import wave
    with wave.open(wav) as f:
        rate = f.getframerate()
        pcm = array.array("h", f.readframes(f.getnframes()))
    hop = int(rate * 0.02)
    energy = [sum(x * x for x in pcm[i:i + hop]) / hop for i in range(0, len(pcm) - hop, hop)]
    floor = sorted(energy)[len(energy) // 10] if energy else 0
    loud = [e > max(floor * 8, 2e4) for e in energy]
    spans, start, quiet = [], None, 0
    for i, on in enumerate(loud + [False] * int(min_gap / 0.02 + 1)):
        if on:
            start = i if start is None else start
            quiet = 0
        elif start is not None:
            quiet += 1
            if quiet * 0.02 >= min_gap:
                end = i - quiet + 1
                if (end - start) * 0.02 >= min_speech:
                    spans.append((start, end))
                start, quiet = None, 0
    paths = []
    base = os.path.splitext(os.path.basename(wav))[0]
    for k, (a, b) in enumerate(spans):
        a, b = max(0, a - 5) * hop, min(len(pcm), (b + 5) * hop)  # 100 ms either side
        p = os.path.join(out_dir, f"{base}_s{k:02d}.wav")
        with wave.open(p, "wb") as g:
            g.setnchannels(1), g.setsampwidth(2), g.setframerate(rate)
            g.writeframes(pcm[a:b].tobytes())
        paths.append(p)
    return paths


def coverage(transcript: str, dhikr: str) -> float:
    """Share of the dhikr's words heard, in order (fuzzy)."""
    w, d = norm(transcript).split(), norm(dhikr).split()
    j = got = 0
    for x in d:
        for q in range(j, min(len(w), j + 4)):
            if sim(w[q], x) >= 0.7:
                got, j = got + 1, q + 1
                break
    return got / max(1, len(d))


def count_segments(cli: str, model: str, segs: list[str], dhikr: str, prompt: bool) -> tuple[int, list[str], float]:
    """Each piece is one pass (or, if the model hears it twice, more) when most of the dhikr is in it."""
    if not segs:
        return 0, [], 0.0
    args = [cli, "-m", model, "-l", "ar", "-nt", "-t", "4", "-otxt", "-np"]
    if prompt:
        args += ["--prompt", dhikr]
    for p in segs:
        args += ["-f", p]
    t = time.time()
    subprocess.run(args, capture_output=True, text=True, timeout=900)
    secs = time.time() - t
    texts = []
    for p in segs:
        try:
            texts.append(" ".join(open(p + ".txt").read().split()))
        except OSError:
            texts.append("")
    # Pieces are heard one by one, so a repetition is never merged away; counting on
    # their joined text also rejoins a pass cut in two at a pause inside it.
    return count(" ".join(texts), dhikr, need=0.6), texts, secs


def transcribe(cli: str, model: str, wav: str, prompt: str | None) -> tuple[str, float]:
    args = [cli, "-m", model, "-l", "ar", "-f", wav, "-nt", "-t", "4"]
    if prompt:
        args += ["--prompt", prompt]
    t = time.time()
    out = subprocess.run(args, capture_output=True, text=True, timeout=600).stdout
    return " ".join(l.strip() for l in out.splitlines() if l.strip()), time.time() - t


def main_segments() -> None:
    cli, clips_json, out_dir = sys.argv[2:5]
    models = sys.argv[5:]
    clips = json.load(open(clips_json))
    seg_dir = os.path.join(out_dir, "segments")
    os.makedirs(seg_dir, exist_ok=True)
    cut = {}
    for c in clips:
        if c["wav"] not in cut:
            cut[c["wav"]] = segments(c["wav"], seg_dir)
    results = []
    for model in models:
        for prompted in (False, True):
            for c in clips:
                segs = cut[c["wav"]]
                n, texts, secs = count_segments(cli, model, segs, c["dhikr"], prompted)
                results.append({"model": os.path.basename(model), "prompt": prompted, "wav": os.path.basename(c["wav"]), "dhikr": c["dhikr"],
                                "n": c["n"], "pieces": len(segs), "counted": n, "secs": round(secs, 2), "dur": c.get("dur"), "texts": texts})
                print(f"{os.path.basename(model):24} {'P' if prompted else '-'} {os.path.basename(c['wav']):18} {c['n']:>2} pieces {len(segs):>2} → {n:>2}  {' | '.join(texts)[:110]}", flush=True)
    json.dump(results, open(os.path.join(out_dir, "results_segments.json"), "w"), ensure_ascii=False, indent=1)
    print("\n| model | prompt | exact | abs. error | false on other speech | real-time factor |")
    print("|---|---|---|---|---|---|")
    for model in models:
        for prompted in (False, True):
            rs = [r for r in results if r["model"] == os.path.basename(model) and r["prompt"] == prompted]
            pos, neg = [r for r in rs if r["n"] > 0], [r for r in rs if r["n"] == 0]
            print(f"| {os.path.basename(model)} | {'yes' if prompted else 'no'} | {sum(r['counted'] == r['n'] for r in pos)}/{len(pos)} | "
                  f"{sum(abs(r['counted'] - r['n']) for r in pos)} | {sum(r['counted'] for r in neg)} | "
                  f"{sum(r['secs'] for r in rs) / max(1e-9, sum(r['dur'] or 0 for r in rs)):.2f} |")
    # How well the cutting alone matches the true count.
    pos = [c for c in clips if c["n"] > 0]
    print(f"\nPieces = true count in {sum(len(cut[c['wav']]) == c['n'] for c in pos)}/{len(pos)} clips")


def main() -> None:
    cli, clips_json, out_dir = sys.argv[1:4]
    models = sys.argv[4:]
    clips = json.load(open(clips_json))
    results = []
    for model in models:
        for prompted in (False, True):
            for c in clips:
                text, secs = transcribe(cli, model, c["wav"], c["dhikr"] if prompted else None)
                results.append({
                    "model": os.path.basename(model), "prompt": prompted, "wav": os.path.basename(c["wav"]),
                    "dhikr": c["dhikr"], "n": c["n"], "counted": count(text, c["dhikr"]), "secs": round(secs, 2),
                    "dur": c.get("dur"), "text": text,
                })
                r = results[-1]
                print(f"{r['model']:24} {'P' if prompted else '-'} {r['wav']:40} {r['n']:>2} → {r['counted']:>2}  {text[:90]}", flush=True)
    json.dump(results, open(os.path.join(out_dir, "results.json"), "w"), ensure_ascii=False, indent=1)
    # Summary: exact counts, total error, false counts on other speech, speed.
    print("\n| model | prompt | exact | abs. error | false on other speech | real-time factor |")
    print("|---|---|---|---|---|---|")
    for model in models:
        for prompted in (False, True):
            rs = [r for r in results if r["model"] == os.path.basename(model) and r["prompt"] == prompted]
            pos = [r for r in rs if r["n"] > 0]
            neg = [r for r in rs if r["n"] == 0]
            exact = sum(r["counted"] == r["n"] for r in pos)
            err = sum(abs(r["counted"] - r["n"]) for r in pos)
            false = sum(r["counted"] for r in neg)
            rtf = sum(r["secs"] for r in rs) / max(1e-9, sum(r["dur"] or 0 for r in rs))
            print(f"| {os.path.basename(model)} | {'yes' if prompted else 'no'} | {exact}/{len(pos)} | {err} | {false} | {rtf:.2f} |")


if __name__ == "__main__":
    main_segments() if sys.argv[1] == "--segments" else main()
