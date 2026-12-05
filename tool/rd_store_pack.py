#!/usr/bin/env python3
"""shots/raw altındaki mağaza görsellerini denetleyip dil klasörlerine dizer:
shots/store/<dil>/{phone,tablet7,tablet10,iosphone,iosphone65,iospad}_<dil>_N.png
ve feature_<dil>.png. Boyutu uymayan görsel hata verir (sessizce kırpılmaz)."""
import glob
import os
import sys

from PIL import Image

SIZES = {
    'phone': (1080, 1920),      # Play telefon (9:16)
    'tablet7': (1200, 1920),    # Play 7" tablet
    'tablet10': (1600, 2560),   # Play 10" tablet
    'iosphone': (1290, 2796),   # iPhone 6,7" / 6,9"
    'iosphone65': (1242, 2688), # iPhone 6,5"
    'iospad': (2064, 2752),     # iPad 13"
    'feature': (1024, 500),     # Play öne çıkan görsel
}

bad, n = [], 0
for p in sorted(glob.glob('shots/raw/*.png')):
    name = os.path.basename(p)[:-4]
    kind, lang = name.split('_')[:2]
    want = SIZES.get(kind)
    img = Image.open(p).convert('RGB')
    if want is None:
        continue
    if img.size != want:
        # Yuvarlama farkı (±2 px) düzeltilir; daha büyük fark hatadır.
        if abs(img.width - want[0]) <= 2 and abs(img.height - want[1]) <= 2:
            img = img.resize(want, Image.LANCZOS)
        else:
            bad.append(f'{name}: {img.width}x{img.height} (beklenen {want[0]}x{want[1]})')
            continue
    d = f'shots/store/{lang}'
    os.makedirs(d, exist_ok=True)
    img.save(f'{d}/{name}.png', optimize=True)
    n += 1
if bad:
    print('HATA:\n  ' + '\n  '.join(bad))
    sys.exit(2)
print('ok', n)
sys.exit(0 if n else 1)
