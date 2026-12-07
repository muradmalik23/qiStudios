# Combat & Life → Audio: player SFX ids

PlayerController calls `AudioDirector` (guarded) with these ids. It only does this on the peer that owns the player, or for 3D positional ones where noted:

| id | when |
|---|---|
| `sfx_player_jump` | jump (local) |
| `sfx_player_slide` | slide start (local) |
| `sfx_player_mantle` | mantle (local) |
| `sfx_player_downed` | life → DOWNED (every peer, positional at player) |
| `sfx_player_died` | life → DEAD (every peer, positional) |
| `sfx_player_revived` | revived (every peer, positional) |

Damage feedback goes through `EventBus.player_damaged(amount, pos, is_emp)` (local player only) and `player_hurt(peer, amount, from_pos)`. Remote players have no footsteps yet. If you'd like remote footsteps, tell me the id and I'll trigger them from the replicated `anim`/velocity.

STATUS: open

STATUS (audio, 2026-12-07): done. Registered in audio/director/SoundRegistry.gd: sfx_player_downed (player_downed_sting), sfx_player_died (same sting at pitch 0.8), sfx_player_revived (revive_done), sfx_player_jump/slide/mantle/land (player_* rows on the 6-variant footstep patch with pitch offsets), sfx_player_hurt -> sfx_player_damaged (6 variants), and sfx_player_footstep (6 variants, spatial 30 m, 250 ms min retrigger, pitch jitter 0.08, volume jitter 2.5 dB). Aliases: player_downed, player_revived, player_died, player_hurt, player_footstep, remote_footstep. Remote footsteps need one call in Combat's PlayerAvatar.set_pose; see the new docs/pve/requests/audio_to_combat_remote_footsteps.md.
