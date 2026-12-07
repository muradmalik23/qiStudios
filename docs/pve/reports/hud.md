# HUD team report: BOILER DOWN PvE HUD

**Owner:** HUD lead, with 4 builder sub-workers (Vitals & Ammo, Squad & Feed, Map & Objectives, Feedback FX) and 1 adversarial visual reviewer.
**Goal (user):** "steal a good GUI" so health, ammo etc. are easier to see. Delivered as an **original** procedural HUD with a Valorant/Apex-inspired *layout* and none of their art. Everything is drawn in code; the only imported asset is the Chakra Petch font (OFL, `ui/hud/fonts/OFL.txt`).

## What exists

| Area | File(s) | Notes |
|---|---|---|
| Root | `ui/hud/PveHUD.tscn`, `ui/hud/PveHUD.gd` | CanvasLayer 20, group `hud`. Polls synced vars plus EventBus. One broken widget script is skipped (`can_instantiate()` guard), so it can't take the HUD down. |
| Style | `ui/hud/HudStyle.gd` | Palette, tier colors, colorblind routing `sem()`, high-contrast, chamfer panels, tracked labels, keycaps, rings, sweeps, fork-knife / marker glyphs, `key_label_for_action` (InputMap labels). |
| Mount | `gameplay/mounts/hud_mount.gd` | Called by `world/PurdueOneToOneWorld.gd`. Also mounts `ui/frontend/MatchOverlay.tscn` (Frontend's pause/results) as a sibling. |
| Widgets | `ui/hud/widgets/*.gd` (base `HudWidget.gd`) | VitalsCard, AmmoPanel, AbilityBar, BucksCounter, SquadCards, KillFeed, Toasts, AnnouncerBanner (announcer + subtitles), Minimap, ObjectiveTracker, Compass, BossBar, SectorCaptureBar, Crosshair (delegates to Settings' CrosshairRenderer), HitMarker, DamageNumbers, DamageArcs, Vignette, DownedOverlay, SpectateOverlay, InteractPrompt |
| Harness | `tests/pve/hud/HudPreview.tscn/.gd`, `capture.ps1` | Fake-data scenarios: combat, lowhp, downed, spectate, boss, capture, reviving, calm, heavy, energy, unarmed |
| Tests | `tests/pve/hud/test_hud_smoke.gd`, `realmatch_shot.ps1` | Smoke test checks that every widget mounts and the APIs don't crash. The real-match script takes a windowed screenshot of a live solo match. |

Layout at the 2560Ã—1440 design canvas (1080p = automatic 0.75Ã—, `hud_scale` 0.75â€“1.5 on top):
- **Left side:** minimap top-left with objective tracker under it; squad cards above a big vitals card bottom-left (HP 64â€“88 px numerals, segmented tier-colored shield).
- **Top-center:** compass, boss bar, capture bar.
- **Right side:** bucks top-right with the kill feed under it; toasts mid-right; ammo bottom-right (mag numerals in the 80s px, reserve, weapon name, rarity chip, fire mode, slot strip).
- **Center:** gadgets bottom-center with cooldown sweeps; prompts and the downed/spectate overlays.

## Published API
Any script can reach the HUD with `var hud = get_tree().get_first_node_in_group("hud")`. Everything below is guarded, so if the HUD is absent nothing happens.
- `hud.show_prompt(text: String, action: StringName = &"interact", hold_progress := -1.0, timeout := 0.0)` puts up a prompt. The keycap comes from InputMap, and `hold_progress` 0..1 draws the hold ring. `hud.hide_prompt()` removes it.
  - `EventBus.interaction_prompt_changed` is also honoured (Combat's revive prompts use it).
- `hud.toast(text, kind)` (kind: info|good|warn|bad|loot|bucks; send mixed case; max 3 shown), `hud.announce(text, speaker, dur)`, `hud.subtitle(speaker, text, dur)`
- `hud.hit_marker(kind)`, `hud.damage_number(world_pos, amount, crit, shield)`, `hud.damage_from(world_pos)`, `hud.bucks_gain(n, reason)`, `hud.kill_feed_push({...})`
- `hud.bind_player(node)` (normally called automatically via `EventBus.local_player_ready`), `hud.set_state(partial)` + `preview_mode` (harness)
- `hud.set_hud_hidden(bool)` / `is_hud_hidden()`: 120 ms fade, used by the Frontend pause menu.
- Debug flags (user args): `--hud_probe` prints a `HUD_PROBE â€¦` line every 5 s and `HUD_BOUND` on bind. `--hud_shot=<abs png> --hud_shot_at=<s>` saves a viewport screenshot.

Settings come from `/root/Settings.get_value()` and update live on `EventBus.settings_changed`:
- gameplay: `hud_scale`, `crosshair`, `damage_numbers`, `hit_markers`
- accessibility: `colorblind`, `high_contrast_hud`, `reduce_shake`, `subtitle_size`
- audio: `subtitles`

The HUD consumes no input, so modal_ui gating doesn't apply to it.

## How it was verified (actual runs, 2026-12-07)
1. **Smoke test:** `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/hud/test_hud_smoke.gd` â†’ `RESULT: PASS (0 failures)` after the final edits.
2. **Harness captures**, 11 scenarios Ã— 1920Ã—1080 and 2560Ã—1440, all 22 produced: `build/captures/hud/hud_<scenario>_<res>_lead2.png`. Accessibility pass (deutan + high contrast + hud_scale 0.8): `hud_{combat,downed}_1920x1080_a11y.png`. I inspected them by eye, and an adversarial reviewer produced a 23-item list. P0 and P1 items are all fixed: no label under 18 px at 1440p, damage numbers outlined at 40/56 px, subtitles don't collide with spectate, downed redundancy removed, player palette avoids red/orange/gold/pink, panels more opaque.
3. **Real solo match (windowed, 2560Ã—1440):** `powershell -ExecutionPolicy Bypass -File tests\pve\hud\realmatch_shot.ps1 -ShotAt 35` â†’ `build/captures/hud/hud_realmatch_solo_lead2.png`. Probe from the real game:
   `HUD_PROBE bound=true peer=1 name=Murad hp=100/100 sh=50/100 bucks=300 wpn=ZUCROW PULSE CARBINE tier=0 mag=36/216 slots=3 abil=2 obj="Liberate Union & State St" sectors=7 stops=23 markers=6`
   The screenshot shows real health/shield/ammo/slots/gadgets/minimap/compass/objective checklist/bucks over the actual campus.
4. **2-player LAN (headless):** `tools\run_lan_test.ps1 -Players 2 -Timeout 75 -Port 0 -ExtraArgs "--hud_probe"`. The HUD bound on **both** host (peer 1) and client (peer 430027850) with `squad=1` (each sees the other), weapon 36/216, 3 slots, 2 gadgets, objective "Liberate Southwest Res Halls", 7 sectors, 23 rest stops.

## Fixed after the first real-match look
- 23 red rest-stop icons cluttered the rim and compass. Now the compass shows the nearest 3 within 200 m, the minimap rim the nearest 2, and occupied stops use a muted red-grey.
- A false "CONTESTED 0%" capture bar appeared anywhere on the map. It now shows only while you stand inside the contested sector's polygon, with the sector's real name.
- Match's chat-length objective strings ("â€¦ - hold [E]: â€¦ (0.0 / 14 s) Tip: â€¦ (1/3)") are now cleaned into `LIBERATE <SECTOR>`, `SECTOR 3/7 Â· 0/3 DONE`, plus a short checklist (2-line wrap, % in its own column).
- An empty weapon showed a red "0/0 RELOAD". It now shows a neutral "UNARMED" chip, and the gadget bar hides when you have no gadgets.

## Known gaps (honest)
- **LAN runs end in an access-violation exit crash (-1073741819).** It happens on both processes, after `NET_SUMMARY` at shutdown, and also happened before this round. In this run the host quit early (~42 s, before its 75 s quit_after), which gave the client a "Host disconnected" toast. Nothing in the logs points at the HUD, but I have **not** proven it's unrelated. Foundation/Net should bisect with the HUD mount disabled.
- **Ping dots** use `Net.get_ping_ms(peer)` if it exists (requested in `hud_to_foundation_signals_legacy_hud.md`). Otherwise they are hidden.
- **Spectate/bleed:** `spectate_peer` / `bleed_max` are optional (`hud_to_combat_spectate_bleed.md`). The fallbacks work, but the bleed ring assumes 30 s if max isn't synced.
- **Live-match coverage:** downed, spectate, boss bar, hit markers, damage numbers and reload/charge were verified in the harness and smoke test only. The real-match runs covered the calm/bound state; I didn't script combat in a live match.
- **Minimap:** no building footprints yet (sector polygons, markers, teammates, rest stops only). The pile-up of off-disc objective markers seen in the real match is fixed: rim glyphs within 24 px merge into one with a count badge (harness `hud_combat_2560x1440_map4.png`). I have not re-shot the live match since. Cardinal letters and rim markers are not decluttered against each other. Key hints come from `Settings.get_action_key_text()`, falling back to InputMap and then a literal key.
- **No gamepad glyphs.** Keycaps come from keyboard InputMap events.
- **Legacy `ui/HUDController.gd` / `ui/HUD.tscn`** are still on disk. They only mount if hud_mount is absent. Deletion is waiting on Foundation's ref sweep (`hud_to_foundation_signals_legacy_hud.md`).
- **Palette sync:** the squad palette changed. Frontend (`FeStyle.gd`) and Cinematics (`SquadStandIn.gd`) were asked to mirror it (`hud_to_frontend_cinematics_player_palette.md`); until they do, lobby and HUD colors for players 2â€“5 differ.
- **Incident:** `HudStyle.gd` was accidentally deleted mid-session by a worker's helper script. A PowerShell function named `Rd` collides with the `Remove-Item` alias. I rebuilt it from transcripts plus the workers' re-appended helpers, and the smoke test passes. All HUD edits since then go temp copy â†’ `--check-only` â†’ single overwrite.

## Fonts (follow-up, Frontend QA)
- In-match HUD text is all custom-drawn through `HudStyle.font(weight)`. A runtime probe showed it was already Chakra Petch (from the HUD's own copy in ui/hud/fonts), not Godot's default.
- It is now consolidated: `HudStyle.font()` returns **FeStyle.font()** (res://ui/frontend/fonts/ChakraPetch-*.ttf, the same FontFile instances and hinting as the frontend; probe `same_as_FeStyle=true` for all weights). It falls back to ui/hud/fonts and then the default only if FeStyle is missing or broken.
- Godot's default font still shows up outside the HUD: project.godot has no gui/theme/custom, so any Label/Button without overrides in non-HUD in-match UI renders the default font. CutsceneOverlay sets base_font = ThemeDB.fallback_font explicitly (title/subtitles). ui/shop, AureliusBanner and GraphicsMenu have no font setup (judging by the code, not screenshots). MatchOverlay.DemoHud is a frontend screenshot stand-in. The legacy HUDController/MinimapSubViewport are not mounted. See requests/hud_to_frontend_project_theme_font.md.
- Re-captures: build/captures/hud/hud_<scenario>_<res>_font.png (11 scenarios x 1920x1080/2560x1440). Smoke test PASS.
- Font capture review (all 22 _font PNGs viewed): no font/overflow regressions. Fixed: (1) holstered/UNARMED state no longer highlights slot 1 as active; the four slot tiles are equal width and the UNARMED plate tucks under them (AmmoPanel._draw_slots(holstered)); (2) harness 'calm' tracker now shows the next sector instead of the just-liberated one (HudPreview only).

## Perf pass + banner wording (2026-12-07 08:45)
- CPU budget (map_to_all_cpu_budget.md):
  - Self time went from ~1.1 ms to ~0.21 ms, plus ~0.66 ms of deferred redraw. Hidden is now 0 ms (it used to be ~1.1).
  - Polling is tiered (every frame / 30 Hz / 4 Hz / 1 Hz caches). The minimap and compass are capped at 30 Hz.
  - Probe: `--hud_perf [--hud_perf_mode=hidden|off] [--hud_perf_spin]`, run with tests/pve/hud/perf_probe.ps1.
  - Open: the fps A/B (visible vs hidden) hints at render-side canvas cost.
- Match wording (match_to_hud_banner_wording.md):
  - The capture banner reads "SECTOR N · CONTESTED" with "NN% LIBERATED".
  - Objective titles wrap to 2 rows.
  - Subtitle lifetime is 0.06 s/char, clamped to 3–7 s, and repeats no longer extend it.
  - The HudPreview capture scenario now uses a worst-case long title.

## Render pass / Bell Tower HUD gap (2026-12-07 15:40)
- **Method:** tests/pve/hud/map_view_ab_probe.{ps1,gd}, a fork of the map team's perf_probe -HudAB. It interleaves HUD on/off phases, then one phase per 2D root and one per widget, and logs canvas draw calls plus a HUDDRAW redraw count per widget. Logs: build/logs/hud/perf_hudab03_1080_* (before), perf_hudab03b_* (per-widget), perf_hudab03c_* (after).
- **Finding:** the reported 71.9→99 fps gap at view 03 was mostly order bias, because the "on" phase was sampled first, during warm-up. With interleaved phases the real gap before this pass was ~1.5 ms. GPU time is identical on and off. The HUD has no world markers, raycasts or nameplates, and group lookups are cached at 1 Hz. Only Minimap and Compass redraw continuously (~25/s each).
- **Fix 1, Minimap layers:** the disc base, the map layer (grid and sectors drawn once in world px, rotated by transform, circle-clipped by a shader) and the contested-sector pulse (modulate.a at 30 Hz) are now separate CanvasItems. The map layer is re-recorded only when its signature or bounds change. Objective rings and footer accent sit on a small 30 Hz anim layer. Visually identical (build/captures/hud/minimap_cmp_render.png).
- **Fix 2, glyph batching:** outlines first, then fills, in HudStyle.draw_label, _label_strong (ObjectiveTracker/BossBar/SectorCaptureBar) and _tab_text (AmmoPanel/VitalsCard/BucksCounter). Outline and fill glyphs live on different font-cache textures, so interleaving them broke every batch.
- **Result (view 03, 1080p, 3 interleaved runs):** HUD on 10.40/11.96/11.64 ms vs off 9.85/10.33/11.23 ms, a gap of ≈0.85 ms (~8%, down from ~1.5 ms). HUD canvas draw calls went from ~590 to ~390 (−34%). This is above the 5% stretch target. The coordinator accepted it, and the whole-string glyph refactor is deferred.
- **Caveats:** shared machine, so noise is ±1–2 ms per phase. The headless draw_cost_bench.gd was not meaningful, because preview data animates every frame.
- **Captures:** build/captures/hud/hud_{combat,boss,capture,lowhp}_{1920x1080,2560x1440}_glyph.png and hud_*_render.png. I viewed boss@1440, lowhp@1080, capture@1440 and combat@1080: text, outlines and layout are correct, with no regressions. Smoke test: RESULT PASS.
