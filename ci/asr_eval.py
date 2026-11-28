"""Word error rate of whisper.cpp models on EveryAyah recitations.

Usage: asr_eval.py <whisper-cli> <clips-dir> <quran.json> <model>...
Prints a markdown table (WER, real-time factor) and per-clip transcripts.
"""
import json, re, subprocess, sys, time, wave, glob, os

cli, clips, qjson, *models = sys.argv[1:]
q = json.load(open(qjson))
ayat = q['ayat']          # [surah, ayah, page, l0, l1, juz, uthmani, plain]
starts = {}
for i, a in enumerate(ayat):
    starts.setdefault((a[0], a[1]), i)

TASHKEEL = re.compile('[ؐ-ًؚ-ٰٟۖ-ۭـ]')
def norm(s):
    s = TASHKEEL.sub('', s)
    s = re.sub('[ٱأإآ]', 'ا', s).replace('ى', 'ي').replace('ة', 'ه').replace('ؤ', 'و').replace('ئ', 'ي').replace('ء', '')
    s = re.sub('[^ء-ي\\s]', '', s)
    return s.split()

def wer(ref, hyp):
    r, h = ref, hyp
    d = list(range(len(h) + 1))
    for i in range(1, len(r) + 1):
        prev, d[0] = d[0], i
        for j in range(1, len(h) + 1):
            cur = min(d[j] + 1, d[j - 1] + 1, prev + (r[i - 1] != h[j - 1]))
            prev, d[j] = d[j], cur
    return d[len(h)], len(r)

files = sorted(glob.glob(os.path.join(clips, '*.wav')))
rows, detail = [], []
for m in models:
    errs = words = 0
    audio = proc = 0.0
    for f in files:
        base = os.path.basename(f)[:-4]          # reciter_SSSAAA
        sa = base.split('_')[-1]
        s, a = int(sa[:3]), int(sa[3:])
        ref = norm(ayat[starts[(s, a)]][7])
        with wave.open(f) as w:
            dur = w.getnframes() / w.getframerate()
        t0 = time.time()
        out = subprocess.run([cli, '-m', m, '-l', 'ar', '-f', f, '-nt', '-t', '4', '-np'], capture_output=True, text=True).stdout
        dt = time.time() - t0
        hyp = norm(out)
        e, n = wer(ref, hyp)
        errs += e; words += n; audio += dur; proc += dt
        detail.append(f'| {os.path.basename(m)} | {base} | {e}/{n} | {" ".join(hyp)} |')
    rows.append(f'| {os.path.basename(m)} | {os.path.getsize(m) / 1e6:.0f} MB | **{100 * errs / max(words, 1):.1f}%** | {errs}/{words} | {proc / max(audio, 1e-9):.2f}× |')

print('| model | size | WER | errors / words | processing time ÷ audio length |')
print('|---|---|---|---|---|')
print('\n'.join(rows))
print('\n<details><summary>Per clip</summary>\n')
print('| model | clip | errors | transcript |\n|---|---|---|---|')
print('\n'.join(detail))
print('\n</details>')
