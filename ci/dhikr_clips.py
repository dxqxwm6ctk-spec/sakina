#!/usr/bin/env python3
"""Test clips for dhikr_eval.py: each dhikr said a known number of times by
several Arabic voices (edge-tts), with uneven pauses and pace, and other speech
that must count as nothing. Writes <out>/clips.json.

Usage: dhikr_clips.py <out dir>
"""
import json
import os
import random
import subprocess
import sys

ADHKAR = [
    ("سُبْحَانَ اللهِ وَبِحَمْدِهِ", 6),
    ("أَسْتَغْفِرُ اللهَ وَأَتُوبُ إِلَيْهِ", 5),
    ("لَا إِلَهَ إِلَّا اللهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", 4),
    ("اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ إِنَّكَ حَمِيدٌ مَجِيدٌ", 3),
    ("اللَّهُمَّ صَلِّ وَسَلِّمْ وَبَارِكْ عَلَى نَبِيِّنَا مُحَمَّدٍ", 5),
    ("سُبْحَانَ اللهِ", 8),
]
OTHER = "ذهبت اليوم إلى السوق واشتريت بعض الخضار والفاكهة ثم عدت إلى البيت وجلست مع العائلة نشرب الشاي"
VOICES = ["ar-SA-HamedNeural", "ar-EG-ShakirNeural", "ar-JO-TaimNeural", "ar-SA-ZariyahNeural"]


def sh(*a: str) -> None:
    subprocess.run(a, check=True, capture_output=True)


def tts(text: str, voice: str, path: str, rate: str = "+0%") -> bool:
    try:
        sh("edge-tts", "--voice", voice, f"--rate={rate}", "--text", text, "--write-media", path)
        return os.path.getsize(path) > 0
    except Exception as e:  # a voice the service does not offer
        print("tts failed", voice, e)
        return False


def duration(path: str) -> float:
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                                capture_output=True, text=True).stdout or 0)


def main() -> None:
    out = sys.argv[1]
    os.makedirs(f"{out}/parts", exist_ok=True)
    rnd = random.Random(7)
    clips = []
    for vi, voice in enumerate(VOICES):
        for di, (dhikr, n) in enumerate(ADHKAR):
            # Each repetition at its own pace, then uneven silences between them.
            parts = []
            for r in range(n):
                p = f"{out}/parts/{vi}_{di}_{r}.mp3"
                if not tts(dhikr, voice, p, rate=f"{rnd.choice([-10, -5, 0, 5, 10, 18]):+d}%"):
                    break
                parts.append(p)
            if len(parts) < n:
                continue
            lst = f"{out}/parts/{vi}_{di}.txt"
            with open(lst, "w") as f:
                for p in parts:
                    sil = f"{p}.sil.wav"
                    sh("ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "anullsrc=r=16000:cl=mono", "-t", f"{rnd.uniform(.15, 1.2):.2f}", sil)
                    wav = f"{p}.wav"
                    sh("ffmpeg", "-loglevel", "error", "-y", "-i", p, "-ar", "16000", "-ac", "1", wav)
                    f.write(f"file '{os.path.abspath(wav)}'\nfile '{os.path.abspath(sil)}'\n")
            clip = f"{out}/v{vi}_d{di}_x{n}.wav"
            # Joined, with a little room noise.
            sh("ffmpeg", "-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", lst,
               "-f", "lavfi", "-i", "anoisesrc=color=pink:amplitude=0.004:r=16000",
               "-filter_complex", "[0][1]amix=inputs=2:duration=first:normalize=0", "-ar", "16000", "-ac", "1", clip)
            clips.append({"wav": os.path.abspath(clip), "dhikr": dhikr, "n": n, "dur": round(duration(clip), 2), "voice": voice})
        # Other speech, with each dhikr as the prompt: nothing may be counted.
        p = f"{out}/parts/{vi}_other.mp3"
        if tts(OTHER, voice, p):
            w = f"{out}/v{vi}_other.wav"
            sh("ffmpeg", "-loglevel", "error", "-y", "-i", p, "-ar", "16000", "-ac", "1", w)
            for dhikr, _ in ADHKAR[:3]:
                clips.append({"wav": os.path.abspath(w), "dhikr": dhikr, "n": 0, "dur": round(duration(w), 2), "voice": voice})
    # A Quran recitation (Ayat al-Kursi, Alafasy), which shares words with the adhkar.
    q = f"{out}/quran.mp3"
    try:
        sh("curl", "-sfL", "-o", q, "https://everyayah.com/data/Alafasy_128kbps/002255.mp3")
        w = f"{out}/quran.wav"
        sh("ffmpeg", "-loglevel", "error", "-y", "-i", q, "-ar", "16000", "-ac", "1", w)
        for dhikr, _ in ADHKAR:
            clips.append({"wav": os.path.abspath(w), "dhikr": dhikr, "n": 0, "dur": round(duration(w), 2), "voice": "Alafasy"})
    except Exception as e:
        print("quran clip failed", e)
    json.dump(clips, open(f"{out}/clips.json", "w"), ensure_ascii=False, indent=1)
    print(len(clips), "clips;", sum(1 for c in clips if c["n"]), "with adhkar")


if __name__ == "__main__":
    main()
