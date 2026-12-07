extends RefCounted
## Maps stops.json `signage.style` → storefront builder script and builds it (REST STOPS team).
## Usage: var anchors: Dictionary = StorefrontRegistry.build_for(parent, stop_dict)
## Builders expose: static func build(parent: Node3D, stop: Dictionary) -> Dictionary (anchors, CONTRACT §5).

const KIT_PATH := "res://gameplay/reststops/storefronts/StorefrontKit.gd"
const BUILDERS := {
	"dining_court": "res://gameplay/reststops/storefronts/DiningCourtFront.gd",
	"brand": "res://gameplay/reststops/storefronts/BrandFront.gd",
	"hfs_retail": "res://gameplay/reststops/storefronts/HfsRetailFront.gd",
	"food_hall": "res://gameplay/reststops/storefronts/FoodHallFront.gd",
}
const STYLE_TO_BUILDER := {
	"ford": "dining_court", "wiley": "dining_court", "earhart": "dining_court",
	"hillenbrand": "dining_court", "windsor": "dining_court",
	"chickfila": "brand", "starbucks": "brand", "panera": "brand", "qdoba": "brand",
	"aubonpain": "brand", "walkons": "brand", "jerseymikes": "brand", "saxbys": "brand",
	"on_the_go": "hfs_retail", "petes_za": "hfs_retail", "onebowl": "hfs_retail",
	"sushi_boss": "hfs_retail", "burrow": "hfs_retail", "famous_franks": "hfs_retail",
	"scoops": "hfs_retail", "harrison_grill": "hfs_retail",
	"pmu_food_hall": "food_hall",
}
const KIND_TO_BUILDER := {
	"dining_court": "dining_court", "brand": "brand", "cafe": "brand",
	"hfs_retail": "hfs_retail", "food_hall": "food_hall",
}


static func builder_path_for(stop: Dictionary) -> String:
	var signage: Dictionary = stop.get("signage", {}) if stop.get("signage", {}) is Dictionary else {}
	var style: String = str(signage.get("style", ""))
	var key: String = str(STYLE_TO_BUILDER.get(style, KIND_TO_BUILDER.get(str(stop.get("kind", "")), "brand")))
	return str(BUILDERS.get(key, ""))


## Builds the storefront for `stop` under `parent` and returns anchors (always complete; defaults filled in).
static func build_for(parent: Node3D, stop: Dictionary) -> Dictionary:
	var kit: GDScript = load(KIT_PATH)
	var anchors: Dictionary = kit.default_anchors()
	var path: String = builder_path_for(stop)
	var built: bool = false
	if not path.is_empty() and ResourceLoader.exists(path):
		var scr: Variant = load(path)
		if scr is GDScript and (scr as GDScript).can_instantiate():
			var res: Variant = (scr as GDScript).call("build", parent, stop)
			if res is Dictionary:
				for k: Variant in (res as Dictionary).keys():
					anchors[k] = res[k]
				built = true
	if not built:
		_build_fallback(kit, parent, stop)
	return anchors


## Minimal but readable generic storefront used when a builder is missing or failed.
static func _build_fallback(kit: GDScript, parent: Node3D, stop: Dictionary) -> void:
	var signage: Dictionary = stop.get("signage", {}) if stop.get("signage", {}) is Dictionary else {}
	var cols: Dictionary = signage.get("colors", {}) if signage.get("colors", {}) is Dictionary else {}
	var primary: Color = kit.color(cols.get("primary", ""), Color(0.81, 0.73, 0.57))
	var secondary: Color = kit.color(cols.get("secondary", ""), Color(0.1, 0.1, 0.1))
	var accent: Color = kit.color(cols.get("accent", ""), Color(1, 1, 1))
	var neon_c: Color = kit.color(cols.get("neon", ""), Color(1.0, 0.3, 0.3))
	var title: String = str(signage.get("title", stop.get("display_name", "Rest Stop")))
	var subtitle: String = str(signage.get("subtitle", ""))
	kit.sign_board(parent, title, subtitle, Vector3(0, 4.2, 0.25), 7.0, 1.4, secondary, primary, accent)
	kit.awning(parent, 7.5, 2.4, 3.3, 0.8, primary, accent, true)
	kit.neon(parent, "OPEN", Vector3(-2.6, 2.0, 0.12), 0.45, neon_c)
	kit.counter(parent, 3.2, Vector3(0, 0, 4.0), primary.darkened(0.3), accent)
	var lines: Array = stop.get("menu_board", []) if stop.get("menu_board", []) is Array else []
	kit.menu_board(parent, "MENU", lines.slice(0, 6), Vector3(2.2, 1.6, 3.6), 1.4, 1.5, primary, primary)
	kit.table_set(parent, Vector3(-3.5, 0, 9.0), accent, secondary, 4, primary)
	kit.table_set(parent, Vector3(3.5, 0, 9.0), accent, secondary, 4, primary)
