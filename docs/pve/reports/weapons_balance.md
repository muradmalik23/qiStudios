# BOILER DOWN — Weapons Balance & Fun Review

*Reviewer: Weapons team, balance + fun. Sources: `data/weapons/defs/*.json`, `mods.json`, `weapon_db.gd`, `catalog.gd`, `WeaponContext.gd`, behaviors, `entities/enemies/**` (EnemyBase, EnemyRegistry, per-type stats, bosses), `Economy.gd`, `ECONOMY_TUNING.md`, GDD §1–§6. Where code and GDD disagree, these numbers follow the code.*
*Calculator: `build/logs/weapons/balance/ttk.gd` (headless; output in `ttk_out.md`).*

## TL;DR

1. **Status effects stack too well on bosses (P0).** Cryo re-freezes a target every ~0.6 s, and shatter has no cooldown. In co-op, every kinetic or railgun hit can then take **×3 brittle** on top of ×2–3 weakpoint, ×1.25 Overwhelmed and ×1.5 tier. Bluelight EMP stuns **bosses for the full 8 s**. A T4 overcharged railgun shot reaches about **5,000 damage**, more than Gridiron's whole hull. Most of the fix belongs in EnemyBase/WeaponContext, not the JSON.
2. **Overwhelmed is one shared slot where the last write wins (P0).** EMP-Grad (×1.2, no slow) wipes out a Textbook's ×1.25 + 30% slow. Damage with `source == null` gets Overwhelmed applied twice.
3. **T4 shop prices cost more than a whole match earns (P0).** Railgun T4 is 11,700 BB; median full-run income is about 7,000. The flat bench prices (1,500 / 3,000) make "buy Junior, bench to Grad" the only sensible way to reach T4, and that path favours the most expensive weapons.
4. **Strictly dominated picks (P1).** The Coil Nailer (600 BB) and the Grade-Curve Revolver (1,100 BB) both do less sustained damage than the **free** carbine and slide rule. The railgun's tap shot is a trap; overcharge is always correct.
5. **Wit.** Most perk text is great and very Purdue. Three Grad descriptions are placeholder-terse: Freight Priority, Finished P and Thesis Defense. Rewrites are in §5.

---

## 0. Modelling assumptions

- **HP:** solo values from code (`EnemyRegistry` / type scripts). Co-op scaling is: elites ×[1, 1.15, 1.3, 1.45, 1.6], fodder ×[1, 1, 1.05, 1.1, 1.15], bosses ×[1, 1.7, 2.35, 2.95, 3.5] for 1–5 players. So co-op boss TTK per player gets *slightly worse* (5p is 3.5× the HP shared by 5 guns, about 0.7× the per-player time).
- **GDD vs code:** the GDD's "normal enemies 30–240 HP" is out of date. Elites go up to **900** (Detour Dozer), Hotbox is 600/150 and Sentry 400/200.
- **Shields:** absorb first. Sonic full charge ×2 vs shield. Carbine plasma ×1.5 vs shield (EnemyBase).
- **Weakpoint multipliers:** 2.0 standard, sniper 2.5, hound rear 2.2, hotbox 2.5 (only with the hatch open), dozer rear engine 3.0. Melee, beams, streams and cones never weakpoint.
- **Bosses:** body hits use armor factors (Hydra housing ×0.5; Carillon P1 ×0.6 for the first 30%, modelled as ×0.8 blended). Phase immunities and adds are ignored. Gridiron has no weakpoint multiplier.
- **Cycles:**
  - Railgun tap = 1.33 s (45 rpm). Overcharge = 1.5 s hold.
  - Tesla: 8.3 s on battery, then a 5 s "reload" (1 s delay + 4 s recharge).
  - Whistle: 3 charges at 0.8 s, then 1 every 4 s (regen).
  - Revolver: real single-load reload is 6 × 0.45 = **2.7 s** (the JSON `reload_sec` 2.0 is HUD-only). The 6th chamber does ×2.5.
  - Boomerang: one pass (out *or* back, 70) per ~1.05 s, no perfect-catch bonus.
- **Excluded:** crits (base crit chance is 0), tier perks, mods, Overwhelmed, brittle. Those are covered in §3.
- **Tier scaling:** damage ×[1, 1.1, 1.22, 1.36, 1.5]; mag/reserve/charges ×[1, 1.1, 1.2, 1.3, 1.4].

## 1. TTK tables

Cells are **shots/seconds** from the first shot, including reloads, single target. A "shot" is one trigger pull or tick: Tesla and grill rows are 0.05 s / 0.067 s ticks, and Cryo-12 is one 8-pellet blast with all pellets hitting.

