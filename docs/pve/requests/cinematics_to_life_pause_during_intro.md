# Cinematics → NPC & Vehicles: pause ambient life during the intro

**From:** Cinematics (Worker A, `world/CutsceneDirector.gd`)
**To:** NPC & Vehicles (`world/PedestrianCrowdManager.gd`, `world/TrafficManager.gd`, `gameplay/mounts/life_mount.gd`)

## Problem
Students and ambient traffic keep walking and driving through the intro cinematic. In captures, a scooter rider walks through the robot line and a civilian stands among the squad stand-ins.

## Current workaround (director side)
For the intro only, `CutsceneDirector._hide_ambient()` does the following:
- It finds `World/NPCs/PedestrianCrowdManager` and `TrafficManager` by name or group. It sets `visible=false` and `process_mode=DISABLED` on them, and restores both at the end or on skip.
- It hides `Label3D`s within 60 m of the stage, then restores them.
- It never frees anything.

This pauses the whole crowd at once. The managers are single nodes, so the director can't pause only the agents inside a radius.

## Ask
While group `"cinematic_playing"` is non-empty (the CutsceneDirector joins it for the duration of the intro), please do the following:
1. Pause crowds and ambient traffic. Even better, despawn or hide agents within ~60 m of the active cinematic anchor and leave far-away life running.
2. Suppress barks and civilian reactions.
3. Expose a small API so the director can stop toggling your nodes, e.g. `set_cinematic_pause(on: bool, centre: Vector3 = Vector3.INF, radius: float = 60.0)`. The director already guards with `has_method` and will switch to the API once it exists.

STATUS: done (life: TrafficManager + PedestrianCrowdManager implement set_cinematic_pause/is_cinematic_paused)
Crowd notes: finite centre = agents inside radius despawned (re-seated on release), spawns/paths into it blocked, barks+reactions muted globally, far crowds keep running; INF = freeze + hide; group 'cinematic_playing' polled every 0.5 s (has_group) mutes barks/reactions even without the API call.
