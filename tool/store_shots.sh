#!/usr/bin/env bash
# Mağaza görsellerini (yeni tasarım) derleme makinesinde (Linux masaüstü,
# sanal ekran) çizer. Görseller /tmp/shots'a, oradan shots/raw'a yazılır.
set -e
LANGS="${1:-tr,en,de,es,fr,ar,fa,he,ur,ru,uk,pl,cs,ro,hu,el,it,pt,nl,sv,da,nb,fi,ja,ko,zh,hi,bn,id,ms,th,vi,fil}"
IFS=',' read -ra ALL <<< "$LANGS"
rm -rf /tmp/shots
mkdir -p shots/raw
for ((i = 0; i < ${#ALL[@]}; i += 4)); do
  CHUNK=$(IFS=','; echo "${ALL[*]:i:4}")
  echo "== $CHUNK"
  rm -rf /tmp/shots
  xvfb-run -a -s "-screen 0 1920x1080x24" \
    flutter test integration_test/redesign_store_test.dart -d linux --dart-define=LANGS="$CHUNK"
  cp /tmp/shots/*.png shots/raw/
  ls shots/raw | wc -l
done
