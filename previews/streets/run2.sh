#!/bin/sh
cd /Users/barathraj/Downloads/mist-village
for area in oldtown:-5,10:-4,11 ganapathy:5,-10:6,-9; do
  name=${area%%:*}; tiles=${area#*:}
  rm -f previews/streets/$name/*.jpg
  /usr/bin/caffeinate -i /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/roadland.py -- --tiles "$tiles" --out previews/streets/$name --samples 48 --typeviews > previews/streets/$name/log.txt 2>&1
done
echo DONE > previews/streets/done2.txt
