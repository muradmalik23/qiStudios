# Bark pool ids (stable API)

Owner: Audio / BARKS. Data: `data/audio/barks/*.json` (schema in `audio/AUDIO_TEAM_CONTRACT.md`). VOICE validates against this file.
Generated from the JSON; **164 pools, 1829 lines**.

## How to call
```gdscript
var ad := get_node_or_null("/root/AudioDirector")
if ad and ad.has_method("bark"):
    ad.bark(&"callout_mortar", &"player_%d" % peer_id, global_position, {"location": "Memorial Mall"})
# announcer pools go through announce() (PA voice, no position):
if ad and ad.has_method("announce"):
    ad.announce(&"announcer_hunger_raid", {"stop": "Ford Dining Court", "location": "North Res Halls"})
```
`bark()`/`announce()` return the spoken text, or `""` if suppressed (cooldown, chatter setting, cap, distance).
Speaker ids are free-form but should be stable per entity (`player_<peer>`, `enemy_<instance_id>`, `clerk_<stop>`, `boss_<id>`, `announcer`); speaker cooldown (6 s) is keyed on them.

## Tags (exact names)
| Tag | Meaning | Example value |
|---|---|---|
| `name` | A player display name (the teammate addressed / the downed / the reviver) | `"Murad"` |
| `enemy` | Enemy display name, lower-case-friendly | `"Boiler-Hound"` |
| `location` | Area / sector / landmark name | `"State Street"` |
| `stop` | Rest stop display name | `"Ford Dining Court"` |
| `boss` | Boss display name | `"Hydra Pump"` |

Lines that use a tag list it in `requires`; the picker skips them when the tag is missing, so **always pass every tag you know**. Every pool has at least 4 untagged lines, so a call with no tags never starves.
Stop keys for clerk pools: `ford wiley earhart hillenbrand windsor chickfila starbucks onthego petesza onebowl`. Enemy keys: `delivery scooter drone hound mortar tabot dozer groundskeeper sentry sniper`. Boss keys: `hydra_pump apollo_mech gridiron_juggernaut phantom_of_elliott union_mainframe carillon_overlord`.

## Conventions
- `max_distance` 0 = global (no distance cull): announcer, boss and nothing else.
- Category/priority follow the contract guide (announcer 80, downed/revive 70, boss 60, callout 40, clerk 30, taunt 25, reaction 15, idle 10), with these deliberate exceptions: `callout_nice_shot` and `callout_kill_streak` are `reaction`/15 (flavor, must not preempt tactical callouts); `callout_pinned` is `downed`/70 (it is a cry for help); `system_low_hp_self` is callout/45; `announcer_ambient` is `announcer`/35 (filler must not preempt callouts or be heard with voice_chatter=off).
- Line ids are `<pool>_<nn>`. Ids are stable for existing lines; new lines are appended.
- `announcer_final_exam` is an extra pool beyond the original contract list.
- `trigger` (optional line field, audio 2026-12-07): soft filter for `robot_*` / `boss_<short>` pools. Pass `tags.trigger` (`spot attack hurt phase kill death adds player_down enrage hacked`); lines with that trigger win, otherwise untriggered lines, otherwise any line. With no `tags.trigger` untriggered lines are preferred. Never starves.
- `robot_*` pools (`robot_enemies.json`) and `boss_<short>` pools (`boss_short.json`: `boss_phantom boss_gridiron boss_apollo boss_carillon boss_hydra boss_union`) are the ids `EnemyBase.try_taunt` calls. `robot_*` = request lines + the matching `taunt_*` lines. `boss_gridiron` uses the aurelius voice (stadium PA).
- `civ_*` pools (`civilians.json`) import `entities/npcs/crowd/CivilianLines.gd` plus extra Purdue-flavoured lines to reach 20. Voice `civilian`: audio/director/VoicePresets.gd pins each speaker id to civ_a (low, 92-122 Hz), civ_b (high, 195-250 Hz) or civ_c (mid, 132-172 Hz) by a stable hash. Pools may also name `civ_a`/`civ_b`/`civ_c` directly.

