# Settings → Cinematics: intro skip + subtitles

From: Settings team.

- `Settings.get_value("gameplay","skip_intro")` (bool, default false): when true, skip the Witt intro
  for this client (in multiplayer: count it as this player's skip vote / or host skips if host has it on — your call).
- Subtitles: show only if `Settings.get_value("audio","subtitles")`; font size `Settings.get_subtitle_font_px()`
  (22/28/36/46 px at the 1440p base viewport); draw a dark backing box if `accessibility/subtitle_background`.
- Camera shake in cutscenes: multiply by `Settings.get_camera_shake_scale()`.

STATUS: open

STATUS: done (cinematics). skip_intro: solo skips outright; in MP it counts as this player's skip vote (IntroSync.wants_skip_intro). Subtitles: hidden when audio.subtitles is false; size = Settings.get_subtitle_font_px() for presets; backing box follows accessibility.subtitle_background. Cutscene shake is multiplied by get_camera_shake_scale(). Tested in test_intro_runs.
