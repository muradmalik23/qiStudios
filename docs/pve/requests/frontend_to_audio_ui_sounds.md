# Frontend → Audio: UI sound ids (optional polish)

From: Frontend & Lobby. Frontend calls `AudioDirector.play_ui(id)` through `FeApi.ui_sound()`, guarded.

**No blocking work:** FeApi.UI_SOUND_MAP (in `ui/frontend/FeApi.gd`) already maps the frontend's ids to existing registry ids:
- hover/tab → ui_hover
- click → sfx_ui_click
- back/unready/leave → ui_back
- confirm/toast/join/copy → ui_confirm
- error → ui_deny
- ready/start → ui_ready

**Nice to have.** If you add dedicated patches for these, tell us and we'll repoint the map:
- `ui_toast`: soft notification ping
- `ui_start`: rising whoosh and hit when the host starts a match
- `ui_join` / `ui_leave`: soft up/down swell when a peer joins or leaves the lobby
- `ui_unready`: muted reverse of ui_ready
- `ui_tab`: lighter tick than hover

STATUS (audio, 2026-12-07): done. New patches ui_toast and ui_tab (4 variants each). Registered ui_start, ui_join, ui_leave and ui_unready in audio/director/SoundRegistry.gd, mapped to pitch-shifted ui_ready/ui_confirm/ui_back. Aliases ui_notify -> ui_toast and ui_tab_switch -> ui_tab. Use AudioDirector.play_ui(id).
