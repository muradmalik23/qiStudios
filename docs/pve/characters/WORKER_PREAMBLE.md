# Characters team: common worker preamble (read fully)

You are a sub-worker of the CHARACTER ART team for BOILER DOWN (Godot 4.6.3 GDScript PvE LAN co-op shooter on the
real Purdue campus). Repo: `C:\Users\Murad\Documents\Projects\qiStudios`, branch `pve-lan`. Never commit, push or
switch branches. Other teams are editing the tree right now: never revert or edit files you don't own.

Read first: `docs/pve/TEAM_BRIEF_COMMON.md`, `docs/pve/characters/CONTRACT.md` (the binding interface + who owns
what), and the parts of `docs/pve/ARCHITECTURE.md` relevant to you.

Hard rules:
- **Atomic .gd edits (MANDATORY):** write into a temp copy (e.g. `build/tmp_characters/<name>.gd`), run
  `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . --check-only -s <temp>`
  and get a clean result, then overwrite the real file in one go. Never leave a real file non-parsing.
- No new `class_name`. Use `preload`/`load` consts.
- Always `--audio-driver Dummy`. Logs to `build/logs/characters/`.
- **Import lock:** never run `--import`/`--editor` except via `powershell -ExecutionPolicy Bypass -File tools/characters/import_locked.ps1`
  (it acquires `.tools\import.lock`, imports, releases). New/changed assets under `res://` need an import before
  Godot can load them.
- **Capture lock:** any non-headless (Vulkan) run must hold `.tools\capture.lock`: create it atomically with
  `New-Item -ItemType File` (fails if it exists; then wait/retry every 20 s), delete it in a `finally`. Keep captures
  short (<= 2 min). Save PNGs under `build/captures/characters/`.
- PowerShell: commands with `<=`, `>` or nested quotes break inline. Write `.ps1` files and run them with
  `powershell -ExecutionPolicy Bypass -File`.
- Blender: `.tools\blender\blender.exe -b --factory-startup -P <script.py> -- <args>` (Blender 4.2 LTS). MPFB2 is
  available headlessly via `.tools\blender_scripts\build_remaster_humans_common.py` (`init_mpfb`, `create_mpfb_human`);
  read how `.tools\blender_scripts\build_remaster_humans_witt.py` uses it (set `BLENDER_USER_RESOURCES` to your own
  `.tools\blender_addons\mpfb\user_env_<tag>` dir so logs never collide). MakeHuman/MPFB assets under
  `.tools\cc0_cache\humans\mpfb_data` are CC0 (check `.tools\cc0_cache\humans\PACK_MANIFEST.json` per asset license;
  only use CC0 / CC-BY assets and record them). CC0 PBR textures exist under `.tools\cc0_cache\flair\cc0_materials`.
- Quality bar: AAA stylized-realistic, near-future tactical student operator, Purdue black and old gold (#CFB991,
  #000000, accent per player slot). Smooth, beveled, rounded geometry, PBR materials, no boxes. Inspect every render /
  capture yourself (read the PNG with your file viewer) and iterate until it truly looks good. Be honest; don't overclaim.
- Report back to your lead (the agent that invoked you) with `send_message`: what you built, file paths, verification
  done, capture paths, known gaps. Send an interim progress message at each major milestone too.