#### Tier 0 — body hits: shots / seconds
| Weapon | scooter | delivery_bot | spot_drone | groundskeeper | ta_bot | sniper | boiler_hound | sentry | hotbox | dozer |
|---|---|---|---|---|---|---|---|---|---|---|
| carbine | 2/0.1 | 4/0.3 | 5/0.4 | 10/0.9 | 11/1.0 | 7/0.6 | 12/1.0 | 23/2.1 | 30/2.8 | 38/5.2 |
| nailer | 1/0.0 | 3/0.4 | 4/0.5 | 8/1.3 | 10/1.6 | 5/0.7 | 9/1.5 | 18/3.1 | 23/5.2 | 27/6.0 |
| cryo12 (8x14) | 1/0.0 | 1/0.0 | 2/0.6 | 3/1.3 | 3/1.3 | 2/0.6 | 3/1.3 | 6/3.1 | 7/3.8 | 9/7.1 |
| tesla (tick) | 4/0.2 | 10/0.4 | 13/0.6 | 27/1.3 | 35/1.7 | 18/0.9 | 34/1.7 | 67/3.3 | 84/4.1 | 100/4.9 |
| slide rule | 1/0.0 | 3/0.4 | 3/0.4 | 6/1.0 | 8/1.4 | 4/0.6 | 8/1.4 | 15/3.9 | 18/4.5 | 22/5.3 |
| revolver | 1/0.0 | 2/0.5 | 2/0.5 | 3/1.0 | 4/1.5 | 2/0.5 | 4/1.5 | 6/2.5 | 8/6.2 | 10/7.2 |
| whistle | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.8 | 2/0.8 | 1/0.0 | 2/0.8 | 4/5.6 | 5/9.6 | 6/13.6 |
| rail (tap) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.3 | 1/0.0 | 2/1.3 | 3/2.7 | 3/2.7 | 4/4.0 |
| rail (overcharge) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.5 | 2/1.5 | 2/1.5 |
| grill (tick) | 3/0.1 | 7/0.4 | 9/0.5 | 18/1.1 | 23/1.5 | 12/0.7 | 22/1.4 | 43/2.8 | 54/3.5 | 65/4.3 |
| mortar (direct) | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.0 | 2/1.0 | 1/0.0 | 2/1.0 | 4/3.0 | 5/6.8 | 5/6.8 |
| sledge swing | 1/0.0 | 1/0.0 | 2/0.8 | 3/1.6 | 4/2.4 | 2/0.8 | 4/2.4 | 7/4.8 | 8/5.6 | 10/7.2 |
| sledge slam | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.5 | 2/1.5 | 1/0.0 | 2/1.5 | 3/3.0 | 4/4.5 | 5/6.0 |
| boomerang (per pass) | 1/0.0 | 2/1.1 | 2/1.1 | 4/3.2 | 5/4.2 | 3/2.1 | 5/4.2 | 9/8.4 | 11/10.5 | 13/12.6 |
| pete-bot | 3/0.3 | 8/1.1 | 10/1.3 | 20/2.8 | 26/3.7 | 14/1.9 | 25/3.6 | 50/7.4 | 63/9.3 | 75/11.1 |

#### Tier 2 — body hits: shots / seconds
| Weapon | scooter | delivery_bot | spot_drone | groundskeeper | ta_bot | sniper | boiler_hound | sentry | hotbox | dozer |
|---|---|---|---|---|---|---|---|---|---|---|
| carbine | 2/0.1 | 4/0.3 | 4/0.3 | 8/0.7 | 9/0.8 | 6/0.5 | 10/0.9 | 19/1.7 | 24/2.2 | 31/2.9 |
| nailer | 1/0.0 | 3/0.4 | 3/0.4 | 6/0.9 | 8/1.3 | 4/0.5 | 8/1.3 | 15/2.5 | 19/3.3 | 22/3.8 |
| cryo12 (8x14) | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.6 | 3/1.3 | 2/0.6 | 3/1.3 | 5/2.5 | 6/3.1 | 7/3.8 |
| tesla (tick) | 3/0.1 | 9/0.4 | 11/0.5 | 22/1.1 | 29/1.4 | 15/0.7 | 28/1.4 | 55/2.7 | 69/3.4 | 82/4.0 |
| slide rule | 1/0.0 | 2/0.2 | 3/0.4 | 5/0.8 | 7/1.2 | 4/0.6 | 6/1.0 | 12/2.2 | 15/3.9 | 18/4.5 |
| revolver | 1/0.0 | 1/0.0 | 2/0.5 | 3/1.0 | 3/1.0 | 2/0.5 | 3/1.0 | 6/2.5 | 6/2.5 | 8/6.2 |
| whistle | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.8 | 2/0.8 | 1/0.0 | 2/0.8 | 3/1.6 | 4/2.4 | 5/6.4 |
| rail (tap) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.3 | 3/2.7 | 3/2.7 |
| rail (overcharge) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.5 | 2/1.5 | 2/1.5 |
| grill (tick) | 2/0.1 | 6/0.3 | 7/0.4 | 15/0.9 | 19/1.2 | 10/0.6 | 18/1.1 | 36/2.3 | 44/2.9 | 53/3.5 |
| mortar (direct) | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.0 | 2/1.0 | 1/0.0 | 2/1.0 | 3/2.0 | 4/3.0 | 5/4.0 |
| sledge swing | 1/0.0 | 1/0.0 | 1/0.0 | 3/1.6 | 3/1.6 | 2/0.8 | 3/1.6 | 6/4.0 | 7/4.8 | 8/5.6 |
| sledge slam | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.5 | 1/0.0 | 2/1.5 | 3/3.0 | 3/3.0 | 4/4.5 |
| boomerang (per pass) | 1/0.0 | 2/1.1 | 2/1.1 | 3/2.1 | 4/3.2 | 2/1.1 | 4/3.2 | 8/7.3 | 9/8.4 | 11/10.5 |
| pete-bot | 3/0.3 | 7/0.9 | 8/1.1 | 17/2.4 | 22/3.1 | 11/1.5 | 21/3.0 | 41/6.0 | 52/7.7 | 62/9.2 |

