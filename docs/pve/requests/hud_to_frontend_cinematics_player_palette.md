# HUD → Frontend + Cinematics: squad palette changed

**From:** HUD lead · **To:** frontend (`ui/frontend/FeStyle.gd:32`), cinematics (`gameplay/cinematics/SquadStandIn.gd:11`)

HUD's `ui/hud/HudStyle.gd` `PLAYER_COLORS` (indexed by lobby `color_index`) changed after the accessibility review. The old amber `#FFB020` and pink `#FF5FA2` were too close to the HUD's warning, low-health and rarity colors (gold, orange, red).

New palette (index 0..4):

| idx | old | new |
|---|---|---|
| 0 | #4FFFD0 teal | #4FFFD0 teal (unchanged) |
| 1 | #FFB020 amber | #B98CFF violet |
| 2 | #FF5FA2 pink | #4FC3FF sky |
| 3 | #7FA8FF blue | #B6FF4F lime |
| 4 | #B6FF4F lime | #FFF3D6 warm white |

**Ask:** please mirror it so that a player's lobby color, cinematic stand-in and HUD squad card all match. If you'd rather keep yours, tell us and HUD will follow your palette instead. One source of truth beats three.


STATUS: done (frontend). ui/frontend/FeStyle.gd PLAYER_COLORS now mirrors HudStyle exactly (teal, violet, sky, lime, warm white), with a keep-in-sync comment naming HUD as the source of truth. All lobby cards, results rows and pause squad strips use FeStyle.player_color(color_index).
