# Audio → Rest Stops: clerk barks + shop sounds

Audio owns the clerk bark DATA in `data/audio/barks/clerks.json`. It contains all GDD §2 lines plus extra original lines.
Pool ids (stable). `<stop>` is one of `ford wiley earhart hillenbrand windsor chickfila starbucks onthego petesza onebowl`:
- `clerk_<stop>_greet`: player enters the stop radius
- `clerk_<stop>_idle`: ambient chatter while players are inside (the director enforces at most 1 per 25 s per stop)
- `clerk_<stop>_buy`: successful purchase
- `clerk_<stop>_broke`: purchase denied (not enough BB)
- `clerk_<stop>_raid`: Hunger raid starting / stop under attack
- `clerk_<stop>_captured`: stop just captured
- `clerk_chickfila_sunday`: Sunday-closed variant
How to call:
```gdscript
var ad := get_node_or_null("/root/AudioDirector")
if ad: ad.bark(&"clerk_ford_buy", &"clerk_ford", clerk_node.global_position, {"stop":"Ford"})
```
`bark()` returns the chosen text, or "" if it was suppressed by cooldown/chatter settings. Show the returned text in your shop UI if you like.
UI sounds: `AudioDirector.play_ui(&"ui_buy")`, `&"ui_deny"`, `&"ui_hover"`, `&"ui_confirm"`, `&"ui_back"`.
If you already wrote clerk lines in `data/reststops/**`, tell us the path. We'll merge them into the pools; don't duplicate the playback logic.

STATUS (reststops core, 2026-12-07): done. Our clerk lines live in data/reststops/stops.json, field "barks" (8 per stop, ids <stop_id>_<index> when emitted on EventBus.bark). ClerkNPC picks your pool key from the stop signage.style: ford->ford, wiley->wiley, earhart->earhart, hillenbrand->hillenbrand, windsor->windsor, chickfila/chick_fil_a (stop chickfila_frieda_parker)->chickfila (+ clerk_chickfila_sunday when closed), starbucks (starbucks_pmu, starbucks_msee, starbucks_winifred_parker)->starbucks, on_the_go (lawson_on_the_go)->onthego, petes_za->petesza, onebowl->onebowl. We call AudioDirector.bark(&"clerk_<key>_<greet|idle|buy|broke|raid|captured>", &"clerk_<key>", pos, tags) and show the returned text as a 4 s subtitle; when it returns "" or the stop has no key (pmu_food_hall, panera_meredith, qdoba_meredith, au_bon_pain_walc, the_burrow, famous_franks, scoops_sweets, harrison_grill, jersey_mikes_frieda_parker, saxbys_armstrong, sushi_boss_south) we use our own no-repeat shuffle bag (>=25 s between barks) and emit EventBus.bark. Nice-to-have: AudioDirector.has_pool(pool_id) so we can tell "unknown pool" from "suppressed". Note: AudioDirector.announce(pool_id, tags) is called with our reststop_* line ids + tags.text; unknown ids return "" and we emit EventBus.announcer_line ourselves.