#### Tier 4 — body hits: shots / seconds
| Weapon | scooter | delivery_bot | spot_drone | groundskeeper | ta_bot | sniper | boiler_hound | sentry | hotbox | dozer |
|---|---|---|---|---|---|---|---|---|---|---|
| carbine | 1/0.0 | 3/0.2 | 3/0.2 | 7/0.6 | 8/0.7 | 5/0.4 | 8/0.7 | 15/1.3 | 20/1.8 | 25/2.3 |
| nailer | 1/0.0 | 2/0.2 | 3/0.4 | 5/0.7 | 7/1.1 | 4/0.5 | 6/0.9 | 12/2.0 | 15/2.5 | 18/3.1 |
| cryo12 (8x14) | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.6 | 2/0.6 | 1/0.0 | 2/0.6 | 4/1.9 | 5/2.5 | 6/3.1 |
| tesla (tick) | 3/0.1 | 7/0.3 | 9/0.4 | 18/0.9 | 23/1.1 | 12/0.5 | 23/1.1 | 45/2.2 | 56/2.7 | 67/3.3 |
| slide rule | 1/0.0 | 2/0.2 | 2/0.2 | 4/0.6 | 5/0.8 | 3/0.4 | 5/0.8 | 10/1.8 | 12/2.2 | 15/2.8 |
| revolver | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.5 | 3/1.0 | 2/0.5 | 3/1.0 | 5/2.0 | 6/2.5 | 6/2.5 |
| whistle | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.8 | 3/1.6 | 3/1.6 | 4/2.4 |
| rail (tap) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.3 | 2/1.3 | 3/2.7 |
| rail (overcharge) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.5 | 2/1.5 |
| grill (tick) | 2/0.1 | 5/0.3 | 6/0.3 | 12/0.7 | 15/0.9 | 8/0.5 | 15/0.9 | 29/1.9 | 36/2.3 | 43/2.8 |
| mortar (direct) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.0 | 1/0.0 | 2/1.0 | 3/2.0 | 3/2.0 | 4/3.0 |
| sledge swing | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.8 | 3/1.6 | 2/0.8 | 3/1.6 | 5/3.2 | 6/4.0 | 7/4.8 |
| sledge slam | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.5 | 3/3.0 | 3/3.0 |
| boomerang (per pass) | 1/0.0 | 1/0.0 | 2/1.1 | 3/2.1 | 3/2.1 | 2/1.1 | 3/2.1 | 6/5.3 | 8/7.3 | 9/8.4 |
| pete-bot | 2/0.1 | 5/0.6 | 7/0.9 | 14/1.9 | 18/2.5 | 9/1.2 | 17/2.4 | 34/5.0 | 42/6.2 | 50/7.4 |

#### Tier 2 — weakpoint hits: shots / seconds
| Weapon | scooter | delivery_bot | spot_drone | groundskeeper | ta_bot | sniper | boiler_hound | sentry | hotbox | dozer |
|---|---|---|---|---|---|---|---|---|---|---|
| carbine | 1/0.0 | 2/0.1 | 2/0.1 | 4/0.3 | 5/0.4 | 3/0.2 | 5/0.4 | 10/0.9 | 10/0.9 | 11/1.0 |
| nailer | 1/0.0 | 2/0.2 | 2/0.2 | 3/0.4 | 4/0.5 | 2/0.2 | 4/0.5 | 8/1.3 | 8/1.3 | 8/1.3 |
| cryo12 (8x14) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.6 | 1/0.0 | 1/0.0 | 3/1.3 | 3/1.3 | 3/1.3 |
| slide rule | 1/0.0 | 1/0.0 | 2/0.2 | 3/0.4 | 4/0.6 | 2/0.2 | 3/0.4 | 6/1.0 | 6/1.0 | 6/1.0 |
| revolver | 1/0.0 | 1/0.0 | 1/0.0 | 2/0.5 | 2/0.5 | 1/0.0 | 2/0.5 | 3/1.0 | 3/1.0 | 3/1.0 |
| rail (tap) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 |
| rail (overcharge) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 |
| mortar (direct) | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 1/0.0 | 2/1.0 | 2/1.0 | 2/1.0 |

