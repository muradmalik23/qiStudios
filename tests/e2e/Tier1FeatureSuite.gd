extends "res://tests/e2e/E2ETestBase.gd"

# Tier 1 Feature Coverage Aggregator Suite (Happy Path — F01 through F24).
# Delegates execution to the 4 modular Tier 1 domain suites via E2ETestBase.add_sub_suite().


func get_suite_name() -> String:
	return "Tier1FeatureSuite"


func get_tier() -> int:
	return 1


func register_tests() -> void:
	add_sub_suite("res://tests/e2e/t1_engine_world.gd")
	add_sub_suite("res://tests/e2e/t1_campus_systems.gd")
	add_sub_suite("res://tests/e2e/t1_combat_vehicles.gd")
	add_sub_suite("res://tests/e2e/t1_campaign_advisor_ui.gd")