## Pools
| Pool id | When to call | Caller team | Min size | Lines | Tags used | Category/priority | Voice |
|---|---|---|---|---|---|---|---|
| `callout_enemy_spotted` | Local player/bot first sees a hostile it has not called out recently (generic; use when no per-type pool fits or as a 50/50 mix with callout_<enemy>). Pass enemy + location when known. | Combat & Life | 20 | 24 | enemy, location | callout/40 | player |
| `callout_delivery` | Player first spots a Rogue Delivery Bot (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | - | callout/40 | player |
| `callout_scooter` | Player first spots a Scooter Swarmer (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | - | callout/40 | player |
| `callout_drone` | Player first spots a Spotlight Drone (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | - | callout/40 | player |
| `callout_hound` | Player first spots a Boiler-Hound (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | name | callout/40 | player |
| `callout_mortar` | Player first spots a Hot-Box Mortar (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | location | callout/40 | player |
| `callout_tabot` | Player first spots a TA-Bot Proctor (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | name | callout/40 | player |
| `callout_dozer` | Player first spots a Detour Dozer (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | - | callout/40 | player |
| `callout_groundskeeper` | Player first spots a Leaf-Blower Groundskeeper (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | - | callout/40 | player |
| `callout_sentry` | Player first spots a Turnstile Sentry (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | - | callout/40 | player |
| `callout_sniper` | Player first spots a PowerPoint Sniper (or it starts its signature attack). Prefer this over callout_enemy_spotted when the type is known. | Combat & Life (spot) / Enemies & Bosses (attack telegraph) | 8 | 10 | name | callout/40 | player |
| `callout_reloading` | Local player starts a reload with an enemy within ~30 m (skip out of combat). | Weapons | 20 | 20 | - | callout/40 | player |
| `callout_low_ammo` | Reserve ammo for the equipped weapon drops below 20%. | Weapons | 12 | 12 | - | callout/40 | player |
| `callout_need_heal` | Player HP falls below 35% while in combat (not downed). For the self-only grunt use system_low_hp_self. | Combat & Life | 12 | 12 | - | callout/40 | player |
| `callout_pinned` | Player is pinned by a Boiler-Hound pounce (or any pin/grab). name = the teammate being asked for help (optional). | Enemies & Bosses | 12 | 12 | name | downed/70 | player |
| `callout_downed` | Local player becomes downed (EventBus.player_downed). Spoken by the downed player. | Audio (EventRouter) / Combat & Life | 12 | 14 | name | downed/70 | player |
| `callout_reviving` | A player begins reviving a teammate. name = the downed teammate. | Combat & Life | 12 | 14 | name | revive/70 | player |
| `callout_revived_thanks` | Revived player gets back up. name = the reviver. | Combat & Life | 12 | 14 | name | revive/70 | player |
| `callout_boss_opening` | Boss exposes a weakpoint / stagger / damage window. boss = boss display name (optional). | Enemies & Bosses | 12 | 12 | boss | callout/40 | player |
| `callout_heading_to` | Player pings a destination / the squad starts moving to an objective or rest stop. location = area name; stop = rest stop name (optional). | HUD (ping wheel) / Match & Sectors | 12 | 16 | location, stop | callout/40 | player |
| `callout_frozen_target` | An enemy becomes BRITTLE (cryo frozen) near the player. | Weapons | 12 | 12 | - | callout/40 | player |
| `callout_shields_up` | Player hits an enemy that has active shield (TA-Bot bubble etc.). enemy optional. | Weapons / Enemies & Bosses | 12 | 12 | enemy | callout/40 | player |
| `callout_nice_shot` | Teammate lands a weakpoint kill / long-range kill. Spoken by a different player than the shooter. name = shooter. | Audio (EventRouter) | 20 | 24 | name | reaction/15 | player |
| `callout_grenade_out` | Player throws a grenade/textbook/EMP. | Weapons | 12 | 12 | - | callout/40 | player |
| `callout_kill_streak` | Player gets 3+ kills within 6 s (or every 5th kill without dying). | Combat & Life | 20 | 24 | - | reaction/15 | player |
| `reaction_kill` | Occasional teammate reaction to a kill (EventRouter rolls ~15% on enemy_killed). | Audio (EventRouter) | 15 | 21 | - | reaction/15 | player |
| `reaction_close_call` | Player survives a big hit (>40% HP in one hit, or a mortar/dozer near-miss within 2 m). | Combat & Life | 15 | 16 | - | reaction/15 | player |
| `reaction_idle_banter` | No combat for 45+ s and squad is moving/idle. Category idle (disabled in chatter=rare). | Audio (EventRouter) | 40 | 47 | - | idle/10 | player |
| `reaction_loot` | Rare+ weapon drop, BB pile, or squirrel core picked up/seen. | Combat & Life / Match & Sectors | 15 | 16 | - | reaction/15 | player |
| `reaction_rest_stop_arrival` | Squad enters a captured rest stop safe radius. stop = stop display name (optional). | Rest Stops & Shop | 15 | 16 | stop | reaction/15 | player |
| `taunt_delivery` | A Rogue Delivery Bot acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_scooter` | A Scooter Swarmer acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_drone` | A Spotlight Drone acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_hound` | A Boiler-Hound acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_mortar` | A Hot-Box Mortar acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_tabot` | A TA-Bot Proctor acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_dozer` | A Detour Dozer acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_groundskeeper` | A Leaf-Blower Groundskeeper acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_sentry` | A Turnstile Sentry acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_sniper` | A PowerPoint Sniper acquires a target / lands a hit (~20% roll). Speaker = enemy node id; pos = enemy position. | Enemies & Bosses | 8 | 10 | - | taunt/25 | aurelius |
| `taunt_generic` | Any robot when no per-type taunt fits, or 30% mix-in. Speaker = enemy node id. | Enemies & Bosses | 30 | 32 | - | taunt/25 | aurelius |
| `taunt_player_down` | A robot near a newly downed player. name = downed player (optional). | Enemies & Bosses | 12 | 14 | name | taunt/25 | aurelius |
| `announcer_match_start` | Match leaves intro and the drop at the Bell Tower plaza begins. | Audio (EventRouter) on match_state_changed | 8 | 9 | - | announcer/80 | announcer |
| `announcer_sector_contested` | Players start a sector objective. location = sector name. | Match & Sectors / Audio (EventRouter) | 8 | 9 | location | announcer/80 | announcer |
| `announcer_sector_lost` | Robots retake a sector (players lose it). location = sector name. | Match & Sectors / Audio (EventRouter) | 8 | 9 | location | announcer/80 | announcer |
| `announcer_sector_won` | Players flip a sector gold. location = sector name. | Match & Sectors / Audio (EventRouter) | 8 | 9 | location | announcer/80 | announcer |
| `announcer_rest_stop_contested` | Players start hacking an Occupation Node (GDD "Occupation of [Stop] contested."). stop = stop name. | Rest Stops & Shop / Audio (EventRouter) | 8 | 11 | stop | announcer/80 | announcer |
| `announcer_hunger_raid` | Hunger meter critical, 30 s before a raid. Pass BOTH stop and location (one GDD line uses {location}). | Rest Stops & Shop / Audio (EventRouter) | 8 | 11 | location, stop | announcer/80 | announcer |
| `announcer_boss_spawn` | Boss activated (EventBus.boss_spawned). boss = display name (optional). | Audio (EventRouter) | 8 | 9 | boss | announcer/80 | announcer |
| `announcer_boss_phase` | Boss crosses a phase threshold. boss optional. | Audio (EventRouter) | 8 | 9 | boss | announcer/80 | announcer |
| `announcer_boss_down` | Boss defeated (EventBus.boss_defeated). boss optional. | Audio (EventRouter) | 8 | 9 | boss | announcer/80 | announcer |
| `announcer_player_down` | A player is downed. name = downed player (optional). | Audio (EventRouter) | 8 | 9 | name | announcer/80 | announcer |
| `announcer_all_revived` | After a revive, every player is up again (and at least one had been down). | Audio (EventRouter) | 8 | 9 | - | announcer/80 | announcer |
| `announcer_squad_wiped` | EventBus.squad_wiped. | Audio (EventRouter) | 8 | 9 | - | announcer/80 | announcer |
| `announcer_extraction` | Extraction phase starts / Boilermaker Special arrives. | Audio (EventRouter) on match_state_changed=extract | 8 | 9 | - | announcer/80 | announcer |
| `announcer_victory` | Results with a win. | Audio (EventRouter) on match_state_changed=results | 8 | 9 | - | announcer/80 | announcer |
| `announcer_final_exam` | EXTRA pool: final landmark (Carillon Overlord) fight begins. Use instead of announcer_boss_spawn for the final boss. | Audio (EventRouter) / Match & Sectors | 8 | 8 | - | announcer/80 | announcer |
| `announcer_ambient` | Ambient PA filler during explore, every 90+ s when nothing else is queued. Priority 35 (below callouts). | Audio (EventRouter / audio_mount) | 40 | 45 | - | announcer/35 | announcer |
| `boss_hydra_pump_intro` | Hydra Pump (Engineering Fountain) arena fight starts (after announcer_boss_spawn). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_hydra_pump_phase` | Hydra Pump (Engineering Fountain) crosses a one-way phase threshold (emit_boss_health phase change). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_hydra_pump_taunt` | Hydra Pump (Engineering Fountain) periodic taunt during the fight (pool cooldown 20 s) or when it downs a player. | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_apollo_mech_intro` | Apollo Mech (Armstrong Hall) arena fight starts (after announcer_boss_spawn). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_apollo_mech_phase` | Apollo Mech (Armstrong Hall) crosses a one-way phase threshold (emit_boss_health phase change). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_apollo_mech_taunt` | Apollo Mech (Armstrong Hall) periodic taunt during the fight (pool cooldown 20 s) or when it downs a player. | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_gridiron_juggernaut_intro` | Gridiron Juggernaut (Ross-Ade) arena fight starts (after announcer_boss_spawn). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_gridiron_juggernaut_phase` | Gridiron Juggernaut (Ross-Ade) crosses a one-way phase threshold (emit_boss_health phase change). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_gridiron_juggernaut_taunt` | Gridiron Juggernaut (Ross-Ade) periodic taunt during the fight (pool cooldown 20 s) or when it downs a player. | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_phantom_of_elliott_intro` | Phantom of Elliott (Elliott Hall) arena fight starts (after announcer_boss_spawn). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_phantom_of_elliott_phase` | Phantom of Elliott (Elliott Hall) crosses a one-way phase threshold (emit_boss_health phase change). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_phantom_of_elliott_taunt` | Phantom of Elliott (Elliott Hall) periodic taunt during the fight (pool cooldown 20 s) or when it downs a player. | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_union_mainframe_intro` | Union Mainframe (PMU) arena fight starts (after announcer_boss_spawn). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_union_mainframe_phase` | Union Mainframe (PMU) crosses a one-way phase threshold (emit_boss_health phase change). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_union_mainframe_taunt` | Union Mainframe (PMU) periodic taunt during the fight (pool cooldown 20 s) or when it downs a player. | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_carillon_overlord_intro` | Carillon Overlord (Bell Tower) arena fight starts (after announcer_boss_spawn). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_carillon_overlord_phase` | Carillon Overlord (Bell Tower) crosses a one-way phase threshold (emit_boss_health phase change). | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `boss_carillon_overlord_taunt` | Carillon Overlord (Bell Tower) periodic taunt during the fight (pool cooldown 20 s) or when it downs a player. | Enemies & Bosses | 6 | 7 | - | boss/60 | boss |
| `clerk_ford_greet` | Ford Dining Court: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_ford_idle` | Ford Dining Court: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_ford_buy` | Ford Dining Court: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_ford_broke` | Ford Dining Court: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_ford_raid` | Ford Dining Court: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_ford_captured` | Ford Dining Court: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_wiley_greet` | Wiley Dining Court: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_wiley_idle` | Wiley Dining Court: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_wiley_buy` | Wiley Dining Court: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_wiley_broke` | Wiley Dining Court: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_wiley_raid` | Wiley Dining Court: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_wiley_captured` | Wiley Dining Court: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_earhart_greet` | Earhart Dining Court: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_earhart_idle` | Earhart Dining Court: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_earhart_buy` | Earhart Dining Court: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_earhart_broke` | Earhart Dining Court: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_earhart_raid` | Earhart Dining Court: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_earhart_captured` | Earhart Dining Court: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_hillenbrand_greet` | Hillenbrand Dining Court: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_hillenbrand_idle` | Hillenbrand Dining Court: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_hillenbrand_buy` | Hillenbrand Dining Court: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_hillenbrand_broke` | Hillenbrand Dining Court: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_hillenbrand_raid` | Hillenbrand Dining Court: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_hillenbrand_captured` | Hillenbrand Dining Court: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_windsor_greet` | Windsor Dining Court: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_windsor_idle` | Windsor Dining Court: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_windsor_buy` | Windsor Dining Court: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_windsor_broke` | Windsor Dining Court: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_windsor_raid` | Windsor Dining Court: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_windsor_captured` | Windsor Dining Court: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_chickfila_greet` | Chick-fil-A @ PMU: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_chickfila_idle` | Chick-fil-A @ PMU: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_chickfila_buy` | Chick-fil-A @ PMU: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_chickfila_broke` | Chick-fil-A @ PMU: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_chickfila_raid` | Chick-fil-A @ PMU: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_chickfila_captured` | Chick-fil-A @ PMU: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_chickfila_sunday` | Chick-fil-A on its closed in-game day: replaces greet AND idle (shop closed, clerk still barks). | Rest Stops & Shop | 6 | 8 | - | clerk/30 | clerk |
| `clerk_starbucks_greet` | Starbucks: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_starbucks_idle` | Starbucks: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_starbucks_buy` | Starbucks: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_starbucks_broke` | Starbucks: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_starbucks_raid` | Starbucks: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_starbucks_captured` | Starbucks: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_onthego_greet` | On-the-GO! Market: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_onthego_idle` | On-the-GO! Market: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_onthego_buy` | On-the-GO! Market: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_onthego_broke` | On-the-GO! Market: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_onthego_raid` | On-the-GO! Market: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_onthego_captured` | On-the-GO! Market: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_petesza_greet` | Pete's Za: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_petesza_idle` | Pete's Za: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_petesza_buy` | Pete's Za: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_petesza_broke` | Pete's Za: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_petesza_raid` | Pete's Za: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_petesza_captured` | Pete's Za: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_onebowl_greet` | 1Bowl: a player enters the stop radius. | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_onebowl_idle` | 1Bowl: ambient clerk chatter while players are inside (max 1 per 25 s per stop). | Rest Stops & Shop | 8 | 10 | - | clerk/30 | clerk |
| `clerk_onebowl_buy` | 1Bowl: successful purchase. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_onebowl_broke` | 1Bowl: purchase denied, not enough BB. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_onebowl_raid` | 1Bowl: Hunger raid starts / stop under attack. | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `clerk_onebowl_captured` | 1Bowl: stop just captured (or recaptured). | Rest Stops & Shop | 6 | 7 | - | clerk/30 | clerk |
| `system_low_hp_self` | Player HP < 25% (self grunt, player voice). Fire once per dip below the threshold. | Combat & Life / Audio (EventRouter) | 8 | 12 | - | callout/45 | player |
| `system_out_of_ammo` | Player tries to fire with zero reserve and zero mag (the empty click). | Weapons | 8 | 12 | - | callout/40 | player |
| `system_bb_rich` | Player BB crosses 2,000 (once per crossing, 120 s pool cooldown). | Match & Sectors (Economy) | 8 | 12 | - | reaction/15 | player |
| `system_shop_closed` | Player interacts with a lost/occupied stop shop. stop optional. (Sunday Chick-fil-A uses clerk_chickfila_sunday.) | Rest Stops & Shop | 8 | 10 | stop | clerk/30 | clerk |
| `robot_generic` | Any robot (EnemyBase.try_taunt) when no per-type pool fits. tags.trigger optional. | Enemies & Bosses | 12 | 35 | - | taunt/25 | aurelius |
| `robot_delivery` | Rogue Delivery Bot try_taunt (spot/attack/hurt/death). | Enemies & Bosses | 12 | 23 | - | taunt/25 | aurelius |
| `robot_scooter` | Scooter Swarmer try_taunt. | Enemies & Bosses | 12 | 12 | - | taunt/25 | aurelius |
| `robot_drone` | Spotlight Drone try_taunt (spot/attack/hurt/death incl. EMP crash). | Enemies & Bosses | 12 | 19 | - | taunt/25 | aurelius |
| `robot_hound` | Boiler-Hound try_taunt. | Enemies & Bosses | 12 | 12 | - | taunt/25 | aurelius |
| `robot_mortar` | Hot-Box Mortar try_taunt. | Enemies & Bosses | 12 | 12 | - | taunt/25 | aurelius |
| `robot_ta` | TA-Bot Proctor try_taunt. | Enemies & Bosses | 12 | 13 | - | taunt/25 | aurelius |
| `robot_dozer` | Detour Dozer try_taunt. | Enemies & Bosses | 12 | 12 | - | taunt/25 | aurelius |
| `robot_groundskeeper` | Leaf-Blower Groundskeeper try_taunt. | Enemies & Bosses | 12 | 12 | - | taunt/25 | aurelius |
| `robot_sentry` | Turnstile Sentry try_taunt; pass trigger=hacked when it gets hacked. | Enemies & Bosses | 12 | 13 | - | taunt/25 | aurelius |
| `robot_sniper` | PowerPoint Sniper try_taunt. | Enemies & Bosses | 12 | 13 | - | taunt/25 | aurelius |
| `robot_player_down` | A robot near a newly downed player (trigger player_down). name = downed player (optional). | Enemies & Bosses | 12 | 16 | name | taunt/25 | aurelius |
| `boss_phantom` | Phantom of Elliott EnemyBase.try_taunt; tags.trigger spot/attack/hurt/phase/kill/death picks the matching lines. | Enemies & Bosses | 12 | 12 | - | boss/60 | boss |
| `boss_gridiron` | Gridiron Juggernaut; AURELIUS on the stadium PA (speaker aurelius_pa). tags.trigger spot/attack/phase/adds/player_down/enrage/hurt/death; untriggered generic line otherwise. | Enemies & Bosses | 17 | 17 | - | boss/60 | aurelius |
| `boss_apollo` | Apollo Mech try_taunt; tags.trigger spot/attack/hurt/phase/kill/death. | Enemies & Bosses | 16 | 16 | - | boss/60 | boss |
| `boss_carillon` | Carillon Overlord (final boss) try_taunt; tags.trigger spot/attack/hurt/phase/kill/death. | Enemies & Bosses | 15 | 15 | - | boss/60 | boss |
| `boss_hydra` | Hydra Pump try_taunt; tags.trigger spot/attack/hurt/phase/kill/death. | Enemies & Bosses | 17 | 17 | - | boss/60 | boss |
| `boss_union` | Union Mainframe try_taunt (lines from boss_union_mainframe_*); tags.trigger spot/phase/attack. | Enemies & Bosses | 21 | 21 | - | boss/60 | boss |
| `civ_flee` | Student civilian flees nearby robots. Speaker civilian; Life rate-limits (1 per 6 s per peer). | Life (NPC & Vehicles) | 20 | 20 | - | reaction/15 | civilian |
| `civ_cower` | Student civilian cornered / hiding. | Life (NPC & Vehicles) | 20 | 20 | - | reaction/15 | civilian |
| `civ_cheer` | Sector liberated; nearby students celebrate. | Life (NPC & Vehicles) | 20 | 20 | - | reaction/15 | civilian |
| `civ_grateful` | A player walks past students after liberation. | Life (NPC & Vehicles) | 20 | 20 | - | reaction/15 | civilian |
| `civ_idle` | Ambient student chatter in liberated areas (very rare). | Life (NPC & Vehicles) | 20 | 20 | - | idle/10 | civilian |
