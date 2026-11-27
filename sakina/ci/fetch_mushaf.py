"""Fetches the King Fahd Complex QCF v2 Mushaf (604 page fonts + word layout) from
Quran.com into sakina/assets/mushaf so the app ships with it and never downloads it.

  assets/mushaf/p{N}.ttf   page fonts
  assets/mushaf/layout.json  {"N": {"line": [[glyph, surah, ayah, isEnd], ...]}}

Run by .github/workflows/mushaf-assets.yml (Quran.com is reachable from GitHub runners).
"""
import json
import os
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'mushaf')
API = 'https://api.quran.com/api/v4'
FONT_URLS = [
    'https://verses.quran.com/fonts/quran/hafs/v2/ttf/p{p}.ttf',
    'https://verses.quran.foundation/fonts/quran/hafs/v2/ttf/p{p}.ttf',
]
UA = {'User-Agent': 'sakina-build/1.0'}


def get(url, tries=5):
    for i in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
                return r.read()
        except Exception as e:  # noqa: BLE001
            if i == tries - 1:
                raise RuntimeError(f'{url}: {e}')
            time.sleep(2 * (i + 1))


def font(p):
    path = os.path.join(OUT, f'p{p}.ttf')
    if os.path.exists(path) and os.path.getsize(path) > 1000:
        return
    last = None
    for u in FONT_URLS:
        try:
            data = get(u.format(p=p))
            if len(data) > 1000:
                open(path, 'wb').write(data)
                return
        except Exception as e:  # noqa: BLE001
            last = e
    raise RuntimeError(f'font p{p}: {last}')


def words(p):
    """All words returned for Quran.com page p (its pagination follows an older Mushaf,
    so every word carries its v2 page and is grouped by that)."""
    out = []
    page = 1
    while page:
        j = json.loads(get(f'{API}/verses/by_page/{p}?words=true&word_fields=code_v1,code_v2,line_number,v1_page,v2_page,line_v1,line_v2'
                           f'&fields=verse_key&per_page=50&page={page}'))
        for v in j['verses']:
            s, a = map(int, v['verse_key'].split(':'))
            for w in v['words']:
                out.append((w['v2_page'], w['line_v2'], w['position'], s, a, w['code_v2'], 1 if w['char_type_name'] == 'end' else 0,
                            w['v1_page'], w['line_v1'], w['code_v1'], w['line_number']))
        page = (j.get('pagination') or {}).get('next_page')
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    with ThreadPoolExecutor(8) as ex:
        list(ex.map(font, range(1, 605)))
    print('fonts ok')
    with ThreadPoolExecutor(8) as ex:
        allw = [w for ws in ex.map(words, range(1, 605)) for w in ws]
    def build(page_i, line_i, code_i):
        seen, layout = set(), {}
        for w in sorted(allw, key=lambda w: (w[page_i], w[line_i], w[3], w[4], w[2])):
            k = (w[3], w[4], w[2])
            if k in seen:
                continue
            seen.add(k)
            layout.setdefault(str(w[page_i]), {}).setdefault(str(w[line_i]), []).append([w[code_i], w[3], w[4], w[6]])
        missing = [p for p in range(1, 605) if str(p) not in layout]
        if missing:
            sys.exit(f'pages without words: {missing[:20]}')
        return layout, len(seen)

    diff = sum(1 for w in allw if w[10] != w[1])
    print('words where line_number != line_v2:', diff)
    v2, n = build(0, 1, 5)
    v1, _ = build(7, 8, 9)
    for name, data in (('layout.json', v2), ('layout_v1.json', v1)):
        with open(os.path.join(OUT, name), 'w', encoding='utf-8') as f:
            json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    seen = range(n)
    print('layout ok', len(seen), 'words')


if __name__ == '__main__':
    main()
