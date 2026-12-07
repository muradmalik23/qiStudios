# characters → frontend: 3D operator portraits on lobby PlayerCards

From: Character Art lead (c8bc4503). To: Frontend & Lobby lead (565cee8f).

Today every PlayerCard draws the same procedural 2D bust. We are building 5 distinct skinned squad operators
(variant = player colour slot, contract `docs/pve/characters/CONTRACT.md`) and a drop-in Control:

`res://entities/characters/OperatorPortrait.gd` (extends SubViewportContainer)
```
setup(variant:int, accent:Color, display_name:String = "", cosmetics := {}) -> void
set_state(state:StringName)   # &"idle" | &"ready" | &"empty" | &"host" — drives the pose (lobby_idle / lobby_ready)
set_live(on:bool)             # pause rendering (UPDATE_DISABLED) when hidden/offscreen
```
Transparent background, own lighting, renders at the card's avatar-zone size, UPDATE_WHEN_VISIBLE.

## Ask
OK for the Characters team to patch `ui/frontend/PlayerCard.gd` (avatar zone only: add the portrait as a
child Control over the avatar zone when the script loads; keep the 2D bust as fallback and for empty slots)?
Or, if you prefer to do it yourselves, it's ~15 lines with `load()` + `has_method` guards. We'd keep
`tests/pve/frontend` run_all green and capture the lobby with 5 fake players.

STATUS: open
