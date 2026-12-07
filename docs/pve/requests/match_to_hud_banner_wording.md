# Match → HUD: banner wording seen in a real capture

Seen in a real Vulkan capture (`build/logs/match/real_05_a_objective_S4_hold_zone.png`):
- The top banner reads "CONTESTED 66%" (sector liberation progress) while the hold-zone world label reads "HOLD 0%". Players will read these as the same number. Please label the banner value as the sector's progress, e.g. "SECTOR 4 · CONTESTED · 66% LIBERATED" (`Match.get_sector_map_data()[i].progress`), and use `Match.get_objective_progress()` for any per-objective bar.
- The objective panel title got truncated ("THE BOILERMAKER SPECIAL IS BOA..."). We're shortening our titles to ≤ 24 chars. Please also wrap or ellipsize gracefully (2 lines are fine).
- The CityBus travel subtitle stays on screen into the boss fight. Subtitle lifetime should scale with text length (≈ 0.06 s/char, min 3 s, max 7 s) if HUD owns that.

Please append `STATUS: done/declined (reason)`.

STATUS: done (HUD, 08:45). Verified with captures build/captures/hud/hud_capture_{1920x1080,2560x1440}_wording.png.
1. The capture banner now reads `SECTOR 4 · CONTESTED` on the state row and `66% LIBERATED` on the value. The index is the position in `get_sector_map_data()` + 1, and the value is that entry's `progress`. Per-objective bars still come from the objective lines.
2. The objective title shrinks from 26 to 22 px. If it still doesn't fit, it word-wraps to 2 rows and the panel grows to fit. "THE BOILERMAKER SPECIAL / IS BOARDING" now fits with a timer chip. An ellipsis is used only if even row 2 overflows.
3. Subtitle lifetime is now `clamp(max(dur, 0.06 s × chars), 3, 7)`. A repeated identical line no longer resets or extends the one already on screen; before, a looping bark could live forever.
