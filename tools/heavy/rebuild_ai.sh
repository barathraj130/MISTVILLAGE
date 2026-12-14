#!/bin/zsh
# The AI-made heavy vehicles, from their raw models (art/heavy_ai) to the game's fleet (tools/heavy/ai_clean.py):
# turned, sized, the AI's badges and lettering painted over (--fill boxes, the model's metres: x0,x1,y0,y1,z0,z1[,shade]),
# our own plates (made-up registrations), route boards and names, lamps where each body's are.
# Positions found from straight-on views: ai_clean.py --views build/heavy/v_<name>.
cd "$(dirname "$0")/../.."
B=/Applications/Blender.app/Contents/MacOS/Blender
V=godot/assets/vehicles
c() { $B -b --factory-startup --python tools/heavy/ai_clean.py -- "$@" 2>&1 | grep -E "^CLEAN|^FILL|Error|Traceback"; }

c --src art/heavy_ai/lorry_ai.glb --out $V/fleet_lorry.glb --nose -Y --length 8.0 --height 3.7 \
  --fill "3.4,4.2,-0.45,0.45,1.72,1.9" --plate "TN 38 BK 4471" --plate-z "0.78,0.95" \
  --rear-board "1.87,1.25,0.22,HORN OK PLEASE"

c --src art/heavy_ai/bus_town_ai.glb --out $V/fleet_bus.glb --nose -X --length 10.5 --height 3.2 \
  --fill "4.6,5.4,-0.15,0.2,1.15,1.33" --plate "TN 38 N 2214" --plate-z "0.54,1.1" \
  --board "2.59,1.5,0.24,1C  GANDHIPURAM"

c --src art/heavy_ai/bus_private_ai.glb --out $V/fleet_bus_private.glb --nose -Y --length 11.0 --height 3.3 \
  --fill "4.9,5.7,-0.18,0.22,0.95,1.13;-5.8,-4.6,-0.6,0.6,2.08,2.52,90;-5.8,-4.6,-0.16,0.16,1.5,1.75" \
  --plate "TN 37 C 5560" --plate-z "0.46,0.9" --board "2.72,1.6,0.22,GANDHIPURAM - SOMANUR" \
  --rear-name "2.3,1.6,0.46,SRI KAVERI TRAVELS"

c --src art/heavy_ai/minitruck_ai.glb --out $V/fleet_minitruck.glb --nose -Y --length 3.8 --height 1.9 \
  --fill "1.5,2.1,-0.06,0.07,0.93,0.985" --plate "TN 66 AL 3092" --plate-z "0.49,0.54" \
  --lamp-z "0.63,0.72" --lamp-y 0.52

c --src art/heavy_ai/tanker_ai.glb --out $V/fleet_tanker.glb --nose -X --length 7.8 --height 3.3 \
  --fill "3.3,4.1,-0.98,-0.78,0.96,1.08" --plate "TN 38 W 6120" --plate-z "1.0,0.89" --lamp-z "0.56,1.0" \
  --rear-name "2.35,1.4,0.34,DRINKING WATER"

# the 108 (hospital.gd): faces -Y as tools/ambulance.py's did; its roof beacons wear "Light blue" / "Light red"
c --src art/heavy_ai/ambulance_ai.glb --out $V/ambulance.glb --nose -Y --length 5.6 --height 2.75 \
  --fill "2.2,3.0,-0.16,0.16,0.8,0.98,30;-3.0,-2.3,-0.08,0.06,1.39,1.5" --plate "TN 38 G 1080" --plate-z "0.41,0.59" \
  --lamp-z "1.0,1.2" --lamp-y 0.85 --beacons "2.65,0.42" --face -Y
