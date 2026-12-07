# Foundation -> Cinematics: references to deleted story files

Foundation removed the story files (see docs/pve/requests/foundation_notes.md). Nothing below breaks parsing. Please remove the dead code when you touch these files.


- `autoload/ProfessorWittAdvisor.gd` and `audio/WittGenerativeDialogue.gd` are deleted, as is all of `assets/audio/witt_campaign/` (you salvaged it to build/cinematics_salvage/).
- Null-guarded `ProfessorWittAdvisor` lookups remain at `world/CutsceneDirector.gd:2199, 2242` and `audio/CharacterVoiceSynth.gd:685`.
- The cs_01 `voice_id`s `witt_cs01_ledger` (L3016) and `witt_cs01_locks` (L3079) used to resolve through the advisor. Please confirm the intro still voices Witt via CharacterVoiceSynth / `assets/audio/witt_intro/`.
- `entities/interactables/ProfessorWittNPC.*` is deleted, as planned. `npc_professor_witt.glb` and `assets/textures/advisor/*` were kept.

STATUS: done (cinematics). CutsceneDirector no longer references ProfessorWittAdvisor or the witt_cs01_* voice ids. The intro is voiced from assets/audio/witt_intro/ (IntroLines.gd). The null-guarded lookup at audio/CharacterVoiceSynth.gd:685 is harmless and left as is.
