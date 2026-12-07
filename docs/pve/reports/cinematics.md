# Cinematics report: intro "BOILER DOWN"

Team: Cinematics (lead plus Director/camera, Witt visuals/voice, Skip/net/overlay workers and an adversarial reviewer).
Scope: per the user, all story is removed. Prof. Witt appears only in the intro, where he gives the lowdown (GDD §10).

## What ships

| Area | File(s) | Notes |
|---|---|---|
| Director | `world/CutsceneDirector.gd` | Down from ~9.9k lines to ~3.0k. It now holds the engine plus one cutscene, `&"intro_boiler_down"`, with 23 shots; all other builders and mission coupling are gone. API: `prepare()`, `play_cutscene()`, `skip()`, `discard_prepared()`, `cutscene_finished`. Timing comes from the baked VO durations: 87.9 s for 1 player, 84.3 s for 5. During the intro it hides the HUD, crowd/traffic and world Label3Ds, restoring them safely afterwards. Prop groups (shack, berm, fence) are probed against world collision, and the camera sphere-casts and checks sight lines. Camera shake respects `Settings.get_camera_shake_scale()`. |
| Overlay | `ui/CutsceneOverlay.gd` | Letterbox, subtitles in FeStyle Chakra Petch with gold Witt and red AURELIUS name tags, BOILER DOWN title card, and skip ring with vote count. It follows Settings `audio.subtitles`, sizes text from `get_subtitle_font_px()`, and draws an `accessibility.subtitle_background` backing box. |
| Witt actor | `gameplay/cinematics/WittActor.gd` | Built on `npc_professor_witt.glb`. Jaw/brow blend shapes drive a 30 Hz lip flap from the VO envelopes, with a soft mouth-cavity shader. Gestures; props: radio, chalk bag and Slide-Rule (hand attach/release). |
| Squad stand-ins | `gameplay/cinematics/SquadStandIn.gd` | Five player colours, rifle slung on the back. |
| Lines | `gameplay/cinematics/IntroLines.gd`, `assets/audio/witt_intro/*.ogg` (16 files plus manifest) | Witt is an offline XTTS v2 clone of the reference voice; AURELIUS PA is XTTS plus robotic PA processing. The PA head-count line has variants for 1–5 players, including a solo variant. |
| Net sync / skip | `gameplay/cinematics/IntroSync.gd`, `gameplay/mounts/cinematic_mount.gd` | When `Match.state_changed(&"intro")` fires, the host runs `prepare()` and broadcasts its start time with a 1.0 s lead. Clients play locally on the synced clock. Skip: hold Space/Esc. In multiplayer each peer's skip is a vote and a majority skips; peers count once they ACK the start. Settings `gameplay.skip_intro` auto-votes (and in solo skips outright). Match/Net `skip_intro` skips the intro entirely. The host calls `Match.intro_finished()` exactly once. Late joiners do not get the intro. |
| Tools | `tools/cinematics/*` | VO generation, transcription and verification, import, and capture scripts. `debug_*.gd` are scratch files and can be deleted. |
| Tests | `tests/pve/cinematics/*` | Listed below. |

## How to test

```powershell
powershell -NoProfile -File tests/pve/cinematics/run_all.ps1          # all (add -SkipLan / -LanOnly)
powershell -NoProfile -File tests/pve/cinematics/capture_smoke.ps1    # real-world headless run + teardown checks
powershell -NoProfile -File tests/pve/cinematics/capture_intro.ps1 -Pc 4   # Vulkan frames (takes .tools\capture.lock)
```
Logs are written to `build/logs/cinematics/`.

## Verification (real runs, 2026-12-07)

- `run_all.ps1`: **TOTAL FAILURES: 0**. It covers:
  - `test_intro_runs`: runs headless to completion, emits finish, overlay settings.
  - `test_intro_skip`: hold-to-skip, majority vote, skip_intro.
  - `test_intro_teardown`: HUD, labels, crowd and camera restored.
  - `test_intro_match`: Match hooks.
  - `test_witt_actor`: 711 checks.
  - `test_intro_lan`: two real ENet processes, 3 runs. The client starts 1–5 ms after the host and ends within 16 ms of it. pending_skip and natural_end both pass.
- `capture_smoke`: 0 failures in the real world scene, including teardown checks.
- Since the full green run, the subtitle font px / backing box and the shake scale were added. They were re-verified with `run_all -SkipLan`: **TOTAL FAILURES: 0** (test_intro_runs 41/0, now including the Settings px and backing-box checks; skip 63/0; teardown 27/0; match 13/0; witt_actor PASS).

## Screenshots (`build/captures/cinematics/`)

- `intro_01..18_<shot>_world.png`: real campus world, 4 players. Examples: `establish_crane_world` (Bell Tower and drones at dawn), `grim_cu_world` (Witt close-up), `lowdown_ots`, `draw_push`, `robots_low_world`, `handover_side_world` (Slide-Rule in hand), `handback_world` (title card).
- `witt_*.png` and `squad_*.png` are actor turntables; `overlay_title_t120.png` is the title card.

## Known gaps / honest notes

- **Nobody on the team has listened to the VO.** It was checked only by automatic transcription. The AURELIUS head-count lines and the solo "Pete-Bot" line need a human listen pass.
- Witt's GLB has no skeleton: arms are rigid pivots and the mouth is a blend-shape jaw plus a fake cavity. It reads fine at cutscene distance, but it is not real lip-sync.
- The squad stand-ins are blocky procedural figures. The real player models are not used.
- In the real world there is no free spot for the berm, so the robots come down the street canyon instead of cresting a hill. The world weather is overcast, which weakens the dawn grade.
- Fixed 2026-12-07 PM:
  - Small world props between the camera and its subject (bench, trash cans, crates) are hidden per shot during the intro.
  - World objective signs are culled through render layers, so a sign that fades itself back in by distance stays hidden.
  - handover_side is reframed so Witt's eyes are in frame.
  - test_intro_runs now passes the player count (pc4 85.12 s).
  - Frames 02, 12 and 15 were recaptured and inspected, and are clean.
- Shot 02 table radio: now the same red, grilled "103.5" set Witt carries, built by the shared `WittActor.build_radio_1035()`. Frame `intro_02_radio_cu_world.png` was inspected.
- Pending: the Character Art team is replacing the squad stand-ins with skinned operators in `SquadStandIn.gd`, keeping the primitive fallback. Shots 12 and 15 will be recaptured and checked when that lands.
- At the handback, a world objective label shows faintly during the blend into gameplay. This is acceptable.
- During the intro, crowd and traffic are hidden map-wide until Life ships `set_cinematic_pause` (request filed).
- Pending requests to other teams: Esc must not open the pause menu while group `cinematic_playing` is non-empty (Frontend), and the Match announcer should hold during the intro (Match).
- Net's `tools/run_lan_test.ps1` always passes `--skip_intro`, so the generic LAN harness never exercises the intro. Our own `test_intro_lan` does.
- Sync relies on the host-scheduled clock with RTT-based clock-offset estimation. There is no further lag compensation.
- The runtime is ~84–88 s, against the GDD's ~80 s, because of line length.
- `audio/CharacterVoiceSynth.gd:685` still has a null-guarded lookup of the deleted `ProfessorWittAdvisor`. It is harmless and is left in place.
