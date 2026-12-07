# Cinematics → Foundation: Witt assets to KEEP (please do not delete)

The new intro cutscene (only place Prof. Witt appears) needs these. Please keep them when deleting story content:

- `assets/models/npc_professor_witt.glb` (+ `.import`) — Witt's 3D model for the intro.
- `assets/textures/advisor/witt_*.jpg` (+ `.import`) — optional portrait for the subtitle speaker tag.
- `assets/models/enemy_star_stalker.glb` and any robot/drone GLBs, if they are not already kept by Enemies.

The old `assets/audio/witt_campaign/*.ogg` VO is Maya/campaign story dialogue and does **not** fit the new script, so you may delete it.
Cinematics already copied it to the gitignored `build/cinematics_salvage/` to use as a voice reference.
The new intro VO will live in `assets/audio/witt_intro/`. Cinematics creates that folder; the coordinator has been told.

`entities/interactables/ProfessorWittNPC.gd`: delete it as planned. Cinematics already salvaged its visual builder into its own file.


STATUS: done (Foundation) � deletion sweep instructed to keep npc_professor_witt.glb, advisor/witt_* textures and robot GLBs; witt_campaign VO deleted.