#### Bosses (solo HP) — seconds, T0 · T2 · T4 (body, or body/weakpoint)
| Weapon | Hydra | Apollo | Gridiron | Phantom | Union | Carillon |
|---|---|---|---|---|---|---|
| carbine | 66/16 · 52/12 · 40/9 | 39/16 · 30/12 · 23/9 | 27 · 20 · 16 | 34/13 · 26/9 · 21/8 | 41/20 · 31/15 · 23/11 | 74/29 · 58/23 · 46/17 |
| nailer | 88/21 · 69/17 · 54/13 | 52/20 · 40/16 · 32/13 | 37 · 28 · 22 | 47/19 · 37/14 · 29/12 | 51/25 · 39/19 · 31/15 | 101/39 · 79/32 · 61/24 |
| cryo12 (8x14) | 94/23 · 71/17 · 57/13 | 57/22 · 43/17 · 33/13 | 38 · 29 · 22 | 51/19 · 38/14 · 30/11 | 53/26 · 42/20 · 32/15 | 108/43 · 83/33 · 65/24 |
| tesla (tick) | 107 · 80 · 59 | 60 · 48 · 37 | 43 · 33 · 24 | 56 · 40 · 34 | 59 · 47 · 36 | 121 · 93 · 71 |
| slide rule | 82/20 · 64/16 · 50/12 | 50/19 · 39/16 · 29/11 | 34 · 26 · 20 | 44/18 · 35/13 · 27/10 | 48/23 · 37/18 · 29/14 | 95/37 · 75/29 · 57/23 |
| revolver | 105/30 · 82/22 · 62/16 | 64/30 · 46/22 · 36/16 | 42 · 33 · 24 | 58/28 · 44/21 · 34/15 | 60/36 · 46/27 · 36/21 | 122/58 · 94/44 · 70/34 |
| whistle | 266 · 214 · 170 | 158 · 122 · 98 | 106 · 82 · 66 | 134 · 106 · 82 | 166 · 130 · 106 | 306 · 246 · 198 |
| rail (tap) | 83/19 · 64/14 · 50/12 | 48/19 · 37/14 · 29/12 | 33 · 25 · 18 | 42/14 · 34/13 · 26/8 | 47/22 · 37/17 · 27/13 | 93/38 · 74/27 · 59/23 |
| rail (overcharge) | 50/11 · 39/8 · 30/6 | 30/11 · 23/8 · 17/6 | 20 · 14 · 13 | 24/10 · 19/6 · 16/5 | 26/13 · 23/11 · 16/6 | 56/21 · 46/16 · 33/13 |
| grill (tick) | 69 · 53 · 44 | 40 · 31 · 26 | 27 · 22 · 16 | 37 · 28 · 24 | 39 · 30 · 25 | 77 · 63 · 50 |
| mortar (direct) | 111/27 · 82/19 · 64/14 | 64/23 · 49/19 · 37/13 | 44 · 33 · 26 | 61/22 · 43/17 · 35/12 | 63/30 · 48/23 · 36/18 | 129/50 · 96/39 · 72/28 |
| sledge swing | 101 · 82 · 67 | 60 · 50 · 40 | 42 · 34 · 28 | 54 · 45 · 36 | 58 · 48 · 39 | 115 · 94 · 77 |
| sledge slam | 81 · 66 · 54 | 48 · 39 · 32 | 33 · 27 · 23 | 44 · 36 · 29 | 47 · 39 · 32 | 93 · 77 · 62 |
| boomerang (per pass) | 180 · 147 · 120 | 107 · 88 · 71 | 75 · 61 · 49 | 97 · 80 · 64 | 104 · 85 · 69 | 206 · 169 · 136 |
| pete-bot | 150 · 123 · 100 | 90 · 74 · 60 | 62 · 51 · 42 | 81 · 66 · 54 | 87 · 72 · 58 | 172 · 141 · 114 |

#### Sustained single-target DPS (body, incl. reload) T0 / T2 / T4
| Weapon | DPS |
|---|---|
| carbine | 171 / 223 / 282 |
| nailer | 136 / 176 / 222 |
| cryo12 (8x14) | 127 / 166 / 210 |
| tesla (tick) | 114 / 147 / 192 |
| slide rule | 145 / 186 / 240 |
| revolver | 113 / 146 / 194 |
| whistle | 41 / 50 / 62 |
| rail (tap) | 146 / 185 / 236 |
| rail (overcharge) | 243 / 310 / 388 |
| grill (tick) | 172 / 222 / 276 |
| mortar (direct) | 107 / 141 / 186 |
| sledge swing | 119 / 145 / 179 |
| sledge slam | 148 / 180 / 222 |
| boomerang (per pass) | 67 / 81 / 100 |
| pete-bot | 80 / 98 / 120 |

