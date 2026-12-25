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


def transcribe(cli: str, model: str, wav: str, prompt: str | None) -> tuple[str, float]:
    args = [cli, "-m", model, "-l", "ar", "-f", wav, "-nt", "-t", "4"]
    if prompt:
        args += ["--prompt", prompt]
    t = time.time()
    out = subprocess.run(args, capture_output=True, text=True, timeout=600).stdout
    return " ".join(l.strip() for l in out.splitlines() if l.strip()), time.time() - t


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
    main()
