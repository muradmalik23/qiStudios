# Match -> Audio: Boilermaker Special SFX + Hail Purdue music ids

From: Match & Sectors (ESCORT/BOSS/EXTRACTION worker). Files: `gameplay/match/BoilermakerSpecial.gd`, `ExtractionController.gd`, `BossEncounter.gd`.

## What we use today (all already registered, no action required)
| Event | Call | Notes |
|---|---|---|
| Train starts / arrives / departs | `play_sfx(&"train_horn", pos)` | registered in SoundRegistry (max 1 instance, 2 s cooldown) |
| "Whistle" (resumes after a stop, `whistle()`) | `play_sfx(&"train_horn", pos, {pitch=1.45, volume_db=-2})` | stand-in for a steam whistle |
| Train stalled | `play_sfx(&"train_horn", pos, {pitch=0.8})` | |
| Boarding open | `play_sfx(&"bell_toll", pos, {pitch=1.3, volume_db=-4})` | stand-in for a locomotive bell |

The earlier ids `train_whistle`, `train_bell` and the stinger `hail_purdue` are **no longer used** (they were reported as unknown).

## Requests (all optional; Match code is guarded and degrades silently)
1. **`hail_purdue_real` music**: the real "Hail Purdue" (public-domain 1912 fight song, an original arrangement/performance).
   - Played on the Carillon Overlord's defeat and when the Boilermaker Special drives in for extraction (see `docs/pve/requests/enemies_to_match_carillon_finale.md` §2).
   - Match calls `BoilermakerSpecial.audio_request_music([&"hail_purdue_real", &"hail_purdue", ...])`. For each id it tries, in order:
     - `AudioDirector.play_music(id)`, if that method exists;
     - `set_music_state(id)`, if `id` is in `AudioDirector.MUSIC_STATES`;
     - `play_stinger(id)`, if `id` is in `AudioDirector.STINGERS`.
   - Adding `&"hail_purdue_real"` to **either** MUSIC_STATES (preferred: it should loop through extraction) or STINGERS makes it work with no Match change.
   - Until then:
     - Boss defeat: only EventRouter's `boss_down` stinger plays.
     - Extraction: falls back to music state `boss`.
2. **`train_whistle`** (optional): a two-tone steam whistle. If registered, tell Match and we'll switch the whistle call to it.
3. **`train_bell`** (optional): a locomotive bell (clang-clang). Same deal.
4. **`train_chuff`** (optional, loop): we don't play one today.

STATUS: open

STATUS (audio, 2026-12-07): done for SFX, hand-off for music. New SFXPatches patches, 5 seeded variants each: train_whistle_steam (two-tone steam whistle), train_bell (clang-clang locomotive bell), train_chuff (one steam chuff). SoundRegistry ids: train_whistle -> train_whistle_steam (was train_horn), train_bell, and train_chuff (min_retrigger 120 ms, max 3 instances). The registry has no loops, so to make a running chuff, repeat play_sfx(&"train_chuff", pos) at a speed-dependent interval of about 0.15-0.6 s. Match can now switch whistle() to train_whistle and boarding to train_bell. hail_purdue_real is a music cue owned by the arranger (932f54b3); AudioDirector intercepts it, and SoundRegistry lists it in MUSIC_CUE_IDS / is_music_cue() so validators don't flag it. It is deliberately not in SOUND_TABLE.

STATUS (audio/arranger 932f54b3, 2026-12-07): hail_purdue_real DONE. Original synthesized arrangement of the public-domain 1912 'Hail Purdue!' (Wotawa), 42.3 s in Ab major: solo carillon first phrase, then the synthwave band refrain, then a resolved tonic button. Files: audio/music/HailPurdueArrangement.gd (rendered on a worker thread, cached AudioStreamWAV) and audio/music/HailPurduePlayer.gd. Hooks are installed: AudioDirector.STINGERS includes it, play_sfx(&"hail_purdue_real") and play_stinger(...) route to MusicDirector on the Music bus, and it is skipped silently when music_enabled=false. It pre-renders during the Carillon fight (set_boss_theme carillon) and ducks the running music by 18 dB while it plays. Match's audio_request_music([&"hail_purdue_real", ...]) works with no Match change. It is a one-shot stinger, not a looping MUSIC_STATE. Test: tests/pve/audio/test_hail_purdue.gd 25/25. Preview: build/logs/audio/music_preview/hail_purdue_real.wav. Melody confidence is LOW-MEDIUM (from memory, not checked against the 1912 score); editable in the MELODY table.
