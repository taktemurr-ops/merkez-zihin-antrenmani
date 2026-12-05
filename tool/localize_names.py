#!/usr/bin/env python3
"""Başlatıcıdaki uygulama adını cihaz diline göre yerelleştirir (33 dil).

Adlar fastlane/metadata/android/<yerel>/title.txt mağaza başlıklarından
alınır; başlatıcıda kesilmemesi için uzun başlıklar ilk ayraçtan (virgül, &,
iki nokta, tire) kısaltılır. Paket adı (applicationId / bundle id) değişmez.

* Android: android:label="@string/app_name"; res/values/strings.xml (İngilizce,
  varsayılan) + values-<dil>/strings.xml.
* iOS: <dil>.lproj/InfoPlist.strings (CFBundleDisplayName, CFBundleName),
  Xcode projesine bölgeler ve değişken grup eklenir; CFBundleDevelopmentRegion en.

patch_platforms.py tarafından çağrılır; tekrar çalıştırılabilir.
"""
import os
import re

META = "fastlane/metadata/android"

# fastlane yereli -> Android kaynak niteleyicileri
ANDROID = {
    "tr-TR": ["tr"], "en-US": ["en"], "de-DE": ["de"], "es-ES": ["es"], "fr-FR": ["fr"],
    "ar": ["ar"], "fa": ["fa"], "iw-IL": ["iw", "he"], "ur": ["ur"], "ru-RU": ["ru"], "uk": ["uk"],
    "pl-PL": ["pl"], "cs-CZ": ["cs"], "ro": ["ro"], "hu-HU": ["hu"], "el-GR": ["el"], "it-IT": ["it"],
    "pt-BR": ["pt-rBR", "pt"], "nl-NL": ["nl"], "sv-SE": ["sv"], "da-DK": ["da"], "no-NO": ["nb", "no"],
    "fi-FI": ["fi"], "ja-JP": ["ja"], "ko-KR": ["ko"], "zh-CN": ["zh-rCN", "zh"], "hi-IN": ["hi"],
    "bn-BD": ["bn"], "id": ["in", "id"], "ms": ["ms"], "th": ["th"], "vi": ["vi"], "fil": ["tl", "fil"],
}
# fastlane yereli -> iOS .lproj
IOS = {
    "tr-TR": "tr", "en-US": "en", "de-DE": "de", "es-ES": "es", "fr-FR": "fr", "ar": "ar", "fa": "fa",
    "iw-IL": "he", "ur": "ur", "ru-RU": "ru", "uk": "uk", "pl-PL": "pl", "cs-CZ": "cs", "ro": "ro",
    "hu-HU": "hu", "el-GR": "el", "it-IT": "it", "pt-BR": "pt-BR", "nl-NL": "nl", "sv-SE": "sv",
    "da-DK": "da", "no-NO": "nb", "fi-FI": "fi", "ja-JP": "ja", "ko-KR": "ko", "zh-CN": "zh-Hans",
    "hi-IN": "hi", "bn-BD": "bn", "id": "id", "ms": "ms", "th": "th", "vi": "vi", "fil": "fil",
}
MAX = 24


def short(title):
    t = title.strip()
    if len(t) <= MAX:
        return t
    for sep in [",", "&", ":", " - ", " – ", "·", "،", "、"]:
        if sep in t:
            head = t.split(sep)[0].strip()
            if len(head) >= 4:
                return head
    return t


def names():
    out = {}
    if not os.path.isdir(META):
        return out
    for loc in sorted(os.listdir(META)):
        p = os.path.join(META, loc, "title.txt")
        if os.path.exists(p):
            with open(p, encoding="utf-8") as f:
                t = f.read().strip()
            if t:
                out[loc] = short(t)
    return out


def _xml(s):
    s = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    return s.replace("'", "\\'").replace('"', '\\"')


def android(n):
    res = "android/app/src/main/res"
    man = "android/app/src/main/AndroidManifest.xml"
    if not os.path.exists(man) or "en-US" not in n:
        return
    def put(folder, name):
        d = os.path.join(res, folder)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "strings.xml"), "w", encoding="utf-8") as f:
            f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                    '    <string name="app_name">%s</string>\n</resources>\n' % _xml(name))
    put("values", n["en-US"])
    for loc, quals in ANDROID.items():
        if loc in n:
            for q in quals:
                put("values-" + q, n[loc])
    with open(man, encoding="utf-8") as f:
        s = f.read()
    s = re.sub(r'android:label="[^"]*"', 'android:label="@string/app_name"', s, count=1)
    with open(man, "w", encoding="utf-8") as f:
        f.write(s)


