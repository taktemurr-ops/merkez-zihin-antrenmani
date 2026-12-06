"""Oyun duman testi için (yalnız CI'da, commit'lenmez): pubspec'teki git
bağımlılıklarının ref'lerini geçici olarak değiştirir.
Kullanım: python3 tool/duman_pins.py "studio_core=<sha>,masa_motoru=<sha>"
Paket pubspec'te yoksa dependency_overrides'a eklenir (depo adı: _ yerine -)."""
import re
import sys

spec = sys.argv[1].strip() if len(sys.argv) > 1 else ''
if not spec:
    sys.exit(0)
text = open('pubspec.yaml', encoding='utf-8').read()
for item in spec.split(','):
    item = item.strip()
    if not item:
        continue
    pkg, ref = item.split('=', 1)
    pkg, ref = pkg.strip(), ref.strip()
    pat = re.compile(r'(\n  ' + re.escape(pkg) + r':\n    git:\n      url: [^\n]+\n      ref: )([^\n]+)')
    text, n = pat.subn(lambda m: m.group(1) + ref, text)
    if n == 0:
        block = '  %s:\n    git:\n      url: https://github.com/taktemurr-ops/%s\n      ref: %s\n' % (pkg, pkg.replace('_', '-'), ref)
        if '\ndependency_overrides:\n' in text:
            text = text.replace('\ndependency_overrides:\n', '\ndependency_overrides:\n' + block, 1)
        else:
            text = text.replace('\ndev_dependencies:\n', '\ndependency_overrides:\n' + block + '\ndev_dependencies:\n', 1)
        n = 1
    print('%s -> %s (%d)' % (pkg, ref, n))
# studio_core hem bağımlılıkta hem geçersiz kılmada aynı olsun; oyun depoları
# çekirdeği kendi ref'iyle istese de merkezdeki geçerli olsun.
if 'studio_core=' in spec and not re.search(r'\ndependency_overrides:\n(?:  .*\n|    .*\n)*  studio_core:', text):
    ref = [i.split('=', 1)[1].strip() for i in spec.split(',') if i.strip().startswith('studio_core=')][0]
    block = '  studio_core:\n    git:\n      url: https://github.com/taktemurr-ops/studio-core\n      ref: %s\n' % ref
    if '\ndependency_overrides:\n' in text:
        text = text.replace('\ndependency_overrides:\n', '\ndependency_overrides:\n' + block, 1)
    else:
        text = text.replace('\ndev_dependencies:\n', '\ndependency_overrides:\n' + block + '\ndev_dependencies:\n', 1)
open('pubspec.yaml', 'w', encoding='utf-8').write(text)
