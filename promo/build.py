# Builds promo.html: the 30 s promo animation (1080×1920), every frame a function of time.
#   python3 promo/build.py                 → promo/promo.html (fonts and page data embedded)
#   cd promo && node shoot.js frames all   → 900 PNG frames (30 fps), needs Playwright
#   ffmpeg -framerate 30 -i frames/f%04d.png -c:v libx264 -crf 17 -pix_fmt yuv420p sakina-promo-9x16.mp4
import base64, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
A = os.path.join(HERE, '..', 'sakina', 'assets') + '/'
def b64(p): return base64.b64encode(open(A + p, 'rb').read()).decode()
layout = json.load(open(A + 'mushaf/layout.json'))
pages = {p: layout[str(p)] for p in (50, 51)}
fonts = {
  'QCF50': 'mushaf/p50.ttf', 'QCF51': 'mushaf/p51.ttf', 'SuraNames': 'fonts/SuraNames.ttf',
  'Amiri': 'fonts/Amiri-Bold.ttf',
}
faces = ''.join(f"@font-face{{font-family:'{n}';src:url(data:font/ttf;base64,{b64(p)});}}\n" for n, p in fonts.items())
for w, f in ((400, 'Regular'), (500, 'Medium'), (600, 'SemiBold'), (700, 'Bold')):
    faces += f"@font-face{{font-family:'Plex';font-weight:{w};src:url(data:font/ttf;base64,{b64('fonts/IBMPlexSansArabic-' + f + '.ttf')});}}\n"
basmala = 'data:image/png;base64,' + b64('images/basmala.png')
html = open(os.path.join(HERE, 'template.html'), encoding='utf-8').read()
html = html.replace('/*FACES*/', faces).replace('__BASMALA__', basmala).replace('__PAGES__', json.dumps(pages, ensure_ascii=False))
open(os.path.join(HERE, 'promo.html'), 'w', encoding='utf-8').write(html)
print('ok', len(html))
