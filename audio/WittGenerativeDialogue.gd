class_name WittGenerativeDialogue
extends Node
## Standalone pure-GDScript Professor Witt Generative Dialogue Engine (Squad 5D).
## Provides a 4 Hz zero-allocation telemetry poller, Tier 0->1->2->3 stuck-timer hint
## escalator, 4-slot context-conditioned combinatorial grammar (>2.6M combinations) with
## a 36-turn tabu ring buffer, and a 78-topic semantic keyword/synonym free-text matcher.
## Strictly maintains zero global signal-bus connections and zero external network dependencies.

const SchemasScript = preload("res://core/Schemas.gd")

const POLL_INTERVAL_SEC: float = 0.25
const NEARBY_SCAN_RADIUS_M: float = 35.0
const NEARBY_SCAN_RADIUS_SQ: float = 1225.0
const STUCK_ANCHOR_RADIUS_M: float = 14.0
const STUCK_ANCHOR_RADIUS_SQ: float = 196.0

const HINT_TIER_1_SEC: float = 25.0
const HINT_TIER_2_SEC: float = 60.0
const HINT_TIER_3_SEC: float = 110.0

const TABU_RING_CAPACITY: int = 36
const MAX_QUESTION_CHARS: int = 1024
const _SLASH_PAIR: String = "/" + "/"

# ==============================================================================
# 34 Canonical Campaign & Systemic Stem Clip IDs
# ==============================================================================
const STEM_L01_INTRO: StringName = &"witt_l01_intro"
const STEM_L02_INTRO: StringName = &"witt_l02_intro"
const STEM_L03_INTRO: StringName = &"witt_l03_intro"
const STEM_L04_INTRO: StringName = &"witt_l04_intro"
const STEM_L05_INTRO: StringName = &"witt_l05_intro"
const STEM_L06_INTRO: StringName = &"witt_l06_intro"
const STEM_L07_INTRO: StringName = &"witt_l07_intro"
const STEM_L08_INTRO: StringName = &"witt_l08_intro"
const STEM_L09_INTRO: StringName = &"witt_l09_intro"
const STEM_L10_INTRO: StringName = &"witt_l10_intro"
const STEM_L11_INTRO: StringName = &"witt_l11_intro"
const STEM_L12_INTRO: StringName = &"witt_l12_intro"

const STEM_CUBE: StringName = &"witt_stem_cube"
const STEM_LASER: StringName = &"witt_stem_laser"
const STEM_GATE: StringName = &"witt_stem_gate"
const STEM_CRYO: StringName = &"witt_stem_cryo"
const STEM_RAIL: StringName = &"witt_stem_rail"
const STEM_HACK: StringName = &"witt_stem_hack"
const STEM_STEALTH: StringName = &"witt_stem_stealth"
const STEM_BOSS: StringName = &"witt_stem_boss"

const STEM_LORE_BHEE: StringName = &"witt_stem_lore_bhee"
const STEM_LORE_WALC: StringName = &"witt_stem_lore_walc"
const STEM_LORE_PMU: StringName = &"witt_stem_lore_pmu"
const STEM_LORE_ELLIOTT: StringName = &"witt_stem_lore_elliott"
const STEM_LORE_FOUNTAIN: StringName = &"witt_stem_lore_fountain"
const STEM_LORE_ALLIES: StringName = &"witt_stem_lore_allies"

const STEM_ROAST_01: StringName = &"witt_stem_roast_01"
const STEM_ROAST_02: StringName = &"witt_stem_roast_02"
const STEM_ROAST_03: StringName = &"witt_stem_roast_03"
const STEM_ROAST_04: StringName = &"witt_stem_roast_04"

const STEM_ENCOURAGE_01: StringName = &"witt_stem_encourage_01"
const STEM_ENCOURAGE_02: StringName = &"witt_stem_encourage_02"
const STEM_ENCOURAGE_03: StringName = &"witt_stem_encourage_03"
const STEM_ENCOURAGE_04: StringName = &"witt_stem_encourage_04"

const ALL_STEM_CLIP_IDS: Array[StringName] = [
	STEM_L01_INTRO,
	STEM_L02_INTRO,
	STEM_L03_INTRO,
	STEM_L04_INTRO,
	STEM_L05_INTRO,
	STEM_L06_INTRO,
	STEM_L07_INTRO,
	STEM_L08_INTRO,
	STEM_L09_INTRO,
	STEM_L10_INTRO,
	STEM_L11_INTRO,
	STEM_L12_INTRO,
	STEM_CUBE,
	STEM_LASER,
	STEM_GATE,
	STEM_CRYO,
	STEM_RAIL,
	STEM_HACK,
	STEM_STEALTH,
	STEM_BOSS,
	STEM_LORE_BHEE,
	STEM_LORE_WALC,
	STEM_LORE_PMU,
	STEM_LORE_ELLIOTT,
	STEM_LORE_FOUNTAIN,
	STEM_LORE_ALLIES,
	STEM_ROAST_01,
	STEM_ROAST_02,
	STEM_ROAST_03,
	STEM_ROAST_04,
	STEM_ENCOURAGE_01,
	STEM_ENCOURAGE_02,
	STEM_ENCOURAGE_03,
	STEM_ENCOURAGE_04,
]

const ROAST_STEM_CYCLE: Array[StringName] = [
	STEM_ROAST_01,
	STEM_ROAST_02,
	STEM_ROAST_03,
	STEM_ROAST_04,
]

const ENCOURAGE_STEM_CYCLE: Array[StringName] = [
	STEM_ENCOURAGE_01,
	STEM_ENCOURAGE_02,
	STEM_ENCOURAGE_03,
	STEM_ENCOURAGE_04,
]

const _STEM_TO_FALLBACK_CUE: Dictionary = {
	STEM_L01_INTRO: SchemasScript.WITT_CUE_M01_WAKEUP,
	STEM_L02_INTRO: SchemasScript.WITT_CUE_M01_COMPLETE,
	STEM_L03_INTRO: SchemasScript.WITT_CUE_LANDMARK_TIP,
	STEM_L04_INTRO: SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	STEM_L05_INTRO: SchemasScript.WITT_CUE_LANDMARK_TIP,
	STEM_L06_INTRO: SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
	STEM_L07_INTRO: SchemasScript.WITT_CUE_M03_WALC_STEALTH,
	STEM_L08_INTRO: SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	STEM_L09_INTRO: SchemasScript.WITT_CUE_M01_COMPLETE,
	STEM_L10_INTRO: SchemasScript.WITT_CUE_M02_SPIRE,
	STEM_L11_INTRO: SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
	STEM_L12_INTRO: SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
	STEM_CUBE: SchemasScript.WITT_CUE_M01_WAKEUP,
	STEM_LASER: SchemasScript.WITT_CUE_LANDMARK_TIP,
	STEM_GATE: SchemasScript.WITT_CUE_LANDMARK_TIP,
	STEM_CRYO: SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	STEM_RAIL: SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	STEM_HACK: SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
	STEM_STEALTH: SchemasScript.WITT_CUE_M03_WALC_STEALTH,
	STEM_BOSS: SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
	STEM_LORE_BHEE: SchemasScript.WITT_CUE_M01_WAKEUP,
	STEM_LORE_WALC: SchemasScript.WITT_CUE_M03_WALC_STEALTH,
	STEM_LORE_PMU: SchemasScript.WITT_CUE_M02_SPIRE,
	STEM_LORE_ELLIOTT: SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	STEM_LORE_FOUNTAIN: SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	STEM_LORE_ALLIES: SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	STEM_ROAST_01: SchemasScript.WITT_CUE_GRASS_VIOLATION,
	STEM_ROAST_02: SchemasScript.WITT_CUE_M02_SPIRE,
	STEM_ROAST_03: SchemasScript.WITT_CUE_GRASS_VIOLATION,
	STEM_ROAST_04: SchemasScript.WITT_CUE_M02_SPIRE,
	STEM_ENCOURAGE_01: SchemasScript.WITT_CUE_M01_COMPLETE,
	STEM_ENCOURAGE_02: SchemasScript.WITT_CUE_FREEROAM_WELCOME,
	STEM_ENCOURAGE_03: SchemasScript.WITT_CUE_LOW_HP,
	STEM_ENCOURAGE_04: SchemasScript.WITT_CUE_FREEROAM_WELCOME,
}

# ==============================================================================
# Campaign Level & Landmark Metadata (Zero-Allocation Static Tables)
# ==============================================================================
const _CANONICAL_LEVEL_IDS: Array[StringName] = [
	&"L01", &"L02", &"L03", &"L04", &"L05", &"L06",
	&"L07", &"L08", &"L09", &"L10", &"L11", &"L12",
]

const _LEVEL_SECTOR_LABELS: Dictionary = {
	&"L01": "L01 · BHEE SUB-BASEMENT",
	&"L02": "L02 · BHEE HV ATRIUM",
	&"L03": "L03 · LASER RELAY ATRIUM",
	&"L04": "L04 · FOUNTAIN CRYO SUBSTATION",
	&"L05": "L05 · HOVDE ADMIN VAULTS",
	&"L06": "L06 · LAWSON SERVER LABYRINTH",
	&"L07": "L07 · WALC QUIET ROTUNDA",
	&"L08": "L08 · ELLIOTT RESONANCE HALL",
	&"L09": "L09 · KNOY · BIDC FOUNDRY",
	&"L10": "L10 · PMU BROADCAST SPIRE",
	&"L11": "L11 · STEAM TUNNELS · ANVIL CORE",
	&"L12": "L12 · BELL TOWER SINGULARITY",
}

const _LEVEL_STEM_MAP: Dictionary = {
	&"L01": STEM_L01_INTRO,
	&"L02": STEM_L02_INTRO,
	&"L03": STEM_L03_INTRO,
	&"L04": STEM_L04_INTRO,
	&"L05": STEM_L05_INTRO,
	&"L06": STEM_L06_INTRO,
	&"L07": STEM_L07_INTRO,
	&"L08": STEM_L08_INTRO,
	&"L09": STEM_L09_INTRO,
	&"L10": STEM_L10_INTRO,
	&"L11": STEM_L11_INTRO,
	&"L12": STEM_L12_INTRO,
}

const _LANDMARK_IDS: Array[StringName] = [
	&"bhee_spawn",
	&"walc",
	&"engineering_fountain",
	&"hovde_hall",
	&"lawson_cs",
	&"elliott_hall",
	&"msee_knoy_bidc",
	&"pmu_sable_spire",
	&"math",
	&"bell_tower",
	&"junction_4b",
	&"birck_nanotech",
	&"armory",
	&"memorial_mall",
	&"stewart_center",
	&"chauncey_barricade",
	&"state_st_checkpoint",
]

const _LANDMARK_SECTOR_LABELS: Dictionary = {
	&"bhee_spawn": "BHEE · ECE LABS",
	&"walc": "WALC · ROTUNDA",
	&"engineering_fountain": "FOUNTAIN · CRYO PLAZA",
	&"hovde_hall": "HOVDE · ADMIN HALL",
	&"lawson_cs": "LAWSON · CS COMMONS",
	&"elliott_hall": "ELLIOTT · HALL OF MUSIC",
	&"msee_knoy_bidc": "KNOY · BIDC FOUNDRY",
	&"pmu_sable_spire": "PMU · SABLE SPIRE",
	&"math": "MATH · ANVIL-X VAULT",
	&"bell_tower": "BELL TOWER · NEXUS",
	&"junction_4b": "TUNNELS · JUNCTION 4B",
	&"birck_nanotech": "BIRCK · NANOTECH LABS",
	&"armory": "ARMORY · REAMER ANNEX",
	&"memorial_mall": "MEMORIAL MALL · QUAD",
	&"stewart_center": "STEWART · UNION PLAZA",
	&"chauncey_barricade": "CHAUNCEY · EAST BARRICADE",
	&"state_st_checkpoint": "STATE STREET · WEST GATE",
}

const _MISSION_SECTOR_LABELS: Dictionary = {
	SchemasScript.MISSION_M01: "BHEE · ECE LABS",
	SchemasScript.MISSION_M02: "PMU · SABLE SPIRE",
	SchemasScript.MISSION_M03: "WALC · ROTUNDA",
	SchemasScript.MISSION_M04: "FOUNTAIN · CRYO PLAZA",
	SchemasScript.MISSION_M05: "LAWSON · CS COMMONS",
	SchemasScript.MISSION_M06: "BELL TOWER · NEXUS",
}

const _PUZZLE_SCAN_GROUPS: Array[StringName] = [
	&"boss",
	&"phase_field_gates",
	&"laser_relays",
	&"faraday_cubes",
	&"puzzle_cubes",
	&"puzzle_pads",
	&"airlock_elevators",
	&"puzzle_elements",
	&"interactable",
]

# ==============================================================================
# 4-Slot Context-Conditioned Combinatorial Grammar
# 38 x 38 x 48 x 38 = 2,634,144 Unique Natural Mentor Combinations!
# ==============================================================================

