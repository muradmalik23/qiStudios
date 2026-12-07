# Request: Enemies -> Combat/Player — per-frame hold-interact hook

**From:** Enemies team (Turnstile Sentry, `entities/enemies/types/TurnstileSentry.gd`)
**To:** Combat / Player (`entities/player/PlayerController.gd`)
**Status:** open. This is not blocking: the sentry already works with today's API, and this would just make hold-to-interact a first-class feature.

## Context
The Turnstile Sentry is hacked by **holding E for 4 s** on its rear BoilerKey reader (an `Area3D` named
`HackArea`, on the `INTERACT_HACK` layer, in the `interactable` group; its parent is the sentry). Today
`PlayerController.try_interact()` is press-only and calls `interact(player)` once.

## What the sentry does today (works without any change)
- `interact(player)` (host) starts a hack session for that player.
- Each host physics tick, the sentry keeps the session alive while
  `player.get_input_node().is_held(BTN_INTERACT /*8*/)` is true and the player is alive and within 4.1 m.
  If either check fails, progress decays at 1.5 s/s.
- `get_interaction_prompt()` is replication-safe because it reads `net_aux`. It returns:
  - `"Hold [E]: Hack Turnstile Sentry (BoilerKey push, 4 s)"`
  - then `"Approving BoilerKey push... NN%  (keep holding [E])"`
  - then `"Turnstile Sentry: BoilerKey approved (Ns left)"`
- Optional helpers you can use: `can_interact(actor) -> bool`, `get_hack_progress() -> float (0..1)`, `is_hacked() -> bool`.

## Ask
While the local/host player holds E and the hovered interactable has the method, please call it **every host physics frame**:

```gdscript
if target.has_method(&"interact_hold"):
    target.call(&"interact_hold", self, delta)   # host only
```

`RestStopInteractable` already exposes the same `interact_hold(actor, delta)` hook ("Combat may switch").
Once Combat calls it, the sentry treats each call as a hold heartbeat with a 0.25 s timeout, so the input-polling
fallback is no longer needed. Nothing else changes.

Nice to have: if the HUD has a radial or progress widget for hold-interacts, read `get_hack_progress()`. Because it is
host state, clients would need `net_aux & 0x7F` (hack %). The prompt text already includes the percentage.

STATUS: done (combat r4: host _server_tick calls _server_interact_hold(delta) every physics frame. While the player is ALIVE, not seated, not carrying a prop and BTN_INTERACT is held, it resolves the same crosshair-ray interactable as try_interact. If that target has_method(&"interact_hold"), it calls target.interact_hold(self, delta). Revive takes priority: nothing is fed while reviving_peer != 0, which _server_revive_scan sets just before whenever a downed teammate is in range. The press-only interact(player) is unchanged.)
