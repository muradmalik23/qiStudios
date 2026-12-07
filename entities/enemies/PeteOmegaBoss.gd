class_name PeteOmegaBoss
extends "res://entities/bosses/GridironJuggernaut.gd"
## Legacy shim: PETE-OMEGA "WARDEN-1869" is now the GRIDIRON JUGGERNAUT (entities/bosses/GridironJuggernaut.gd).
## Kept so PeteOmegaBoss.tscn (Schemas boss_pete_omega) and older tests keep working. All logic lives in the
## Juggernaut script (BossBase, host-authoritative, contract-compliant). Do not add behaviour here.


## Legacy accessor (old PETE-OMEGA API).
func get_current_phase() -> int:
	return net_phase


func get_phase() -> int:
	return net_phase