def _id(seed):
    import hashlib
    return hashlib.md5(seed.encode()).hexdigest()[:24].upper()


def ios(n):
    plist = "ios/Runner/Info.plist"
    pbx = "ios/Runner.xcodeproj/project.pbxproj"
    if not os.path.exists(plist) or not os.path.exists(pbx):
        return
    with open(plist, encoding="utf-8") as f:
        s = f.read()
    s = re.sub(r"(<key>CFBundleDevelopmentRegion</key>\s*<string>)[^<]*(</string>)", r"\g<1>en\g<2>", s)
    if "en-US" in n:
        s = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", r"\g<1>%s\g<2>" % n["en-US"], s)
    with open(plist, "w", encoding="utf-8") as f:
        f.write(s)
    regions = []
    for loc, lp in IOS.items():
        if loc not in n:
            continue
        d = os.path.join("ios/Runner", lp + ".lproj")
        os.makedirs(d, exist_ok=True)
        v = n[loc].replace("\\", "\\\\").replace('"', '\\"')
        with open(os.path.join(d, "InfoPlist.strings"), "w", encoding="utf-8") as f:
            f.write('"CFBundleDisplayName" = "%s";\n"CFBundleName" = "%s";\n' % (v, v))
        regions.append(lp)
    with open(pbx, encoding="utf-8") as f:
        p = f.read()
    if "InfoPlist.strings" in p:
        return
    group = _id("gs100-infoplist-group")
    build = _id("gs100-infoplist-build")
    refs = []
    for r in regions:
        rid = _id("gs100-infoplist-" + r)
        refs.append((rid, r))
    fr = "".join('\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = %s; path = %s.lproj/InfoPlist.strings; sourceTree = "<group>"; };\n'
                 % (rid, r, '"%s"' % r if "-" in r else r, r) for rid, r in refs)
    p = p.replace("/* End PBXFileReference section */", fr + "/* End PBXFileReference section */", 1)
    vg = ('/* Begin PBXVariantGroup section */\n' if "/* Begin PBXVariantGroup section */" not in p else "")
    entry = ('\t\t%s /* InfoPlist.strings */ = {\n\t\t\tisa = PBXVariantGroup;\n\t\t\tchildren = (\n%s\t\t\t);\n'
             '\t\t\tname = InfoPlist.strings;\n\t\t\tsourceTree = "<group>";\n\t\t};\n'
             % (group, "".join("\t\t\t\t%s /* %s */,\n" % (rid, r) for rid, r in refs)))
    if vg:
        p = p.replace("/* Begin XCBuildConfiguration section */",
                      vg + entry + "/* End PBXVariantGroup section */\n\n/* Begin XCBuildConfiguration section */", 1)
    else:
        p = p.replace("/* End PBXVariantGroup section */", entry + "/* End PBXVariantGroup section */", 1)
    p = p.replace("/* End PBXBuildFile section */",
                  "\t\t%s /* InfoPlist.strings in Resources */ = {isa = PBXBuildFile; fileRef = %s /* InfoPlist.strings */; };\n"
                  "/* End PBXBuildFile section */" % (build, group), 1)
    # Runner grubuna ve kaynak aşamasına ekle.
    m = re.search(r"(97C146F01CF9000F007C117D /\* Runner \*/ = \{\s*isa = PBXGroup;\s*children = \()", p)
    if m:
        p = p[:m.end()] + "\n\t\t\t\t%s /* InfoPlist.strings */," % group + p[m.end():]
    m = re.search(r"(97C146EC1CF9000F007C117D /\* Resources \*/ = \{\s*isa = PBXResourcesBuildPhase;\s*buildActionMask = \d+;\s*files = \()", p)
    if m:
        p = p[:m.end()] + "\n\t\t\t\t%s /* InfoPlist.strings in Resources */," % build + p[m.end():]
    m = re.search(r"knownRegions = \((.*?)\);", p, re.S)
    if m:
        have = set(re.findall(r'"?([A-Za-z-]+)"?,', m.group(1)))
        add = "".join('\n\t\t\t\t"%s",' % r for r in regions if r not in have)
        p = p[:m.end(1)] + add + p[m.end(1):]
    with open(pbx, "w", encoding="utf-8") as f:
        f.write(p)


def main():
    n = names()
    android(n)
    ios(n)
    return n


if __name__ == "__main__":
    for k, v in sorted(main().items()):
        print(k, v)
