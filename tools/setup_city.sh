#!/usr/bin/env bash
# Build the Coimbatore city for a fresh clone: godot/assets/city/ (the streaming tiles and their side files),
# which is not in git (too big, and made from data under the ODbL). It gets the two raw inputs into mapdata/,
# then runs the tools/citygen pipeline in order. About an hour on the 8 GB M1; ~1.5 GB of disk while it runs.
#
#   tools/setup_city.sh                 ask before each download, then build
#   tools/setup_city.sh --yes           download without asking
#   tools/setup_city.sh --inputs DIR    take the raw files from DIR (laid out like mapdata/) instead of downloading
#   tools/setup_city.sh --python PY     use this Python (with tools/citygen/requirements.txt installed); default .venv
#   tools/setup_city.sh --inputs-only   only fetch the inputs and the Python packages
#   tools/setup_city.sh --restart       build again from the first stage (otherwise a stopped run carries on)
#
# Inputs (docs/DATA_SOURCES.md):
#   mapdata/N11E076.hgt.gz   SRTM 1" elevation tile via Mapzen terrain tiles (public domain), 13 MB
#   the regional OSM extract  Geofabrik southern-zone, ODbL © OpenStreetMap contributors, ~560 MB
#     The city in the game was built from the 2026-10-09 extract (mapdata/cbe/2026-10-09/southern-zone.osm.pbf),
#     which Geofabrik no longer hosts. If that file is here it is used; otherwise the archived 2026-10-01 monthly
#     extract is downloaded, and the city built from it can differ in a few streets from the one in the game.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

YES=0; INPUTS=""; PY=""; ONLY_INPUTS=0; RESTART=0
while [ $# -gt 0 ]; do
  case "$1" in
    --yes|-y) YES=1 ;;
    --inputs) INPUTS="$2"; shift ;;
    --python) PY="$2"; shift ;;
    --inputs-only) ONLY_INPUTS=1 ;;
    --restart) RESTART=1 ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
  shift
done

DEM=mapdata/N11E076.hgt.gz
DEM_URL=https://s3.amazonaws.com/elevation-tiles-prod/skadi/N11/N11E076.hgt.gz
DEM_SHA=7ba2967a032f8cba5f3bbd03b7009dff97184588e92c1a40a2db90f0dd0f7406
PBF=mapdata/cbe/2026-10-09/southern-zone.osm.pbf                        # config/city.yaml source.pbf
PBF_SHA=842cea87cac1d3f8657466d248676b787915fe0e94a25da7a9aec137bae5d87f
ALT=mapdata/cbe/2026-10-01/southern-zone-261001.osm.pbf
ALT_URL=https://download.geofabrik.de/asia/india/southern-zone/southern-zone-261001.osm.pbf
ALT_MD5=ee478a7d5581b887625f8fc792c23fd4                                # Geofabrik's own .md5 for that file

say() { printf '\n== %s\n' "$*"; }
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
md5of() { if command -v md5 >/dev/null; then md5 -q "$1"; else md5sum "$1" | cut -d' ' -f1; fi; }
ask() {   # ask "question" → 0 on yes
  [ "$YES" = 1 ] && return 0
  read -r -p "$1 [y/N] " a </dev/tty || return 1
  case "$a" in y|Y|yes) return 0 ;; *) return 1 ;; esac
}
from_inputs() {   # from_inputs REL → copy DIR/REL (or DIR/basename) into REL; 0 if found
  [ -n "$INPUTS" ] || return 1
  local f
  for f in "$INPUTS/${1#mapdata/}" "$INPUTS/$(basename "$1")"; do
    if [ -f "$f" ]; then
      mkdir -p "$(dirname "$1")"
      cp -c "$f" "$1" 2>/dev/null || cp "$f" "$1"       # (cp -c: an APFS clone, no extra disk)
      echo "  $1 ← $f"
      return 0
    fi
  done
  return 1
}
fetch() {   # fetch URL OUT MB
  mkdir -p "$(dirname "$2")"
  ask "Download $(basename "$2") (about $3 MB) from $1?" || { echo "  not downloaded: stopping" >&2; exit 1; }
  curl -fL --retry 3 -C - -o "$2.part" "$1"
  mv "$2.part" "$2"
}

# ---------------------------------------------------------------- inputs
say "inputs"
if [ ! -f "$DEM" ]; then from_inputs "$DEM" || fetch "$DEM_URL" "$DEM" 13; fi
[ "$(sha "$DEM")" = "$DEM_SHA" ] || { echo "  $DEM: checksum does not match (delete it and run again)" >&2; exit 1; }
echo "  $DEM ok"

