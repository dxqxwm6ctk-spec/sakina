#!/usr/bin/env python3
"""Packs the 604 QCF v2 page fonts into xz files of 20 pages each, for the app bundle.

The App Store limits cellular downloads to 200 MB, and the page fonts are most of
the app: the IPA's zip compression brings them to ~136 MB, xz over runs of twenty
pages to ~110 MB (the pages share much of their glyph data). The app unpacks a run
when a page in it is first shown (MushafSource), about a third of a second.

Writes <out>/qNN.xz and <out>/index.json ({"run": 20, "pages": {"p": [run, offset, length]}}),
then unpacks every run and checks each font is byte-identical to its source.
Usage: pack_mushaf_fonts.py <dir with p1.ttf … p604.ttf> <out dir>
"""
import hashlib
import json
import lzma
import os
import sys

RUN = 20


def main(src: str, out: str) -> None:
    os.makedirs(out, exist_ok=True)
    pages = {}
    for r, first in enumerate(range(1, 605, RUN), start=1):
        blob = bytearray()
        for p in range(first, min(first + RUN, 605)):
            b = open(os.path.join(src, f"p{p}.ttf"), "rb").read()
            pages[str(p)] = [r, len(blob), len(b)]
            blob += b
        with open(os.path.join(out, f"q{r:02d}.xz"), "wb") as f:
            f.write(lzma.compress(bytes(blob), format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC32, preset=9 | lzma.PRESET_EXTREME))
    with open(os.path.join(out, "index.json"), "w") as f:
        json.dump({"run": RUN, "pages": pages}, f, separators=(",", ":"))
    # Check: every font comes back byte for byte.
    runs = {}
    for p, (r, off, n) in pages.items():
        data = runs.get(r) or runs.setdefault(r, lzma.decompress(open(os.path.join(out, f"q{r:02d}.xz"), "rb").read()))
        want = hashlib.sha256(open(os.path.join(src, f"p{p}.ttf"), "rb").read()).digest()
        assert hashlib.sha256(data[off:off + n]).digest() == want, p
    total = sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out))
    print(f"{len(pages)} pages in {len(runs)} runs, {total / 1e6:.1f} MB; every font checked")


if __name__ == "__main__":
    main(*sys.argv[1:3])
