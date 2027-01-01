#!/bin/bash
set -u
tar -xf pack.tar obb || true
OBB=$(ls obb/*.obb | head -1); echo "OBB=$OBB"
python3 big4.py list "$OBB" > files.txt 2>&1
echo "FILES=$(wc -l < files.txt)"
grep -iE 'friend|invite|ftf|matchmak|lobby|online|pregame|matchup|hub' files.txt | grep -viE '\.(png|dds|jpg|wav|mp3|bnk|dat)$' | head -60 > picks.txt
echo "PICKS=$(wc -l < picks.txt)"
while read -r f; do
  echo "== $f"
  python3 big4.py cat "$OBB" "$f" 2>/dev/null | strings -n 5 | grep -iE 'direct|evt_|invite|host|join|connect' | sort -u | head -14
done < picks.txt