if [ ! -f "$PBF" ]; then from_inputs "$PBF" || true; fi
if [ -f "$PBF" ]; then
  [ "$(sha "$PBF")" = "$PBF_SHA" ] || { echo "  $PBF: checksum does not match the extract the game was built from" >&2; exit 1; }
  echo "  $PBF ok (the extract the game's city was built from)"
  unset MV_CITY_PBF
else
  if [ ! -f "$ALT" ]; then from_inputs "$ALT" || fetch "$ALT_URL" "$ALT" 560; fi
  [ "$(md5of "$ALT")" = "$ALT_MD5" ] || { echo "  $ALT: checksum does not match (delete it and run again)" >&2; exit 1; }
  echo "  $ALT ok (2026-10-01: the 2026-10-09 extract is no longer hosted; a few streets may differ)"
  export MV_CITY_PBF="$ROOT/$ALT"
fi

# ---------------------------------------------------------------- python
say "python"
if [ -z "$PY" ]; then
  PY=.venv/bin/python
  if [ ! -x "$PY" ]; then
    ask "Create .venv and install tools/citygen/requirements.txt from PyPI (about 120 MB)?" || exit 1
    python3 -m venv .venv
    .venv/bin/pip install -q -r tools/citygen/requirements.txt
  fi
fi
"$PY" -c "import numpy, scipy, shapely, pyproj, geopandas, osmium, yaml" \
  || { echo "  $PY lacks the packages in tools/citygen/requirements.txt" >&2; exit 1; }
echo "  $("$PY" -V) ok"
[ "$ONLY_INPUTS" = 1 ] && exit 0

# ---------------------------------------------------------------- the pipeline (docs/CBE_MAP_PIPELINE.md)
# Each stage leaves a stamp in build/cbe/stages/; a run that stopped carries on from the stage after the last stamp.
STAMPS=build/cbe/stages
FIT1=build/cbe/fit1                    # the tiles as fitground.py first left them: levelroads.py reads these
[ "$RESTART" = 1 ] && rm -rf "$STAMPS"
mkdir -p "$STAMPS"
stage() {   # stage NAME cmd...
  local name="$1"; shift
  if [ -f "$STAMPS/$name" ]; then echo "  $name: done before"; return; fi
  say "$name"
  local t0=$SECONDS
  "$@"
  echo "  $name: $((SECONDS - t0)) s"
  touch "$STAMPS/$name"
}
# a stage after levelroads.py must not run on its own output again: a later stamp missing means start over there
reset_after() { local s; for s in "$@"; do rm -f "$STAMPS/$s"; done; }
C=tools/citygen
save_fit1() { rm -rf "$FIT1"; mkdir -p "$FIT1"; cp -c godot/assets/city/chunks/*.bin "$FIT1/" 2>/dev/null || cp godot/assets/city/chunks/*.bin "$FIT1/"; }

[ -f "$STAMPS/chunk" ] || reset_after divided overlaps fitground1 fit1 levelroads fitground2 stubs nearroads forest_pockets mapdata
[ -f "$STAMPS/fit1" ] || reset_after levelroads fitground2
stage extract        "$PY" $C/run.py extract          # cut the city out of the regional extract → build/cbe/cache/osm.gpkg
stage classify       "$PY" $C/run.py classify         # road classes → build/cbe/cache/roads.gpkg (+ water, signals, surfaces)
stage chunk          "$PY" $C/chunk.py                # the tiles: godot/assets/city/chunks, index.json, water.bin, surfaces.json
stage divided        "$PY" $C/divided.py              # medians of divided roads → divided.json
stage overlaps       "$PY" $C/overlaps.py             # roads over roads, trimmed → overlaps.json
stage fitground1     "$PY" $C/fitground.py            # the land raised to the roads
stage fit1           save_fit1
stage levelroads     "$PY" $C/levelroads.py godot/assets/city/chunks --src="$FIT1"   # touching roads at one height
stage fitground2     "$PY" $C/fitground.py            # the land kept under what levelroads.py moved
stage stubs          "$PY" $C/stubs.py                # side-street junctions cut at the median → stubs.json
stage nearroads      "$PY" $C/nearroads.py            # the next tiles' roads, for planting → nearroads.bin
stage forest_pockets "$PY" $C/forest_pockets.py       # green areas with the roads cut out → forest_pockets.json
stage mapdata        "$PY" $C/mapdata.py              # the minimap → map.bin
rm -rf "$FIT1"

say "city ready: $(ls godot/assets/city/chunks | wc -l | tr -d ' ') tiles in godot/assets/city ($(du -sh godot/assets/city | cut -f1))"
