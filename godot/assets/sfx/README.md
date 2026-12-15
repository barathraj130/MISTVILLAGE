# Sound effects (scripts/audio/sfx.gd)
A sound is a file or a folder of takes here: `door_open.ogg`, or `door_open/1.ogg, 2.ogg…` (one picked each time,
slightly higher or lower). Scripts play it by name: `Sfx.play(self, "door_open", global_position)`.
A name with no file is silent, so a script can call a sound before its recording exists.
Only free sounds allowed in a sold game (CC0 or similar), each source written in SOURCES.md beside them.
