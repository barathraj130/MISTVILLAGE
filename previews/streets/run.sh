#!/bin/sh
cd /Users/barathraj/Downloads/mist-village
for area in gandhipuram:-1,-1:0,0 oldtown:-5,10:-4,11 rspuram:-9,3:-8,4 ganapathy:5,-10:6,-9; do
  name=${area%%:*}; tiles=${area#*:}
  mkdir -p previews/streets/$name
  /usr/bin/caffeinate -i /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/roadland.py -- --tiles "$tiles" --out previews/streets/$name --samples 48 --typeviews > previews/streets/$name/log.txt 2>&1
done
echo DONE > previews/streets/done.txt
