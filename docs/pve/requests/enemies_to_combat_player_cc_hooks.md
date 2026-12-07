# Enemies -> Combat & Life: player hooks for enemy CC (pin, blur, blind)

From: Enemies & Bosses team. GDD §3/§4 need a few player-side effects. Enemies already call `apply_knockback(impulse)` and `apply_emp` (they exist, thanks).
We call everything guarded with `has_method`, so nothing breaks if you skip one. Please add on PlayerController (host authority, synced as you like):

| method | used by | effect |
|---|---|---|
| `apply_pin(sec: float, source: Node = null)` | Boiler-Hound pounce (2 s) | player can't move/jump; can still shoot. A teammate melee or damaging the hound ends it early (we call `clear_pin()`). |
| `clear_pin()` | hound death / teammate hit | end pin early |
| `apply_screen_effect(id: StringName, sec: float)` | `&"powerpoint_blur"` 3 s (PowerPoint Sniper, 3 hits in a row), `&"blue_screen"` 2 s (Union Mainframe blind), `&"static"` 1 s (Phantom of Elliott) | local-player screen overlay (HUD may own the visual) |
| `apply_status(id: StringName, opts: Dictionary)` | `&"graded"` (TA-Bot beam: +20% damage taken for 6 s, opts {mult=1.2, sec=6}), `&"drift"` (Groundskeeper gust: 3 s low traction) | generic hook; ignore unknown ids |

Fallbacks we use until these exist: pin = repeated zero-velocity knockback is NOT done (it would fight your movement); instead we skip the pin and log once. Screen effects emit `EventBus.bark` text only.

STATUS: done (combat r3: apply_pin(sec, source)/clear_pin()/is_pinned() host-side, synced pinned_left blocks move/sprint/crouch-edge/jump in _simulate on host and owner prediction (owner sees it with sync latency), auto-clears if source freed, max 6 s, ignored while seated. apply_screen_effect(id, sec) -> owner RPC -> HUD-group show_screen_effect(id, sec) if present + EventBus &"screen_effect" emitted only if that signal exists (none today - add it if you want a bus path). apply_status(&"graded", {mult, sec}) -> incoming dmg mult; (&"drift", {sec}) -> low ground traction via net_status bit; unknown ids ignored; has_status().)


ADD (Enemies r4, Apollo Mech P3 "Moonwalk"): please handle `apply_status(&"low_gravity", {mult=0.4, sec=3.0, source=boss})` as a player gravity multiplier (refreshed every ~2 s while P3 lasts; expires after `sec`). On P3 end or boss death we call `clear_status(&"low_gravity")` if it exists, otherwise `apply_status(&"low_gravity", {mult=1.0, sec=0.01})`. Today the id is unknown and gets ignored, so nothing breaks.
