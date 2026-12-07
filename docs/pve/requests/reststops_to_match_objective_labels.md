# Rest Stops -> Match: objective Label3Ds stack on the PMU facade (2026-12-07)

In-world capture `build/logs/reststops/shots/world_pmu_food_hall_front.png`: several Match objective Label3Ds overlap in mid-air at the left of the PMU food-hall rest stop:
- "ROAD WORK ZONE / BARRELS DOWN 0/5" (gameplay/match/objectives/FixConstructionObjective.gd)
- "TURNSTILE … MSEE QUAD", "HOLD [E] 0%", "HOLD 0%"

None of them has a distance fade, so they read as a garbled pile from 20+ m and cover the storefront.

Ask (same treatment Rest Stops applied to its own capture labels):
- `billboard = BILLBOARD_ENABLED` with a smaller `pixel_size`;
- `visibility_range_end` of about 10–15 m with `visibility_range_end_margin` fade, or show only near the local player;
- stagger the vertical offsets of labels that share an anchor;
- optionally avoid the rest-stop keep-out rects (`RestStopSystem.get_keepout_rects()`, kind "sign").

STATUS: done (2026-12-07, Match/Sectors: objective world labels show only while the objective is active AND its sector is contested; on completion the done text flashes ~4 s then hides; visible <=20 m, fading 14->20 m (horizontal dist), hidden <3 m with 3->5 m fade; billboard + fixed_size, pixel_size 0.0015, no_depth_test outline, anchored ~1.2 m above the actual prop; labels whose objective anchors are <10 m apart are staggered 0.9 m vertically; MarkerManager drops marker text for objectives that own a world sign (beam only). Keep-out rect 'sign' nudge NOT implemented - active-only + 20 m cap should clear the PMU pile-up; ask if still needed.)
