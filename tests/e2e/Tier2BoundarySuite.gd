extends "res://tests/e2e/E2ETestBase.gd"

# Tier 2 Boundary, Corner & Negative/Robustness Aggregator Suite (F01 through F24).
# Delegates execution to the 4 modular Tier 2 domain suites via E2ETestBase.add_sub_suite().


func get_suite_name() -> String:
	return "Tier2BoundarySuite"


func get_tier() -> int:
	return 2


func register_tests() -> void:
	add_sub_suite("res://tests/e2e/t2_engine_world.gd")
	add_sub_suite("res://tests/e2e/t2_campus_systems.gd")
	add_sub_suite("res://tests/e2e/t2_combat_vehicles.gd")
	add_sub_suite("res://tests/e2e/t2_campaign_advisor_ui.gd")