### 1a. Ammo budget per full refill (T0, single target, body)

| Weapon | Damage per refill | Comment |
|---|---|---|
| Carbine | 252 rds × 24 = **6,050** | Fine. Starter. |
| Coil Nailer | 126 × 34 = 4,280 | Less than the carbine *and* worse DPS |
| Cryo-12 | 56 × 112 = 6,270 | Setup weapon, fine |
| Tesla / Slide rule / Sledge / Boomerang | ∞ | Tesla's infinite budget plus chains makes it the "never refill" pick |
| Revolver | 42 × 85 (+chamber) ≈ 4,500 | Low for a 1,100 BB weapon |
| Train-Whistle | 18 blasts × 160 = **2,880** per target | Cone helps, but it can't meaningfully touch a boss (100–300 s TTK) |
| Railgun | 30 × 468 (overcharge) = **14,040** | Best boss weapon by far. Pierce 3 on top. |
| Grill | 800 fuel × 14 = 11,200 | Plus briquettes. 8 m range is its real cost. |
| Drum Mortar | 20 × 180 = 3,600 per target | Per target in a 5 m AoE, so ×3–4 in practice |
| Pete-Bot | ≈3,600 per deploy (80 DPS × 45 s) | Plus taunt. 60% uptime. |

### 1b. Crowd value (estimated targets hit per shot × single-target DPS)

| Weapon | Hits | Effective crowd DPS T0 | Note |
|---|---|---|---|
| Tesla | 1 + 2 chains @ ×0.6 ≈ 2.2 | ~250 | Plus a 0.75 s stun after a 3 s hold |
| Grill | 8 m cone ≈ 2–3 | ~350–500 | Plus briquette DoT 100/robot. Melts fodder. |
| Drum Mortar | 5 m AoE ≈ 3 | ~320 | Plus hatch ×2.5 and reveal |
| Train-Whistle | 40° cone 18 m ≈ 4 | ~160 sustained, 3 × 640 burst | Knockback / stagger < 1000 HP are the real value |
| Railgun | pierce 3 ≈ 2 in lanes | ~480 | |
| Sledge slam | 2.5 m full, falls off to 6 m ≈ 3 | ~400 | |
| Boomerang | up to 4 each way ≈ 3 | ~200 | Too weak; see P1 |
| Coil Nailer alt (Arc-Pin) | 2 nails, chains 3 @ 10 m | ~45 × 4 per 0.45 s ≈ 400 burst | The nailer's only real niche |

### 1c. Gadgets — value per use (T0)

| Gadget | Per-use value | BB per use | Verdict |
|---|---|---|---|
| Textbook Grenade | 120 dmg r6 (one-shots fodder in radius) + **Overwhelmed ×1.25 / 30% slow / 6 s**. With 4 players at ~200 DPS that's ≈ 1,200 bonus team damage, or ≈ 300 vs a boss (×1.10 / 3 s). | 133 | Good, fair |
| Bluelight EMP | 95 dmg r12 + **8 s stun on everything, bosses included** + opens hatches + drops drones. One EMP = 8 s of zero boss pressure plus free hatch ×2.5 shots. | 250 | **Overtuned vs bosses.** Grad (+20% team dmg during the stun) makes it the best item in the game. |
| Detour Wall | 1,200 HP block for 40 s, 1.5 s stun on contact (bosses half) | 225 | Good, niche. Grad 80 s is strong but fine. |
| Pete-Bot | ≈3,600 dmg + 10 m taunt 3 s / 15 s per 75 s cycle | 1,500 once (refill 0) | Fine. Solo gets a free one, which is a good solo-assist design. |

## 2. Role clarity, dominated weapons, progression

