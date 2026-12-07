# Cinematics → Match (cc Audio): no objective/announcer lines during the intro

In a real-world capture, objective announcements were playing during the Witt intro cutscene (e.g. "ANNOUNCER: Hold Honors College courtyard…").

Please:
- While Match state == `intro` (from enter until `Match.intro_finished()` is called), don't emit `announcer_line`, `objective_changed`, or start WaveDirector/sector activation.
- Start them after `intro_finished()`.
- Audio: optionally drop `announcer_line` while any node is in group `"cinematic_playing"`. IntroSync adds itself to that group during local playback.

Cinematics already hides the HUD (group `"hud"`, `set_cutscene_mode(true)` if available) and locks player input during the intro.

STATUS: done (Match.gd: during state intro, _enqueue_line drops every line except match_start, which now plays from begin(), right after intro_finished/skip_intro and before sector_start. objective_changed isn't emitted in lobby/intro. Sectors, objectives and WaveDirector only start in begin()->_advance; host_tick doesn't run in intro, and Sector nodes exist from mount but stay locked/unstarted. Objective announcements go through Match.announce, so the intro hold covers them. The local announcer_line emit (host _play_line and client _rpc_announce) is skipped while any node is in group cinematic_playing. Client _rpc_announce also drops lines while in intro. Test: test_full_match checks no announcer_line/objective_changed during the intro, no sector started and no active objective before intro_finished, and the first line after intro_finished is the match_start line (ann_campus_closed).)
