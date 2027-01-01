#!/bin/bash
set -u
tar -xf pack.tar obb || true
OBB=$(ls obb/*.obb | head -1); echo "OBB=$OBB"
python3 big4.py list "$OBB" > list.txt 2>&1
echo "LISTLINES=$(wc -l < list.txt)"
head -2 list.txt
awk '{print $NF}' list.txt > names.txt
echo "NAMES=$(wc -l < names.txt)"
echo "### ftf.nav"
F=$(grep -i 'gamemodes\\ftf\\ftf.nav' names.txt | head -1); echo "F=$F"
python3 big4.py cat "$OBB" "$F" 2>/dev/null | head -c 4000
echo
echo "### flow files with invite/friend/private"
for f in $(grep -iE 'invite|friend|private|matchup|lobby' names.txt | grep -viE '\.(png|dds|jpg|wav|mp3|bnk|dat|swf|layout|dd|vvm|lreq|ttf|otf|xml|bin)$'); do
  echo "== $f"
  python3 big4.py cat "$OBB" "$f" 2>/dev/null | strings -n 4 | grep -iE 'evt_|direct|invite|host|join|connect' | sort -u | head -18
done
