#!/bin/zsh
# Re-record the driving shots in the new sedan (Nov 17 build). Resumable; one at a time.
cd "$(dirname "$0")/.."
C=trailer/clips
cap() { [[ -f $C/$2.done ]] && return; .claude/skills/game-trailer/scripts/capture.sh "$@" && touch $C/$2.done; }
S=(--nohud --testdrive --long --vehicle=sedan)
cap $C drive_dusk 45 -- $S --cam=0 --clock=17:25
cap $C drive_cockpit 32 -- $S --cam=1 --clock=16:40
cap $C drive_cine 32 -- $S --cam=4 --clock=17:35
cap $C drive_rain_night 45 -- $S --cam=0 --weather=rain --clock=17:00
echo ALL_DONE
