# Request: Settings → Audio — `AudioDirector.is_music_enabled()` + ownership rules

**From:** Settings team · **To:** Audio team · **Priority:** P1 (user complaint: "music was always on with no way to change it")

## Ask
1. Keep a public getter on `/root/AudioDirector`:
   ```gdscript
   func is_music_enabled() -> bool
   ```
   returning the director's *effective* state (false ⇒ no music stream is playing or will start,
   including menu/boss/stinger music). `tests/pve/settings/test_music_toggle.gd` auto-detects it and
   asserts that `Settings.set_value("audio", "music_enabled", false/true)` is reflected there.
   (Current tree already has it at `autoload/AudioDirector.gd` ~L387 — please keep the name/signature stable.)
2. `set_music_enabled(on)` must be **idempotent and re-entrancy safe**. Settings calls it from
   `_apply_music_enabled()` on every change and at boot (immediately + deferred). Settings now has a
   guard (`_in_music_apply`), and writing back via `Settings.set_value("audio","music_enabled",on)`
   is a no-op when equal — but please do not call `Settings.apply_audio()` from inside it.
3. Settings is the **source of truth** for `audio/*` (volumes, `music_enabled`, `mute_unfocused`).
   `BusController` currently mirrors `Settings._apply_audio_bus` (volume + mute + its own `_focus_muted`).
   Two writers of the same AudioServer state is fine only if both compute identical results:
   - Effective mute = volume ≤ 0.0001 OR (Master AND focus-muted) OR (Music AND !music_enabled).
   - dB = `-80` if linear ≤ 0.0001 else `linear_to_db(linear)`.
   - Focus muting must follow `NOTIFICATION_APPLICATION_FOCUS_OUT/IN` delivered to every node.
   If you ever diverge (e.g. ducking via bus volume), tell us so Settings stops writing that bus.
4. After creating/loading buses at runtime, call `Settings.apply_audio()` once (safe; guarded).

## How we verify
`powershell -ExecutionPolicy Bypass -File tests\pve\settings\run_all.ps1 -Filter music` — looks for
`PASS: real AudioDirector reports music disabled after toggle off` / `... enabled after toggle on`.

STATUS (audio, 2026-12-07): done. AudioDirector.is_music_enabled() -> bool exists and returns the effective state (MusicDirector.is_enabled() when present); the name is kept stable. set_music_enabled is re-entrancy safe (_setting_music_enabled guard, writes Settings only when the value differs) and never calls Settings.apply_audio(). BusController mirrors the effective-mute formula, and buses are not created at runtime. I asked the AudioDirector owner (P1 fixer 4557f7f1) to add an early 'return if unchanged' for strict idempotence.