| Weapon | Role | Verdict |
|---|---|---|
| Zucrow Carbine (starter) | Generalist / shields (plasma) | **Best general sustained DPS in the game at 0 BB** (171 → 282). It's a starter, yet it beats 5 shop weapons. Fine as a baseline; the shop has to beat it. |
| Coil Nailer 2K1 (600) | Crowd control via Arc-Pin stun-chain + frozen ×3 | **Dominated** as a primary (136 vs 171 DPS, less ammo). Needs a damage bump to have a reason to exist past Arc-Pin. |
| Cryo-Scatter 12 (900) | Setup / freeze / brittle enabler | Clear niche. **Too good in co-op**: one blast freezes (2 stacks), with no freeze cooldown → permanent ×3 for teammates. |
| Tesla Arc Rifle (1,400) | Crowd chain, infinite ammo, stun | Clear niche. Middling single-target, which is fine. |
| Slide-Rule Sidearm (starter) | Precision, infinite | Great; headshot refunds reward skill. 420 DPS all-headshot. |
| Grade-Curve Revolver (1,100) | Precision burst | **Dominated by the free slide rule** in body and headshot DPS. 85 damage doesn't one-shot a 90 HP delivery bot, and the 2.7 s real reload hurts. |
| Train-Whistle Cannon (2,200) | Crowd control: knockback / shield strip / stagger | Niche is clear (control, not damage), but **ammo (15 reserve) and 4 s regen** make it feel empty after one fight. |
| Lorentz Railgun (2,600) | Boss killer / piercing | **No-brainer for bosses**. Overcharge (×1.8 for +0.17 s) dominates tap fire, so tap is a trap. 14 k damage per refill. |
| Tailgate Grill (1,900) | Close crowd + support (smoke heal, clears cryo) | Strong and distinct. The 8 m range is a real cost. OK. |
| Drum Mortar (2,000) | Indirect AoE / hotbox opener / reveal | Clear niche. Fine. |
| Boilermaker Sledge (starter) | Melee crowd + frozen-hit rivets | Good. Slam is the right button. |
| Unfinished-P Boomerang (1,300) | Ranged melee multi-hit | **Weakest weapon in the game** (67 DPS per target). Senior Scope Creep (35 m) *lowers* DPS by lengthening the flight. |
| Pete-Bot | Support / taunt | Clear |
| Textbook / EMP / Detour | Team debuff / hard CC / zoning | Clear. EMP is too strong on bosses. |

**Starter → shop progression.** Of the T0 shop weapons, only the Railgun, Grill and Cryo (setup) are clear upgrades over the free kit. Nailer, Revolver and Boomerang are strictly or practically worse than a starter. A first-wave 600 BB Nailer purchase feels like a downgrade, which is bad for new players. Duplicate drops up to Junior mean T2 starters (carbine T2 223 DPS) outclass most T0 shop weapons too.

## 3. Rarity scaling & mod sanity — compounding exploits

The pipeline is multiplicative: `base × tier (≤1.5) × mod (overclocked_coil 1.12) × Overwhelmed (1.25) × marked (1.10) × crit (Squirrel's Foot) × weakpoint (2–3) × brittle (×3, kinetic/railgun) [× plasma 1.5 vs shield]`.

| Combo | Per hit | Notes |
|---|---|---|
| Railgun T4, overcharge, coil, Textbook, weakpoint, brittle | 260 × 1.5 × 1.8 × 1.12 × 1.25 × 2 × 3 ≈ **5,900** | Kills **any elite at 5p**, more than Gridiron's 4,200 hull, ~65% of Hydra's. Two players can loop it with Cryo-12 freezing every 0.6 s. |
| Revolver T4 6th chamber, brittle | 85 × 1.5 × 2.5 × 3 ≈ 956 (×1.25 OW = 1,195) | The 6th chamber *replaces* the weakpoint mult, so it's capped. Fine. |
| Sledge slam on frozen | 220 × 1.5 × 3 = 990 AoE + rivets | Melee + cryo synergy is intended and fun. OK, but bosses shouldn't be in the loop. |
| Carbine + Cryo Core mod | 630 rpm × 0.3 stacks → freezes in ~7 hits | A *primary* that self-freezes, then nailer/railgun teammates ×3. Cryo Core at 700 BB is the real enabler. |
| EMP-Grad on a boss | ×1.2 for **8 s** + 8 s stun | Better than Textbook's boss value (×1.10 / 3 s) and also *overwrites* it. |

**Structural problems:**

1. **Shatter has no internal cooldown and bosses mostly don't resist brittle.** Only Gridiron (speed scale 0.4, 3 s shatter stagger) and Hydra (cryo → stumps) react. `brittle_frozen_speed_scale` defaults to 0, a full AI lock for 6 s.
2. **EMP stun isn't reduced on bosses.** Overwhelmed is the *only* status with boss reduction.
3. **Overwhelmed is one meta slot, last writer wins.** Weaker applications overwrite stronger ones (EMP-Grad 1.2 replaces Textbook 1.25 and clears its slow).
4. **`source == null` double-dips Overwhelmed.** Both WeaponContext and EnemyBase apply it: ×1.5625 instead of ×1.25.
5. **Shield split runs twice.** WeaponContext pre-inflates by shield_mult, then EnemyBase splits again, so roughly a third of plasma_core's shield bonus bleeds into hull. Minor, but it's a bug.
6. **Crit is dead content.** Base crit chance is 0, so `crit_mult` in every def only matters with Squirrel's Foot (+5%), and it then stacks *on top of* weakpoint. Either give precision weapons base crit or delete the key from the UI.
7. **Tier scaling itself is sane.** ×1.5 damage / ×1.4 mag at T4 gives ~1.65× sustained, and mod slots 1/1/2/2/3 are fine. The problem is the cross-system statuses, not rarity.

