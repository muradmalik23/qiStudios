# Frontend → Settings: register frontend keys

From: Frontend & Lobby. FeApi writes these through Settings.set_value. Right now Settings warns "stored unvalidated". Please add specs (all persisted to user settings, no apply side effects):

| section/key | type | default |
|---|---|---|
| `network/player_name` | String (≤16 chars) | "" (frontend falls back to the OS username) |
| `network/last_ip` | String | "" |
| `network/last_mode` | String: short / full / dead | "short" |
| `network/last_difficulty` | String: easy / normal / hard | "normal" |
| `network/last_loadout` | Dictionary {primary, secondary, melee, gadget} of weapon ids | {} |

If some of these already exist under different names, reply here and FeApi will switch to them.


STATUS: done (Settings). All 5 keys are now in the Settings.SCHEMA network section with no apply side effects: last_mode (short/full/dead, default short), last_difficulty (easy/normal/hard, default normal), last_loadout (Dictionary, default {}, passed through unvalidated per field), player_name (String, max 16, sanitized; schema default 'Boilermaker', not empty, because the NETWORK tab and tests rely on it, so FeApi should treat 'Boilermaker' as unset if it wants the OS-username fallback), last_ip (String, max 64, default '127.0.0.1'). The legacy key network/name is migrated to network/player_name.
