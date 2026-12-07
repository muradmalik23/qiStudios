# Common brief for every BOILER DOWN team lead

You are a **team lead** on a large parallel effort turning `C:\Users\Murad\Documents\Projects\qiStudios` (Godot 4.6, branch `pve-lan`) into **BOILER DOWN**: a PvE-only LAN co-op shooter for 1–5 players who take back the WHOLE present-day Purdue campus (every residence hall included) from evil robots. It has cyberpunk landmark bosses, dining-hall rest stops with witty weapon shops, and Prof. Witt appears only in the intro cutscene. Story mode, the campaign, Maya and the allies are all removed.

The user wants AAA quality, fun and witty gameplay. They have been disappointed by over-optimistic reports before. **Be honest. Verify in real runs.**

## Read first
- `docs/pve/ARCHITECTURE.md`: the binding contract covering APIs, signals, network model, mounts, **file ownership**, and rules. Follow it exactly.
- `docs/pve/GDD.md`: the design. Numbers, names and lines come from here.
- Your team-specific reference docs (listed in your brief).

## How to work
- **Staff up.** You may and should spawn your own subagents (`invoke_subagent`, type `self` for builders, `research` for read-only investigation) to parallelize inside your owned files. Give each sub-worker a disjoint file set. Tokens are not a concern; quality is. Use a fresh adversarial reviewer subagent to critique your team's work before reporting.
- **Stay in your lane.** Only write files your team owns (ARCHITECTURE §9) or new files inside your owned dirs. If you need something from another team, write the request as a markdown file in `docs/pve/requests/<from>_to_<to>_<topic>.md` and keep going with a guarded fallback (`has_method`, `get_node_or_null`).
- **Other teams are editing the same tree right now.** Expect files you don't own to change under you. Never revert them. If something outside your area breaks your tests, note it and work around it.
- **Godot runs:**
  - Binary: `.tools\godot\Godot_v4.6.3-stable_win64_console.exe`.
  - Always pass `--audio-driver Dummy`.
  - Never run `--import`/`--editor` without holding `.tools\import.lock`. Same for Vulkan captures with `.tools\capture.lock`. Create the lock atomically (`New-Item -ItemType File` fails if it exists), and delete it in a `finally`.
  - Logs go to `build/logs/<team>/` (gitignored).
- **PowerShell:** commands containing `<=`, `>`, or nested quotes break inline. Write `.ps1` scripts and run them with `powershell -File`.
- **No new `class_name`.** No commits.
- **When done**, write `docs/pve/reports/<team>.md` (what works, verified how, screenshots paths, known gaps), then reply to the coordinator with a concise summary. If blocked on a decision, message the coordinator.


## MANDATORY (coordinator, 02:12): atomic edits for every .gd file
Half-written files have repeatedly broken boot for ALL teams: Net.gd, WeaponContext.gd, Match.gd, Settings.gd, MusicDeck.gd, VoiceManager.gd, AudioSynthesizer.gd, InputBootstrap.gd.
Every worker editing any script MUST: (1) write into a temp copy, (2) run `--headless --check-only --script <temp>` or the equivalent and get a clean result, (3) only then overwrite the real file in one go. Never leave a real file in a non-parsing state, not even for a minute. Leads: forward this to every sub-worker now.

## Scratch scripts (added 2026-12-07 10:50)
- `build/` now has a `.gdignore`: Godot will not scan or register class_names there. Put ALL scratch/temp copies of scripts under `build/` (or outside res://). NEVER leave temp copies of class_name scripts anywhere else in res:// (they hijack the global class cache).