## 4. Prices vs economy

Income (Economy.gd + ECONOMY_TUNING sim, p50, 2–3p):

- **Start and pace:** 300 starting, **~230–250 BB/min**.
- **Payouts:** objective 200, sector 500, rest stop 250, raid 100, mid-boss 900 (GDD: 1,500), no-down 200.
- **Kills:** bounties ×0.25, so 1–23 BB per kill.
- **Cumulative earnings:** ~1,850 by end of Sector A (7.5 min), ~3,900 pre-mid-boss, **~7,000 per full run** (short ~3,900, dead-run ~9,400).
- **Pace in waves:** about one rest-stop capture wave ≈ 290 BB.

Prices are `base × price_mult [1, 1.4, 2, 3, 4.5]`. Bench upgrades are flat: Junior → Senior 1,500, Senior → Grad 3,000.

| Weapon | T0 | T2 | T4 (shop) | Waves (~290) to afford T0 / T2 / T4 | Junior + bench to Grad |
|---|---|---|---|---|---|
| Carbine (tiered) | 500 | 1,000 | 2,250 | 2 / 3.5 / 8 | 5,500 |
| Slide rule (tiered) | 400 | 800 | 1,800 | 1.5 / 3 / 6 | 5,300 |
| Sledge (tiered) | 450 | 900 | 2,030 | 1.5 / 3 / 7 | 5,400 |
| Coil Nailer | 600 | 1,200 | 2,700 | 2 / 4 / 9 | 5,700 |
| Cryo-12 | 900 | 1,800 | 4,050 | 3 / 6 / 14 | 6,300 |
| Revolver | 1,100 | 2,200 | 4,950 | 4 / 8 / 17 | 6,700 |
| Boomerang | 1,300 | 2,600 | 5,850 | 4.5 / 9 / 20 | 7,100 |
| Tesla | 1,400 | 2,800 | 6,300 | 5 / 10 / 22 | 7,300 |
| Pete-Bot | 1,500 | 3,000 | 6,750 | 5 / 10 / 23 | 7,500 |
| Grill | 1,900 | 3,800 | 8,550 | 6.5 / 13 / 29 | 8,300 |
| Mortar | 2,000 | 4,000 | 9,000 | 7 / 14 / 31 | 8,500 |
| Whistle | 2,200 | 4,400 | 9,900 | 7.5 / 15 / 34 | 8,900 |
| Railgun | 2,600 | 5,200 | **11,700** | 9 / 18 / **40** | **9,700** (cheaper than T3 shop at 7,800 + 3,000) |
| Textbook ×3 / EMP ×2 / Detour ×2 | 400 / 500 / 450 | ×2 | ×4.5 | 1.5 / 2 / 1.5 at T0 | — |

**Findings:**

- **T0 heavies are reachable around Sector A's end (~1,850–2,600). That's good pacing.**
- **T4 shop prices are unreachable** for every non-starter weapon (2,700–11,700 vs ~7,000 lifetime income, before ammo and gadgets). A Grad item should be a *drop/bench dream*, not a shop SKU nobody buys.
- **The flat bench cost compresses the curve:** cheap weapons pay the same 4,500 to go Junior → Grad as the Railgun. Railgun T2 + bench is a 4,500 "discount" compared with T4 in the shop.
- **Lucky Gold Rivet (800 BB, +15% kill BB)** never pays back. Kill BB is ~1–6 per kill after ×0.25, so +15% is roughly +0.5 BB per kill, meaning ~1,600 kills to break even.
- **Ammo refill 150 is fine** for normal weapons, but the Whistle (2,880 damage per refill) and Mortar burn it fastest.

## 5. Fun / wit pass

The voice is strong. Office Hours, Dean's List, Kirchhoff's Law, Ice Cream Social, Brain Freeze, Show Your Work, Log-Log Scale, Rush Hour ("The 5:15 express does not wait."), Merge Conflict ("You resolved it by force-pushing."), Scope Creep, SafeWalk, Lane Closure and Indefinitely Delayed are all funny *and* say what they do. Keep them.

Weak lines, with rewrites (keep the mechanic sentence first, joke second):

| Perk (key) | Current | Proposed `desc` |
|---|---|---|
| train_whistle_cannon `perks.grad` "Freight Priority" | "Becomes a 30 m line." | "The cone becomes a 30 m × 3 m line that blows through everything in it. Freight has right-of-way; you are not freight." |
| unfinished_p_boomerang `perks.grad` "Finished P" | "Splits into 3." | "Each throw splits into 3 boomerangs that all come back. After 140 years, someone finally finished the P." |
| lorentz_railgun `perks.grad` "Thesis Defense" | "A kill refunds the round." | "Killing with a shot refunds that round. Your committee has no further questions." |
| coil_nailer_2k1 senior "Lab Partner" (if desc lacks numbers) | — | Make sure it reads "Arc-Pin chains to 4 targets instead of 3. Finally, a lab partner who does the work." |
| lucky_gold_rivet (mod) | +15% kill BB | If kept: "+15% Boiler Bucks from kills. Statistically worthless, spiritually priceless." (honest wit if the numbers stay bad). Better: change the mechanic (see P1). |