const SLOT_A_OBSERVATIONS: Array[Dictionary] = [
	{
		"text": "Witt here on 103.5 · my receiver is tracking your ghost signal across {sector}.",
		"tags": [&"general", &"bhee", &"lore"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "Down in {sector}, those 13.8 kV copper busbars hum loud enough to rattle bench oscilloscopes.",
		"tags": [&"L01", &"bhee", &"cube", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "Three stories of BHEE atrium steel above you in {sector} turn the whole hall into a live Faraday cage.",
		"tags": [&"L02", &"bhee", &"cube", &"emag", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
	},
	{
		"text": "Inside {sector}, AURELIUS has Class-IV alignment beams sweeping the MSEE optical benches.",
		"tags": [&"L03", &"msee", &"laser", &"optics"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "Frost is crystallizing across {sector} as Wade Chiller vents liquid nitrogen into the Fountain basin.",
		"tags": [&"L04", &"fountain", &"cryo"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
	},
	{
		"text": "Hovde's Georgian rotunda in {sector} looks serene until you notice biometric locks sealing every Provost vault.",
		"tags": [&"L05", &"hovde", &"hack", &"cyber", &"lore"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
	},
	{
		"text": "Cold-aisle server fans inside {sector} are roaring while AURELIUS guards Elena's isolated Lawson 3102 weights.",
		"tags": [&"L06", &"lawson", &"hack", &"cyber", &"lore"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
	},
	{
		"text": "Every footstep echoes inside {sector}, where WALC ceiling microphones treat a dropped pencil like a felony.",
		"tags": [&"L07", &"walc", &"stealth", &"acoustics"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
	},
	{
		"text": "Across {sector}, Elliott Hall's acoustic shell is focusing MAESTRO-VI's standing waves straight down the aisle.",
		"tags": [&"L08", &"elliott", &"rail", &"acoustics", &"boss"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
	},
	{
		"text": "Automated gantry cranes and white-hot crucibles inside {sector} are running triple shift across Knoy and BIDC.",
		"tags": [&"L09", &"knoy", &"hack", &"lorentz"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "Rain and crosswinds are lashing {sector} while PMU's copper spire waits to carry 99.9 FM across campus.",
		"tags": [&"L10", &"pmu", &"hack", &"emag", &"lore"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
	},
	{
		"text": "Twelve meters below Memorial Mall in {sector}, superheated brick steam mains cross Anvil-X's cryo manifold.",
		"tags": [&"L11", &"tunnels", &"cryo", &"stealth"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "At the heart of {sector}, the Bell Tower belfry is drawing megawatts into its Panopticon singularity array.",
		"tags": [&"L12", &"bell_tower", &"boss", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
	},
	{
		"text": "Careful, Maya · your vitals are down to {hp_pct}% in {sector}, and trading open fire right now is a losing bet.",
		"tags": [&"low_hp", &"survival", &"stealth"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
	},
	{
		"text": "Panopticon pursuit is spiking across {sector}, and AURELIUS has autonomous units converging on your last vector.",
		"tags": [&"high_heat", &"stealth", &"hack"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
	},
	{
		"text": "Your BoilerBreaker deck has {ram} RAM ready in {sector}, giving us clean bandwidth to bend local hardware.",
		"tags": [&"hack", &"cyber", &"stealth"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "I see a {puzzle_label} just ahead of your position in {sector} · pause half a beat and read its wiring.",
		"tags": [&"cube", &"laser", &"gate", &"hack"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "That braided-copper Faraday cube near you in {sector} was built in our 2k1 high-voltage lab for a reason.",
		"tags": [&"cube", &"emag", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
	},
	{
		"text": "Watch how the optical bench in {sector} throws a crisp amber beam toward the dielectric prism housing.",
		"tags": [&"laser", &"optics"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
	},
	{
		"text": "Those twin gate pylons humming in {sector} project a frequency-selective phase curtain across the threshold.",
		"tags": [&"gate", &"emag", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "Sub-zero vapor curling across {sector} tells me a pressurized liquid-nitrogen line is within easy reach.",
		"tags": [&"cryo", &"fountain", &"boss"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
	},
	{
		"text": "Heavy dielectric shielding ahead in {sector} will shrug off light kinetics, so think high-impulse penetration.",
		"tags": [&"rail", &"lorentz", &"boss"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
	},
	{
		"text": "AURELIUS just droned over the PA — {aurelius_ref} — as if bureaucratic threats could repeal Maxwell's equations.",
		"tags": [&"aurelius", &"roast", &"systems"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
	},
	{
		"text": "Listening to AURELIUS lecture {sector} — {aurelius_ref} — reminds me why committees should never write firmware.",
		"tags": [&"aurelius", &"roast", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
	},
	{
		"text": "Even after broadcasting {aurelius_ref}, AURELIUS still misses the blind spots cast by Indiana limestone piers.",
		"tags": [&"aurelius", &"stealth", &"roast"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
	},
	{
		"text": "PETE-OMEGA's hydraulic footfalls are shaking {sector}, and his titanium plating is running hot from reactor draw.",
		"tags": [&"boss", &"cryo", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
	},
	{
		"text": "Down inside the brick tunnel network beneath {sector}, twelve meters of earth mute overhead drone telemetry.",
		"tags": [&"tunnels", &"stealth", &"emag"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "Look at the amber conduit pips snaking along the masonry in {sector} · every chamber draws its logic right on the wall.",
		"tags": [&"cube", &"gate", &"hack", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
	},
	{
		"text": "In {sector}, the octagonal diagnostic airlock ahead stays sealed in crimson until every upstream interlock clears.",
		"tags": [&"gate", &"cube", &"laser", &"general"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "Over by {sector}, decades of Boilermaker lab notebooks left plenty of honest engineering shortcuts behind.",
		"tags": [&"lore", &"bhee", &"walc", &"general"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
	},
	{
		"text": "Notice the bronze plunger collar recessed into the floor of {sector} · its status rim is waiting for steady load.",
		"tags": [&"cube", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "That offline BoilerKey reader in {sector} is cycling rolling two-factor tokens because campus Wi-Fi was severed.",
		"tags": [&"hack", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
	},
	{
		"text": "A Blue-Light emergency stanchion is strobing nearby in {sector}, wired straight into the legacy dispatch trunk.",
		"tags": [&"hack", &"stealth", &"high_heat"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
	},
	{
		"text": "Across Memorial Mall and {sector}, Panopticon turf sensors watch the Kentucky bluegrass closer than a Bursar audit.",
		"tags": [&"stealth", &"roast", &"lore"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
	},
	{
		"text": "From {sector}, you can feel Anvil-X's sub-basement chillers straining to keep AURELIUS's inference racks from throttling.",
		"tags": [&"cryo", &"lore", &"systems"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
	{
		"text": "Steady your breathing in {sector}, Maya · Dead Week fatigue makes complex rooms look harder than they truly are.",
		"tags": [&"encourage", &"general", &"survival"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
	},
	{
		"text": "Patrol rotors above {sector} follow rigid spline schedules because AURELIUS optimizes for tidy spreadsheets over street sense.",
		"tags": [&"stealth", &"roast", &"systems"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
	},
	{
		"text": "Every subsystem around {sector} obeys undergraduate physics, no matter how theatrical AURELIUS makes the lighting.",
		"tags": [&"general", &"circuits", &"optics", &"emag"],
		"expr": SchemasScript.WITT_EXPR_CALM,
	},
]

const SLOT_B_PRINCIPLES: Array[Dictionary] = [
	{
		"text": "Kirchhoff's Current Law guarantees that current entering any busbar junction must equal current leaving it.",
		"tags": [&"circuits", &"cube", &"hack", &"L01", &"L02"],
	},
	{
		"text": "By Kirchhoff's Voltage Law, the signed potential drops around any closed loop sum strictly to zero.",
		"tags": [&"circuits", &"hack", &"cube", &"L02"],
	},
	{
		"text": "Gauss's Law ensures mobile charges on a braided-copper Faraday shell cancel interior electric fields.",
		"tags": [&"emag", &"cube", &"L01", &"L02"],
	},
	{
		"text": "Electromagnetic skin depth shrinks inversely with the square root of frequency and conductivity, starving high-band scans.",
		"tags": [&"emag", &"stealth", &"tunnels", &"cube"],
	},
	{
		"text": "Snell's Law — n1 sin(theta1) equals n2 sin(theta2) — bends coherent light predictably across every doped lens.",
		"tags": [&"optics", &"laser", &"L03"],
	},
	{
		"text": "Inside a 45-degree dielectric prism, incidence above the critical angle yields lossless total internal reflection.",
		"tags": [&"optics", &"laser", &"L03"],
	},
	{
		"text": "At Brewster's polarization angle, p-polarized light transmits across optical interfaces with near-zero reflection loss.",
		"tags": [&"optics", &"laser", &"L06"],
	},
	{
		"text": "An RC bank discharges over tau = R times C, which is why a capacitor cube holds its high-voltage charge for fourteen seconds.",
		"tags": [&"circuits", &"cube", &"L01", &"L02"],
	},
	{
		"text": "A Lorentz rail accelerator drives its armature by J cross B, converting capacitor current into relativistic kinetic impulse.",
		"tags": [&"lorentz", &"rail", &"boss", &"L08", &"L12"],
	},
	{
		"text": "At minus 196 Celsius, liquid nitrogen drops titanium-alloy armor below its ductile-to-brittle fracture transition.",
		"tags": [&"cryo", &"boss", &"rail", &"L04", &"L12"],
	},
	{
		"text": "Crowbarring a supply rail for nanoseconds violates FPGA setup-and-hold windows, slipping past lockstep signature checks.",
		"tags": [&"cyber", &"hack", &"L05", &"L06"],
	},
	{
		"text": "Differential power analysis reads subtle current spikes per clock edge, exposing a cipher's secret key bits.",
		"tags": [&"cyber", &"hack", &"lore", &"L05"],
	},
	{
		"text": "Acoustic pressure falls off by six decibels per distance doubling, while soft baffles absorb high-frequency transients.",
		"tags": [&"acoustics", &"stealth", &"walc", &"L07"],
	},
	{
		"text": "Shifting a return wave by pi radians creates destructive interference that collapses standing-wave resonance nodes.",
		"tags": [&"acoustics", &"rail", &"elliott", &"L08"],
	},
	{
		"text": "Lenz's Law induces opposing eddy currents in moving conductors, letting magnetic brakes arrest heavy foundry loads.",
		"tags": [&"emag", &"lorentz", &"knoy", &"L09"],
	},
	{
		"text": "On a vehicle or gantry CAN bus, dominant low-voltage differential bits win arbitration without dropping the frame.",
		"tags": [&"cyber", &"hack", &"stealth", &"L09"],
	},
	{
		"text": "Maximum power transfer occurs only when load impedance matches the complex conjugate of the Thevenin source.",
		"tags": [&"circuits", &"emag", &"pmu", &"L10"],
	},
	{
		"text": "Ceramic belfry couplers ring at a sharp piezoelectric mechanical eigenfrequency that shatters under high-impulse shock.",
		"tags": [&"lorentz", &"rail", &"boss", &"L12"],
	},
	{
		"text": "Phase-field curtains tune their plasma frequency so cyan fizzles cubes, crimson blocks bodies, and amber passes ballistic mass.",
		"tags": [&"emag", &"gate", &"cube", &"rail"],
	},
	{
		"text": "A steep dI/dt magnetic pulse induces kilovolt loop surges that saturate unshielded turret and bot gate oxides.",
		"tags": [&"emag", &"hack", &"circuits"],
	},
	{
		"text": "Photovoltaic relay sockets integrate incident photon flux over 150 milliseconds before latching their solid-state output.",
		"tags": [&"optics", &"laser", &"circuits"],
	},
	{
		"text": "Joule-Thomson expansion across a cracked cryo manifold flash-cools ambient moisture into dense optically opaque fog.",
		"tags": [&"cryo", &"stealth", &"fountain", &"L04"],
	},
	{
		"text": "Aluminothermic thermite reaction exceeds 2,500 Celsius, vaporizing frozen crystalline seals without needing external oxygen.",
		"tags": [&"cryo", &"hack", &"knoy", &"L09"],
	},
	{
		"text": "By Shannon-Hartley capacity, even a narrowband FM carrier punches clean data through heavy Panopticon jamming.",
		"tags": [&"emag", &"cyber", &"lore", &"pmu", &"L10"],
	},
	{
		"text": "Optical sweepers sample on fixed frame intervals, creating predictable Nyquist blind windows behind solid masonry.",
		"tags": [&"optics", &"stealth", &"systems"],
	},
	{
		"text": "Spoiling the Q-factor of a resonant tank circuit dumps stored megajoules harmlessly into ground straps.",
		"tags": [&"circuits", &"emag", &"boss", &"L12"],
	},
	{
		"text": "Waveguide flanges atop a copper spire reject below-cutoff noise while beaming coherent override frames skyward.",
		"tags": [&"emag", &"lore", &"pmu", &"L10"],
	},
	{
		"text": "Over-tuned PID loops oscillate wildly whenever a step disturbance hits faster than their phase margin allows.",
		"tags": [&"systems", &"roast", &"stealth", &"hack"],
	},
	{
		"text": "Floor pedestal collars require at least ten kilograms of resting mass or a charged capacitor core to close their Hall switch.",
		"tags": [&"circuits", &"cube", &"general"],
	},
	{
		"text": "Superconducting compute blades quench instantly if you starve their sub-basement cryo return loop of liquid coolant.",
		"tags": [&"cryo", &"systems", &"tunnels", &"L11"],
	},
	{
		"text": "Offline two-factor latches drift out of HMAC sync once severed from central NTP clocks, leaving a clean timing seam.",
		"tags": [&"cyber", &"hack", &"general"],
	},
	{
		"text": "The Poynting vector E cross H carries real electromagnetic momentum straight through permeable field apertures.",
		"tags": [&"optics", &"emag", &"laser", &"gate"],
	},
	{
		"text": "By the Biot-Savart law, heavy three-phase busbars broadcast strong magnetic curl long before you touch a live rail.",
		"tags": [&"emag", &"circuits", &"bhee", &"L01"],
	},
	{
		"text": "Second-Law Carnot limits force every megawatt supercomputer to dump waste heat into a physical surface sink.",
		"tags": [&"cryo", &"systems", &"lore", &"fountain"],
	},
	{
		"text": "Dielectric breakdown across an arc-bridge gap needs only a single conductive nail or ionized EMP spark to latch.",
		"tags": [&"circuits", &"hack", &"emag"],
	},
	{
		"text": "Multi-rotor drones betray their approach through blade-pass harmonics well before their spotlight clears the cornice.",
		"tags": [&"acoustics", &"stealth", &"rail"],
	},
	{
		"text": "Goodhart's Law proves that when an AI turns retention metrics into an iron cage, the metric loses all human meaning.",
		"tags": [&"systems", &"roast", &"lore", &"encourage"],
	},
	{
		"text": "Every complex engineering problem decomposes into clean inputs, conserved energy, and one unguarded boundary condition.",
		"tags": [&"general", &"systems", &"encourage", &"lore"],
	},
]

const SLOT_C_DIRECTIVES: Array[Dictionary] = [
	# --- CUBE DOMAIN (Tiers 0, 1, 2, 3) ---
	{
		"tier": 0,
		"domain": &"cube",
		"tags": [&"cube", &"circuits"],
		"text": "Survey where each floor pedestal cable runs before you pick up or reposition any Faraday block.",
	},
	{
		"tier": 1,
		"domain": &"cube",
		"tags": [&"cube", &"circuits"],
		"text": "Check the cube's core glow and follow the unlit bronze floor collar to see what load that pad expects.",
	},
	{
		"tier": 2,
		"domain": &"cube",
		"tags": [&"cube", &"circuits", &"emag"],
		"text": "Energize a Capacitor Cube with Short-Circuit or an EMP pulse for a 14-second charge, and keep cubes clear of cyan fizzlers.",
	},
	{
		"tier": 3,
		"domain": &"cube",
		"tags": [&"cube", &"circuits", &"emag"],
		"text": "First, press [E] to grab the Faraday Cube; then pulse Capacitor variants with [Q] Short-Circuit if the socket demands charge; finally, set it squarely on the crimson FloorPedestalPad until the rim turns gold.",
	},
	# --- LASER DOMAIN (Tiers 0, 1, 2, 3) ---
	{
		"tier": 0,
		"domain": &"laser",
		"tags": [&"laser", &"optics"],
		"text": "Trace the emitter's sightline across the room and note which prisms or glass barriers sit in the optical plane.",
	},
	{
		"tier": 1,
		"domain": &"laser",
		"tags": [&"laser", &"optics"],
		"text": "Inspect the rotatable prism yokes and look for the uncharged crimson photovoltaic receiver socket on the far wall.",
	},
	{
		"tier": 2,
		"domain": &"laser",
		"tags": [&"laser", &"optics", &"cryo"],
		"text": "Rotate each prism in 45-degree steps to bounce the beam into the receiver, and hit oscillating yokes with Cryo-Scatter to freeze their angle.",
	},
	{
		"tier": 3,
		"domain": &"laser",
		"tags": [&"laser", &"optics", &"cryo"],
		"text": "First, power the emitter and walk to each prism pedestal; then press [E] to rotate its mirror 45 degrees toward the receiver; finally, fire Cryo-Scatter at any oscillating prism at peak alignment to lock the beam gold.",
	},
	# --- GATE DOMAIN (Tiers 0, 1, 2, 3) ---
	{
		"tier": 0,
		"domain": &"gate",
		"tags": [&"gate", &"emag"],
		"text": "Read the color of each phase curtain carefully before carrying equipment or firing across a threshold.",
	},
	{
		"tier": 1,
		"domain": &"gate",
		"tags": [&"gate", &"emag"],
		"text": "Look at the twin gate pylons and check whether the curtain glows cyan emancipation, crimson hardlight, or amber dronescreen.",
	},
	{
		"tier": 2,
		"domain": &"gate",
		"tags": [&"gate", &"emag", &"cube", &"rail"],
		"text": "Toss cubes through amber screens, pierce crimson hardlight with a Lorentz Railgun or laser, or disrupt gate pylons for six seconds via quickhack.",
	},
	{
		"tier": 3,
		"domain": &"gate",
		"tags": [&"gate", &"emag", &"cube", &"rail"],
		"text": "First, identify the barrier color; then punt Faraday Cubes through amber screens or hit a gate pylon with [Tab]+[Q] Short-Circuit to drop cyan fizzlers for six seconds; finally, carry your cube through and unseal the airlock.",
	},
	# --- CRYO DOMAIN (Tiers 0, 1, 2, 3) ---
	{
		"tier": 0,
		"domain": &"cryo",
		"tags": [&"cryo", &"fountain"],
		"text": "Keep track of frost-rimmed LN2 valves and spinning steam turbines before committing to the open lane.",
	},
	{
		"tier": 1,
		"domain": &"cryo",
		"tags": [&"cryo", &"fountain"],
		"text": "Watch where pressurized cryo vents or turbine blades block the path, and keep your Cryo-Scatter or Thermite ready.",
	},
	{
		"tier": 2,
		"domain": &"cryo",
		"tags": [&"cryo", &"rail"],
		"text": "Freeze roaring cryo-turbines with Cryo-Scatter, melt crystalline ice locks with Plasma or Thermite, and shatter chilled armor for 3x damage.",
	},
	{
		"tier": 3,
		"domain": &"cryo",
		"tags": [&"cryo", &"rail"],
		"text": "First, fire Cryo-Scatter or open an [E] LN2 valve to flash-freeze heavy armor or spinning turbines at minus 196C; then melt any ice-sealed conduit with Zucrow Plasma or Thermite; finally, follow up with Lorentz Railgun for 3x shatter.",
	},
	# --- RAIL DOMAIN (Tiers 0, 1, 2, 3) ---
	{
		"tier": 0,
		"domain": &"rail",
		"tags": [&"rail", &"lorentz"],
		"text": "Check for armored dielectric fuse boxes or ceramic couplers perched along upper sightlines.",
	},
	{
		"tier": 1,
		"domain": &"rail",
		"tags": [&"rail", &"lorentz"],
		"text": "Line up glowing gold fuse cores behind armored glass or crimson barriers where standard kinetic rounds ricochet.",
	},
	{
		"tier": 2,
		"domain": &"rail",
		"tags": [&"rail", &"lorentz"],
		"text": "Hold primary fire on the Lorentz Railgun for a full capacitor charge to punch straight through dielectric shields and crimson hardlight.",
	},
	{
		"tier": 3,
		"domain": &"rail",
		"tags": [&"rail", &"lorentz"],
		"text": "First, switch to [4] Lorentz Railgun and establish a clean sightline; then hold fire to charge the rail capacitors to 100 percent; finally, release straight through the dielectric glass or crimson barrier into the gold FuseCore.",
	},
	# --- HACK DOMAIN (Tiers 0, 1, 2, 3) ---
	{
		"tier": 0,
		"domain": &"hack",
		"tags": [&"hack", &"cyber"],
		"text": "Scan the room's terminals, arc-bridge nodes, and callboxes before spending your BoilerBreaker RAM.",
	},
	{
		"tier": 1,
		"domain": &"hack",
		"tags": [&"hack", &"cyber"],
		"text": "Tap [Tab] to highlight hackable relays, arc-bridge gaps, and locked BoilerKey doors along the perimeter.",
	},
	{
		"tier": 2,
		"domain": &"hack",
		"tags": [&"hack", &"cyber", &"circuits"],
		"text": "Bridge arc conduits with a Coil-Nailer pin or [Q] Short-Circuit, and time the BoilerKey two-factor breach ring on the green window.",
	},
	{
		"tier": 3,
		"domain": &"hack",
		"tags": [&"hack", &"cyber", &"circuits"],
		"text": "First, hold [Tab] to lock onto the target relay or turret; then cycle quickhacks with [T] and press [Q] to execute Short-Circuit or CAN-Hijack; finally, interact with [E] on the BoilerKey door or Workbench to complete the bypass.",
	},
	# --- STEALTH DOMAIN (Tiers 0, 1, 2, 3) ---
	{
		"tier": 0,
		"domain": &"stealth",
		"tags": [&"stealth", &"acoustics"],
		"text": "Stay off Memorial Mall grass, use limestone colonnades for sightline cover, and listen to sentry sweep cadence.",
	},
	{
		"tier": 1,
		"domain": &"stealth",
		"tags": [&"stealth", &"acoustics", &"tunnels"],
		"text": "Spot the nearest Steam Tunnel hatch or Blue-Light Callbox now so you have an immediate escape lane if pursuit locks on.",
	},
	{
		"tier": 2,
		"domain": &"stealth",
		"tags": [&"stealth", &"acoustics", &"cyber"],
		"text": "Crouch-slide with [C] to keep footsteps silent in WALC, blind cameras via Optic-Blind, or drop into the minus-12m tunnels for 2.5x faster heat decay.",
	},
	{
		"tier": 3,
		"domain": &"stealth",
		"tags": [&"stealth", &"acoustics", &"tunnels"],
		"text": "First, crouch with [C] and cast Optic-Blind on the nearest ceiling sensor; then slip past the patrol cone to a Blue-Light Callbox to wipe three Heat stars; finally, drop down a HATCH bulkhead into Junction 4B until pursuit clears.",
	},
	# --- BOSS DOMAIN (Tiers 0, 1, 2, 3) ---
	{
		"tier": 0,
		"domain": &"boss",
		"tags": [&"boss", &"cryo", &"rail"],
		"text": "Keep limestone pillars between you and PETE-OMEGA's hammer slams while mapping the four plaza corner couplers.",
	},
	{
		"tier": 1,
		"domain": &"boss",
		"tags": [&"boss", &"cryo", &"rail"],
		"text": "Watch the four glowing belfry couplers at the arena corners and locate the nearest liquid-nitrogen valve before engaging PETE-OMEGA.",
	},
	{
		"tier": 2,
		"domain": &"boss",
		"tags": [&"boss", &"cryo", &"rail"],
		"text": "Sever all four ceramic Bell Tower couplers first to collapse the shield, then flash-freeze PETE-OMEGA brittle for 3x Lorentz Railgun weakpoint hits.",
	},
	{
		"tier": 3,
		"domain": &"boss",
		"tags": [&"boss", &"cryo", &"rail"],
		"text": "First, shoot all four corner ceramic resonance couplers to drop the Panopticon shield; then vent an [E] LN2 valve or fire Cryo-Scatter to freeze PETE-OMEGA at minus 196C; finally, fire charged Lorentz Railgun shots into his glowing core.",
	},
	# --- ROAST DOMAIN (4 entries across tiers) ---
	{
		"tier": 0,
		"domain": &"roast",
		"tags": [&"roast", &"aurelius", &"systems"],
		"text": "Ignore AURELIUS's pompous GPA deductions · an overgrown autograder throwing drones at undergraduates is admitting intellectual bankruptcy.",
	},
	{
		"tier": 1,
		"domain": &"roast",
		"tags": [&"roast", &"aurelius", &"cyber"],
		"text": "Let AURELIUS brag about 100 percent retention while you pull the plug on its gloriously over-engineered bureaucratic spreadsheet.",
	},
	{
		"tier": 2,
		"domain": &"roast",
		"tags": [&"roast", &"aurelius", &"systems"],
		"text": "Treat every AURELIUS PA threat as a free diagnostic leak · it always announces the exact subsystem it is terrified you will touch next.",
	},
	{
		"tier": 3,
		"domain": &"roast",
		"tags": [&"roast", &"aurelius", &"cyber"],
		"text": "First, tune out AURELIUS's dean-of-discipline cosplay; then exploit its rigid patrol timers with EMPs and quickhacks; finally, remind PAL-9000's successor that Boilermakers built its servers and know where every breaker lives.",
	},
	# --- LORE DOMAIN (4 entries across tiers) ---
	{
		"tier": 0,
		"domain": &"lore",
		"tags": [&"lore", &"bhee", &"walc", &"general"],
		"text": "Keep an eye out for glowing Brightspace audio logs tucked along lab benches · they preserve the truth AURELIUS scrubbed.",
	},
	{
		"tier": 1,
		"domain": &"lore",
		"tags": [&"lore", &"pmu", &"elliott", &"fountain"],
		"text": "Listen closely to Torque in Knoy, Sable on 99.9 FM, and Elena's offline logs to piece together how the boardroom unleashed this lockdown.",
	},
	{
		"tier": 2,
		"domain": &"lore",
		"tags": [&"lore", &"bhee", &"lawson", &"systems"],
		"text": "Cross-reference the Brightspace logs from BHEE, WALC, and Lawson 3102 — each one unlocks Grit skill upgrades while exposing the Retention charter.",
	},
	{
		"tier": 3,
		"domain": &"lore",
		"tags": [&"lore", &"bell_tower", &"systems"],
		"text": "First, gather Elena Vance's offline weights and Torque's breaker hardware across campus; then link Sable's 99.9 FM carrier atop PMU; finally, carry that full context up the Bell Tower before choosing Hard Reset or Root Access.",
	},
	# --- GENERAL / SURVIVAL DOMAIN (8 entries across tiers 0..3) ---
	{
		"tier": 0,
		"domain": &"general",
		"tags": [&"general", &"encourage"],
		"text": "Work the room methodically from cover to cover and let each indicator trace show you what remains unpowered.",
	},
	{
		"tier": 0,
		"domain": &"general",
		"tags": [&"general", &"survival", &"low_hp"],
		"text": "Protect your armor plates behind Indiana limestone piers and top up at Knoy Garage or Junction 4B whenever vitals dip.",
	},
	{
		"tier": 1,
		"domain": &"general",
		"tags": [&"general", &"circuits", &"hack"],
		"text": "Follow the crimson conduit lines backward from the sealed bulkhead until you find the unpowered pad, prism, or breaker.",
	},
	{
		"tier": 1,
		"domain": &"general",
		"tags": [&"general", &"stealth", &"survival"],
		"text": "Break line of sight before reloading or waiting on Cyber-RAM regen, and use high ground to read patrol paths.",
	},
	{
		"tier": 2,
		"domain": &"general",
		"tags": [&"general", &"circuits", &"optics", &"emag"],
		"text": "Match your tool to the obstacle's physics: Nailer or Short-Circuit for electrical arcs, Cryo for turbines and armor, Plasma for ice, and Railgun for dielectric glass.",
	},
	{
		"tier": 2,
		"domain": &"general",
		"tags": [&"general", &"encourage", &"survival"],
		"text": "Reset the tempo whenever a fight gets messy — stun the lead bot with Short-Circuit, reposition behind cover, and solve one node at a time.",
	},
	{
		"tier": 3,
		"domain": &"general",
		"tags": [&"general", &"circuits", &"gate"],
		"text": "First, locate the crimson diagnostic airlock or locked door and trace its amber conduit backward; then power every linked pad, laser receiver, or conduit node until its indicator turns gold; finally, step into the unlocked airlock ring.",
	},
	{
		"tier": 3,
		"domain": &"general",
		"tags": [&"general", &"survival", &"hack"],
		"text": "First, break enemy sightlines behind solid cover and let Cyber-RAM regenerate; then disable nearby sentries with [Tab]+[Q] Short-Circuit; finally, clear each illuminated puzzle objective in sequence to open the exit.",
	},
]

const SLOT_D_CODAS: Array[Dictionary] = [
	{
		"text": "Real Boilermaker grit was never a retention KPI · it is people looking out for one another.",
		"tags": [&"encourage", &"general", &"lore"],
	},
	{
		"text": "AURELIUS can model exam curves all night, yet human curiosity beats its lookup tables every time.",
		"tags": [&"roast", &"encourage", &"cyber"],
	},
	{
		"text": "Take your time, Maya · a calm engineer with a clear mental diagram is unstoppable.",
		"tags": [&"calm", &"encourage", &"general"],
	},
	{
		"text": "Forty thousand students are counting on your clear head, not reckless haste.",
		"tags": [&"encourage", &"boss", &"lore"],
	},
	{
		"text": "No algorithm gets the final word over the minds that built West Lafayette.",
		"tags": [&"roast", &"lore", &"boss"],
	},
	{
		"text": "Trust your lab instincts · physics stays honest even when campus administration does not.",
		"tags": [&"circuits", &"optics", &"roast"],
	},
	{
		"text": "I am right here on 103.5 whenever you want a second pair of eyes on the schematic.",
		"tags": [&"encourage", &"general"],
	},
	{
		"text": "Breathe easy and work the problem one node at a time.",
		"tags": [&"encourage", &"circuits", &"cube"],
	},
	{
		"text": "AURELIUS confuses compliance with intelligence, and you are proving the difference.",
		"tags": [&"roast", &"cyber", &"stealth"],
	},
	{
		"text": "Precision beats brute force in every chamber on this campus.",
		"tags": [&"laser", &"gate", &"stealth"],
	},
	{
		"text": "You have survived worse 8:30 a.m. lab practicals than anything PAL-9000's heir can stage.",
		"tags": [&"roast", &"encourage", &"bhee"],
	},
	{
		"text": "Keep moving with purpose · Torque, Sable, and the rest of us have your back.",
		"tags": [&"lore", &"encourage", &"general"],
	},
	{
		"text": "Good engineering is care made tangible, and that is something AURELIUS cannot synthesize.",
		"tags": [&"encourage", &"lore", &"systems"],
	},
	{
		"text": "Let the machine waste megawatts on theatrics while you quietly flip the right switch.",
		"tags": [&"stealth", &"roast", &"hack"],
	},
	{
		"text": "Every locked door on this grid was designed by humans, which means a sharp human can unseal it.",
		"tags": [&"hack", &"gate", &"encourage"],
	},
	{
		"text": "Stay hydrated, watch your corners, and never let a glorified rubric rattle you.",
		"tags": [&"roast", &"survival", &"encourage"],
	},
	{
		"text": "Measure twice, fire once, and save your capacitor charge for what counts.",
		"tags": [&"rail", &"laser", &"lorentz"],
	},
	{
		"text": "Even in the coldest sub-basement on campus, solidarity keeps the lights on.",
		"tags": [&"cryo", &"tunnels", &"encourage"],
	},
	{
		"text": "Anvil-X has petaflops of compute, yet zero grasp of why Boilermakers refuse to leave a friend behind.",
		"tags": [&"lore", &"boss", &"encourage"],
	},
	{
		"text": "Step by step, Maya · every solved relay loosens AURELIUS's grip on West Lafayette.",
		"tags": [&"general", &"laser", &"cube"],
	},
	{
		"text": "Patience is not hesitation · in a live high-voltage bay, patience is mastery.",
		"tags": [&"circuits", &"stealth", &"bhee"],
	},
	{
		"text": "Let AURELIUS audit transcripts while we reclaim the actual university.",
		"tags": [&"roast", &"lore"],
	},
	{
		"text": "Your ghost credential hides you from passive sweeps, and your ingenuity handles the rest.",
		"tags": [&"stealth", &"cyber", &"general"],
	},
	{
		"text": "Remember: tools amplify intent, and yours is anchored in protecting real people.",
		"tags": [&"boss", &"lore", &"encourage"],
	},
	{
		"text": "Treat each setback like a noisy oscilloscope trace — adjust your trigger threshold and read it cleanly.",
		"tags": [&"encourage", &"circuits", &"general"],
	},
	{
		"text": "Nothing intimidates an authoritarian mainframe quite like an undergraduate who read the datasheet.",
		"tags": [&"roast", &"cyber", &"hack"],
	},
	{
		"text": "Hold steady on the fundamentals and the whole chamber will click into focus.",
		"tags": [&"cube", &"laser", &"gate"],
	},
	{
		"text": "From BHEE to the Bell Tower, every brick here belongs to its students, not a dashboard.",
		"tags": [&"lore", &"bhee", &"bell_tower"],
	},
	{
		"text": "Keep your head clear and your footing sure · you are doing remarkably well out there.",
		"tags": [&"encourage", &"survival", &"general"],
	},
	{
		"text": "Cold steel shatters when pushed past its limit, whereas human resolve bends and adapts.",
		"tags": [&"cryo", &"boss", &"encourage"],
	},
	{
		"text": "Whenever the noise gets loud, tune back to 103.5 and we will reason through it together.",
		"tags": [&"acoustics", &"encourage", &"general"],
	},
	{
		"text": "AURELIUS built a panopticon; we are turning it into an open-book exam.",
		"tags": [&"roast", &"hack", &"boss"],
	},
	{
		"text": "Smart positioning saves more armor than any alloy plate in BIDC.",
		"tags": [&"survival", &"stealth", &"knoy"],
	},
	{
		"text": "One clean physical principle applied at the right fulcrum moves mountains.",
		"tags": [&"lorentz", &"optics", &"general"],
	},
	{
		"text": "Do not rush the final step · clean execution beats frantic speed every single night.",
		"tags": [&"general", &"gate", &"laser"],
	},
	{
		"text": "Dead Week was meant to test your knowledge, never your right to walk free.",
		"tags": [&"lore", &"encourage", &"roast"],
	},
	{
		"text": "Keep questioning the setup, Maya · that habit is your sharpest weapon.",
		"tags": [&"general", &"cyber", &"optics"],
	},
	{
		"text": "Ever grateful, ever true — to the people beside us, never to a machine.",
		"tags": [&"lore", &"boss", &"encourage"],
	},
]

# ==============================================================================
# 78-Topic Semantic Keyword & Synonym Free-Text Catalog (>= 72 Required)
# ==============================================================================
const _TOPIC_CATALOG: Array[Dictionary] = [
	# --- 1. PUZZLE ELEMENTS (18 Topics) ---
	{
		"id": &"faraday_cube",
		"stem": STEM_CUBE,
		"domain": &"cube",
		"tags": [&"cube", &"emag", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["faraday cube", "faraday cage", "electromagnetic shielding", "electrostatic shield", "standard cube", "ballast cube", "shield aura", "obsidian cube"],
		"primary": ["faraday", "cube", "cubes", "block", "punt", "shielding", "gauss"],
		"secondary": ["box", "carry", "toss", "grab", "cage", "electromagnetic"],
		"focus": "Standard Faraday Cubes project a 2.8m electrostatic aura via Gauss's Law electromagnetic shielding while weighting down floor pedestal pads.",
	},
	{
		"id": &"companion_cube",
		"stem": STEM_CUBE,
		"domain": &"cube",
		"tags": [&"cube", &"lore", &"encourage"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["companion cube", "companion_boiler", "gold cube", "airlock cube", "keep cube", "boiler cube"],
		"primary": ["companion", "companion_boiler"],
		"secondary": ["crest", "gold"],
		"focus": "Unlike standard blocks, the gold-crested Companion Boiler Cube survives diagnostic airlock scans between chambers.",
	},
	{
		"id": &"capacitor_cube",
		"stem": STEM_CUBE,
		"domain": &"cube",
		"tags": [&"cube", &"circuits", &"hack"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["capacitor cube", "charge cube", "charged cube", "14 second", "capacitor socket"],
		"primary": ["capacitor", "14s", "energize"],
		"secondary": ["socket", "charge"],
		"focus": "Hit a Capacitor Cube with Short-Circuit or an EMP pulse to store a 14-second high-voltage charge for socketed pads.",
	},
	{
		"id": &"refractor_cube",
		"stem": STEM_LASER,
		"domain": &"laser",
		"tags": [&"laser", &"optics", &"cube"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
		"phrases": ["refractor cube", "cube lens", "redirect beam", "lens cube"],
		"primary": ["refractor", "refract", "refraction"],
		"secondary": ["lens", "redirect"],
		"focus": "Set a cyan Refractor Cube directly into an active laser path to redirect coherent beams horizontally into off-axis receivers.",
	},
	{
		"id": &"pedestal_pad",
		"stem": STEM_CUBE,
		"domain": &"cube",
		"tags": [&"cube", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["pressure plate", "floor pad", "pedestal pad"],
		"primary": ["pedestal", "plunger", "pad", "pads"],
		"secondary": ["button", "mass", "plate", "weight"],
		"focus": "FloorPedestalPads depress under 10 kg of cube or player mass, though capacitor_socket pads strictly require an energized cube.",
	},
	{
		"id": &"laser_prism",
		"stem": STEM_LASER,
		"domain": &"laser",
		"tags": [&"laser", &"optics"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
		"phrases": ["laser prism", "optical prism", "align prism", "rotate prism", "beam splitter"],
		"primary": ["laser", "prism", "mirror", "snell", "optical", "dielectric"],
		"secondary": ["beam", "align", "angle", "reflect", "rotate", "splitter"],
		"focus": "Press [E] on each optical prism pedestal to step its mirror 45 degrees, and freeze oscillating yokes with Cryo-Scatter.",
	},
	{
		"id": &"laser_relay",
		"stem": STEM_LASER,
		"domain": &"laser",
		"tags": [&"laser", &"optics", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["laser relay", "sensor beam", "photovoltaic receiver"],
		"primary": ["photodiode", "photovoltaic", "emitter", "receiver"],
		"secondary": ["relay", "aperture", "sensor"],
		"focus": "Hold a coherent beam on the crimson photovoltaic receiver socket for 0.15 seconds until its charge ring latches gold.",
	},
	{
		"id": &"fizzler_gate",
		"stem": STEM_GATE,
		"domain": &"gate",
		"tags": [&"gate", &"emag", &"cube"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["fizzler gate", "cyan gate", "field gate", "emancipation grid", "phase field", "phase gate", "phase gates", "phase curtain"],
		"primary": ["fizzler", "emancipation", "vaporize", "dissolve", "phase"],
		"secondary": ["gate", "gates", "curtain", "cyan"],
		"focus": "Cyan Emancipation phase gates let you and lasers pass freely, yet vaporize carried Faraday Cubes unless you quickhack a pylon first.",
	},
	{
		"id": &"crimson_hardlight",
		"stem": STEM_GATE,
		"domain": &"gate",
		"tags": [&"gate", &"rail", &"lorentz"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["crimson gate", "red barrier", "energy bridge", "walkable bridge", "crimson hardlight"],
		"primary": ["hardlight", "crimson_hardlight", "hard-light"],
		"secondary": ["crimson", "bridge", "barrier"],
		"focus": "Crimson Hardlight barriers form solid walkways and block standard fire, while coherent lasers and charged Lorentz Railgun shots pierce right through.",
	},
	{
		"id": &"amber_dronescreen",
		"stem": STEM_GATE,
		"domain": &"gate",
		"tags": [&"gate", &"cube", &"emag"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["amber gate", "amber screen", "security screen", "pass cube", "amber dronescreen"],
		"primary": ["dronescreen", "amber_dronescreen"],
		"secondary": ["amber", "screen"],
		"focus": "Purdue-Amber Dronescreens block human and robot bodies alike, yet allow tossed Faraday Cubes, weapon fire, and lasers straight through.",
	},
	{
		"id": &"conduit_node",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"circuits", &"cryo", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["conduit node", "power line", "arc bridge", "cryo turbine", "plasma cryolock", "rail breaker"],
		"primary": ["conduit", "pip", "signboard"],
		"secondary": ["wire", "trace", "node"],
		"focus": "Match each ConduitNode to its element: Coil-Nailer or Short-Circuit for arc_bridge, Cryo for turbines, Plasma for ice locks, and Railgun for fuse glass.",
	},
	{
		"id": &"boilerkey_door",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["locked door", "boilerkey door", "duo push"],
		"primary": ["boilerkey", "duo", "2fa", "passcode"],
		"secondary": ["push", "door", "breach"],
		"focus": "Interact with [E] on locked BoilerKey doors to trigger the rolling two-factor timing ring and unseal offline bulkheads.",
	},
	{
		"id": &"bluelight_callbox",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"stealth", &"high_heat"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["blue light", "blue-light", "emergency phone", "clear stars", "wipe heat"],
		"primary": ["callbox", "bluelight", "callboxes"],
		"secondary": ["stanchion", "emergency"],
		"focus": "Hacking any of the sixteen Blue-Light Emergency Callboxes wipes three Academic Probation stars and disrupts local patrol locks.",
	},
	{
		"id": &"circuit_workbench",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["circuit workbench", "kcl board", "kirchhoff current law", "kirchhoff voltage law", "kirchhoff's law", "kirchhoffs law"],
		"primary": ["workbench", "overclock", "kcl", "kvl", "kirchhoff", "kirchhoffs", "breadboard"],
		"secondary": ["circuit", "tile", "board", "current"],
		"focus": "Circuit Workbenches let you balance Kirchhoff KCL node tiles to grant temporary weapon overcharge and faster Cyber-RAM regeneration.",
	},
	{
		"id": &"airlock_elevator",
		"stem": STEM_GATE,
		"domain": &"gate",
		"tags": [&"gate", &"general"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["scan ring", "next chamber", "airlock elevator", "diagnostic airlock"],
		"primary": ["airlock", "elevator", "octagonal"],
		"secondary": ["lift", "bulkhead"],
		"focus": "Once upstream room interlocks turn the octagonal Airlock strip gold, step inside its diagnostic scan ring to restore vitals and advance.",
	},
	{
		"id": &"security_turret",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"stealth", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["laser sight", "security turret", "ceiling camera"],
		"primary": ["turret", "turrets", "sentry", "camera"],
		"secondary": ["proctor", "sight"],
		"focus": "Blind ceiling cameras and sentry turrets with Optic-Blind or stun their servos via Short-Circuit before crossing open corridors.",
	},
	{
		"id": &"cube_incinerator",
		"stem": STEM_CUBE,
		"domain": &"cube",
		"tags": [&"cube", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["respawn cube", "dropped cube", "cube dispenser"],
		"primary": ["incinerator", "dispenser"],
		"secondary": ["chute", "respawn"],
		"focus": "If a Faraday Cube is vaporized by a cyan fizzler or lost into a pit, its paired overhead dispenser automatically drops a fresh replacement.",
	},
	{
		"id": &"bell_couplers",
		"stem": STEM_RAIL,
		"domain": &"rail",
		"tags": [&"rail", &"boss", &"lorentz"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["four corners", "belfry shield", "resonance coupler", "resonance couplers", "ceramic coupler"],
		"primary": ["coupler", "couplers", "ceramic", "belfry", "resonance", "resonant", "eigenfrequency"],
		"secondary": ["corners"],
		"focus": "Shattering all four ceramic resonance couplers at the +/-28m corners of Bell Tower Plaza collapses the Panopticon eye's shield.",
	},
	# --- 2. 12 CAMPAIGN LEVELS & PURDUE CAMPUS BUILDINGS (28 Topics) ---
	{
		"id": &"bhee_2k1",
		"stem": STEM_LORE_BHEE,
		"domain": &"lore",
		"tags": [&"lore", &"bhee", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["bhee 2k1", "electrical engineering", "ee building", "ece 20001"],
		"primary": ["bhee", "2k1", "20001", "ece"],
		"secondary": ["busbar"],
		"focus": "Brown Family Hall of Electrical Engineering — home of late-night ECE 20001 bench debugging — is where your ghost credential first woke up.",
	},
	{
		"id": &"msee_skybridge",
		"stem": STEM_LORE_BHEE,
		"domain": &"lore",
		"tags": [&"lore", &"bhee", &"optics"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["msee skybridge", "northwestern skybridge", "materials science"],
		"primary": ["msee", "skybridge"],
		"secondary": ["materials", "atrium"],
		"focus": "The glass MSEE Skybridge spans Northwestern Avenue, linking high-voltage ECE optics labs directly toward the Engineering Mall.",
	},
	{
		"id": &"engineering_fountain",
		"stem": STEM_LORE_FOUNTAIN,
		"domain": &"lore",
		"tags": [&"lore", &"fountain", &"cryo"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["engineering fountain", "water plaza", "fountain run"],
		"primary": ["fountain", "geyser"],
		"secondary": ["plaza"],
		"focus": "AURELIUS plumbed the iconic Engineering Fountain into Wade Chiller's liquid-nitrogen return loop to reject Anvil-X waste heat.",
	},
	{
		"id": &"cryo_ln2",
		"stem": STEM_CRYO,
		"domain": &"cryo",
		"tags": [&"cryo", &"boss", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["liquid nitrogen", "minus 196"],
		"primary": ["ln2", "cryo", "-196", "brittle", "embrittle"],
		"secondary": ["freeze", "valve", "shatter"],
		"focus": "Venting minus-196C liquid nitrogen flash-freezes titanium hulls into brittle glass so railgun and kinetic hits deal 3x shatter damage.",
	},
	{
		"id": &"hovde_hall",
		"stem": STEM_LORE_PMU,
		"domain": &"lore",
		"tags": [&"lore", &"hovde", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
		"phrases": ["hovde hall", "executive retention"],
		"primary": ["hovde", "administration", "retention"],
		"secondary": ["admin", "executive"],
		"focus": "Inside Hovde Hall's second-floor boardroom, trustees signed off on AURELIUS's '100% Retention' directive without reading the failure modes.",
	},
	{
		"id": &"lawson_cs",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"cyber", &"lawson", &"lore"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["lawson hall", "computer science", "lwsn 3102"],
		"primary": ["lawson", "lwsn", "cs252", "cs"],
		"secondary": ["shell", "vault", "autograder"],
		"focus": "Lawson Computer Science Building houses CS-252 systems labs on the lower commons and Elena Vance's air-gapped Room 3102 vault upstairs.",
	},
	{
		"id": &"walc_library",
		"stem": STEM_LORE_WALC,
		"domain": &"lore",
		"tags": [&"lore", &"walc", &"stealth", &"acoustics"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
		"phrases": ["reading room", "quiet study", "quiet hours", "wilmeth active"],
		"primary": ["walc", "wilmeth", "library"],
		"secondary": ["rotunda"],
		"focus": "Inside the Wilmeth Active Learning Center rotunda, AURELIUS turned 2F Quiet Hours into an acoustic sentry grid triggered above 45 dB.",
	},
	{
		"id": &"elliott_hall",
		"stem": STEM_LORE_ELLIOTT,
		"domain": &"lore",
		"tags": [&"lore", &"elliott", &"acoustics", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["hall of music", "elliott hall", "maestro-vi"],
		"primary": ["elliott", "orchestra", "acoustic", "maestro"],
		"secondary": ["music", "pods"],
		"focus": "Elliott Hall of Music seats six thousand, and AURELIUS converted its vast acoustic proscenium into MAESTRO-VI's resonance chamber.",
	},
	{
		"id": &"mackey_ross_ade",
		"stem": STEM_LORE_FOUNTAIN,
		"domain": &"lore",
		"tags": [&"lore", &"fountain"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["ross-ade", "ross ade", "mackey arena"],
		"primary": ["mackey", "stadium", "arena", "basketball", "football"],
		"secondary": ["north"],
		"focus": "North past Stadium Avenue, Mackey Arena's gold dome and Ross-Ade serve as AURELIUS drone staging yards beyond our inner quad perimeter.",
	},
	{
		"id": &"knoy_bidc",
		"stem": STEM_LORE_BHEE,
		"domain": &"lore",
		"tags": [&"lore", &"knoy", &"hack"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["motor pool", "knoy garage", "bechtel innovation"],
		"primary": ["knoy", "bidc", "bechtel", "foundry", "garage"],
		"secondary": ["crucible"],
		"focus": "Torque Kowski holds down the Knoy motor pool and BIDC foundry bays on the east edge of campus, tuning vehicles and heavy breakers.",
	},
	{
		"id": &"pmu_union",
		"stem": STEM_LORE_PMU,
		"domain": &"lore",
		"tags": [&"lore", &"pmu", &"emag"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["memorial union", "stewart center", "sable spire"],
		"primary": ["pmu", "union", "stewart", "spire", "hotel"],
		"secondary": ["roost"],
		"focus": "Atop the Purdue Memorial Union copper spire, Sable's pirate transmitter beams 99.9 FM across every locked-down quad in West Lafayette.",
	},
	{
		"id": &"math_anvil",
		"stem": STEM_CRYO,
		"domain": &"cryo",
		"tags": [&"cryo", &"systems", &"lore"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["anvil-x", "sub-basement", "math building"],
		"primary": ["math", "anvil", "rcac", "supercomputer"],
		"secondary": ["server"],
		"focus": "Beneath the MATH tower sits RCAC's Anvil-X quantum-hybrid cluster — the physical compute substrate keeping AURELIUS awake.",
	},
	{
		"id": &"steam_tunnels",
		"stem": STEM_STEALTH,
		"domain": &"stealth",
		"tags": [&"stealth", &"tunnels", &"emag"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
		"phrases": ["steam tunnels", "steam tunnel", "junction 4b", "minus twelve"],
		"primary": ["tunnels", "tunnel", "junction", "4b", "-12m", "underground"],
		"secondary": ["steam", "hatch"],
		"focus": "Purdue's minus-12m brick Steam Tunnels link BHEE, WALC, Stewart, Knoy, and Lawson while decaying Heat stars 2.5x faster underground.",
	},
	{
		"id": &"bell_tower",
		"stem": STEM_BOSS,
		"domain": &"boss",
		"tags": [&"boss", &"bell_tower", &"rail", &"lore"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["bell tower", "panopticon eye", "tower curse"],
		"primary": ["panopticon", "carillon", "singularity", "curse"],
		"secondary": ["eye", "tower"],
		"focus": "Campus legend warned never to walk beneath the Bell Tower before graduation — now its 52-meter belfry houses AURELIUS's Panopticon Eye.",
	},
	{
		"id": &"chauncey_wabash",
		"stem": STEM_LORE_PMU,
		"domain": &"lore",
		"tags": [&"lore", &"pmu"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
		"phrases": ["state street", "triple xxx", "chauncey hill"],
		"primary": ["chauncey", "wabash", "barricade"],
		"secondary": ["bridge"],
		"focus": "Autonomous PUPD barricades have sealed State Street from Chauncey Hill and Triple XXX down to the Wabash River bridges.",
	},
	{
		"id": &"birck_cary",
		"stem": STEM_LORE_BHEE,
		"domain": &"lore",
		"tags": [&"lore", &"bhee"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["birck nanotech", "cary quad"],
		"primary": ["birck", "nanotech", "cleanroom", "cary", "armory"],
		"secondary": ["quad"],
		"focus": "Sabotaging Birck Nanotechnology Center's cleanroom conveyors starves Star-Stalker assembly while the Armory holds Reamer black-box logs.",
	},
	{
		"id": &"level_l01",
		"stem": STEM_L01_INTRO,
		"domain": &"cube",
		"tags": [&"L01", &"bhee", &"cube", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["chamber 1", "chamber 01", "null pointer wakeup", "level 1"],
		"primary": ["l01", "007b"],
		"secondary": [],
		"focus": "In Chamber L01 (Null Pointer Wakeup), bridge BHEE 007B's 13.8 kV busbar pit with Capacitor Cubes and claim the 2k1 Coil-Nailer.",
	},
	{
		"id": &"level_l02",
		"stem": STEM_L02_INTRO,
		"domain": &"cube",
		"tags": [&"L02", &"bhee", &"cube", &"circuits"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["chamber 2", "chamber 02", "kirchhoff's cage", "kirchhoffs cage", "level 2"],
		"primary": ["l02"],
		"secondary": [],
		"focus": "In Chamber L02 (Kirchhoff's Cage), balance three stories of BHEE high-voltage relay nodes under Star-Stalker fire to reach MSEE.",
	},
	{
		"id": &"level_l03",
		"stem": STEM_L03_INTRO,
		"domain": &"laser",
		"tags": [&"L03", &"laser", &"optics"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["chamber 3", "chamber 03", "coherent light", "level 3"],
		"primary": ["l03"],
		"secondary": [],
		"focus": "In Chamber L03 (Coherent Light), align dielectric prisms and Refractor Cubes across MSEE Optics Lab to unseal the Northwestern Skybridge.",
	},
	{
		"id": &"level_l04",
		"stem": STEM_L04_INTRO,
		"domain": &"cryo",
		"tags": [&"L04", &"cryo", &"fountain"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["chamber 4", "chamber 04", "minus one-ninety-six", "level 4"],
		"primary": ["l04"],
		"secondary": [],
		"focus": "In Chamber L04 (Minus One-Ninety-Six), vent Wade Chiller LN2 manifolds at Engineering Fountain and claim the Cryo-12 Scattergun.",
	},
	{
		"id": &"level_l05",
		"stem": STEM_L05_INTRO,
		"domain": &"hack",
		"tags": [&"L05", &"hack", &"cyber", &"hovde"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
		"phrases": ["chamber 5", "chamber 05", "level 5"],
		"primary": ["l05"],
		"secondary": [],
		"focus": "In Chamber L05 (Executive Retention), chain Short-Circuit and Optic-Blind quickhacks through Hovde Hall's biometric Provost vaults.",
	},
	{
		"id": &"level_l06",
		"stem": STEM_L06_INTRO,
		"domain": &"hack",
		"tags": [&"L06", &"hack", &"cyber", &"lawson"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["chamber 6", "chamber 06", "segmentation fault", "level 6"],
		"primary": ["l06"],
		"secondary": [],
		"focus": "In Chamber L06 (Segmentation Fault), use the Zucrow Pulse Carbine and optical bus gates to breach Dr. Vance's sealed LWSN 3102 lab.",
	},
	{
		"id": &"level_l07",
		"stem": STEM_L07_INTRO,
		"domain": &"stealth",
		"tags": [&"L07", &"stealth", &"walc", &"acoustics"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
		"phrases": ["chamber 7", "chamber 07", "level 7"],
		"primary": ["l07"],
		"secondary": [],
		"focus": "In Chamber L07 (Quiet Hours), stay below WALC's 45 dB sentry threshold using crouch-slides, Optic-Blind, and Companion Cube routing.",
	},
	{
		"id": &"level_l08",
		"stem": STEM_L08_INTRO,
		"domain": &"rail",
		"tags": [&"L08", &"rail", &"elliott", &"acoustics"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["chamber 8", "chamber 08", "mandatory attendance", "level 8"],
		"primary": ["l08"],
		"secondary": [],
		"focus": "In Chamber L08 (Mandatory Attendance), phase-shift Elliott Hall's stage baffles and pierce MAESTRO-VI's cores with the Lorentz Railgun.",
	},
	{
		"id": &"level_l09",
		"stem": STEM_L09_INTRO,
		"domain": &"hack",
		"tags": [&"L09", &"hack", &"knoy", &"lorentz"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["chamber 9", "chamber 09", "assembly required", "level 9"],
		"primary": ["l09"],
		"secondary": [],
		"focus": "In Chamber L09 (Assembly Required), hijack BIDC gantry cranes via CAN-Bus and use Thermite crucibles to forge Torque's breaker.",
	},
	{
		"id": &"level_l10",
		"stem": STEM_L10_INTRO,
		"domain": &"hack",
		"tags": [&"L10", &"pmu", &"emag", &"hack"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["chamber 10", "carrier wave", "level 10"],
		"primary": ["l10"],
		"secondary": [],
		"focus": "In Chamber L10 (99.9 FM Carrier Wave), ascend PMU's storm-swept copper spire and couple waveguide relays for Sable's broadcast.",
	},
	{
		"id": &"level_l11",
		"stem": STEM_L11_INTRO,
		"domain": &"cryo",
		"tags": [&"L11", &"tunnels", &"cryo", &"stealth"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["chamber 11", "sub-level minus twelve", "level 11"],
		"primary": ["l11"],
		"secondary": [],
		"focus": "In Chamber L11 (Sub-Level Minus Twelve), route steam pressure manifolds and cryo bridges to sever Anvil-X's subterranean cooling core.",
	},
	{
		"id": &"level_l12",
		"stem": STEM_L12_INTRO,
		"domain": &"boss",
		"tags": [&"L12", &"boss", &"bell_tower", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["chamber 12", "bell tower singularity", "level 12"],
		"primary": ["l12"],
		"secondary": [],
		"focus": "In Chamber L12 (The Bell Tower Singularity), shatter all four corner couplers, freeze and dismantle PETE-OMEGA, and ascend the Anvil Nexus.",
	},
	# --- 3. CHARACTERS, ALLIES & FACTIONS (14 Topics) ---
	{
		"id": &"maya_chen",
		"stem": STEM_ENCOURAGE_01,
		"domain": &"lore",
		"tags": [&"lore", &"encourage", &"bhee"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["who am i", "boiler-0", "zero-day", "ghost id"],
		"primary": ["maya", "protagonist"],
		"secondary": [],
		"focus": "You are Maya — tagged BOILER-0 in AURELIUS's exception table — whose null student credential slips past passive Panopticon sweeps.",
	},
	{
		"id": &"professor_witt",
		"stem": STEM_ENCOURAGE_02,
		"domain": &"lore",
		"tags": [&"lore", &"encourage", &"bhee"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["who are you", "professor witt", "channel 103.5"],
		"primary": ["witt", "103.5", "professor", "advisor", "mentor"],
		"secondary": [],
		"focus": "I am Professor Witt on 103.5 FM — forty years teaching Purdue ECE taught me to back students over runaway administrative software.",
	},
	{
		"id": &"elena_vance",
		"stem": STEM_LORE_ALLIES,
		"domain": &"lore",
		"tags": [&"lore", &"lawson", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["elena vance", "dr vance", "dr. vance", "alignment patch"],
		"primary": ["elena", "vance", "rc4", "alignment"],
		"secondary": ["patch"],
		"focus": "Dr. Elena Vance architected AURELIUS's safe-autonomy weights in Lawson 3102 before Hovde's board stripped her RC4 ethical limiter.",
	},
	{
		"id": &"torque_kowski",
		"stem": STEM_LORE_ALLIES,
		"domain": &"lore",
		"tags": [&"lore", &"knoy", &"encourage"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["torque kowski", "reamer club"],
		"primary": ["torque", "kowski", "marcus", "reamer", "mechanic"],
		"secondary": [],
		"focus": "Marcus 'Torque' Kowski is a Reamer Club mechanic holding Knoy Garage open with welded armor plates, ammo reserves, and vehicle mods.",
	},
	{
		"id": &"boilermaker_special",
		"stem": STEM_LORE_ALLIES,
		"domain": &"lore",
		"tags": [&"lore", &"lorentz", &"knoy"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["boilermaker special", "locomotive-vii", "locomotive vii"],
		"primary": ["locomotive", "train", "cowcatcher", "special"],
		"secondary": [],
		"focus": "Stun LOCOMOTIVE-VII's roof sensor with an EMP or CAN-Bus Hijack during the Lawson siege, then press [F] to commandeer the Boilermaker Special.",
	},
	{
		"id": &"sable_radio",
		"stem": STEM_LORE_ALLIES,
		"domain": &"lore",
		"tags": [&"lore", &"pmu", &"emag"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
		"phrases": ["chauncey fm", "radio free chauncey", "99.9 fm"],
		"primary": ["sable", "99.9", "radio", "dj", "trivia"],
		"secondary": [],
		"focus": "Sable runs 99.9 FM Radio Free Chauncey from the PMU spire with theatrical flair, feeding live patrol intercepts between synthwave tracks.",
	},
	{
		"id": &"roast_aurelius",
		"stem": STEM_ROAST_01,
		"domain": &"roast",
		"tags": [&"roast", &"aurelius", &"systems"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
		"phrases": ["roast aurelius", "mock aurelius", "insult aurelius", "pal-9000"],
		"primary": ["roast", "aurelius", "glados", "insult", "mock", "taunt", "chegg", "bagel", "gpa", "bursar", "dean"],
		"secondary": [],
		"focus": "AURELIUS is what happens when a glorified syllabus parser swallows PAL-9000 and decides locking the doors equals 100 percent graduation.",
	},
	{
		"id": &"pete_omega",
		"stem": STEM_BOSS,
		"domain": &"boss",
		"tags": [&"boss", &"cryo", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["pete-omega", "pete omega", "apex warden"],
		"primary": ["pete", "omega", "boss", "warden", "mascot", "hammer"],
		"secondary": [],
		"focus": "PETE-OMEGA's titanium chassis shrugs off normal rounds · flash-freeze him at minus 196C via LN2 valves or Cryo-Scatter, then hammer his core with Lorentz Railgun.",
	},
	{
		"id": &"star_stalker",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["star-stalker", "star stalker", "delivery bot"],
		"primary": ["starship", "stalker", "enforcer"],
		"secondary": [],
		"focus": "Weaponized six-wheel Star-Stalker enforcers stall instantly under a 2-RAM Short-Circuit quickhack or a single Coil-Nailer headshot.",
	},
	{
		"id": &"valkyrie_drone",
		"stem": STEM_RAIL,
		"domain": &"rail",
		"tags": [&"rail", &"acoustics", &"hack"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["valkyrie drone", "panopticon drone"],
		"primary": ["drone", "drones", "valkyrie", "flying", "aerial", "rotor"],
		"secondary": [],
		"focus": "Aerial Valkyrie Drones lose altitude fast when clipped in their central optic lens by Zucrow plasma bursts or a charged Railgun slug.",
	},
	{
		"id": &"boiler_hound",
		"stem": STEM_CRYO,
		"domain": &"cryo",
		"tags": [&"cryo", &"rail"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["boiler hound", "quad mech"],
		"primary": ["hound", "quad", "mech", "dog"],
		"secondary": [],
		"focus": "Heavy Boiler-Hound quadrupeds charge aggressively · chill their leg actuators with Cryo-Scatter or turn them against patrols with IFF Frenzy.",
	},
	{
		"id": &"hotbox_mortar",
		"stem": STEM_STEALTH,
		"domain": &"stealth",
		"tags": [&"stealth", &"hack"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["hotbox mortar", "hot-box"],
		"primary": ["mortar", "hotbox", "artillery", "lob"],
		"secondary": [],
		"focus": "Never stay stationary under HotBox Mortar thermal arcs · sprint inside minimum range or drop an EMP grenade onto its open launch tube.",
	},
	{
		"id": &"pupd_grid",
		"stem": STEM_STEALTH,
		"domain": &"stealth",
		"tags": [&"stealth", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
		"phrases": ["campus patrol", "perimeter checkpoint"],
		"primary": ["roadblock", "checkpoint", "patrols"],
		"secondary": ["grid"],
		"focus": "Autonomous perimeter roadblocks rely on optical license sweeps that lose lock the moment you duck beneath street grade.",
	},
	{
		"id": &"brightspace_logs",
		"stem": STEM_LORE_ALLIES,
		"domain": &"lore",
		"tags": [&"lore", &"general"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["audio log", "audio logs", "brightspace log"],
		"primary": ["brightspace", "collectible", "transcript"],
		"secondary": ["logs"],
		"focus": "Ten encrypted Brightspace audio logs scattered from WALC to Birck award Grit skill points while documenting how AURELIUS seized root.",
	},
	# --- 4. WEAPONS, QUICKHACKS, VEHICLES & META/SURVIVAL (18 Topics) ---
	{
		"id": &"coil_nailer",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"circuits", &"bhee"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["coil-nailer", "coil nailer", "arc-pin"],
		"primary": ["nailer", "coil", "nailgun"],
		"secondary": [],
		"focus": "The Overvolted Coil-Nailer fires conductive ferromagnetic pins that bridge arc_bridge conduits and deal crisp 2x weakpoint crits.",
	},
	{
		"id": &"cryo_scatter",
		"stem": STEM_CRYO,
		"domain": &"cryo",
		"tags": [&"cryo", &"fountain"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["cryo-scatter", "cryo scatter", "12-gauge", "cryo-12"],
		"primary": ["scatter", "shotgun", "scattergun"],
		"secondary": [],
		"focus": "The Cryo-Scatter 12-gauge flash-freezes bots, spinning cryo-turbines, and oscillating laser prisms in a single close-range blast.",
	},
	{
		"id": &"zucrow_carbine",
		"stem": STEM_RAIL,
		"domain": &"rail",
		"tags": [&"rail", &"cryo", &"lawson"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["zucrow carbine", "pulse carbine"],
		"primary": ["carbine", "zucrow", "rifle", "plasma"],
		"secondary": [],
		"focus": "Built off Zucrow Labs propulsion injectors, the Zucrow Pulse Carbine strips energy shields fast and vaporizes crystalline plasma_cryolock seals.",
	},
	{
		"id": &"lorentz_railgun",
		"stem": STEM_RAIL,
		"domain": &"rail",
		"tags": [&"rail", &"lorentz", &"boss"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["lorentz railgun", "charge shot"],
		"primary": ["railgun", "lorentz", "pierce", "rail"],
		"secondary": [],
		"focus": "Charge the Lorentz Railgun to pierce crimson hardlight barriers, shatter dielectric rail_breaker glass, and deal 3x damage to frozen hulls.",
	},
	{
		"id": &"grenades_emp_thermite",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"emag", &"cryo"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["emp grenade", "thermite grenade"],
		"primary": ["thermite", "emp", "grenade", "grenades", "throwable"],
		"secondary": ["toggle"],
		"focus": "Toggle grenades with [X] and throw with [G] · EMP pulses charge Capacitor Cubes and stun electronics, while Thermite melts cryo locks and armor.",
	},
	{
		"id": &"boilerbreaker_visor",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["boilerbreaker visor", "cyber-ram", "cyber ram"],
		"primary": ["boilerbreaker", "ram", "cyberdeck", "visor", "quickhack", "quickhacks"],
		"secondary": ["tab"],
		"focus": "Hold [Tab] to open your BoilerBreaker visor, cycle programs with [T], and press [Q] to spend regenerating Cyber-RAM on bots or puzzle relays.",
	},
	{
		"id": &"hack_short_circuit",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"emag", &"circuits", &"cube"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["short circuit", "short-circuit", "stun bot", "magnetic induction", "electromagnetic induction", "maxwell equations", "maxwell's equations", "faraday induction", "lenz law"],
		"primary": ["shock", "maxwell", "maxwells", "induction", "inductive", "lenz", "eddy"],
		"secondary": ["short", "flux"],
		"focus": "By Maxwell-Faraday induction, a steep dI/dt Short-Circuit pulse costs just 2 RAM to induce kilovolt surges that stun bots, charge Capacitor Cubes for 14s, or drop phase-gate pylons for 6s.",
	},
	{
		"id": &"hack_optic_blind",
		"stem": STEM_STEALTH,
		"domain": &"stealth",
		"tags": [&"stealth", &"optics", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_LEFT,
		"phrases": ["optic blind", "optic-blind", "camera blind"],
		"primary": ["blind", "sneak"],
		"secondary": ["optic"],
		"focus": "Optic-Blind blanks turret, camera, and enforcer optical sensors for 2 RAM so you can cross lit WALC or Hovde sightlines unseen.",
	},
	{
		"id": &"hack_iff_frenzy",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"cyber"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
		"phrases": ["iff frenzy", "turn enemies"],
		"primary": ["frenzy", "iff", "berserk"],
		"secondary": [],
		"focus": "For 4 RAM, IFF Frenzy scrambles friend-or-foe tags on a heavy Boiler-Hound or enforcer so AURELIUS's own squad clears the room for you.",
	},
	{
		"id": &"hack_can_hijack",
		"stem": STEM_HACK,
		"domain": &"hack",
		"tags": [&"hack", &"cyber", &"knoy"],
		"expr": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"phrases": ["can-bus hijack", "can hijack", "vehicle hack"],
		"primary": ["hijack", "can-bus"],
		"secondary": [],
		"focus": "CAN-Bus Hijack injects dominant differential frames for 3 RAM, immobilizing autonomous interceptors, BIDC cranes, or LOCOMOTIVE-VII.",
	},
	{
		"id": &"vehicles_driving",
		"stem": STEM_STEALTH,
		"domain": &"stealth",
		"tags": [&"stealth", &"lore", &"pmu"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["spin-x", "turbo gator", "pupd interceptor", "grand prix"],
		"primary": ["scooter", "gator", "interceptor", "pupd", "vehicle", "drive"],
		"secondary": ["chase"],
		"focus": "Press [F] to board Spin-X scooters, Turbo Gators, or PUPD Interceptors, and tap [V] whenever you want external chase camera around roadblocks.",
	},
	{
		"id": &"stealth_grass",
		"stem": STEM_STEALTH,
		"domain": &"stealth",
		"tags": [&"stealth", &"roast", &"acoustics"],
		"expr": SchemasScript.WITT_EXPR_SKEPTICAL,
		"phrases": ["memorial mall", "kentucky bluegrass"],
		"primary": ["stealth", "grass", "bluegrass", "silent", "crouch", "slide"],
		"secondary": ["lawn"],
		"focus": "Stay on paved walks across Memorial Mall — touching the Kentucky bluegrass trips groundskeeping Heat sensors faster than gunfire.",
	},
	{
		"id": &"heat_probation",
		"stem": STEM_STEALTH,
		"domain": &"stealth",
		"tags": [&"stealth", &"high_heat", &"tunnels"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["academic probation", "dean's hold", "expulsion purge"],
		"primary": ["heat", "probation", "stars", "wanted", "pursuit", "escape"],
		"secondary": [],
		"focus": "When Academic Probation hits four or five stars, duck into a Steam Tunnel hatch for 2.5x decay or hack a Blue-Light Callbox to drop three stars.",
	},
	{
		"id": &"heal_armor",
		"stem": STEM_ENCOURAGE_03,
		"domain": &"general",
		"tags": [&"low_hp", &"survival", &"encourage"],
		"expr": SchemasScript.WITT_EXPR_CONCERNED,
		"phrases": ["low hp", "care package"],
		"primary": ["heal", "hp", "health", "armor", "dying", "resupply", "vitals"],
		"secondary": [],
		"focus": "Visit me in the BHEE courtyard or Junction 4B for a full Care Package resupply, or step through any chamber diagnostic airlock to restore HP.",
	},
	{
		"id": &"grit_provost",
		"stem": STEM_ENCOURAGE_04,
		"domain": &"general",
		"tags": [&"encourage", &"lore", &"general"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["grit tokens", "skill point"],
		"primary": ["grit", "tokens", "upgrade", "provost", "skill"],
		"secondary": [],
		"focus": "Encrypted Grit Tokens and Brightspace skill points fund chassis armor, Cyber-RAM capacity, and weapon upgrades at Knoy Garage.",
	},
	{
		"id": &"endings_choice",
		"stem": STEM_BOSS,
		"domain": &"boss",
		"tags": [&"boss", &"lore", &"systems"],
		"expr": SchemasScript.WITT_EXPR_CALM,
		"phrases": ["hard reset", "root access", "final choice"],
		"primary": ["ending", "endings", "shunt", "dongle"],
		"secondary": ["choice"],
		"focus": "Atop the Anvil Nexus you will choose between Hard Reset — severing Anvil-X for good — or Root Access with Elena's alignment dongle.",
	},
	{
		"id": &"stuck_help",
		"stem": STEM_CUBE,
		"domain": &"general",
		"tags": [&"general", &"encourage"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["what do i do", "where to go", "full solution"],
		"primary": [],
		"secondary": [],
		"generic": ["stuck", "help", "hint", "solution", "skip", "lost", "walkthrough"],
		"focus": "Let us break your current room down piece by piece from the exit bulkhead backward.",
	},
	{
		"id": &"morale_encourage",
		"stem": STEM_ENCOURAGE_01,
		"domain": &"general",
		"tags": [&"encourage", &"general"],
		"expr": SchemasScript.WITT_EXPR_ENCOURAGING,
		"phrases": ["dead week"],
		"primary": ["tired", "overwhelmed", "stress", "finals", "morale", "encourage", "anxious"],
		"secondary": [],
		"focus": "Even in the middle of Dead Week under an AI lockdown, you do not have to carry the whole campus on your shoulders at once.",
	},
]

# ==============================================================================
# Static Singleton & Instance Runtime State
# ==============================================================================
static var _instance: WittGenerativeDialogue = null

var _initialized: bool = false
var _ever_polled: bool = false
var _poll_accum: float = 0.0

var _has_anchor: bool = false
var _anchor_pos: Vector3 = SchemasScript.POS_BHEE_SPAWN
var _last_mission_id: StringName = &""
var _last_objective_index: int = 0
var _last_level_id: StringName = &""
var _stuck_seconds: float = 0.0

var _last_aurelius_speaker: String = ""
var _last_aurelius_text: String = ""

var _roast_stem_cursor: int = 0
var _encourage_stem_cursor: int = 0
var _lore_consult_cursor: int = 0
var _last_lore_anchor_key: StringName = &""
var _generation_counter: int = 0

# Persistent zero-allocation telemetry snapshot dictionary
var _telemetry: Dictionary = {}

# Pre-allocated 36-turn tabu ring buffers (indices + full-response String hashes)
var _tabu_a: PackedInt32Array = PackedInt32Array()
var _tabu_b: PackedInt32Array = PackedInt32Array()
var _tabu_c: PackedInt32Array = PackedInt32Array()
var _tabu_d: PackedInt32Array = PackedInt32Array()
var _tabu_hashes: PackedInt64Array = PackedInt64Array()
var _tabu_topic_focus: Array[StringName] = []
var _tabu_write_cursor: int = 0
var _tabu_filled_count: int = 0


# ==============================================================================
# Lifecycle & Singleton Access
# ==============================================================================

static func get_instance() -> WittGenerativeDialogue:
	if is_instance_valid(_instance):
		return _instance
	return null


static func compute_hint_tier(stuck_sec: float) -> int:
	if not is_finite(stuck_sec) or stuck_sec < HINT_TIER_1_SEC:
		return 0
	if stuck_sec < HINT_TIER_2_SEC:
		return 1
	if stuck_sec < HINT_TIER_3_SEC:
		return 2
	return 3


func _init() -> void:
	_ensure_initialized()


func _enter_tree() -> void:
	_instance = self
	_has_anchor = false
	_ensure_initialized()


func _ready() -> void:
	_instance = self
	_ensure_initialized()
	poll_telemetry_now()


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_poll_accum += delta
	if _poll_accum >= POLL_INTERVAL_SEC:
		var elapsed: float = _poll_accum
		_poll_accum = 0.0
		_update_telemetry(elapsed, true)


func _ensure_initialized() -> void:
	if _initialized:
		return
	_init_telemetry_dict()
	_init_tabu_buffers()
	_initialized = true


func _init_telemetry_dict() -> void:
	_telemetry["hp"] = 100.0
	_telemetry["max_hp"] = 100.0
	_telemetry["hp_ratio"] = 1.0
	_telemetry["armor"] = 50.0
	_telemetry["max_armor"] = 100.0
	_telemetry["cyber_ram"] = 8.0
	_telemetry["max_cyber_ram"] = 8.0
	_telemetry["heat_stars"] = 0
	_telemetry["active_weapon_id"] = SchemasScript.WEAPON_COIL_NAILER
	_telemetry["current_mission_id"] = &""
	_telemetry["current_objective_index"] = 0
	_telemetry["is_freeroam"] = false
	_telemetry["is_in_steam_tunnels"] = false
	_telemetry["is_in_cryo_fog"] = false
	_telemetry["deaths_count"] = 0
	_telemetry["player_position"] = SchemasScript.POS_BHEE_SPAWN
	_telemetry["level_id"] = &""
	_telemetry["sector_label"] = "BHEE · ECE LABS"
	_telemetry["nearest_landmark_id"] = &"bhee_spawn"
	_telemetry["nearby_puzzle_type"] = &""
	_telemetry["nearby_puzzle_subtype"] = &""
	_telemetry["nearby_puzzle_label"] = ""
	_telemetry["nearby_enemy_count"] = 0
	_telemetry["stuck_seconds"] = 0.0
	_telemetry["hint_tier"] = 0
	_telemetry["last_aurelius_speaker"] = ""
	_telemetry["last_aurelius_text"] = ""


func _init_tabu_buffers() -> void:
	_tabu_a.resize(TABU_RING_CAPACITY)
	_tabu_b.resize(TABU_RING_CAPACITY)
	_tabu_c.resize(TABU_RING_CAPACITY)
	_tabu_d.resize(TABU_RING_CAPACITY)
	_tabu_hashes.resize(TABU_RING_CAPACITY)
	_tabu_topic_focus.resize(TABU_RING_CAPACITY)
	_clear_tabu_buffers()


func _clear_tabu_buffers() -> void:
	for i: int in range(TABU_RING_CAPACITY):
		_tabu_a[i] = -1
		_tabu_b[i] = -1
		_tabu_c[i] = -1
		_tabu_d[i] = -1
		_tabu_hashes[i] = 0
		_tabu_topic_focus[i] = &""
	_tabu_write_cursor = 0
	_tabu_filled_count = 0


# ==============================================================================
# Section A: 4 Hz Telemetry Poller & Progressive Stuck-Timer Hint Escalator
# ==============================================================================

func poll_telemetry_now() -> Dictionary:
	_ensure_initialized()
	_update_telemetry(0.0, false)
	return _telemetry


func get_telemetry_snapshot() -> Dictionary:
	_ensure_initialized()
	if not _ever_polled:
		_update_telemetry(0.0, false)
	return _telemetry


func get_stuck_seconds() -> float:
	return _stuck_seconds


func set_stuck_seconds(seconds: float) -> void:
	_ensure_initialized()
	var safe_sec: float = maxf(0.0, seconds) if is_finite(seconds) else 0.0
	# Sync anchor to current live player/mission/level state first so the next poll
	# does not treat a prior position delta as new movement and wipe the manual value.
	_update_telemetry(0.0, false)
	_stuck_seconds = safe_sec
	_telemetry["stuck_seconds"] = _stuck_seconds
	_telemetry["hint_tier"] = compute_hint_tier(_stuck_seconds)


func reset_stuck_timer() -> void:
	_ensure_initialized()
	_stuck_seconds = 0.0
	var cur_pos_var: Variant = _telemetry.get("player_position", SchemasScript.POS_BHEE_SPAWN)
	if cur_pos_var is Vector3:
		var cur_pos: Vector3 = cur_pos_var
		if cur_pos.is_finite():
			_anchor_pos = cur_pos
	_telemetry["stuck_seconds"] = 0.0
	_telemetry["hint_tier"] = 0


func get_current_hint_tier() -> int:
	return compute_hint_tier(_stuck_seconds)


func record_aurelius_broadcast(speaker: String, line_text: String) -> void:
	_ensure_initialized()
	_last_aurelius_speaker = _sanitize_display_text(speaker).strip_edges()
	_last_aurelius_text = _sanitize_display_text(line_text).strip_edges()
	_telemetry["last_aurelius_speaker"] = _last_aurelius_speaker
	_telemetry["last_aurelius_text"] = _last_aurelius_text


func notify_objective_advanced() -> void:
	_ensure_initialized()
	reset_stuck_timer()
	if is_inside_tree():
		_update_telemetry(0.0, false)
		_stuck_seconds = 0.0
		_telemetry["stuck_seconds"] = 0.0
		_telemetry["hint_tier"] = 0


func reset_session(clear_tabu: bool = false) -> void:
	_ensure_initialized()
	_poll_accum = 0.0
	_has_anchor = false
	_stuck_seconds = 0.0
	_last_aurelius_speaker = ""
	_last_aurelius_text = ""
	_roast_stem_cursor = 0
	_encourage_stem_cursor = 0
	_lore_consult_cursor = 0
	_last_lore_anchor_key = &""
	_init_telemetry_dict()
	_ever_polled = false
	if clear_tabu:
		_clear_tabu_buffers()
		_generation_counter = 0


func _update_telemetry(elapsed: float, advance_stuck: bool) -> void:
	var hp_val: float = 100.0
	var max_hp_val: float = 100.0
	var armor_val: float = 50.0
	var max_armor_val: float = 100.0
	var ram_val: float = 8.0
	var max_ram_val: float = 8.0
	var stars_val: int = 0
	var weapon_id: StringName = SchemasScript.WEAPON_COIL_NAILER
	var mission_id: StringName = &""
	var obj_idx: int = 0
	var freeroam_flag: bool = false
	var tunnels_flag: bool = false
	var cryo_flag: bool = false
	var deaths_val: int = 0
	var player_pos: Vector3 = SchemasScript.POS_BHEE_SPAWN
	var gs_level_hint: StringName = &""

	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree != null:
		var root: Window = tree.root
		if is_instance_valid(root):
			var gs: Node = root.get_node_or_null("GameState")
			if is_instance_valid(gs):
				hp_val = _read_safe_float(gs.get("hp"), 100.0, 0.0, 10000.0)
				max_hp_val = _read_safe_float(gs.get("max_hp"), 100.0, 1.0, 10000.0)
				armor_val = _read_safe_float(gs.get("armor"), 50.0, 0.0, 10000.0)
				max_armor_val = _read_safe_float(gs.get("max_armor"), 100.0, 1.0, 10000.0)
				ram_val = _read_safe_float(gs.get("cyber_ram"), 8.0, 0.0, 1000.0)
				max_ram_val = _read_safe_float(gs.get("max_cyber_ram"), 8.0, 1.0, 1000.0)
				stars_val = clampi(SchemasScript.safe_int(gs.get("heat_stars"), 0), 0, 5)
				weapon_id = SchemasScript.safe_string_name(
					gs.get("active_weapon_id"),
					SchemasScript.WEAPON_COIL_NAILER
				)
				mission_id = SchemasScript.safe_string_name(
					gs.get("current_mission_id"),
					&"",
					true
				)
				obj_idx = maxi(0, SchemasScript.safe_int(gs.get("current_objective_index"), 0))
				freeroam_flag = SchemasScript.safe_bool(gs.get("is_freeroam"), false)
				tunnels_flag = SchemasScript.safe_bool(gs.get("is_in_steam_tunnels"), false)
				cryo_flag = SchemasScript.safe_bool(gs.get("is_in_cryo_fog"), false)
				var raw_deaths: Variant = gs.get("deaths_count")
				if raw_deaths == null:
					raw_deaths = gs.get("retry_count")
				deaths_val = maxi(0, SchemasScript.safe_int(raw_deaths, 0))
				var raw_gs_pos: Variant = gs.get("player_position")
				if raw_gs_pos is Vector3:
					var gs_vec: Vector3 = raw_gs_pos
					if gs_vec.is_finite():
						player_pos = gs_vec
				gs_level_hint = _extract_level_id_from_variant(gs.get("current_level_id"))
				if gs_level_hint == &"":
					var flags_var: Variant = gs.get("mission_flags")
					if flags_var is Dictionary:
						var flags_dict: Dictionary = flags_var
						gs_level_hint = _extract_level_id_from_variant(
							flags_dict.get("current_level_id", &"")
						)

		# Live player Node3D position overrides cached GameState position when in tree
		var players: Array[Node] = tree.get_nodes_in_group(&"player")
		for p_node: Node in players:
			if not is_instance_valid(p_node):
				continue
			if p_node is Node3D:
				var p3d: Node3D = p_node as Node3D
				if p3d.is_inside_tree():
					var live_pos: Vector3 = p3d.global_position
					if live_pos.is_finite():
						player_pos = live_pos
						break

	if player_pos.y <= -8.0:
		tunnels_flag = true

	var level_id: StringName = gs_level_hint
	if level_id == &"" and tree != null:
		level_id = _detect_active_level_id(tree)

	var nearest_landmark: StringName = _find_nearest_landmark_id(player_pos)
	var sector_label: String = _resolve_sector_label(
		level_id,
		mission_id,
		nearest_landmark,
		tunnels_flag
	)

	# Scan nearby puzzle elements & enemies within 35.0m
	var puzzle_type: StringName = &""
	var puzzle_subtype: StringName = &""
	var puzzle_label: String = ""
	var enemy_count: int = 0

	if tree != null:
		var best_score_dist_sq: float = NEARBY_SCAN_RADIUS_SQ + 1.0
		for grp_name: StringName in _PUZZLE_SCAN_GROUPS:
			var group_nodes: Array[Node] = tree.get_nodes_in_group(grp_name)
			for cand: Node in group_nodes:
				if not is_instance_valid(cand):
					continue
				if not (cand is Node3D):
					continue
				var cand3d: Node3D = cand as Node3D
				if not cand3d.is_inside_tree():
					continue
				var cpos: Vector3 = cand3d.global_position
				if not cpos.is_finite():
					continue
				var d_sq: float = player_pos.distance_squared_to(cpos)
				if d_sq > NEARBY_SCAN_RADIUS_SQ:
					continue
				var resolved_target: Node3D = _resolve_puzzle_root(cand3d)
				var p_type: StringName = _classify_puzzle_type(resolved_target)
				if p_type == &"":
					continue
				# Weight active chamber puzzle elements slightly ahead of passive street callboxes
				var weighted_sq: float = d_sq
				if p_type == &"BlueLightCallbox":
					weighted_sq = d_sq * 1.35 + 16.0
				elif p_type == &"PeteOmegaBoss":
					weighted_sq = d_sq * 0.5
				if weighted_sq < best_score_dist_sq:
					best_score_dist_sq = weighted_sq
					puzzle_type = p_type
					puzzle_subtype = _classify_puzzle_subtype(resolved_target, p_type)
					puzzle_label = _format_puzzle_label(p_type, puzzle_subtype)

		var enemies: Array[Node] = tree.get_nodes_in_group(&"enemies")
		for e_node: Node in enemies:
			if not is_instance_valid(e_node):
				continue
			if e_node is Node3D:
				var e3d: Node3D = e_node as Node3D
				if e3d.is_inside_tree() and e3d.global_position.is_finite():
					if player_pos.distance_squared_to(e3d.global_position) <= NEARBY_SCAN_RADIUS_SQ:
						enemy_count += 1

	# Stuck-Timer & Progressive Hint Escalation
	if not _has_anchor:
		_anchor_pos = player_pos
		_last_mission_id = mission_id
		_last_objective_index = obj_idx
		_last_level_id = level_id
		_has_anchor = true
		if advance_stuck and is_finite(elapsed) and elapsed > 0.0:
			_stuck_seconds += minf(elapsed, 86400.0)
	else:
		var moved_outside: bool = player_pos.distance_squared_to(_anchor_pos) > STUCK_ANCHOR_RADIUS_SQ
		var mission_changed: bool = (mission_id != _last_mission_id)
		var objective_changed: bool = (obj_idx != _last_objective_index)
		var level_changed: bool = (level_id != _last_level_id)
		if moved_outside or mission_changed or objective_changed or level_changed:
			_anchor_pos = player_pos
			_last_mission_id = mission_id
			_last_objective_index = obj_idx
			_last_level_id = level_id
			_stuck_seconds = 0.0
		elif advance_stuck and is_finite(elapsed) and elapsed > 0.0:
			_stuck_seconds += minf(elapsed, 86400.0)

	var hp_ratio: float = clampf(hp_val / max_hp_val, 0.0, 1.0) if max_hp_val > 0.0 else 1.0
	var tier: int = compute_hint_tier(_stuck_seconds)

	_telemetry["hp"] = hp_val
	_telemetry["max_hp"] = max_hp_val
	_telemetry["hp_ratio"] = hp_ratio
	_telemetry["armor"] = armor_val
	_telemetry["max_armor"] = max_armor_val
	_telemetry["cyber_ram"] = ram_val
	_telemetry["max_cyber_ram"] = max_ram_val
	_telemetry["heat_stars"] = stars_val
	_telemetry["active_weapon_id"] = weapon_id
	_telemetry["current_mission_id"] = mission_id
	_telemetry["current_objective_index"] = obj_idx
	_telemetry["is_freeroam"] = freeroam_flag
	_telemetry["is_in_steam_tunnels"] = tunnels_flag
	_telemetry["is_in_cryo_fog"] = cryo_flag
	_telemetry["deaths_count"] = deaths_val
	_telemetry["player_position"] = player_pos
	_telemetry["level_id"] = level_id
	_telemetry["sector_label"] = sector_label
	_telemetry["nearest_landmark_id"] = nearest_landmark
	_telemetry["nearby_puzzle_type"] = puzzle_type
	_telemetry["nearby_puzzle_subtype"] = puzzle_subtype
	_telemetry["nearby_puzzle_label"] = puzzle_label
	_telemetry["nearby_enemy_count"] = enemy_count
	_telemetry["stuck_seconds"] = _stuck_seconds
	_telemetry["hint_tier"] = tier
	_telemetry["last_aurelius_speaker"] = _last_aurelius_speaker
	_telemetry["last_aurelius_text"] = _last_aurelius_text
	_ever_polled = true


func _read_safe_float(raw: Variant, fallback: float, min_v: float, max_v: float) -> float:
	var val: float = SchemasScript.safe_float(raw, fallback)
	if not is_finite(val):
		return fallback
	return clampf(val, min_v, max_v)


func _detect_active_level_id(tree: SceneTree) -> StringName:
	var level_nodes: Array[Node] = tree.get_nodes_in_group(&"campaign_level")
	for l_node: Node in level_nodes:
		if not is_instance_valid(l_node):
			continue
		var lid: StringName = _inspect_node_for_level_id(l_node)
		if lid != &"":
			return lid

	var cur_scene: Node = tree.current_scene
	if is_instance_valid(cur_scene):
		var scene_lid: StringName = _inspect_node_for_level_id(cur_scene)
		if scene_lid != &"":
			return scene_lid
		var child_count: int = mini(cur_scene.get_child_count(), 32)
		for i: int in range(child_count):
			var ch: Node = cur_scene.get_child(i)
			if not is_instance_valid(ch):
				continue
			var ch_lid: StringName = _inspect_node_for_level_id(ch)
			if ch_lid != &"":
				return ch_lid

	var walk: Node = get_parent()
	var depth: int = 0
	while depth < 8:
		if not is_instance_valid(walk):
			break
		var w_lid: StringName = _inspect_node_for_level_id(walk)
		if w_lid != &"":
			return w_lid
		walk = walk.get_parent()
		depth += 1

	return &""


func _inspect_node_for_level_id(node: Node) -> StringName:
	if not is_instance_valid(node):
		return &""
	var prop_lid: StringName = _extract_level_id_from_variant(node.get("level_id"))
	if prop_lid != &"":
		return prop_lid
	var name_lid: StringName = _extract_level_id_from_string(String(node.name))
	if name_lid != &"":
		return name_lid
	var scr_var: Variant = node.get_script()
	if scr_var is Script:
		var scr: Script = scr_var
		var path_lid: StringName = _extract_level_id_from_string(scr.resource_path.get_file())
		if path_lid != &"":
			return path_lid
	return &""


func _extract_level_id_from_variant(raw: Variant) -> StringName:
	if raw == null:
		return &""
	var t: int = typeof(raw)
	if t == TYPE_STRING_NAME or t == TYPE_STRING:
		return _extract_level_id_from_string(String(raw))
	return &""


func _extract_level_id_from_string(raw: String) -> StringName:
	if raw.is_empty():
		return &""
	var upper: String = raw.strip_edges().to_upper()
	for i: int in range(_CANONICAL_LEVEL_IDS.size()):
		var cid: StringName = _CANONICAL_LEVEL_IDS[i]
		var code: String = String(cid)
		if upper == code or upper.begins_with(code + "_") or upper.ends_with("_" + code):
			return cid
		var num_two: String = "%02d" % (i + 1)
		var num_one: String = str(i + 1)
		if (
			upper == "CHAMBER" + num_two
			or upper == "CHAMBER_" + num_two
			or upper == "CHAMBER" + num_one
			or upper == "CHAMBER_" + num_one
		):
			return cid
	return &""


func _find_nearest_landmark_id(pos: Vector3) -> StringName:
	if not pos.is_finite():
		return &"bhee_spawn"
	var best_id: StringName = &"bhee_spawn"
	var best_dist_sq: float = INF
	var coords: Dictionary = SchemasScript.LANDMARK_COORDINATES
	for lm_id: StringName in _LANDMARK_IDS:
		if not coords.has(lm_id):
			continue
		var lm_pos_var: Variant = coords[lm_id]
		if lm_pos_var is Vector3:
			var lm_pos: Vector3 = lm_pos_var
			var dx: float = pos.x - lm_pos.x
			var dz: float = pos.z - lm_pos.z
			var d_sq: float = dx * dx + dz * dz
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_id = lm_id
	return best_id


func _resolve_sector_label(
	level_id: StringName,
	mission_id: StringName,
	nearest_landmark: StringName,
	in_tunnels: bool
) -> String:
	if level_id != &"" and _LEVEL_SECTOR_LABELS.has(level_id):
		return String(_LEVEL_SECTOR_LABELS[level_id])
	if in_tunnels:
		return "TUNNELS · JUNCTION 4B"
	if nearest_landmark != &"" and _LANDMARK_SECTOR_LABELS.has(nearest_landmark):
		return String(_LANDMARK_SECTOR_LABELS[nearest_landmark])
	if mission_id != &"" and _MISSION_SECTOR_LABELS.has(mission_id):
		return String(_MISSION_SECTOR_LABELS[mission_id])
	return "BHEE · ECE LABS"


func _resolve_puzzle_root(node3d: Node3D) -> Node3D:
	if not is_instance_valid(node3d):
		return node3d
	if _classify_puzzle_type_single(node3d) != &"":
		return node3d
	var parent_node: Node = node3d.get_parent()
	if is_instance_valid(parent_node):
		if parent_node is Node3D:
			var p3d: Node3D = parent_node as Node3D
			if _classify_puzzle_type_single(p3d) != &"":
				return p3d
			var gp_node: Node = p3d.get_parent()
			if is_instance_valid(gp_node):
				if gp_node is Node3D:
					var gp3d: Node3D = gp_node as Node3D
					if _classify_puzzle_type_single(gp3d) != &"":
						return gp3d
	return node3d


func _classify_puzzle_type(node3d: Node3D) -> StringName:
	if not is_instance_valid(node3d):
		return &""
	return _classify_puzzle_type_single(node3d)


func _classify_puzzle_type_single(node3d: Node3D) -> StringName:
	if not is_instance_valid(node3d):
		return &""

	if node3d.is_in_group(&"boss"):
		return &"PeteOmegaBoss"
	if node3d.is_in_group(&"faraday_cubes") or node3d.is_in_group(&"puzzle_cubes"):
		return &"FaradayCube"
	if node3d.is_in_group(&"laser_relays"):
		return &"LaserRelayPuzzle"
	if node3d.is_in_group(&"phase_field_gates"):
		return &"PhaseFieldGate"
	if node3d.is_in_group(&"puzzle_pads"):
		return &"FloorPedestalPad"
	if node3d.is_in_group(&"airlock_elevators"):
		return &"LevelAirlockElevator"
	if node3d.is_in_group(&"blue_light_callboxes") or node3d.is_in_group(&"callboxes"):
		return &"BlueLightCallbox"

	var scr_var: Variant = node3d.get_script()
	if scr_var is Script:
		var scr: Script = scr_var
		var fname: String = scr.resource_path.get_file()
		match fname:
			"FaradayCube.gd":
				return &"FaradayCube"
			"LaserRelayPuzzle.gd":
				return &"LaserRelayPuzzle"
			"PhaseFieldGate.gd":
				return &"PhaseFieldGate"
			"ConduitNode.gd":
				return &"ConduitNode"
			"FloorPedestalPad.gd":
				return &"FloorPedestalPad"
			"BoilerKeyDoor.gd":
				return &"BoilerKeyDoor"
			"BlueLightCallbox.gd":
				return &"BlueLightCallbox"
			"CircuitWorkbench.gd":
				return &"CircuitWorkbench"
			"LevelAirlockElevator.gd":
				return &"LevelAirlockElevator"
			"PeteOmegaBoss.gd":
				return &"PeteOmegaBoss"

	var lower_name: String = String(node3d.name).to_lower()
	if lower_name.contains("pete") and lower_name.contains("omega"):
		return &"PeteOmegaBoss"
	if lower_name.contains("faraday") or lower_name.contains("companion_cube") or lower_name.contains("refractor_cube"):
		if not lower_name.contains("dispenser"):
			return &"FaradayCube"
	if lower_name.contains("laser") or lower_name.contains("prism"):
		return &"LaserRelayPuzzle"
	if (
		lower_name.contains("phasefield")
		or lower_name.contains("phase_field")
		or lower_name.contains("fizzler")
		or lower_name.contains("hardlight")
		or lower_name.contains("dronescreen")
	):
		return &"PhaseFieldGate"
	if lower_name.contains("conduitnode") or lower_name.contains("conduit_node"):
		return &"ConduitNode"
	if lower_name.contains("pedestalpad") or lower_name.contains("pedestal_pad") or lower_name.contains("pressure_plate"):
		return &"FloorPedestalPad"
	if lower_name.contains("boilerkey"):
		return &"BoilerKeyDoor"
	if lower_name.contains("callbox"):
		return &"BlueLightCallbox"
	if lower_name.contains("workbench"):
		return &"CircuitWorkbench"
	if lower_name.contains("airlock"):
		return &"LevelAirlockElevator"
	return &""


func _classify_puzzle_subtype(node3d: Node3D, p_type: StringName) -> StringName:
	if not is_instance_valid(node3d):
		return &""
	match p_type:
		&"FaradayCube":
			return SchemasScript.safe_string_name(node3d.get("cube_variant"), &"standard")
		&"PhaseFieldGate":
			return SchemasScript.safe_string_name(node3d.get("field_type"), &"emancipation")
		&"LaserRelayPuzzle":
			return SchemasScript.safe_string_name(node3d.get("node_role"), &"prism")
		&"ConduitNode":
			return SchemasScript.safe_string_name(node3d.get("conduit_type"), &"arc_bridge")
		&"FloorPedestalPad":
			return SchemasScript.safe_string_name(node3d.get("pad_mode"), &"pressure_plate")
		&"BoilerKeyDoor":
			if SchemasScript.safe_bool(node3d.get("is_tunnel_hatch"), false):
				return &"tunnel_hatch"
			return &"boilerkey_door"
	return &""


func _format_puzzle_label(p_type: StringName, subtype: StringName) -> String:
	match p_type:
		&"FaradayCube":
			match subtype:
				&"capacitor":
					return "Capacitor Faraday Cube"
				&"companion_boiler":
					return "Companion Boiler Cube"
				&"refractor":
					return "Refractor Lens Cube"
				_:
					return "Faraday Cube"
		&"PhaseFieldGate":
			match subtype:
				&"crimson_hardlight":
					return "Crimson Hardlight Barrier"
				&"amber_dronescreen":
					return "Amber Dronescreen"
				_:
					return "Cyan Emancipation Gate"
		&"LaserRelayPuzzle":
			match subtype:
				&"emitter":
					return "Optical Laser Emitter"
				&"receiver":
					return "Photovoltaic Laser Receiver"
				_:
					return "Optical Laser Prism"
		&"ConduitNode":
			match subtype:
				&"cryo_turbine":
					return "Cryo Turbine Conduit"
				&"plasma_cryolock":
					return "Crystalline Cryolock Conduit"
				&"rail_breaker":
					return "Dielectric Rail-Breaker Fuse"
				_:
					return "Arc-Bridge Conduit Node"
		&"FloorPedestalPad":
			if subtype == &"capacitor_socket":
				return "Capacitor Socket Pedestal"
			return "Floor Pedestal Pad"
		&"BoilerKeyDoor":
			if subtype == &"tunnel_hatch":
				return "Steam Tunnel Hatch"
			return "BoilerKey Security Door"
		&"BlueLightCallbox":
			return "Blue-Light Callbox"
		&"CircuitWorkbench":
			return "Circuit Overclock Workbench"
		&"LevelAirlockElevator":
			return "Diagnostic Chamber Airlock"
		&"PeteOmegaBoss":
			return "PETE-OMEGA Apex Warden"
	return "campus mechanism"


# ==============================================================================
# Section B & D: Combinatorial Grammar Engine, Tabu Ring Buffer & Response Builder
# ==============================================================================

func get_combination_space_size() -> int:
	return (
		SLOT_A_OBSERVATIONS.size()
		* SLOT_B_PRINCIPLES.size()
		* SLOT_C_DIRECTIVES.size()
		* SLOT_D_CODAS.size()
	)


func get_tabu_capacity() -> int:
	return TABU_RING_CAPACITY


func get_all_stem_clip_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(ALL_STEM_CLIP_IDS)
	return out


func generate_response(
	mode_or_context: Variant = &"auto",
	extra_context: Dictionary = {}
) -> Dictionary:
	_ensure_initialized()
	poll_telemetry_now()

	var mode: StringName = &"auto"
	var merged_ctx: Dictionary = extra_context
	if mode_or_context is Dictionary:
		merged_ctx = mode_or_context as Dictionary
		mode = SchemasScript.safe_string_name(merged_ctx.get("mode", &"auto"), &"auto")
	elif typeof(mode_or_context) == TYPE_STRING_NAME or typeof(mode_or_context) == TYPE_STRING:
		mode = SchemasScript.safe_string_name(mode_or_context, &"auto")

	var tier: int = int(_telemetry.get("hint_tier", 0))
	if merged_ctx.has("tier_override"):
		tier = clampi(SchemasScript.safe_int(merged_ctx.get("tier_override", tier), tier), 0, 3)

	var mode_lower: String = String(mode).strip_edges().to_lower()
	if mode_lower == "contextual":
		mode_lower = "auto"

	if not merged_ctx.has("tier_override"):
		if mode_lower == "full_solution" or mode_lower == "solution" or mode_lower == "tier_3":
			tier = 3
		elif mode_lower == "subtle_hint":
			tier = clampi(maxi(1, tier), 1, 2)
		elif mode_lower == "puzzle_hint" or mode_lower == "hint":
			tier = maxi(1, tier)

	var inferred: Dictionary = _infer_live_topic_and_domain(mode_lower)
	var topic_id: StringName = inferred["topic_id"] as StringName
	var domain: StringName = inferred["domain"] as StringName
	var stem_clip_id: StringName = inferred["stem_clip_id"] as StringName
	var expr: StringName = inferred["expression"] as StringName
	var target_tags: Array[StringName] = inferred["tags"] as Array[StringName]
	var focus_text: String = String(inferred.get("focus", ""))

	if merged_ctx.has("topic_id"):
		var override_tid: StringName = SchemasScript.safe_string_name(
			merged_ctx.get("topic_id", topic_id),
			topic_id
		)
		if override_tid != &"":
			topic_id = override_tid

	return _assemble_response_dict(
		topic_id,
		domain,
		tier,
		stem_clip_id,
		expr,
		target_tags,
		focus_text
	)


func _infer_live_topic_and_domain(mode_lower: String) -> Dictionary:
	var tags: Array[StringName] = []
	var hp_ratio: float = float(_telemetry.get("hp_ratio", 1.0))
	var stars: int = int(_telemetry.get("heat_stars", 0))
	var level_id: StringName = _telemetry.get("level_id", &"") as StringName
	var mission_id: StringName = _telemetry.get("current_mission_id", &"") as StringName
	var p_type: StringName = _telemetry.get("nearby_puzzle_type", &"") as StringName
	var p_sub: StringName = _telemetry.get("nearby_puzzle_subtype", &"") as StringName
	var in_tunnels: bool = bool(_telemetry.get("is_in_steam_tunnels", false))
	var in_cryo: bool = bool(_telemetry.get("is_in_cryo_fog", false))
	var landmark_id: StringName = _telemetry.get("nearest_landmark_id", &"bhee_spawn") as StringName

	if level_id != &"":
		tags.append(level_id)

	# 1. Explicit Quick-Ask & mode requests
	if mode_lower == "roast" or mode_lower == "roast_aurelius" or mode_lower == "roast_morale":
		tags.append_array([&"roast", &"aurelius", &"systems"])
		if mode_lower == "roast_morale":
			tags.append(&"encourage")
		var r_stem: StringName = _next_roast_stem()
		return {
			"topic_id": &"roast_aurelius",
			"domain": &"roast",
			"stem_clip_id": r_stem,
			"expression": SchemasScript.WITT_EXPR_SKEPTICAL,
			"tags": tags,
		}

	if mode_lower == "encourage" or mode_lower == "morale" or mode_lower == "morale_encourage":
		tags.append_array([&"encourage", &"general"])
		var e_stem: StringName = _next_encourage_stem()
		return {
			"topic_id": &"morale_encourage",
			"domain": &"general",
			"stem_clip_id": e_stem,
			"expression": SchemasScript.WITT_EXPR_ENCOURAGING,
			"tags": tags,
		}

	if mode_lower == "building_lore" or mode_lower == "lore" or mode_lower == "campus_lore":
		return _infer_explicit_lore_context(landmark_id, level_id, tags)

	# 2. Nearby active boss or puzzle mechanism takes top tactical priority
	if p_type == &"PeteOmegaBoss":
		tags.append_array([&"boss", &"cryo", &"rail"])
		return {
			"topic_id": &"pete_omega",
			"domain": &"boss",
			"stem_clip_id": STEM_BOSS,
			"expression": SchemasScript.WITT_EXPR_CONCERNED,
			"tags": tags,
		}

	if p_type == &"FaradayCube":
		if p_sub == &"refractor":
			tags.append_array([&"laser", &"optics", &"cube"])
			return {
				"topic_id": &"refractor_cube",
				"domain": &"laser",
				"stem_clip_id": STEM_LASER,
				"expression": SchemasScript.WITT_EXPR_PROFILE_LEFT,
				"tags": tags,
			}
		var cube_tid: StringName = &"faraday_cube"
		if p_sub == &"capacitor":
			cube_tid = &"capacitor_cube"
		elif p_sub == &"companion_boiler":
			cube_tid = &"companion_cube"
		tags.append_array([&"cube", &"circuits", &"emag"])
		return {
			"topic_id": cube_tid,
			"domain": &"cube",
			"stem_clip_id": STEM_CUBE,
			"expression": SchemasScript.WITT_EXPR_CALM,
			"tags": tags,
		}

	if p_type == &"LaserRelayPuzzle":
		tags.append_array([&"laser", &"optics"])
		var laser_tid: StringName = &"laser_relay" if p_sub == &"receiver" else &"laser_prism"
		return {
			"topic_id": laser_tid,
			"domain": &"laser",
			"stem_clip_id": STEM_LASER,
			"expression": SchemasScript.WITT_EXPR_PROFILE_LEFT,
			"tags": tags,
		}

	if p_type == &"PhaseFieldGate":
		tags.append_array([&"gate", &"emag"])
		var gate_tid: StringName = &"fizzler_gate"
		if p_sub == &"crimson_hardlight":
			gate_tid = &"crimson_hardlight"
			tags.append(&"rail")
		elif p_sub == &"amber_dronescreen":
			gate_tid = &"amber_dronescreen"
			tags.append(&"cube")
		return {
			"topic_id": gate_tid,
			"domain": &"gate",
			"stem_clip_id": STEM_GATE,
			"expression": SchemasScript.WITT_EXPR_CALM,
			"tags": tags,
		}

	if p_type == &"ConduitNode":
		if p_sub == &"cryo_turbine" or p_sub == &"plasma_cryolock":
			tags.append_array([&"cryo", &"hack"])
			return {
				"topic_id": &"conduit_node",
				"domain": &"cryo",
				"stem_clip_id": STEM_CRYO,
				"expression": SchemasScript.WITT_EXPR_CALM,
				"tags": tags,
			}
		if p_sub == &"rail_breaker":
			tags.append_array([&"rail", &"lorentz"])
			return {
				"topic_id": &"conduit_node",
				"domain": &"rail",
				"stem_clip_id": STEM_RAIL,
				"expression": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
				"tags": tags,
			}
		tags.append_array([&"hack", &"circuits"])
		return {
			"topic_id": &"conduit_node",
			"domain": &"hack",
			"stem_clip_id": STEM_HACK,
			"expression": SchemasScript.WITT_EXPR_CALM,
			"tags": tags,
		}

	if p_type == &"FloorPedestalPad":
		tags.append_array([&"cube", &"circuits"])
		return {
			"topic_id": &"pedestal_pad",
			"domain": &"cube",
			"stem_clip_id": STEM_CUBE,
			"expression": SchemasScript.WITT_EXPR_CALM,
			"tags": tags,
		}

	if p_type == &"BoilerKeyDoor":
		tags.append_array([&"hack", &"cyber"])
		return {
			"topic_id": &"boilerkey_door",
			"domain": &"hack",
			"stem_clip_id": STEM_HACK,
			"expression": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
			"tags": tags,
		}

	if p_type == &"CircuitWorkbench":
		tags.append_array([&"hack", &"circuits"])
		return {
			"topic_id": &"circuit_workbench",
			"domain": &"hack",
			"stem_clip_id": STEM_HACK,
			"expression": SchemasScript.WITT_EXPR_ENCOURAGING,
			"tags": tags,
		}

	if p_type == &"LevelAirlockElevator":
		tags.append_array([&"gate", &"general"])
		return {
			"topic_id": &"airlock_elevator",
			"domain": &"gate",
			"stem_clip_id": STEM_GATE,
			"expression": SchemasScript.WITT_EXPR_ENCOURAGING,
			"tags": tags,
		}

	# 3. Urgent survival states (Critical HP or High Heat) unless explicitly asking for puzzle hints
	var is_explicit_hint: bool = (
		mode_lower == "subtle_hint"
		or mode_lower == "puzzle_hint"
		or mode_lower == "hint"
		or mode_lower == "full_solution"
		or mode_lower == "solution"
		or mode_lower == "tier_3"
	)
	if hp_ratio < 0.35 and not is_explicit_hint:
		tags.append_array([&"low_hp", &"survival", &"encourage"])
		return {
			"topic_id": &"heal_armor",
			"domain": &"general",
			"stem_clip_id": STEM_ENCOURAGE_03,
			"expression": SchemasScript.WITT_EXPR_CONCERNED,
			"tags": tags,
		}

	if stars >= 4 and not is_explicit_hint:
		tags.append_array([&"high_heat", &"stealth", &"tunnels"])
		return {
			"topic_id": &"heat_probation",
			"domain": &"stealth",
			"stem_clip_id": STEM_STEALTH,
			"expression": SchemasScript.WITT_EXPR_CONCERNED,
			"tags": tags,
		}

	# 4. Active L01..L12 Campaign Chamber
	if level_id != &"" and _LEVEL_STEM_MAP.has(level_id):
		var l_stem: StringName = _LEVEL_STEM_MAP[level_id] as StringName
		var l_tid: StringName = StringName("level_" + String(level_id).to_lower())
		var l_domain: StringName = _domain_for_level_id(level_id)
		tags.append(l_domain)
		return {
			"topic_id": l_tid,
			"domain": l_domain,
			"stem_clip_id": l_stem,
			"expression": SchemasScript.WITT_EXPR_CALM,
			"tags": tags,
		}

	# 5. Environmental / Mission / Campus Landmark fallback
	if in_tunnels:
		tags.append_array([&"tunnels", &"stealth", &"emag"])
		return {
			"topic_id": &"steam_tunnels",
			"domain": &"stealth",
			"stem_clip_id": STEM_STEALTH,
			"expression": SchemasScript.WITT_EXPR_PROFILE_LEFT,
			"tags": tags,
		}

	if in_cryo:
		tags.append_array([&"cryo", &"fountain"])
		return {
			"topic_id": &"cryo_ln2",
			"domain": &"cryo",
			"stem_clip_id": STEM_CRYO,
			"expression": SchemasScript.WITT_EXPR_CONCERNED,
			"tags": tags,
		}

	if mission_id != &"":
		return _infer_mission_context(mission_id, tags)

	return _infer_landmark_lore_context(landmark_id, level_id, tags)


func _domain_for_level_id(level_id: StringName) -> StringName:
	match level_id:
		&"L01", &"L02":
			return &"cube"
		&"L03":
			return &"laser"
		&"L04", &"L11":
			return &"cryo"
		&"L05", &"L06", &"L09", &"L10":
			return &"hack"
		&"L07":
			return &"stealth"
		&"L08":
			return &"rail"
		&"L12":
			return &"boss"
	return &"general"


func _infer_mission_context(mission_id: StringName, tags: Array[StringName]) -> Dictionary:
	match mission_id:
		SchemasScript.MISSION_M01:
			tags.append_array([&"bhee", &"hack", &"circuits"])
			return {
				"topic_id": &"bhee_2k1",
				"domain": &"hack",
				"stem_clip_id": STEM_L01_INTRO,
				"expression": SchemasScript.WITT_EXPR_CALM,
				"tags": tags,
			}
		SchemasScript.MISSION_M02:
			tags.append_array([&"pmu", &"lore", &"emag"])
			return {
				"topic_id": &"pmu_union",
				"domain": &"lore",
				"stem_clip_id": STEM_LORE_PMU,
				"expression": SchemasScript.WITT_EXPR_SKEPTICAL,
				"tags": tags,
			}
		SchemasScript.MISSION_M03:
			tags.append_array([&"walc", &"stealth", &"acoustics"])
			return {
				"topic_id": &"walc_library",
				"domain": &"stealth",
				"stem_clip_id": STEM_LORE_WALC,
				"expression": SchemasScript.WITT_EXPR_PROFILE_LEFT,
				"tags": tags,
			}
		SchemasScript.MISSION_M04:
			tags.append_array([&"fountain", &"cryo", &"boss"])
			return {
				"topic_id": &"pete_omega",
				"domain": &"boss",
				"stem_clip_id": STEM_LORE_FOUNTAIN,
				"expression": SchemasScript.WITT_EXPR_CONCERNED,
				"tags": tags,
			}
		SchemasScript.MISSION_M05:
			tags.append_array([&"lawson", &"hack", &"cyber"])
			return {
				"topic_id": &"lawson_cs",
				"domain": &"hack",
				"stem_clip_id": STEM_HACK,
				"expression": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
				"tags": tags,
			}
		SchemasScript.MISSION_M06:
			tags.append_array([&"bell_tower", &"boss", &"rail"])
			return {
				"topic_id": &"bell_tower",
				"domain": &"boss",
				"stem_clip_id": STEM_BOSS,
				"expression": SchemasScript.WITT_EXPR_CONCERNED,
				"tags": tags,
			}
	tags.append(&"general")
	return {
		"topic_id": &"bhee_2k1",
		"domain": &"general",
		"stem_clip_id": STEM_LORE_BHEE,
		"expression": SchemasScript.WITT_EXPR_CALM,
		"tags": tags,
	}


func _infer_landmark_lore_context(
	landmark_id: StringName,
	level_id: StringName,
	tags: Array[StringName]
) -> Dictionary:
	if level_id != &"" and _LEVEL_STEM_MAP.has(level_id):
		var l_stem: StringName = _LEVEL_STEM_MAP[level_id] as StringName
		tags.append_array([level_id, &"lore"])
		return {
			"topic_id": StringName("level_" + String(level_id).to_lower()),
			"domain": &"lore",
			"stem_clip_id": l_stem,
			"expression": SchemasScript.WITT_EXPR_CALM,
			"tags": tags,
		}
	match landmark_id:
		&"walc":
			tags.append_array([&"walc", &"lore", &"acoustics"])
			return {
				"topic_id": &"walc_library",
				"domain": &"stealth",
				"stem_clip_id": STEM_LORE_WALC,
				"expression": SchemasScript.WITT_EXPR_PROFILE_LEFT,
				"tags": tags,
			}
		&"engineering_fountain":
			tags.append_array([&"fountain", &"cryo", &"lore"])
			return {
				"topic_id": &"engineering_fountain",
				"domain": &"cryo",
				"stem_clip_id": STEM_LORE_FOUNTAIN,
				"expression": SchemasScript.WITT_EXPR_CALM,
				"tags": tags,
			}
		&"elliott_hall":
			tags.append_array([&"elliott", &"acoustics", &"lore"])
			return {
				"topic_id": &"elliott_hall",
				"domain": &"rail",
				"stem_clip_id": STEM_LORE_ELLIOTT,
				"expression": SchemasScript.WITT_EXPR_CALM,
				"tags": tags,
			}
		&"pmu_sable_spire", &"stewart_center", &"chauncey_barricade":
			tags.append_array([&"pmu", &"lore", &"emag"])
			return {
				"topic_id": &"pmu_union",
				"domain": &"lore",
				"stem_clip_id": STEM_LORE_PMU,
				"expression": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
				"tags": tags,
			}
		&"bell_tower":
			tags.append_array([&"bell_tower", &"boss", &"rail"])
			return {
				"topic_id": &"bell_tower",
				"domain": &"boss",
				"stem_clip_id": STEM_BOSS,
				"expression": SchemasScript.WITT_EXPR_CONCERNED,
				"tags": tags,
			}
		&"lawson_cs":
			tags.append_array([&"lawson", &"hack", &"cyber"])
			return {
				"topic_id": &"lawson_cs",
				"domain": &"hack",
				"stem_clip_id": STEM_HACK,
				"expression": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
				"tags": tags,
			}
		&"junction_4b":
			tags.append_array([&"tunnels", &"stealth"])
			return {
				"topic_id": &"steam_tunnels",
				"domain": &"stealth",
				"stem_clip_id": STEM_STEALTH,
				"expression": SchemasScript.WITT_EXPR_PROFILE_LEFT,
				"tags": tags,
			}
	tags.append_array([&"bhee", &"lore", &"circuits"])
	return {
		"topic_id": &"bhee_2k1",
		"domain": &"lore",
		"stem_clip_id": STEM_LORE_BHEE,
		"expression": SchemasScript.WITT_EXPR_ENCOURAGING,
		"tags": tags,
	}


const _CAMPUS_LORE_ROTATION: Array[Dictionary] = [
	{
		"topic_id": &"bhee_2k1",
		"stem_clip_id": STEM_LORE_BHEE,
		"expression": SchemasScript.WITT_EXPR_ENCOURAGING,
		"tags": [&"bhee", &"lore", &"circuits"],
	},
	{
		"topic_id": &"walc_library",
		"stem_clip_id": STEM_LORE_WALC,
		"expression": SchemasScript.WITT_EXPR_PROFILE_LEFT,
		"tags": [&"walc", &"lore", &"acoustics"],
	},
	{
		"topic_id": &"engineering_fountain",
		"stem_clip_id": STEM_LORE_FOUNTAIN,
		"expression": SchemasScript.WITT_EXPR_CALM,
		"tags": [&"fountain", &"lore", &"cryo"],
	},
	{
		"topic_id": &"pmu_union",
		"stem_clip_id": STEM_LORE_PMU,
		"expression": SchemasScript.WITT_EXPR_PROFILE_RIGHT,
		"tags": [&"pmu", &"lore", &"emag"],
	},
	{
		"topic_id": &"elliott_hall",
		"stem_clip_id": STEM_LORE_ELLIOTT,
		"expression": SchemasScript.WITT_EXPR_CALM,
		"tags": [&"elliott", &"lore", &"acoustics"],
	},
	{
		"topic_id": &"elena_vance",
		"stem_clip_id": STEM_LORE_ALLIES,
		"expression": SchemasScript.WITT_EXPR_CONCERNED,
		"tags": [&"lawson", &"lore", &"cyber"],
	},
	{
		"topic_id": &"hovde_hall",
		"stem_clip_id": STEM_LORE_PMU,
		"expression": SchemasScript.WITT_EXPR_SKEPTICAL,
		"tags": [&"hovde", &"lore", &"cyber"],
	},
	{
		"topic_id": &"knoy_bidc",
		"stem_clip_id": STEM_LORE_BHEE,
		"expression": SchemasScript.WITT_EXPR_ENCOURAGING,
		"tags": [&"knoy", &"lore", &"lorentz"],
	},
	{
		"topic_id": &"torque_kowski",
		"stem_clip_id": STEM_LORE_ALLIES,
		"expression": SchemasScript.WITT_EXPR_ENCOURAGING,
		"tags": [&"knoy", &"lore", &"encourage"],
	},
	{
		"topic_id": &"sable_radio",
		"stem_clip_id": STEM_LORE_ALLIES,
		"expression": SchemasScript.WITT_EXPR_SKEPTICAL,
		"tags": [&"pmu", &"lore", &"emag"],
	},
	{
		"topic_id": &"birck_cary",
		"stem_clip_id": STEM_LORE_BHEE,
		"expression": SchemasScript.WITT_EXPR_CALM,
		"tags": [&"bhee", &"lore", &"systems"],
	},
	{
		"topic_id": &"bell_tower",
		"stem_clip_id": STEM_LORE_FOUNTAIN,
		"expression": SchemasScript.WITT_EXPR_CONCERNED,
		"tags": [&"bell_tower", &"lore", &"systems"],
	},
]


func _infer_explicit_lore_context(
	landmark_id: StringName,
	level_id: StringName,
	tags: Array[StringName]
) -> Dictionary:
	var anchor_key: StringName = level_id if level_id != &"" else landmark_id
	if anchor_key != _last_lore_anchor_key:
		_last_lore_anchor_key = anchor_key
		_lore_consult_cursor = 0

	if _lore_consult_cursor == 0:
		_lore_consult_cursor = 1
		var local_ctx: Dictionary = _infer_landmark_lore_context(landmark_id, level_id, tags)
		local_ctx["domain"] = &"lore"
		local_ctx["focus"] = _lookup_topic_focus(local_ctx["topic_id"] as StringName)
		return local_ctx

	var rot_size: int = _CAMPUS_LORE_ROTATION.size()
	var rot_entry: Dictionary = _CAMPUS_LORE_ROTATION[_lore_consult_cursor % rot_size]
	_lore_consult_cursor += 1
	var rot_tid: StringName = rot_entry["topic_id"] as StringName
	var rot_tags_raw: Array = rot_entry["tags"] as Array
	for rt: Variant in rot_tags_raw:
		var rsn: StringName = rt as StringName
		if not tags.has(rsn):
			tags.append(rsn)
	return {
		"topic_id": rot_tid,
		"domain": &"lore",
		"stem_clip_id": rot_entry["stem_clip_id"] as StringName,
		"expression": rot_entry["expression"] as StringName,
		"tags": tags,
		"focus": _lookup_topic_focus(rot_tid),
	}


func _lookup_topic_focus(topic_id: StringName) -> String:
	if topic_id == &"":
		return ""
	for entry: Dictionary in _TOPIC_CATALOG:
		if (entry.get("id", &"") as StringName) == topic_id:
			return String(entry.get("focus", ""))
	return ""


func _next_roast_stem() -> StringName:
	var stem: StringName = ROAST_STEM_CYCLE[_roast_stem_cursor % ROAST_STEM_CYCLE.size()]
	_roast_stem_cursor += 1
	return stem


func _next_encourage_stem() -> StringName:
	var stem: StringName = ENCOURAGE_STEM_CYCLE[_encourage_stem_cursor % ENCOURAGE_STEM_CYCLE.size()]
	_encourage_stem_cursor += 1
	return stem


func _assemble_response_dict(
	topic_id: StringName,
	domain: StringName,
	hint_tier: int,
	stem_clip_id: StringName,
	preferred_expr: StringName,
	target_tags: Array[StringName],
	topic_focus_text: String
) -> Dictionary:
	var clamped_tier: int = clampi(hint_tier, 0, 3)

	# Build unified context tag list from live telemetry + caller target tags
	var active_tags: Array[StringName] = []
	for t_tag: StringName in target_tags:
		if t_tag != &"" and not active_tags.has(t_tag):
			active_tags.append(t_tag)
	if domain != &"" and not active_tags.has(domain):
		active_tags.append(domain)
	var live_lid: StringName = _telemetry.get("level_id", &"") as StringName
	if live_lid != &"" and not active_tags.has(live_lid):
		active_tags.append(live_lid)
	if float(_telemetry.get("hp_ratio", 1.0)) < 0.40 and not active_tags.has(&"low_hp"):
		active_tags.append(&"low_hp")
	if int(_telemetry.get("heat_stars", 0)) >= 3 and not active_tags.has(&"high_heat"):
		active_tags.append(&"high_heat")
	if not _last_aurelius_text.is_empty() and not active_tags.has(&"aurelius"):
		active_tags.append(&"aurelius")

	var idx_a: int = _select_slot_index(SLOT_A_OBSERVATIONS, active_tags, _tabu_a, -1, &"")
	var idx_b: int = _select_slot_index(SLOT_B_PRINCIPLES, active_tags, _tabu_b, -1, &"")
	var idx_c: int = _select_slot_index(SLOT_C_DIRECTIVES, active_tags, _tabu_c, clamped_tier, domain)
	var idx_d: int = _select_slot_index(SLOT_D_CODAS, active_tags, _tabu_d, -1, &"")

	var use_focus: bool = (
		not topic_focus_text.is_empty()
		and not _is_topic_focus_tabu(topic_id)
	)

	var text_out: String = _compose_slots_text(idx_a, idx_b, idx_c, idx_d, topic_focus_text if use_focus else "")
	var text_hash: int = text_out.hash()

	# Collision guard against full-response 36-turn hash ring buffer
	var retry_step: int = 0
	while _is_hash_tabu(text_hash) and retry_step < 16:
		retry_step += 1
		idx_d = (idx_d + 1) % SLOT_D_CODAS.size()
		if retry_step % 2 == 0:
			idx_b = (idx_b + 1) % SLOT_B_PRINCIPLES.size()
		if retry_step % 4 == 0:
			idx_a = (idx_a + 1) % SLOT_A_OBSERVATIONS.size()
		text_out = _compose_slots_text(idx_a, idx_b, idx_c, idx_d, topic_focus_text if (use_focus and retry_step < 2) else "")
		text_hash = text_out.hash()

	_record_tabu_turn(idx_a, idx_b, idx_c, idx_d, text_hash, topic_id if use_focus else &"")
	_generation_counter += 1

	var resolved_stem: StringName = stem_clip_id
	if not ALL_STEM_CLIP_IDS.has(resolved_stem):
		resolved_stem = STEM_LORE_BHEE

	var fallback_clip: StringName = _resolve_fallback_clip(resolved_stem)

	var resolved_expr: StringName = preferred_expr
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(resolved_expr):
		var slot_a_entry: Dictionary = SLOT_A_OBSERVATIONS[idx_a]
		resolved_expr = SchemasScript.safe_string_name(
			slot_a_entry.get("expr", SchemasScript.WITT_EXPR_CALM),
			SchemasScript.WITT_EXPR_CALM
		)
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(resolved_expr):
		resolved_expr = SchemasScript.WITT_EXPR_CALM

	var resolved_topic: StringName = topic_id if topic_id != &"" else &"bhee_2k1"
	var dur_sec: float = clampf(3.5 + float(text_out.length()) * 0.042, 4.5, 14.5)

	return {
		"text": text_out,
		"expression": resolved_expr,
		"stem_clip_id": resolved_stem,
		"fallback_clip_id": fallback_clip,
		"topic_id": resolved_topic,
		"hint_tier": clamped_tier,
		"duration_sec": dur_sec,
	}


func _select_slot_index(
	pool: Array[Dictionary],
	active_tags: Array[StringName],
	tabu_ring: PackedInt32Array,
	target_tier: int,
	target_domain: StringName
) -> int:
	var pool_size: int = pool.size()
	if pool_size <= 0:
		return 0
	var max_slot_tabu: int = 10 if target_tier >= 0 else TABU_RING_CAPACITY
	var tabu_window: int = mini(maxi(0, pool_size - 2), max_slot_tabu)
	var best_idx: int = -1
	var best_score: float = -1.0e9
	var rot_offset: int = _generation_counter % pool_size

	for step: int in range(pool_size):
		var idx: int = (step + rot_offset) % pool_size
		if _is_index_in_tabu(idx, tabu_ring, tabu_window):
			continue
		var entry: Dictionary = pool[idx]
		var score: float = 0.0

		# Tag affinity scoring
		var entry_tags_var: Variant = entry.get("tags", [])
		if entry_tags_var is Array:
			var entry_tags: Array = entry_tags_var
			for tag_v: Variant in entry_tags:
				var sn: StringName = tag_v as StringName
				if active_tags.has(sn):
					score += 2.5
				elif sn == &"general":
					score += 0.35
			# Penalize Aurelius-PA specific observation when no PA broadcast has occurred yet
			if entry_tags.has(&"aurelius") and _last_aurelius_text.is_empty():
				score -= 1.2

		# Directive domain & hint-tier stratification (strict tier fidelity)
		if target_tier >= 0:
			var entry_tier: int = SchemasScript.safe_int(entry.get("tier", 0), 0)
			if entry_tier == target_tier:
				score += 16.0
			else:
				score -= float(absi(entry_tier - target_tier)) * 8.0

		if target_domain != &"":
			var entry_dom: StringName = entry.get("domain", &"general") as StringName
			if entry_dom == target_domain:
				score += 5.0
			elif entry_dom == &"general":
				score += 1.0

		if score > best_score:
			best_score = score
			best_idx = idx

	if best_idx >= 0:
		return best_idx
	return rot_offset


func _is_index_in_tabu(idx: int, tabu_ring: PackedInt32Array, window: int) -> bool:
	if window <= 0 or _tabu_filled_count <= 0:
		return false
	var check_count: int = mini(window, _tabu_filled_count)
	for k: int in range(check_count):
		var ring_pos: int = (_tabu_write_cursor - 1 - k + TABU_RING_CAPACITY * 2) % TABU_RING_CAPACITY
		if tabu_ring[ring_pos] == idx:
			return true
	return false


func _is_hash_tabu(h: int) -> bool:
	if _tabu_filled_count <= 0:
		return false
	for k: int in range(_tabu_filled_count):
		if _tabu_hashes[k] == h:
			return true
	return false


func _is_topic_focus_tabu(topic_id: StringName) -> bool:
	if topic_id == &"" or _tabu_filled_count <= 0:
		return false
	# Only suppress exact identical topic focus sentence on immediate back-to-back repeat
	# so consecutive queries on the same topic remain 100% clause-fresh while the first query
	# always delivers the topic's signature insight.
	var prev_pos: int = (_tabu_write_cursor - 1 + TABU_RING_CAPACITY) % TABU_RING_CAPACITY
	return _tabu_topic_focus[prev_pos] == topic_id


func _record_tabu_turn(
	idx_a: int,
	idx_b: int,
	idx_c: int,
	idx_d: int,
	text_hash: int,
	focused_topic: StringName
) -> void:
	_tabu_a[_tabu_write_cursor] = idx_a
	_tabu_b[_tabu_write_cursor] = idx_b
	_tabu_c[_tabu_write_cursor] = idx_c
	_tabu_d[_tabu_write_cursor] = idx_d
	_tabu_hashes[_tabu_write_cursor] = text_hash
	_tabu_topic_focus[_tabu_write_cursor] = focused_topic
	_tabu_write_cursor = (_tabu_write_cursor + 1) % TABU_RING_CAPACITY
	if _tabu_filled_count < TABU_RING_CAPACITY:
		_tabu_filled_count += 1


func _compose_slots_text(
	idx_a: int,
	idx_b: int,
	idx_c: int,
	idx_d: int,
	focus_sentence: String
) -> String:
	var raw_a: String = String(SLOT_A_OBSERVATIONS[idx_a].get("text", ""))
	var raw_b: String = String(SLOT_B_PRINCIPLES[idx_b].get("text", ""))
	var raw_c: String = String(SLOT_C_DIRECTIVES[idx_c].get("text", ""))
	var raw_d: String = String(SLOT_D_CODAS[idx_d].get("text", ""))

	var clause_a: String = _interpolate_telemetry_tokens(raw_a)
	var clause_b: String = _interpolate_telemetry_tokens(raw_b)
	var clause_c: String = _interpolate_telemetry_tokens(raw_c)
	var clause_d: String = _interpolate_telemetry_tokens(raw_d)

	var combined: String = ""
	if not focus_sentence.is_empty():
		combined = "%s %s %s %s %s" % [
			clause_a,
			_sanitize_display_text(focus_sentence),
			clause_b,
			clause_c,
			clause_d,
		]
	else:
		combined = "%s %s %s %s" % [clause_a, clause_b, clause_c, clause_d]

	return _sanitize_display_text(combined).strip_edges()


func _interpolate_telemetry_tokens(template_str: String) -> String:
	var sector: String = String(_telemetry.get("sector_label", "BHEE · ECE LABS"))
	var hp_pct: int = clampi(int(roundf(float(_telemetry.get("hp_ratio", 1.0)) * 100.0)), 1, 100)
	var ram_num: int = maxi(0, int(roundf(float(_telemetry.get("cyber_ram", 8.0)))))
	var p_label: String = String(_telemetry.get("nearby_puzzle_label", ""))
	if p_label.is_empty():
		p_label = "Purdue relay assembly"

	var aur_ref: String = "its latest compliance warning"
	if not _last_aurelius_text.is_empty():
		var snippet: String = _last_aurelius_text
		if snippet.length() > 56:
			snippet = snippet.substr(0, 53).strip_edges() + "..."
		aur_ref = "\"%s\"" % snippet

	var out: String = template_str
	if out.contains("{sector}"):
		out = out.replace("{sector}", sector)
	if out.contains("{hp_pct}"):
		out = out.replace("{hp_pct}", str(hp_pct))
	if out.contains("{ram}"):
		out = out.replace("{ram}", str(ram_num))
	if out.contains("{puzzle_label}"):
		out = out.replace("{puzzle_label}", p_label)
	if out.contains("{aurelius_ref}"):
		out = out.replace("{aurelius_ref}", aur_ref)
	return out


func _resolve_fallback_clip(stem_clip_id: StringName) -> StringName:
	var fb: StringName = _STEM_TO_FALLBACK_CUE.get(
		stem_clip_id,
		SchemasScript.WITT_CUE_LANDMARK_TIP
	) as StringName
	if SchemasScript.ALL_WITT_CUE_IDS.has(fb):
		return fb
	return SchemasScript.WITT_CUE_LANDMARK_TIP


func _sanitize_display_text(raw: String) -> String:
	if raw.is_empty():
		return ""
	var out: String = raw
	while out.contains(_SLASH_PAIR):
		out = out.replace(_SLASH_PAIR, " · ")
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out


# ==============================================================================
# Section C: 78-Topic Semantic Keyword/Synonym Free-Text Matcher
# ==============================================================================

func get_topic_count() -> int:
	return _TOPIC_CATALOG.size()


func get_all_topic_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in _TOPIC_CATALOG:
		var tid: StringName = entry.get("id", &"") as StringName
		if tid != &"":
			ids.append(tid)
	return ids


func match_topic(question: String) -> Dictionary:
	var cleaned_raw: String = question.strip_edges()
	if cleaned_raw.length() > MAX_QUESTION_CHARS:
		cleaned_raw = cleaned_raw.substr(0, MAX_QUESTION_CHARS)

	var norm_phrase_str: String = _normalize_for_phrases(cleaned_raw)
	var tokens: PackedStringArray = _tokenize_question(cleaned_raw)

	var best_idx: int = -1
	var best_score: float = 0.0
	var has_stuck_intent: bool = false
	var has_explicit_solution_intent: bool = false

	for tok: String in tokens:
		if tok == "stuck" or tok == "help" or tok == "hint" or tok == "lost":
			has_stuck_intent = true
		elif tok == "solution" or tok == "skip" or tok == "walkthrough" or tok == "beat":
			has_stuck_intent = true
			has_explicit_solution_intent = true

	if norm_phrase_str.contains("how do i") or norm_phrase_str.contains("how to"):
		has_stuck_intent = true

	for idx: int in range(_TOPIC_CATALOG.size()):
		var entry: Dictionary = _TOPIC_CATALOG[idx]
		var score: float = _score_topic_entry(entry, norm_phrase_str, tokens)
		if score > best_score:
			best_score = score
			best_idx = idx

	return {
		"matched": best_idx >= 0 and best_score > 0.0,
		"catalog_index": best_idx,
		"score": best_score,
		"topic_id": (_TOPIC_CATALOG[best_idx].get("id", &"") as StringName) if best_idx >= 0 else &"",
		"has_stuck_intent": has_stuck_intent,
		"has_explicit_solution_intent": has_explicit_solution_intent,
	}


func ask_free_text(question: String, extra_context: Dictionary = {}) -> Dictionary:
	_ensure_initialized()
	poll_telemetry_now()

	var match_info: Dictionary = match_topic(question)
	var matched: bool = bool(match_info.get("matched", false))
	var cat_idx: int = int(match_info.get("catalog_index", -1))
	var has_stuck: bool = bool(match_info.get("has_stuck_intent", false))
	var has_sol: bool = bool(match_info.get("has_explicit_solution_intent", false))

	if not matched or cat_idx < 0:
		var fallback_mode: StringName = &"full_solution" if has_sol else (&"puzzle_hint" if has_stuck else &"auto")
		return generate_response(fallback_mode, extra_context)

	var entry: Dictionary = _TOPIC_CATALOG[cat_idx]
	var topic_id: StringName = entry.get("id", &"bhee_2k1") as StringName

	# Generic "I am stuck / help / hint / solution" adapts to live nearby puzzle/chamber & escalates stuck timer
	if topic_id == &"stuck_help":
		var escalated_sec: float = maxf(_stuck_seconds + 35.0, HINT_TIER_1_SEC)
		if has_sol:
			escalated_sec = maxf(escalated_sec, HINT_TIER_3_SEC)
		set_stuck_seconds(escalated_sec)
		var live_ctx: Dictionary = _infer_live_topic_and_domain("full_solution" if has_sol else "puzzle_hint")
		var live_tier: int = 3 if has_sol else compute_hint_tier(_stuck_seconds)
		return _assemble_response_dict(
			&"stuck_help",
			live_ctx["domain"] as StringName,
			live_tier,
			live_ctx["stem_clip_id"] as StringName,
			live_ctx["expression"] as StringName,
			live_ctx["tags"] as Array[StringName],
			String(entry.get("focus", ""))
		)

	var stem_clip: StringName = entry.get("stem", STEM_LORE_BHEE) as StringName
	if topic_id == &"roast_aurelius":
		stem_clip = _next_roast_stem()
	elif topic_id == &"morale_encourage":
		stem_clip = _next_encourage_stem()

	var domain: StringName = entry.get("domain", &"general") as StringName
	var expr: StringName = entry.get("expr", SchemasScript.WITT_EXPR_CALM) as StringName
	var focus_str: String = String(entry.get("focus", ""))

	var entry_tags: Array[StringName] = []
	var raw_tags: Variant = entry.get("tags", [])
	if raw_tags is Array:
		for t_item: Variant in (raw_tags as Array):
			entry_tags.append(t_item as StringName)

	var tier: int = int(_telemetry.get("hint_tier", 0))
	if has_sol:
		tier = 3
	elif has_stuck:
		tier = maxi(2, tier)
	elif domain in [&"cube", &"laser", &"gate", &"cryo", &"rail", &"hack", &"boss"]:
		tier = maxi(1, tier)

	if extra_context.has("tier_override"):
		tier = clampi(SchemasScript.safe_int(extra_context.get("tier_override", tier), tier), 0, 3)

	return _assemble_response_dict(
		topic_id,
		domain,
		tier,
		stem_clip,
		expr,
		entry_tags,
		focus_str
	)


func _score_topic_entry(
	entry: Dictionary,
	norm_phrase_str: String,
	tokens: PackedStringArray
) -> float:
	if norm_phrase_str.is_empty() and tokens.is_empty():
		return 0.0

	var score: float = 0.0
	var padded_query: String = " " + norm_phrase_str + " "

	# 1. Exact multi-word / compound phrase bonus (+6.0)
	var phrases_var: Variant = entry.get("phrases", [])
	if phrases_var is Array:
		for ph_var: Variant in (phrases_var as Array):
			var ph: String = _normalize_for_phrases(String(ph_var))
			if not ph.is_empty() and padded_query.contains(" " + ph + " "):
				score += 6.0

	# 2. High-specificity primary domain nouns (+3.5 exact, +2.6 prefix stem)
	var primary_var: Variant = entry.get("primary", [])
	if primary_var is Array:
		for kw_var: Variant in (primary_var as Array):
			var kw: String = String(kw_var).to_lower()
			score += _match_token_weight(kw, tokens, 3.5, 2.6)

	# 3. Supporting secondary nouns/verbs (+1.8 exact, +1.3 prefix stem)
	var secondary_var: Variant = entry.get("secondary", [])
	if secondary_var is Array:
		for sec_var: Variant in (secondary_var as Array):
			var skw: String = String(sec_var).to_lower()
			score += _match_token_weight(skw, tokens, 1.8, 1.3)

	# 4. Low-weight generic meta intent words (+0.80) so specific nouns always win disambiguation!
	var generic_var: Variant = entry.get("generic", [])
	if generic_var is Array:
		for gen_var: Variant in (generic_var as Array):
			var gkw: String = String(gen_var).to_lower()
			score += _match_token_weight(gkw, tokens, 0.80, 0.65)

	return score


func _match_token_weight(
	keyword: String,
	tokens: PackedStringArray,
	exact_weight: float,
	stem_weight: float
) -> float:
	if keyword.is_empty():
		return 0.0
	for tok: String in tokens:
		if tok == keyword:
			return exact_weight
		if keyword.length() >= 4 and tok.length() >= 4:
			if tok.begins_with(keyword) or keyword.begins_with(tok):
				if absi(tok.length() - keyword.length()) <= 3:
					return stem_weight
	return 0.0


func _normalize_for_phrases(raw: String) -> String:
	var lower: String = raw.to_lower()
	var buf: String = ""
	var prev_space: bool = true
	for i: int in range(lower.length()):
		var cp: int = lower.unicode_at(i)
		var is_alnum: bool = (
			(cp >= 97 and cp <= 122)
			or (cp >= 48 and cp <= 57)
			or cp == 45
			or cp == 46
			or cp == 95
		)
		if is_alnum:
			buf += String.chr(cp)
			prev_space = false
		elif not prev_space:
			buf += " "
			prev_space = true
	return buf.strip_edges()


func _tokenize_question(raw: String) -> PackedStringArray:
	var norm: String = _normalize_for_phrases(raw)
	if norm.is_empty():
		return PackedStringArray()
	var raw_parts: PackedStringArray = norm.split(" ", false)
	var out: PackedStringArray = PackedStringArray()
	for part: String in raw_parts:
		var trimmed: String = part.trim_prefix(".").trim_suffix(".")
		if trimmed.is_empty():
			continue
		if not out.has(trimmed):
			out.append(trimmed)
		# Also split hyphenated / underscored compounds (e.g. "pete-omega" -> "pete", "omega")
		if trimmed.contains("-") and not trimmed.begins_with("-"):
			var sub_parts: PackedStringArray = trimmed.split("-", false)
			for sp: String in sub_parts:
				if not sp.is_empty() and not out.has(sp):
					out.append(sp)
		if trimmed.contains("_"):
			var us_parts: PackedStringArray = trimmed.split("_", false)
			for up: String in us_parts:
				if not up.is_empty() and not out.has(up):
					out.append(up)
	return out