Flavor suggestions (P2): the Revolver could lean into "curve" more (e.g. 6th-chamber hit callout "*Curved to a B+*"). A Thesis Defense kill could pop a "*Passed with revisions*" toast.

## 6. Change list (prioritized)

### P0 — broken

| # | Where / key | Change | Reason |
|---|---|---|---|
| 1 | EnemyBase brittle (code, enemy team) | Add `brittle_shatter_icd_sec` = 4.0 per target, and for bosses set `brittle_frozen_speed_scale` = 0.5 with shatter ×1.5 (not ×3) | Infinite ×3 refreeze loop trivializes bosses in co-op |
| 2 | EnemyBase stun / `bluelight_emp.params` (code + JSON) | Boss stun ×0.25 (8 s → 2 s); EMP-Grad `boss_mult` 1.2 → 1.10, `boss_sec` 8 → 4 | Only Overwhelmed is boss-reduced. EMP gives 8 s of free boss + ×1.2. |
| 3 | WeaponContext / EnemyBase Overwhelmed meta (code) | On re-apply keep `max(mult)` and `max(remaining)`; never clear an existing slow | EMP-Grad overwrites Textbook's ×1.25 + slow |
| 4 | EnemyBase `_apply_damage_impl` (code) | Skip Overwhelmed when WeaponContext already applied it (`source == null` path) | Double ×1.25 |
| 5 | `catalog.gd` TIERS `price_mult` | `[1.0, 1.4, 2.0, 2.6, 3.4]` **or** hide T3/T4 from the shop (drops + bench only) | T4 costs 2,700–11,700 vs ~7,000 lifetime income |

### P1 — important

| # | Key | New value | Reason |
|---|---|---|---|
| 6 | `coil_nailer_2k1.damage` | 34 → **42** | 136 → ~168 DPS. Stops being worse than the free carbine. |
| 7 | `grade_curve_revolver.damage` | 85 → **95** | Body one-shots 90 HP delivery bots; 6-round cylinder kills a sentry |
| 8 | `grade_curve_revolver.params.reload_per_round` (+ `single_load_sec`, `reload_sec` 2.0 → 2.1) | 0.45 → **0.35** | Real reload 2.7 s → 2.1 s. Lifts sustained above the slide rule. |
| 9 | `lorentz_railgun.params.overcharge_mult` | 1.8 → **1.55** | Overcharge stays best but stops making tap pointless (−14% boss DPS) |
| 10 | `lorentz_railgun.reserve` | 25 → **20** | 14 k damage per refill is ~2× any other gun's budget |
| 11 | `train_whistle_cannon.params.charge_regen_sec` | 4 → **3**; `reserve` 15 → **24** | Control weapon runs dry after one fight (2,880 damage per refill) |
| 12 | `unfinished_p_boomerang.damage` / `params.back_damage` | 70 → **90** each | 67 → ~86 DPS per target. Weakest weapon at 1,300 BB. |
| 13 | `unfinished_p_boomerang` senior overrides `range_m` | 35 → **25** (keep 6 hits each way) | 35 m *lowers* DPS; a Senior perk shouldn't be a downgrade |
| 14 | `mods.json lucky_gold_rivet` | price 800 → **300** and `bb_kill_mult` → flat `bb_per_kill` +3 | Never pays back with ×0.25 bounties |
| 15 | `cryo_scatter_12.params.cryo_per_pellet` | 1 → **0.5** (a full blast still freezes non-bosses with ≥4 pellets) | Reduces the free 1-pull freeze for brittle chaining; pairs with P0 #1 |
| 16 | `catalog.gd` bench `upgrade_price` | Scale with base: Junior → Senior = `0.6 × base`, Senior → Grad = `1.2 × base` (min 1,000 / 2,000) | Flat 1,500 / 3,000 makes cheap weapons' Grad overpriced and the Railgun's a steal |

### P2 — nice

- Rewrite the three Grad descs as in §5.
- Fix the double shield split in WeaponContext/EnemyBase (plasma_core bleed into hull).
- Give precision weapons a base `crit_chance` (slide rule / revolver 0.05) or hide `crit_mult` from the UI.
- Sync `grade_curve_revolver.reload_sec` with the real single-load total so the HUD doesn't lie.
- Update GDD §2 enemy HP range (30–900) and payout numbers (mid-boss 900) to match code.
- `drum_mortar.reload_sec` 2.8 → 2.5 *if* playtests feel slow. It's fine on paper.
