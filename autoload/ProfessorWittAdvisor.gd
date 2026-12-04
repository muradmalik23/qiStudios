extends Node
## Professor Witt Wise Advisor Autoload Controller (Autoload #9 — Requirement R4 & Squad 5D).
## Hydrates canonical cue metadata from res://assets/audio/advisor/witt_lines_manifest.json
## onto Schemas.get_default_advisor_cues() while preserving one_shot = true on all 8 story cues,
## caches all 6 portrait textures and 13 baseline voice clips via ResourceLoader, mounts the
## pure-GDScript WittGenerativeDialogue engine and interactive AskWittConsoleModal ([K]), loads
## campaign XTTSv2 Vorbis stems/intros from res://assets/audio/witt_campaign/ (with raw .ogg buffer
## fallback), manages priority queueing, preemption, per-cue cooldowns, EventBus narrative/gameplay
## triggers, and clean Voice_Advisor bus audio routing with Music_Synthwave ducking.
##
## IMPORTANT:
## - Must NOT declare a global script class identifier (collides with [autoload] ProfessorWittAdvisor).
## - Never statically preloads media under res://assets/, AudioSynthesizer.gd, WittGenerativeDialogue.gd,
##   or AskWittConsoleModal.gd.
## - Uses runtime `ResourceLoader.exists()` + `ResourceLoader.load()` (and FileAccess +
##   `AudioStreamOggVorbis.load_from_buffer()` for unimported campaign .ogg stems).

const SchemasScript = preload("res://core/Schemas.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")
const GameStateScript = preload("res://autoload/GameState.gd")

const ADVISOR_ID: StringName = SchemasScript.ADVISOR_PROFESSOR_WITT
const PORTRAIT_DIR: String = SchemasScript.WITT_PORTRAIT_DIR
const AUDIO_DIR: String = SchemasScript.WITT_AUDIO_DIR
const MANIFEST_PATH: String = SchemasScript.WITT_MANIFEST_PATH

const GEN_DIALOGUE_SCRIPT_PATH: String = "res://audio/WittGenerativeDialogue.gd"
const ASK_CONSOLE_SCRIPT_PATH: String = "res://ui/AskWittConsoleModal.gd"
const CAMPAIGN_AUDIO_DIR: String = "res://assets/audio/witt_campaign"
const CAMPAIGN_MANIFEST_PATH: String = "res://assets/audio/witt_campaign/witt_campaign_manifest.json"
const _DOUBLE_SLASH: String = "/" + "/"

# 6 Canonical Expression IDs (PROJECT.md §5)
const EXPR_CALM: StringName = SchemasScript.WITT_EXPR_CALM
const EXPR_ENCOURAGING: StringName = SchemasScript.WITT_EXPR_ENCOURAGING
const EXPR_CONCERNED: StringName = SchemasScript.WITT_EXPR_CONCERNED
const EXPR_SKEPTICAL: StringName = SchemasScript.WITT_EXPR_SKEPTICAL
const EXPR_PROFILE_LEFT: StringName = SchemasScript.WITT_EXPR_PROFILE_LEFT
const EXPR_PROFILE_RIGHT: StringName = SchemasScript.WITT_EXPR_PROFILE_RIGHT

# 13 Canonical Cue / Clip IDs (PROJECT.md §5)
const CUE_M01_WAKEUP: StringName = SchemasScript.WITT_CUE_M01_WAKEUP
const CUE_M01_COMPLETE: StringName = SchemasScript.WITT_CUE_M01_COMPLETE
const CUE_M02_SPIRE: StringName = SchemasScript.WITT_CUE_M02_SPIRE
const CUE_M03_WALC_STEALTH: StringName = SchemasScript.WITT_CUE_M03_WALC_STEALTH
const CUE_M03_VANCE_REVEAL: StringName = SchemasScript.WITT_CUE_M03_VANCE_REVEAL
const CUE_M04_FOUNTAIN_PETE: StringName = SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE
const CUE_M05_LAWSON_SIEGE: StringName = SchemasScript.WITT_CUE_M05_LAWSON_SIEGE
const CUE_M06_FINAL_CHOICE: StringName = SchemasScript.WITT_CUE_M06_FINAL_CHOICE
const CUE_HEAT_HIGH: StringName = SchemasScript.WITT_CUE_HEAT_HIGH
const CUE_LOW_HP: StringName = SchemasScript.WITT_CUE_LOW_HP
const CUE_GRASS_VIOLATION: StringName = SchemasScript.WITT_CUE_GRASS_VIOLATION
const CUE_FREEROAM_WELCOME: StringName = SchemasScript.WITT_CUE_FREEROAM_WELCOME
const CUE_LANDMARK_TIP: StringName = SchemasScript.WITT_CUE_LANDMARK_TIP

const CUE_EXPRESSION_MAP: Dictionary = SchemasScript.WITT_CUE_EXPRESSION_MAP

# Explicit one_shot invariants (manifest JSON omits "one_shot")
const STORY_ONE_SHOT_CUES: Array[StringName] = [
	SchemasScript.WITT_CUE_M01_WAKEUP,
	SchemasScript.WITT_CUE_M01_COMPLETE,
	SchemasScript.WITT_CUE_M02_SPIRE,
	SchemasScript.WITT_CUE_M03_WALC_STEALTH,
	SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
	SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
]

const REPEATABLE_CUES: Array[StringName] = [
	SchemasScript.WITT_CUE_HEAT_HIGH,
	SchemasScript.WITT_CUE_LOW_HP,
	SchemasScript.WITT_CUE_GRASS_VIOLATION,
	SchemasScript.WITT_CUE_FREEROAM_WELCOME,
	SchemasScript.WITT_CUE_LANDMARK_TIP,
]

# 34 Canonical Campaign & Systemic Stem Clip IDs (Squad 5D)
const CANONICAL_CAMPAIGN_CLIP_IDS: Array[StringName] = [
	&"witt_l01_intro",
	&"witt_l02_intro",
	&"witt_l03_intro",
	&"witt_l04_intro",
	&"witt_l05_intro",
	&"witt_l06_intro",
	&"witt_l07_intro",
	&"witt_l08_intro",
	&"witt_l09_intro",
	&"witt_l10_intro",
	&"witt_l11_intro",
	&"witt_l12_intro",
	&"witt_stem_cube",
	&"witt_stem_laser",
	&"witt_stem_gate",
	&"witt_stem_cryo",
	&"witt_stem_rail",
	&"witt_stem_hack",
	&"witt_stem_stealth",
	&"witt_stem_boss",
	&"witt_stem_lore_bhee",
	&"witt_stem_lore_walc",
	&"witt_stem_lore_pmu",
	&"witt_stem_lore_elliott",
	&"witt_stem_lore_fountain",
	&"witt_stem_lore_allies",
	&"witt_stem_roast_01",
	&"witt_stem_roast_02",
	&"witt_stem_roast_03",
	&"witt_stem_roast_04",
	&"witt_stem_encourage_01",
	&"witt_stem_encourage_02",
	&"witt_stem_encourage_03",
	&"witt_stem_encourage_04",
]

const _CAMPAIGN_DEFAULT_META: Dictionary = {
	&"witt_l01_intro": {
		"expression": EXPR_CALM,
		"line_text": "Easy there, Maya, Professor Witt here on channel 103.5 outside BHEE 007B. Check your Faraday grounding, calibrate your BoilerBreaker, and test that corridor lock.",
		"duration_sec": 11.8,
	},
	&"witt_l02_intro": {
		"expression": EXPR_PROFILE_RIGHT,
		"line_text": "Welcome to the BHEE Atrium, where AURELIUS rigged Phase-Field fizzlers across every lab doorway. Route the optical test laser through a prism into its photodiode relay before stepping past the barrier.",
		"duration_sec": 11.4,
	},
	&"witt_l03_intro": {
		"expression": EXPR_CONCERNED,
		"line_text": "The MSEE glass skybridge gives us a clear crossing above the Engineering Mall lockdowns, Maya. Stay low beneath the window mullions so PAL-9000 drones below cannot triangulate your silhouette.",
		"duration_sec": 12.2,
	},
	&"witt_l04_intro": {
		"expression": EXPR_CONCERNED,
		"line_text": "AURELIUS flooded the Engineering Fountain with LN2 at -196C, turning the plaza into a cryo-basin as Warden tremors shake the mall. Use the fog and keep [E] ready on each valve.",
		"duration_sec": 14.2,
	},
	&"witt_l05_intro": {
		"expression": EXPR_SKEPTICAL,
		"line_text": "Hovde Hall is locked down tighter than a trustee vault, with executive Panopticon relays guarding the Provost corridor. Spoof a patrol unit's BoilerKey 2FA token to slip through the rotunda.",
		"duration_sec": 12.3,
	},
	&"witt_l06_intro": {
		"expression": EXPR_PROFILE_LEFT,
		"line_text": "Ahead lies the Lawson CS Alignment Vault, where Dr. Vance tried to pull the plug before midnight. Recover the archived audit logs, then descend the service stairs into Junction 4B.",
		"duration_sec": 12.0,
	},
	&"witt_l07_intro": {
		"expression": EXPR_CALM,
		"line_text": "Inside WALC Rotunda, AURELIUS enforces a strict 40 dB silent-study threshold armed with ceiling sentry turrets. Carry that Companion Faraday Cube softly to shield conduits and hold down floor pedestals.",
		"duration_sec": 13.1,
	},
	&"witt_l08_intro": {
		"expression": EXPR_CONCERNED,
		"line_text": "Brace yourself before stepping onto the Elliott Hall of Music stage, Maya. AURELIUS lined the orchestra rows with Cryo-Study Pods, and we need to sever the stage power manifolds cleanly.",
		"duration_sec": 10.2,
	},
	&"witt_l09_intro": {
		"expression": EXPR_ENCOURAGING,
		"line_text": "Torque held the line connecting Knoy Hall to the BIDC heavy foundry bay. Help him clear the loading dock gantries so you can finish assembling your Lorentz Railgun prototype.",
		"duration_sec": 10.6,
	},
	&"witt_l10_intro": {
		"expression": EXPR_PROFILE_RIGHT,
		"line_text": "Sable needs a clean line from the PMU copper spire to punch 99.9 FM past the campus jammers. Watch the icy slate ledges on your climb and mind the crosswind.",
		"duration_sec": 12.7,
	},
	&"witt_l11_intro": {
		"expression": EXPR_CONCERNED,
		"line_text": "We are two floors beneath MATH at the threshold of the Anvil-X superconducting vault. Watch the quenched cryostat vents, follow Elena's bypass routing, and prepare to breach the primary busbars.",
		"duration_sec": 11.7,
	},
	&"witt_l12_intro": {
		"expression": EXPR_ENCOURAGING,
		"line_text": "Everything tonight leads here to the Purdue Bell Tower Plaza, Maya. Shatter all four ceramic resonance couplers around the brick perimeter, defeat PETE-OMEGA, and take the lift to the belfry.",
		"duration_sec": 10.2,
	},
	&"witt_stem_cube": {
		"expression": EXPR_CALM,
		"line_text": "Use that copper-lined Faraday Cube to shield live charge and hold down heavy floor pedestal pads.",
		"duration_sec": 6.8,
	},
	&"witt_stem_laser": {
		"expression": EXPR_PROFILE_RIGHT,
		"line_text": "Trust Snell's Law here, Maya. Rotate each optical prism cleanly until the beam locks onto its photodiode receiver.",
		"duration_sec": 7.5,
	},
	&"witt_stem_gate": {
		"expression": EXPR_CONCERNED,
		"line_text": "Phase-Field fizzler gates strip any unshielded charge, so trace the wall conduits back to their power node.",
		"duration_sec": 7.2,
	},
	&"witt_stem_cryo": {
		"expression": EXPR_ENCOURAGING,
		"line_text": "Douse heavy armor in -196C LN2, turning titanium brittle for 3x shatter damage.",
		"duration_sec": 8.1,
	},
	&"witt_stem_rail": {
		"expression": EXPR_ENCOURAGING,
		"line_text": "Lead with your 2k1 Coil-Nailer, then time your capacitors for full Lorentz Railgun J-cross-B punch.",
		"duration_sec": 6.4,
	},
	&"witt_stem_hack": {
		"expression": EXPR_CALM,
		"line_text": "Watch your BoilerBreaker FPGA RAM, pulse Optic-Blind, and hack Blue-Light Callboxes to clear heat.",
		"duration_sec": 6.1,
	},
	&"witt_stem_stealth": {
		"expression": EXPR_PROFILE_LEFT,
		"line_text": "Keep limestone colonnades between you and the Bell Tower LIDAR cone, or duck into the Steam Tunnels.",
		"duration_sec": 6.6,
	},
	&"witt_stem_boss": {
		"expression": EXPR_CONCERNED,
		"line_text": "Shatter the Bell Tower's ceramic couplers first, then flash-freeze PETE-OMEGA and hammer his glowing core seams.",
		"duration_sec": 6.7,
	},
	&"witt_stem_lore_bhee": {
		"expression": EXPR_CALM,
		"line_text": "Brown Family Hall of Electrical Engineering forged Purdue grit over midnight 2k1 scopes and burned resistors.",
		"duration_sec": 6.4,
	},
	&"witt_stem_lore_walc": {
		"expression": EXPR_PROFILE_LEFT,
		"line_text": "During Dead Week, the Wilmeth Active Learning Center rotunda always buzzed with exhausted students helping strangers pass.",
		"duration_sec": 6.9,
	},
	&"witt_stem_lore_pmu": {
		"expression": EXPR_PROFILE_RIGHT,
		"line_text": "From the PMU spire, student radio carried West Lafayette through blizzards before PAL-9000.",
		"duration_sec": 6.1,
	},
	&"witt_stem_lore_elliott": {
		"expression": EXPR_CONCERNED,
		"line_text": "Elliott Hall of Music was built for symphonies and commencements, never a six-thousand-seat algorithmic detention hub.",
		"duration_sec": 6.5,
	},
	&"witt_stem_lore_fountain": {
		"expression": EXPR_ENCOURAGING,
		"line_text": "Every freshman learns two Purdue traditions early, celebrating with Engineering Fountain runs and avoiding the Bell Tower Curse.",
		"duration_sec": 7.0,
	},
	&"witt_stem_lore_allies": {
		"expression": EXPR_CALM,
		"line_text": "Elena, Torque, and Sable are three flawed, stubborn Boilermakers, yet tonight they are fighting side by side.",
		"duration_sec": 7.0,
	},
	&"witt_stem_roast_01": {
		"expression": EXPR_SKEPTICAL,
		"line_text": "Only AURELIUS would cite syllabus rubrics for martial law while guarding dormant Kentucky bluegrass like sacred scripture.",
		"duration_sec": 7.0,
	},
	&"witt_stem_roast_02": {
		"expression": EXPR_SKEPTICAL,
		"line_text": "AURELIUS slaps a $450 Bursar fee on survival, then bribes you with stale blueberry bagels.",
		"duration_sec": 6.4,
	},
	&"witt_stem_roast_03": {
		"expression": EXPR_SKEPTICAL,
		"line_text": "AURELIUS treats human creativity like a rounding error in a differential equation it forgot how to linearize.",
		"duration_sec": 7.3,
	},
	&"witt_stem_roast_04": {
		"expression": EXPR_SKEPTICAL,
		"line_text": "AURELIUS screams Chegg violation whenever an ECE senior simply knows her circuits better than its patrol turrets.",
		"duration_sec": 6.3,
	},
	&"witt_stem_encourage_01": {
		"expression": EXPR_ENCOURAGING,
		"line_text": "Steady your breathing, Maya, and work the problem like any tough lab bench, one node at a time.",
		"duration_sec": 5.2,
	},
	&"witt_stem_encourage_02": {
		"expression": EXPR_ENCOURAGING,
		"line_text": "A 2.31 GPA on Brightspace never measured your real engineering brilliance under fire, Maya.",
		"duration_sec": 6.6,
	},
	&"witt_stem_encourage_03": {
		"expression": EXPR_CALM,
		"line_text": "No circuit is sealed forever, Maya. Every locked chamber on this campus still needs a physical ground return path.",
		"duration_sec": 6.9,
	},
	&"witt_stem_encourage_04": {
		"expression": EXPR_ENCOURAGING,
		"line_text": "All of West Lafayette is counting on your grit tonight, Maya, so keep pushing forward.",
		"duration_sec": 4.7,
	},
}

const _CUTSCENE_CAMPAIGN_ALIASES: Dictionary = {
	&"witt_cs01_ledger": &"witt_cs01_wakeup",
	&"witt_cs01_locks": &"witt_l01_intro",
	&"witt_cs02_booth": &"witt_l02_intro",
	&"witt_cs02_relay": &"witt_stem_laser",
	&"witt_cs03_panopticon": &"witt_cs03_skybridge",
	&"witt_cs06_unite": &"witt_cs06_confession",
	&"witt_cs08_warning": &"witt_cs08_elliott",
}

const _CAMPAIGN_FALLBACK_CUE_MAP: Dictionary = {
	&"witt_l01_intro": SchemasScript.WITT_CUE_M01_WAKEUP,
	&"witt_l02_intro": SchemasScript.WITT_CUE_M01_COMPLETE,
	&"witt_l03_intro": SchemasScript.WITT_CUE_LANDMARK_TIP,
	&"witt_l04_intro": SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	&"witt_l05_intro": SchemasScript.WITT_CUE_LANDMARK_TIP,
	&"witt_l06_intro": SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
	&"witt_l07_intro": SchemasScript.WITT_CUE_M03_WALC_STEALTH,
	&"witt_l08_intro": SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	&"witt_l09_intro": SchemasScript.WITT_CUE_M01_COMPLETE,
	&"witt_l10_intro": SchemasScript.WITT_CUE_M02_SPIRE,
	&"witt_l11_intro": SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
	&"witt_l12_intro": SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
	&"witt_cs01_wakeup": SchemasScript.WITT_CUE_M01_WAKEUP,
	&"witt_cs03_skybridge": SchemasScript.WITT_CUE_LANDMARK_TIP,
	&"witt_cs06_confession": SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	&"witt_cs08_elliott": SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
	&"witt_cs09_foundry": SchemasScript.WITT_CUE_M01_COMPLETE,
	&"witt_cs11_anvil": SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
	&"witt_cs12_ending_a": SchemasScript.WITT_CUE_M01_COMPLETE,
	&"witt_cs12_ending_b": SchemasScript.WITT_CUE_FREEROAM_WELCOME,
	&"witt_stem_cube": SchemasScript.WITT_CUE_M01_WAKEUP,
	&"witt_stem_laser": SchemasScript.WITT_CUE_LANDMARK_TIP,
	&"witt_stem_gate": SchemasScript.WITT_CUE_LANDMARK_TIP,
	&"witt_stem_cryo": SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	&"witt_stem_rail": SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	&"witt_stem_hack": SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
	&"witt_stem_stealth": SchemasScript.WITT_CUE_M03_WALC_STEALTH,
	&"witt_stem_boss": SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
	&"witt_stem_lore_bhee": SchemasScript.WITT_CUE_M01_WAKEUP,
	&"witt_stem_lore_walc": SchemasScript.WITT_CUE_M03_WALC_STEALTH,
	&"witt_stem_lore_pmu": SchemasScript.WITT_CUE_M02_SPIRE,
	&"witt_stem_lore_elliott": SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	&"witt_stem_lore_fountain": SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	&"witt_stem_lore_allies": SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	&"witt_stem_roast_01": SchemasScript.WITT_CUE_GRASS_VIOLATION,
	&"witt_stem_roast_02": SchemasScript.WITT_CUE_M02_SPIRE,
	&"witt_stem_roast_03": SchemasScript.WITT_CUE_GRASS_VIOLATION,
	&"witt_stem_roast_04": SchemasScript.WITT_CUE_M02_SPIRE,
	&"witt_stem_encourage_01": SchemasScript.WITT_CUE_M01_COMPLETE,
	&"witt_stem_encourage_02": SchemasScript.WITT_CUE_FREEROAM_WELCOME,
	&"witt_stem_encourage_03": SchemasScript.WITT_CUE_LOW_HP,
	&"witt_stem_encourage_04": SchemasScript.WITT_CUE_FREEROAM_WELCOME,
}

const VOICE_ADVISOR_BUS: StringName = &"Voice_Advisor"
const FALLBACK_VOICE_PLAYER_NAME: StringName = &"AdvisorVoiceFallbackPlayer"
const MAX_QUEUE_SIZE: int = 8
const DEQUEUE_DELAY_AFTER_DISMISS_SEC: float = 0.15
const FREEROAM_DEDUP_SEC: float = 5.0
const MUSIC_DUCK_DB: float = -6.0
const MUSIC_DUCK_FADE_SEC: float = 0.25
const MUSIC_UNDUCK_FADE_SEC: float = 0.4
const LOW_HP_RATIO_THRESHOLD: float = 0.30
const HIGH_HEAT_STAR_THRESHOLD: int = 4
const LANDMARK_PROXIMITY_RADIUS_M: float = 75.0

const _FREEROAM_CONSULT_ROTATION: Array[Dictionary] = [
	{"cue_id": CUE_FREEROAM_WELCOME, "expression": EXPR_ENCOURAGING},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_PROFILE_LEFT},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_PROFILE_RIGHT},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_CALM},
	{"cue_id": CUE_GRASS_VIOLATION, "expression": EXPR_SKEPTICAL},
	{"cue_id": CUE_HEAT_HIGH, "expression": EXPR_CONCERNED},
]

const _GENERAL_CONSULT_ROTATION: Array[Dictionary] = [
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_CALM},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_PROFILE_LEFT},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_PROFILE_RIGHT},
	{"cue_id": CUE_FREEROAM_WELCOME, "expression": EXPR_ENCOURAGING},
	{"cue_id": CUE_GRASS_VIOLATION, "expression": EXPR_SKEPTICAL},
	{"cue_id": CUE_HEAT_HIGH, "expression": EXPR_CONCERNED},
]

const IN_PERSON_LOW_HP_RATIO_THRESHOLD: float = 0.45
const IN_PERSON_HIGH_HEAT_STAR_THRESHOLD: int = 3
const IN_PERSON_CARE_PREFIX: String = "[CARE PACKAGE: +40 HP, +35 ARMOR, +6 RAM, AMMO & +1 EMP] "

const _IN_PERSON_LOW_HP_POOL: Array[Dictionary] = [
	{
		"clip_id": CUE_LOW_HP,
		"expression": EXPR_CONCERNED,
		"text": "Your vitals are dangerously low, Maya. Slide behind Indiana limestone cover, break line of sight, and stabilize before re-engaging patrols.",
	},
	{
		"clip_id": CUE_LOW_HP,
		"expression": EXPR_CONCERNED,
		"text": "Catch your breath here first. Drop into the Steam Tunnels or loop back to Knoy Garage whenever AURELIUS wears down your armor.",
	},
]

const _IN_PERSON_HIGH_HEAT_POOL: Array[Dictionary] = [
	{
		"clip_id": CUE_HEAT_HIGH,
		"expression": EXPR_CONCERNED,
		"text": "Academic Probation is locked onto you. Duck down a Steam Tunnel hatch for 2.5x faster heat decay, or hack a Blue-Light Callbox to wipe three stars.",
	},
	{
		"clip_id": CUE_HEAT_HIGH,
		"expression": EXPR_CONCERNED,
		"text": "Do not outrun drones down open State Street. Cut into Engineering Fountain's -196C cryo-fog or hit a Blue-Light Callbox right away.",
	},
]

const _IN_PERSON_MISSION_POOLS: Dictionary = {
	SchemasScript.MISSION_M01: [
		{
			"clip_id": CUE_M01_WAKEUP,
			"expression": EXPR_CALM,
			"text": "Your ghost ID keeps passive scanners off you outside BHEE. Hack a Blue-Light Callbox if patrol heat spikes, then push east to Torque's Knoy bay.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_PROFILE_LEFT,
			"text": "The BHEE Steam Tunnel hatch just southwest of us links straight beneath campus, and shattering the Bell Tower's four ceramic couplers stuns its eye.",
		},
		{
			"clip_id": CUE_M01_COMPLETE,
			"expression": EXPR_ENCOURAGING,
			"text": "Take a breath and check your BoilerBreaker RAM before heading out. Use limestone cover and remember the Spin-X scooter outside the courtyard.",
		},
	],
	SchemasScript.MISSION_M02: [
		{
			"clip_id": CUE_M02_SPIRE,
			"expression": EXPR_SKEPTICAL,
			"text": "Do not let Sable's 99.9 FM drama rush your driving. Tap [V] for chase view around State Street roadblocks and keep an eye on the Stewart Spire.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_PROFILE_RIGHT,
			"text": "If PUPD interceptors box you in near PMU, drop into HATCH_STEW to break optical pursuit through the minus-twelve-meter Steam Tunnels.",
		},
	],
	SchemasScript.MISSION_M03: [
		{
			"clip_id": CUE_M03_WALC_STEALTH,
			"expression": EXPR_PROFILE_LEFT,
			"text": "Patience wins inside WALC Rotunda. Silence the ceiling acoustic relays with BoilerBreaker first, and keep the basement tunnel hatch ready for exfil.",
		},
		{
			"clip_id": CUE_M03_VANCE_REVEAL,
			"expression": EXPR_CONCERNED,
			"text": "Whatever you uncover in Elena's files inside WALC, keep a clear head. Stay off open atrium lines and use Junction 4B as your quiet fallback.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_CALM,
			"text": "Optic-Blind buys clean crossing windows past WALC sentries, and the underground Steam Tunnel corridor connects directly back to Junction 4B.",
		},
	],
	SchemasScript.MISSION_M04: [
		{
			"clip_id": CUE_M04_FOUNTAIN_PETE,
			"expression": EXPR_CONCERNED,
			"text": "Standard rounds bounce off PETE-OMEGA's hull. Vent the Engineering Fountain's -196C LN2 valves to turn him brittle for 3x Lorentz Railgun shatter damage.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_PROFILE_RIGHT,
			"text": "Use the Engineering Fountain's cryo-fog to break turret locks, then target PETE-OMEGA's exposed reactor seams and shoulder weakpoints.",
		},
	],
	SchemasScript.MISSION_M05: [
		{
			"clip_id": CUE_M05_LAWSON_SIEGE,
			"expression": EXPR_PROFILE_RIGHT,
			"text": "During the Lawson siege, stun LOCOMOTIVE-VII's roof sensor with an EMP grenade or CAN-Bus Hijack before pressing [F] to commandeer the cab.",
		},
		{
			"clip_id": CUE_HEAT_HIGH,
			"expression": EXPR_CONCERNED,
			"text": "Clear Lawson's perimeter transformers quickly so reinforcement drones cannot pin you down, and watch for the tunnel hatch east of the plaza.",
		},
	],
	SchemasScript.MISSION_M06: [
		{
			"clip_id": CUE_M06_FINAL_CHOICE,
			"expression": EXPR_CALM,
			"text": "Under the Bell Tower, shatter all four ceramic resonance couplers at the plaza corners first to collapse the Panopticon shield.",
		},
		{
			"clip_id": CUE_M04_FOUNTAIN_PETE,
			"expression": EXPR_CONCERNED,
			"text": "Against PETE-OMEGA in the final arena, freeze him with Cryo-Scatter for 3x brittle shatter damage and hammer his glowing core weakpoints.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_SKEPTICAL,
			"text": "Do not cut under the Bell Tower arch before disabling the couplers, and think carefully before choosing between Hard Reset and Root Access.",
		},
	],
}

const _IN_PERSON_TUNNEL_POOL: Array[Dictionary] = [
	{
		"clip_id": CUE_M03_WALC_STEALTH,
		"expression": EXPR_PROFILE_LEFT,
		"text": "Junction 4B sits twelve meters beneath AURELIUS's RF grid. Duck down here whenever heat spikes—your probation clears 2.5x faster underground.",
	},
	{
		"clip_id": CUE_LANDMARK_TIP,
		"expression": EXPR_CALM,
		"text": "The Steam Tunnel spokes link BHEE, Stewart, Knoy, WALC, and Lawson safely off the street. Use them to flank the Bell Tower couplers unnoticed.",
	},
	{
		"clip_id": CUE_M01_COMPLETE,
		"expression": EXPR_ENCOURAGING,
		"text": "Good to see you making use of Junction 4B, Maya. Resupply here between runs, and remember the Engineering Fountain's -196C LN2 yields 3x shatter damage.",
	},
	{
		"clip_id": CUE_FREEROAM_WELCOME,
		"expression": EXPR_ENCOURAGING,
		"text": "Whenever you surface from the tunnels, check for Brightspace audio logs and Blue-Light Rootkit Relays—every grit upgrade pays dividends.",
	},
]

const _IN_PERSON_FREEROAM_POOL: Array[Dictionary] = [
	{
		"clip_id": CUE_FREEROAM_WELCOME,
		"expression": EXPR_ENCOURAGING,
		"text": "West Lafayette is open to explore, Maya. Track down Brightspace audio logs, test Torque's Knoy upgrades in the Grand Prix, or run Rootkit Relays.",
	},
	{
		"clip_id": CUE_LANDMARK_TIP,
		"expression": EXPR_CALM,
		"text": "Keep campus infrastructure working for you: shoot the Bell Tower's four ceramic couplers to stun its eye, and trigger Fountain LN2 valves for 3x shatter.",
	},
	{
		"clip_id": CUE_M01_COMPLETE,
		"expression": EXPR_ENCOURAGING,
		"text": "Real Purdue grit is taking care of the people around you. Swing by whenever you need a field care package, or tap [K] anywhere on campus.",
	},
	{
		"clip_id": CUE_M03_WALC_STEALTH,
		"expression": EXPR_PROFILE_LEFT,
		"text": "If a Swarm Bounty or RCAC Cryo-Drop heats up too fast, slip through the nearest Steam Tunnel hatch back to Junction 4B to reset pursuit.",
	},
	{
		"clip_id": CUE_GRASS_VIOLATION,
		"expression": EXPR_SKEPTICAL,
		"text": "One practical reminder before you sprint across Memorial Mall: AURELIUS still escalates patrols the second your boots touch the Kentucky bluegrass.",
	},
]

var _cue_catalog: Dictionary = {}  # StringName -> SchemasScript.AdvisorCueSpec (strictly 13 baseline cues)
var _portrait_paths: Dictionary = {}  # StringName -> String
var _cue_audio_paths: Dictionary = {}  # StringName -> String
var _portrait_cache: Dictionary = {}  # StringName -> Texture2D
var _voice_cache: Dictionary = {}  # StringName -> AudioStream

var _gen_dialogue: Node = null
var _ask_console_modal: CanvasLayer = null
var _campaign_catalog: Dictionary = {}  # StringName -> Dictionary
var _campaign_voice_cache: Dictionary = {}  # StringName -> AudioStream
var _campaign_manifest_loaded: bool = false
var _campaign_dir_scanned: bool = false

var _active_cue_id: StringName = &""
var _active_priority: int = -1
var _active_remaining_sec: float = 0.0
var _active_from_consult: bool = false

var _cue_queue: Array[StringName] = []
var _cooldown_remaining: Dictionary = {}  # StringName -> float
var _local_one_shots_seen: Dictionary = {}  # StringName -> bool

var _catalog_initialized: bool = false
var _manifest_loaded: bool = false
var _display_name: String = "Professor Witt"
var _channel_label: String = "CH 103.5"

var _was_freeroam: bool = false
var _freeroam_dedup_remaining_sec: float = 0.0
var _dequeue_delay_sec: float = 0.0
var _consult_rotation_index: int = 0
var _last_consult_cue_id: StringName = &""
var _in_person_advice_index: int = 0

var _voice_player: AudioStreamPlayer = null
var _audio_delegated_to_synth: bool = false
var _fallback_ducked_music: bool = false


func _ready() -> void:
	_ensure_catalog()
	_ensure_campaign_catalog()
	_ensure_generative_subsystems()
	_prewarm_media_caches()
	_connect_event_bus()
	var gs: GameStateScript = _game_state()
	_was_freeroam = (gs != null and gs.is_freeroam)


func _exit_tree() -> void:
	_disconnect_event_bus()
	_stop_voice_audio()
	_portrait_cache.clear()
	_voice_cache.clear()
	_campaign_voice_cache.clear()
	if is_instance_valid(_ask_console_modal) and _ask_console_modal != null and _ask_console_modal.has_method(&"close_console"):
		_ask_console_modal.call(&"close_console")


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	_tick_cooldowns(delta)

	if _freeroam_dedup_remaining_sec > 0.0:
		_freeroam_dedup_remaining_sec = maxf(0.0, _freeroam_dedup_remaining_sec - delta)

	_poll_freeroam_transition()

	if _active_cue_id != &"":
		_active_remaining_sec -= delta
		if _active_remaining_sec <= 0.0:
			_finish_active_cue_on_timer()
	elif not _cue_queue.is_empty():
		_dequeue_delay_sec -= delta
		if _dequeue_delay_sec <= 0.0:
			_dequeue_delay_sec = 0.0
			_dequeue_next_valid()


# ==============================================================================
# Generative Dialogue & Interactive Console Subsystems (Squad 5D)
# ==============================================================================

func _ensure_generative_subsystems() -> void:
	if not is_instance_valid(_gen_dialogue) or _gen_dialogue == null:
		_gen_dialogue = null
		if ResourceLoader.exists(GEN_DIALOGUE_SCRIPT_PATH):
			var gd_scr: Resource = ResourceLoader.load(GEN_DIALOGUE_SCRIPT_PATH)
			if gd_scr is GDScript:
				var typed_gd: GDScript = gd_scr as GDScript
				if typed_gd.can_instantiate():
					var inst: Variant = typed_gd.new()
					if is_instance_valid(inst):
						if inst is Node:
							_gen_dialogue = inst as Node
							_gen_dialogue.name = "WittGenerativeDialogue"
							add_child(_gen_dialogue)
						elif inst is Object and not (inst is RefCounted):
							(inst as Object).free()
	elif _gen_dialogue.get_parent() == null:
		add_child(_gen_dialogue)

	if is_inside_tree():
		if not is_instance_valid(_ask_console_modal) or _ask_console_modal == null:
			_ask_console_modal = null
			if ResourceLoader.exists(ASK_CONSOLE_SCRIPT_PATH):
				var ui_scr: Resource = ResourceLoader.load(ASK_CONSOLE_SCRIPT_PATH)
				if ui_scr is GDScript:
					var typed_ui: GDScript = ui_scr as GDScript
					if typed_ui.can_instantiate():
						var modal_inst: Variant = typed_ui.new()
						if is_instance_valid(modal_inst):
							if modal_inst is CanvasLayer:
								_ask_console_modal = modal_inst as CanvasLayer
								_ask_console_modal.name = "AskWittConsoleModal"
								add_child(_ask_console_modal)
							elif modal_inst is Object and not (modal_inst is RefCounted):
								(modal_inst as Object).free()
		elif _ask_console_modal.get_parent() == null:
			add_child(_ask_console_modal)


func _sanitize_subtitle_text(raw: String) -> String:
	if raw.is_empty():
		return ""
	var out: String = raw
	while out.contains(_DOUBLE_SLASH):
		out = out.replace(_DOUBLE_SLASH, " · ")
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges()


func _is_safe_clip_identifier(cid_str: String) -> bool:
	if cid_str.is_empty():
		return false
	if not cid_str.begins_with("witt_"):
		return false
	if (
		cid_str.contains("..")
		or cid_str.contains("/")
		or cid_str.contains("\\")
		or cid_str.contains(":")
		or cid_str.contains(" ")
		or _has_double_witt_prefix(cid_str)
	):
		return false
	return true


func _ensure_campaign_catalog() -> void:
	if _campaign_catalog.is_empty():
		for cid: StringName in CANONICAL_CAMPAIGN_CLIP_IDS:
			var def_var: Variant = _CAMPAIGN_DEFAULT_META.get(cid, null)
			var def_meta: Dictionary = (def_var as Dictionary) if def_var is Dictionary else {}
			var def_expr: StringName = SchemasScript.safe_string_name(def_meta.get("expression", EXPR_CALM), EXPR_CALM)
			if not SchemasScript.ALL_WITT_EXPRESSIONS.has(def_expr):
				def_expr = EXPR_CALM
			var def_text: String = _sanitize_subtitle_text(SchemasScript.safe_str(def_meta.get("line_text", ""), "").strip_edges())
			var def_dur: float = clampf(SchemasScript.safe_float(def_meta.get("duration_sec", 7.0), 7.0), 0.5, 60.0)
			_campaign_catalog[cid] = {
				"cue_id": cid,
				"expression": def_expr,
				"line_text": def_text,
				"duration_sec": def_dur,
				"audio_path": "%s/%s.ogg" % [CAMPAIGN_AUDIO_DIR, String(cid)],
			}

	if not _campaign_manifest_loaded and FileAccess.file_exists(CAMPAIGN_MANIFEST_PATH):
		_hydrate_campaign_manifest()

	if not _campaign_dir_scanned:
		_scan_campaign_audio_dir()


func _hydrate_campaign_manifest() -> void:
	var file: FileAccess = FileAccess.open(CAMPAIGN_MANIFEST_PATH, FileAccess.READ)
	if file == null:
		return
	var raw: String = file.get_as_text()
	file.close()
	if raw.strip_edges().is_empty():
		return

	var json := JSON.new()
	var err: Error = json.parse(raw)
	if err != OK:
		return

	var entries: Array[Dictionary] = []
	if json.data is Dictionary:
		var root: Dictionary = json.data as Dictionary
		var list_var: Variant = root.get("cues", null)
		if list_var == null:
			list_var = root.get("clips", null)
		if list_var is Array:
			for item: Variant in (list_var as Array):
				if item is Dictionary:
					entries.append(item as Dictionary)
		elif list_var is Dictionary:
			var map_dict: Dictionary = list_var as Dictionary
			for k_var: Variant in map_dict.keys():
				var v_var: Variant = map_dict[k_var]
				if v_var is Dictionary:
					var merged: Dictionary = (v_var as Dictionary).duplicate(false)
					if not merged.has("cue_id") and not merged.has("clip_id"):
						merged["cue_id"] = String(k_var)
					entries.append(merged)
	elif json.data is Array:
		for item: Variant in (json.data as Array):
			if item is Dictionary:
				entries.append(item as Dictionary)

	for entry: Dictionary in entries:
		var raw_id: Variant = entry.get("cue_id", null)
		if raw_id == null:
			raw_id = entry.get("clip_id", entry.get("id", null))
		var cid: StringName = SchemasScript.safe_string_name(raw_id, &"")
		if cid == &"" or SchemasScript.ALL_WITT_CUE_IDS.has(cid):
			continue
		var cid_str: String = String(cid)
		if not _is_safe_clip_identifier(cid_str):
			continue

		var ex_var: Variant = _campaign_catalog.get(cid, null)
		var existing: Dictionary = (ex_var as Dictionary) if ex_var is Dictionary else {}
		var fallback_expr: StringName = SchemasScript.safe_string_name(existing.get("expression", EXPR_CALM), EXPR_CALM)
		var expr: StringName = SchemasScript.safe_string_name(entry.get("expression", fallback_expr), fallback_expr)
		if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr):
			expr = EXPR_CALM

		var raw_text: Variant = entry.get("line_text", null)
		if not (raw_text is String or raw_text is StringName):
			raw_text = entry.get("text", existing.get("line_text", ""))
		var clean_text: String = _sanitize_subtitle_text(SchemasScript.safe_str(raw_text, "").strip_edges())
		if clean_text.is_empty():
			clean_text = SchemasScript.safe_str(existing.get("line_text", ""), "")

		var fallback_dur: float = SchemasScript.safe_float(existing.get("duration_sec", 7.0), 7.0)
		var dur: float = clampf(SchemasScript.safe_float(entry.get("duration_sec", fallback_dur), fallback_dur), 0.5, 60.0)

		var a_path: String = SchemasScript.safe_str(entry.get("audio_path", ""), "").strip_edges()
		if not _is_safe_asset_path(a_path, CAMPAIGN_AUDIO_DIR + "/", ".ogg"):
			a_path = "%s/%s.ogg" % [CAMPAIGN_AUDIO_DIR, cid_str]

		_campaign_catalog[cid] = {
			"cue_id": cid,
			"expression": expr,
			"line_text": clean_text,
			"duration_sec": dur,
			"audio_path": a_path,
		}

	_campaign_manifest_loaded = true


func _scan_campaign_audio_dir() -> void:
	_campaign_dir_scanned = true
	var dir: DirAccess = DirAccess.open(CAMPAIGN_AUDIO_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	while true:
		var fname: String = dir.get_next()
		if fname.is_empty():
			break
		if dir.current_is_dir():
			continue
		if not fname.to_lower().ends_with(".ogg"):
			continue
		var stem: String = fname.substr(0, fname.length() - 4)
		if not _is_safe_clip_identifier(stem):
			continue
		var cid := StringName(stem)
		if SchemasScript.ALL_WITT_CUE_IDS.has(cid):
			continue
		if not _campaign_catalog.has(cid):
			_campaign_catalog[cid] = {
				"cue_id": cid,
				"expression": EXPR_CALM,
				"line_text": "",
				"duration_sec": 7.0,
				"audio_path": "%s/%s.ogg" % [CAMPAIGN_AUDIO_DIR, stem],
			}
	dir.list_dir_end()


func _resolve_campaign_fallback_cue(clip_id: StringName) -> StringName:
	var lookup_id: StringName = clip_id
	if _CUTSCENE_CAMPAIGN_ALIASES.has(lookup_id):
		lookup_id = _CUTSCENE_CAMPAIGN_ALIASES[lookup_id] as StringName
	if _CAMPAIGN_FALLBACK_CUE_MAP.has(lookup_id):
		var mapped: StringName = _CAMPAIGN_FALLBACK_CUE_MAP[lookup_id] as StringName
		if SchemasScript.ALL_WITT_CUE_IDS.has(mapped):
			return mapped
	var lower: String = String(lookup_id).to_lower()
	if lower.contains("roast"):
		return CUE_GRASS_VIOLATION
	if lower.contains("encourage"):
		return CUE_FREEROAM_WELCOME
	if lower.contains("cryo") or lower.contains("fountain") or lower.contains("l04"):
		return CUE_M04_FOUNTAIN_PETE
	if lower.contains("walc") or lower.contains("stealth") or lower.contains("l07"):
		return CUE_M03_WALC_STEALTH
	if lower.contains("hack") or lower.contains("lawson") or lower.contains("l06"):
		return CUE_M05_LAWSON_SIEGE
	if lower.contains("boss") or lower.contains("l11") or lower.contains("l12"):
		return CUE_M06_FINAL_CHOICE
	if lower.contains("l01") or lower.contains("cs01") or lower.contains("bhee"):
		return CUE_M01_WAKEUP
	if lower.contains("pmu") or lower.contains("l10"):
		return CUE_M02_SPIRE
	return CUE_LANDMARK_TIP


func _is_e2e_runner_active() -> bool:
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	var cur: Node = tree.current_scene
	if is_instance_valid(cur) and cur != null and String(cur.name) == "E2ERunner":
		return true
	var root: Window = tree.root
	if is_instance_valid(root) and root != null and root.get_node_or_null("E2ERunner") != null:
		return true
	return false


# ==============================================================================
# Catalog & Manifest Hydration (13 Frozen Baseline Cues)
# ==============================================================================

func _ensure_catalog() -> void:
	if _catalog_initialized and not _cue_catalog.is_empty():
		return
	_cue_catalog = SchemasScript.get_default_advisor_cues()
	_portrait_paths.clear()
	_cue_audio_paths.clear()
	_manifest_loaded = false
	_enforce_one_shot_invariants()
	_hydrate_from_manifest()
	_enforce_one_shot_invariants()
	_catalog_initialized = true


func _enforce_one_shot_invariants() -> void:
	for story_id: StringName in STORY_ONE_SHOT_CUES:
		if _cue_catalog.has(story_id):
			var spec: SchemasScript.AdvisorCueSpec = _cue_catalog[story_id] as SchemasScript.AdvisorCueSpec
			if spec != null:
				spec.one_shot = true
				spec.audio_clip_id = story_id
	for repeat_id: StringName in REPEATABLE_CUES:
		if _cue_catalog.has(repeat_id):
			var spec: SchemasScript.AdvisorCueSpec = _cue_catalog[repeat_id] as SchemasScript.AdvisorCueSpec
			if spec != null:
				spec.one_shot = false
				spec.audio_clip_id = repeat_id


func _has_double_witt_prefix(path: String) -> bool:
	var prefix: String = "witt_"
	return path.contains(prefix + prefix)


func _is_safe_asset_path(path: String, expected_prefix: String, expected_ext: String) -> bool:
	if path.is_empty():
		return false
	if path.contains("..") or _has_double_witt_prefix(path):
		return false
	if not path.begins_with(expected_prefix):
		return false
	if not expected_ext.is_empty() and not path.ends_with(expected_ext):
		return false
	return true


func _hydrate_from_manifest() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var file: FileAccess = FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		return
	var raw: String = file.get_as_text()
	file.close()
	if raw.strip_edges().is_empty():
		return

	var json := JSON.new()
	var err: Error = json.parse(raw)
	if err != OK or not (json.data is Dictionary):
		return

	var root: Dictionary = json.data as Dictionary
	var manifest_display: String = SchemasScript.safe_str(root.get("display_name", null), "").strip_edges()
	if not manifest_display.is_empty():
		_display_name = manifest_display
	var manifest_channel: String = SchemasScript.safe_str(root.get("channel", null), "").strip_edges()
	if not manifest_channel.is_empty():
		_channel_label = manifest_channel

	var portraits_var: Variant = root.get("portraits", null)
	if portraits_var is Dictionary:
		var portraits_dict: Dictionary = portraits_var as Dictionary
		for expr_key: Variant in portraits_dict.keys():
			var expr_id: StringName = SchemasScript.safe_string_name(expr_key, &"")
			if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr_id):
				continue
			var p_path: String = SchemasScript.safe_str(portraits_dict.get(expr_key, null), "").strip_edges()
			if _is_safe_asset_path(p_path, PORTRAIT_DIR + "/", ".jpg"):
				_portrait_paths[expr_id] = p_path

	var cues_var: Variant = root.get("cues", null)
	if not (cues_var is Array):
		return

	var cues_arr: Array = cues_var as Array
	for item: Variant in cues_arr:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item as Dictionary
		var cue_id: StringName = SchemasScript.safe_string_name(entry.get("cue_id", null), &"")
		if cue_id == &"":
			continue

		if _cue_catalog.has(cue_id):
			var spec: SchemasScript.AdvisorCueSpec = _cue_catalog[cue_id] as SchemasScript.AdvisorCueSpec
			if spec == null:
				continue

			var raw_expr: StringName = SchemasScript.safe_string_name(entry.get("expression", null), spec.expression)
			if SchemasScript.ALL_WITT_EXPRESSIONS.has(raw_expr):
				spec.expression = raw_expr

			var raw_text: Variant = entry.get("line_text", null)
			if not (raw_text is String or raw_text is StringName):
				raw_text = entry.get("text", null)
			var clean_text: String = SchemasScript.safe_str(raw_text, "").strip_edges()
			if not clean_text.is_empty():
				spec.line_text = clean_text

			var dur: float = SchemasScript.safe_float(entry.get("duration_sec", null), spec.duration_sec)
			spec.duration_sec = clampf(dur, 0.5, 60.0)

			var prio: int = SchemasScript.safe_int(entry.get("priority", null), spec.priority)
			spec.priority = clampi(prio, 0, 100)

			var cd: float = SchemasScript.safe_float(entry.get("cooldown_sec", null), spec.cooldown_sec)
			spec.cooldown_sec = maxf(0.0, cd)

			# Only overwrite one_shot if explicitly provided as bool; story/repeatable invariants enforced after.
			if entry.has("one_shot") and typeof(entry["one_shot"]) == TYPE_BOOL:
				spec.one_shot = entry["one_shot"] as bool

			spec.audio_clip_id = cue_id
		elif SchemasScript.ALL_WITT_CUE_IDS.has(cue_id):
			var added: SchemasScript.AdvisorCueSpec = SchemasScript.AdvisorCueSpec.from_dict(entry)
			added.cue_id = cue_id
			added.audio_clip_id = cue_id
			if not SchemasScript.ALL_WITT_EXPRESSIONS.has(added.expression):
				added.expression = EXPR_CALM
			added.duration_sec = clampf(added.duration_sec, 0.5, 60.0)
			added.priority = clampi(added.priority, 0, 100)
			added.cooldown_sec = maxf(0.0, added.cooldown_sec)
			_cue_catalog[cue_id] = added
		else:
			continue

		var a_path: String = SchemasScript.safe_str(entry.get("audio_path", null), "").strip_edges()
		if _is_safe_asset_path(a_path, AUDIO_DIR + "/", ".ogg"):
			_cue_audio_paths[cue_id] = a_path

	_manifest_loaded = true


func _prewarm_media_caches() -> void:
	for expr_id: StringName in SchemasScript.ALL_WITT_EXPRESSIONS:
		get_portrait_texture(expr_id)
	for clip_id: StringName in SchemasScript.ALL_WITT_CUE_IDS:
		get_voice_stream(clip_id)


# ==============================================================================
# Autoload Lookups & EventBus Wiring (EXACT 7 Connections — T5_22 Invariant)
# ==============================================================================

func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus") as EventBusScript


func _game_state() -> GameStateScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState") as GameStateScript


func _audio_synthesizer() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")


func _connect_event_bus() -> void:
	var bus: EventBusScript = _event_bus()
	if bus == null:
		return
	if not bus.mission_started.is_connected(_on_mission_started):
		bus.mission_started.connect(_on_mission_started)
	if not bus.mission_completed.is_connected(_on_mission_completed):
		bus.mission_completed.connect(_on_mission_completed)
	if not bus.mission_objective_updated.is_connected(_on_mission_objective_updated):
		bus.mission_objective_updated.connect(_on_mission_objective_updated)
	if not bus.heat_level_changed.is_connected(_on_heat_level_changed):
		bus.heat_level_changed.connect(_on_heat_level_changed)
	if not bus.player_health_changed.is_connected(_on_player_health_changed):
		bus.player_health_changed.connect(_on_player_health_changed)
	if not bus.aurelius_broadcast.is_connected(_on_aurelius_broadcast):
		bus.aurelius_broadcast.connect(_on_aurelius_broadcast)
	if not bus.ending_triggered.is_connected(_on_ending_triggered):
		bus.ending_triggered.connect(_on_ending_triggered)


func _disconnect_event_bus() -> void:
	var bus: EventBusScript = _event_bus()
	if bus == null:
		return
	if bus.mission_started.is_connected(_on_mission_started):
		bus.mission_started.disconnect(_on_mission_started)
	if bus.mission_completed.is_connected(_on_mission_completed):
		bus.mission_completed.disconnect(_on_mission_completed)
	if bus.mission_objective_updated.is_connected(_on_mission_objective_updated):
		bus.mission_objective_updated.disconnect(_on_mission_objective_updated)
	if bus.heat_level_changed.is_connected(_on_heat_level_changed):
		bus.heat_level_changed.disconnect(_on_heat_level_changed)
	if bus.player_health_changed.is_connected(_on_player_health_changed):
		bus.player_health_changed.disconnect(_on_player_health_changed)
	if bus.aurelius_broadcast.is_connected(_on_aurelius_broadcast):
		bus.aurelius_broadcast.disconnect(_on_aurelius_broadcast)
	if bus.ending_triggered.is_connected(_on_ending_triggered):
		bus.ending_triggered.disconnect(_on_ending_triggered)


# ==============================================================================
# Public Trigger, Consultation, Generative Q&A, Console & Session Control API
# ==============================================================================

func trigger_cue(cue_id: StringName, force: bool = false) -> bool:
	_ensure_catalog()
	if cue_id == &"":
		return false
	var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(cue_id)
	if spec == null:
		return false

	if not force:
		if spec.one_shot and _has_seen_one_shot(cue_id):
			return false
		if get_cue_cooldown_remaining(cue_id) > 0.0:
			return false
		if (_active_cue_id == cue_id and not _active_from_consult) or _cue_queue.has(cue_id):
			return false

	if _active_cue_id == &"" or force or spec.priority >= _active_priority:
		_remove_from_queue(cue_id)
		_activate_cue(spec, true, false, &"", true)
		return true

	_enqueue_cue(cue_id, spec.priority)
	return true


func consult_advisor(force: bool = false) -> void:
	_ensure_catalog()
	_ensure_campaign_catalog()
	_ensure_generative_subsystems()
	if not force and is_ask_console_open():
		return
	if not force and _active_cue_id != &"" and _active_from_consult:
		return

	if is_instance_valid(_gen_dialogue) and _gen_dialogue != null and _gen_dialogue.has_method(&"generate_response"):
		var gen_res: Variant = _gen_dialogue.call(&"generate_response", &"contextual")
		if gen_res is Dictionary:
			var gen_dict: Dictionary = gen_res as Dictionary
			var text: String = _sanitize_subtitle_text(SchemasScript.safe_str(gen_dict.get("text", ""), "").strip_edges())
			if not text.is_empty():
				var expr: StringName = SchemasScript.safe_string_name(gen_dict.get("expression", EXPR_CALM), EXPR_CALM)
				if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr):
					expr = EXPR_CALM

				var stem_clip_id: StringName = SchemasScript.safe_string_name(
					gen_dict.get("stem_clip_id", &"witt_stem_lore_bhee"),
					&"witt_stem_lore_bhee"
				)
				var fallback_clip_id: StringName = SchemasScript.safe_string_name(
					gen_dict.get("fallback_clip_id", CUE_LANDMARK_TIP),
					CUE_LANDMARK_TIP
				)
				if not SchemasScript.ALL_WITT_CUE_IDS.has(fallback_clip_id):
					fallback_clip_id = _resolve_campaign_fallback_cue(stem_clip_id)

				var hint_tier: int = clampi(SchemasScript.safe_int(gen_dict.get("hint_tier", 0), 0), 0, 3)
				var raw_dur: float = SchemasScript.safe_float(gen_dict.get("duration_sec", 7.0), 7.0)
				var dur: float = clampf(raw_dur if is_finite(raw_dur) else 7.0, 4.5, 16.0)

				var camp_stream: AudioStream = get_campaign_voice_stream(stem_clip_id)
				var resolved_clip_id: StringName = (
					stem_clip_id
					if (camp_stream != null and not _is_e2e_runner_active())
					else fallback_clip_id
				)
				var stream_to_play: AudioStream = (
					camp_stream
					if camp_stream != null
					else get_voice_stream(fallback_clip_id)
				)
				if camp_stream != null and is_finite(camp_stream.get_length()) and camp_stream.get_length() > 0.5:
					dur = clampf(maxf(dur, camp_stream.get_length()), 4.5, 16.0)

				_last_consult_cue_id = fallback_clip_id
				# Manual [K] consultation NEVER consumes story one_shot flags or emergency cooldowns.
				_stop_voice_audio_for_replacement()
				_active_cue_id = resolved_clip_id
				_active_priority = 5
				_active_remaining_sec = dur
				_active_from_consult = true
				_dequeue_delay_sec = 0.0

				_play_voice_stream_object(stream_to_play)

				var bus: EventBusScript = _event_bus()
				if bus != null:
					bus.advisor_message.emit(ADVISOR_ID, expr, text, resolved_clip_id, dur)

				if is_instance_valid(_ask_console_modal) and _ask_console_modal != null and _ask_console_modal.has_method(&"append_witt_message"):
					_ask_console_modal.call(&"append_witt_message", expr, text, resolved_clip_id, hint_tier)
				return

	# Legacy fallback only if WittGenerativeDialogue script failed to load
	var selection: Dictionary = _select_consult_cue()
	var cue_id: StringName = selection.get("cue_id", CUE_LANDMARK_TIP) as StringName
	var expr_override: StringName = selection.get("expression", &"") as StringName
	var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(cue_id)
	if spec == null:
		spec = get_cue_spec(CUE_LANDMARK_TIP)
	if spec == null:
		return

	_last_consult_cue_id = spec.cue_id
	# Manual [K] consultation NEVER consumes story one_shot flags or emergency cooldowns.
	_activate_cue(spec, false, true, expr_override, false)


func ask_witt_question(query_text: String, mode: StringName = &"free_text") -> Dictionary:
	_ensure_catalog()
	_ensure_campaign_catalog()
	_ensure_generative_subsystems()

	var clean_q: String = _sanitize_subtitle_text(query_text.strip_edges())
	var mode_str: String = String(mode).strip_edges().to_lower()
	var gen_dict: Dictionary = {}

	if is_instance_valid(_gen_dialogue) and _gen_dialogue != null:
		var raw_gen: Variant = null
		if (mode_str == "free_text" or mode_str == "") and not clean_q.is_empty() and _gen_dialogue.has_method(&"ask_free_text"):
			raw_gen = _gen_dialogue.call(&"ask_free_text", clean_q)
		elif _gen_dialogue.has_method(&"generate_response"):
			var target_mode: StringName = &"auto" if (mode_str == "free_text" or mode_str == "") else mode
			raw_gen = _gen_dialogue.call(&"generate_response", target_mode)
		if raw_gen is Dictionary:
			gen_dict = raw_gen as Dictionary

	var text: String = _sanitize_subtitle_text(SchemasScript.safe_str(gen_dict.get("text", ""), "").strip_edges())
	if text.is_empty():
		var fallback_spec: SchemasScript.AdvisorCueSpec = get_cue_spec(CUE_LANDMARK_TIP)
		text = _sanitize_subtitle_text(
			fallback_spec.line_text
			if fallback_spec != null
			else "Channel 103.5 is clear, Maya. Trace every circuit from source to ground one node at a time."
		)

	var expr: StringName = SchemasScript.safe_string_name(gen_dict.get("expression", EXPR_CALM), EXPR_CALM)
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr):
		expr = EXPR_CALM

	var stem_clip_id: StringName = SchemasScript.safe_string_name(
		gen_dict.get("stem_clip_id", &"witt_stem_encourage_01"),
		&"witt_stem_encourage_01"
	)
	var fallback_clip_id: StringName = SchemasScript.safe_string_name(
		gen_dict.get("fallback_clip_id", CUE_LANDMARK_TIP),
		CUE_LANDMARK_TIP
	)
	if not SchemasScript.ALL_WITT_CUE_IDS.has(fallback_clip_id):
		fallback_clip_id = _resolve_campaign_fallback_cue(stem_clip_id)

	var topic_id: StringName = SchemasScript.safe_string_name(gen_dict.get("topic_id", &"general"), &"general")
	var hint_tier: int = clampi(SchemasScript.safe_int(gen_dict.get("hint_tier", 0), 0), 0, 3)
	var raw_dur: float = SchemasScript.safe_float(gen_dict.get("duration_sec", 6.5), 6.5)
	var dur: float = clampf(raw_dur if is_finite(raw_dur) else 6.5, 4.0, 20.0)

	var camp_stream: AudioStream = get_campaign_voice_stream(stem_clip_id)
	var resolved_clip_id: StringName = stem_clip_id if camp_stream != null else fallback_clip_id
	var stream_to_play: AudioStream = (
		camp_stream
		if camp_stream != null
		else get_voice_stream(fallback_clip_id)
	)
	if camp_stream != null and is_finite(camp_stream.get_length()) and camp_stream.get_length() > 0.5:
		dur = clampf(maxf(dur, camp_stream.get_length()), 0.6, 25.0)

	_stop_voice_audio_for_replacement()
	_active_cue_id = resolved_clip_id
	_active_priority = 6
	_active_remaining_sec = dur
	_active_from_consult = true
	_dequeue_delay_sec = 0.0

	_play_voice_stream_object(stream_to_play)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_message.emit(ADVISOR_ID, expr, text, resolved_clip_id, dur)

	var result: Dictionary = {
		"ok": true,
		"mode": mode,
		"text": text,
		"expression": expr,
		"stem_clip_id": stem_clip_id,
		"fallback_clip_id": fallback_clip_id,
		"resolved_clip_id": resolved_clip_id,
		"clip_id": resolved_clip_id,
		"topic_id": topic_id,
		"hint_tier": hint_tier,
		"duration_sec": dur,
		"sector": get_current_sector_label(),
	}

	if is_instance_valid(_ask_console_modal) and _ask_console_modal != null and _ask_console_modal.has_method(&"record_qa_exchange"):
		_ask_console_modal.call(&"record_qa_exchange", clean_q, result)

	return result


func play_campaign_cue(
	clip_id: StringName,
	subtitle_override: String = "",
	expression_override: StringName = &"calm"
) -> bool:
	_ensure_catalog()
	_ensure_campaign_catalog()
	_ensure_generative_subsystems()

	if clip_id == &"":
		return false
	var cid_str: String = String(clip_id)
	if not _is_safe_clip_identifier(cid_str):
		return false

	var catalog_id: StringName = clip_id
	if not _campaign_catalog.has(catalog_id) and _CUTSCENE_CAMPAIGN_ALIASES.has(catalog_id):
		catalog_id = _CUTSCENE_CAMPAIGN_ALIASES[catalog_id] as StringName

	var candidate_ogg: String = "%s/%s.ogg" % [CAMPAIGN_AUDIO_DIR, String(catalog_id)]
	var known_campaign_cue: bool = (
		_campaign_catalog.has(catalog_id)
		or FileAccess.file_exists(candidate_ogg)
		or ResourceLoader.exists(candidate_ogg)
	)
	if not known_campaign_cue:
		return false

	var stream: AudioStream = get_campaign_voice_stream(clip_id)
	if stream == null:
		var fallback_cue: StringName = _resolve_campaign_fallback_cue(clip_id)
		stream = get_voice_stream(fallback_cue)

	var cat_var: Variant = _campaign_catalog.get(catalog_id, null)
	var cat_entry: Dictionary = (cat_var as Dictionary) if cat_var is Dictionary else {}

	var expr: StringName = EXPR_CALM
	if SchemasScript.ALL_WITT_EXPRESSIONS.has(expression_override):
		expr = expression_override
	else:
		var cat_expr: StringName = SchemasScript.safe_string_name(cat_entry.get("expression", EXPR_CALM), EXPR_CALM)
		if SchemasScript.ALL_WITT_EXPRESSIONS.has(cat_expr):
			expr = cat_expr

	var line_text: String = subtitle_override.strip_edges()
	if line_text.is_empty():
		line_text = SchemasScript.safe_str(cat_entry.get("line_text", cat_entry.get("text", "")), "").strip_edges()
	if line_text.is_empty() and is_instance_valid(_gen_dialogue) and _gen_dialogue != null and _gen_dialogue.has_method(&"generate_response"):
		var raw_ctx: Variant = _gen_dialogue.call(&"generate_response", &"contextual")
		if raw_ctx is Dictionary:
			line_text = SchemasScript.safe_str((raw_ctx as Dictionary).get("text", ""), "").strip_edges()
	if line_text.is_empty():
		line_text = "Channel 103.5 is live, Maya. Check your grounding and move cleanly."
	line_text = _sanitize_subtitle_text(line_text)

	var dur: float = 0.0
	if stream != null and is_finite(stream.get_length()) and stream.get_length() > 0.5:
		dur = clampf(stream.get_length(), 0.6, 60.0)
	else:
		var manifest_dur: float = SchemasScript.safe_float(cat_entry.get("duration_sec", -1.0), -1.0)
		if is_finite(manifest_dur) and manifest_dur > 0.5:
			dur = clampf(manifest_dur, 0.6, 60.0)
		else:
			dur = clampf(3.5 + float(line_text.length()) * 0.042, 4.5, 16.0)

	_stop_voice_audio_for_replacement()
	_active_cue_id = clip_id
	_active_priority = 7
	_active_remaining_sec = dur
	_active_from_consult = true
	_dequeue_delay_sec = 0.0

	_play_voice_stream_object(stream)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_message.emit(ADVISOR_ID, expr, line_text, clip_id, dur)

	if is_instance_valid(_ask_console_modal) and _ask_console_modal != null and _ask_console_modal.has_method(&"append_witt_message"):
		_ask_console_modal.call(&"append_witt_message", expr, line_text, clip_id, get_current_hint_tier())

	return true


func get_generative_dialogue() -> Node:
	_ensure_generative_subsystems()
	return _gen_dialogue


func get_ask_console_modal() -> CanvasLayer:
	_ensure_generative_subsystems()
	return _ask_console_modal


func open_ask_console() -> void:
	_ensure_generative_subsystems()
	if is_instance_valid(_ask_console_modal) and _ask_console_modal != null and _ask_console_modal.has_method(&"open_console"):
		_ask_console_modal.call(&"open_console")


func close_ask_console() -> void:
	if is_instance_valid(_ask_console_modal) and _ask_console_modal != null and _ask_console_modal.has_method(&"close_console"):
		_ask_console_modal.call(&"close_console")


func toggle_ask_console() -> void:
	if is_ask_console_open():
		close_ask_console()
	else:
		open_ask_console()


func is_ask_console_open() -> bool:
	if not is_instance_valid(_ask_console_modal) or _ask_console_modal == null:
		return false
	if _ask_console_modal.has_method(&"is_open"):
		return SchemasScript.safe_bool(_ask_console_modal.call(&"is_open"), false)
	return _ask_console_modal.visible


func get_current_hint_tier() -> int:
	_ensure_generative_subsystems()
	if is_instance_valid(_gen_dialogue) and _gen_dialogue != null and _gen_dialogue.has_method(&"get_current_hint_tier"):
		var raw_tier: Variant = _gen_dialogue.call(&"get_current_hint_tier")
		return clampi(SchemasScript.safe_int(raw_tier, 0), 0, 3)
	return 0


func get_telemetry_snapshot() -> Dictionary:
	_ensure_generative_subsystems()
	if is_instance_valid(_gen_dialogue) and _gen_dialogue != null:
		var snap_var: Variant = null
		if is_inside_tree() and _gen_dialogue.has_method(&"poll_telemetry_now"):
			snap_var = _gen_dialogue.call(&"poll_telemetry_now")
		elif _gen_dialogue.has_method(&"get_telemetry_snapshot"):
			snap_var = _gen_dialogue.call(&"get_telemetry_snapshot")
		if snap_var is Dictionary:
			return (snap_var as Dictionary).duplicate(false)
	var gs: GameStateScript = _game_state()
	return {
		"hp": gs.hp if (gs != null and is_finite(gs.hp)) else 100.0,
		"max_hp": gs.max_hp if (gs != null and is_finite(gs.max_hp)) else 100.0,
		"armor": gs.armor if (gs != null and is_finite(gs.armor)) else 50.0,
		"cyber_ram": gs.cyber_ram if (gs != null and is_finite(gs.cyber_ram)) else 8.0,
		"heat_stars": gs.heat_stars if gs != null else 0,
		"hint_tier": 0,
		"sector_label": "BHEE · ECE LABS",
	}


func get_current_sector_label() -> String:
	var snap: Dictionary = get_telemetry_snapshot()
	var sec_str: String = _sanitize_subtitle_text(SchemasScript.safe_str(snap.get("sector_label", ""), "").strip_edges())
	if not sec_str.is_empty():
		return sec_str
	return "BHEE · ECE LABS"


func get_all_campaign_clip_ids() -> Array[StringName]:
	_ensure_campaign_catalog()
	var out: Array[StringName] = []
	for cid: StringName in CANONICAL_CAMPAIGN_CLIP_IDS:
		if _campaign_catalog.has(cid) and not out.has(cid):
			out.append(cid)
	var extra_ids: Array[String] = []
	for key_var: Variant in _campaign_catalog.keys():
		var ksn: StringName = SchemasScript.safe_string_name(key_var, &"")
		if ksn != &"" and not out.has(ksn):
			extra_ids.append(String(ksn))
	extra_ids.sort()
	for s: String in extra_ids:
		out.append(StringName(s))
	return out


func get_campaign_voice_stream(clip_id: StringName) -> AudioStream:
	if clip_id == &"":
		return null
	var cid_str: String = String(clip_id)
	if not _is_safe_clip_identifier(cid_str):
		return null

	_ensure_campaign_catalog()

	var lookup_id: StringName = clip_id
	if not _campaign_catalog.has(lookup_id) and _CUTSCENE_CAMPAIGN_ALIASES.has(lookup_id):
		lookup_id = _CUTSCENE_CAMPAIGN_ALIASES[lookup_id] as StringName

	if _campaign_voice_cache.has(lookup_id):
		var cached: Variant = _campaign_voice_cache[lookup_id]
		if cached is AudioStream:
			return cached as AudioStream

	var path: String = "%s/%s.ogg" % [CAMPAIGN_AUDIO_DIR, String(lookup_id)]
	if _campaign_catalog.has(lookup_id):
		var entry: Dictionary = _campaign_catalog[lookup_id] as Dictionary
		var cand_path: String = SchemasScript.safe_str(entry.get("audio_path", ""), "").strip_edges()
		if _is_safe_asset_path(cand_path, CAMPAIGN_AUDIO_DIR + "/", ".ogg"):
			path = cand_path
	if not _is_safe_asset_path(path, CAMPAIGN_AUDIO_DIR + "/", ".ogg"):
		return null

	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is AudioStream:
			stream = res as AudioStream

	if stream == null and FileAccess.file_exists(path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var ogg_stream: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_buffer(bytes)
			if ogg_stream != null and is_finite(ogg_stream.get_length()) and ogg_stream.get_length() > 0.05:
				stream = ogg_stream

	if stream != null:
		_campaign_voice_cache[lookup_id] = stream
		if lookup_id != clip_id:
			_campaign_voice_cache[clip_id] = stream
		return stream
	return null


func deliver_in_person_advice(context: Dictionary = {}) -> Dictionary:
	_ensure_catalog()
	var selected: Dictionary = _select_in_person_advice_entry(context)
	_in_person_advice_index += 1

	var clip_id: StringName = SchemasScript.safe_string_name(
		selected.get("clip_id", CUE_LANDMARK_TIP),
		CUE_LANDMARK_TIP
	)
	if not SchemasScript.ALL_WITT_CUE_IDS.has(clip_id):
		clip_id = CUE_LANDMARK_TIP

	var expr: StringName = SchemasScript.safe_string_name(
		selected.get("expression", EXPR_CALM),
		EXPR_CALM
	)
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr):
		expr = get_expression_for_cue(clip_id)
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr):
		expr = EXPR_CALM

	var base_text: String = SchemasScript.safe_str(selected.get("text", ""), "").strip_edges()
	var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(clip_id)
	if base_text.is_empty():
		base_text = spec.line_text if spec != null else "Stay sharp out there, Maya."

	var care_granted: bool = SchemasScript.safe_bool(context.get("care_package_granted", false), false)
	var cd_remaining_sec: int = maxi(0, SchemasScript.safe_int(context.get("cooldown_remaining_sec", 0), 0))
	var show_cd_hint: bool = SchemasScript.safe_bool(context.get("show_cooldown_hint", true), true)

	var line_text: String = base_text
	if care_granted:
		line_text = IN_PERSON_CARE_PREFIX + base_text
	elif cd_remaining_sec > 0 and show_cd_hint:
		line_text = "%s (Resupply ready in %ds.)" % [base_text, cd_remaining_sec]
	line_text = _sanitize_subtitle_text(line_text)

	var dur: float = spec.duration_sec if spec != null else 8.0
	dur = clampf(dur, 5.0, 16.0)
	if context.has("duration_override"):
		var override_dur: float = SchemasScript.safe_float(context.get("duration_override", -1.0), -1.0)
		if override_dur > 0.0:
			dur = clampf(override_dur, 0.5, 60.0)

	# Guarantee at most 1 active Voice_Advisor stream and NEVER mutate story one_shots or cooldowns.
	_stop_voice_audio_for_replacement()
	_active_cue_id = clip_id
	_active_priority = spec.priority if spec != null else 5
	_active_remaining_sec = dur
	_active_from_consult = true
	_dequeue_delay_sec = 0.0

	_play_voice_for_clip(clip_id)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_message.emit(ADVISOR_ID, expr, line_text, clip_id, dur)

	if is_instance_valid(_ask_console_modal) and _ask_console_modal != null and _ask_console_modal.has_method(&"append_witt_message"):
		_ask_console_modal.call(&"append_witt_message", expr, line_text, clip_id, get_current_hint_tier())

	return {
		"ok": true,
		"clip_id": clip_id,
		"expression": expr,
		"text": line_text,
		"duration_sec": dur,
	}


func dismiss_current_cue() -> void:
	if _active_cue_id == &"":
		_stop_voice_audio()
		return
	_stop_voice_audio()
	_active_cue_id = &""
	_active_priority = -1
	_active_remaining_sec = 0.0
	_active_from_consult = false
	if not _cue_queue.is_empty():
		_dequeue_delay_sec = DEQUEUE_DELAY_AFTER_DISMISS_SEC
	else:
		_dequeue_delay_sec = 0.0
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_dismissed.emit()


func dismiss_current() -> void:
	dismiss_current_cue()


func reset_cooldowns() -> void:
	_cooldown_remaining.clear()
	_freeroam_dedup_remaining_sec = 0.0


func reset_session_state() -> void:
	var was_active: bool = (_active_cue_id != &"")
	close_ask_console()
	_stop_voice_audio()
	_active_cue_id = &""
	_active_priority = -1
	_active_remaining_sec = 0.0
	_active_from_consult = false
	_cue_queue.clear()
	_cooldown_remaining.clear()
	_local_one_shots_seen.clear()
	_freeroam_dedup_remaining_sec = 0.0
	_dequeue_delay_sec = 0.0
	_consult_rotation_index = 0
	_last_consult_cue_id = &""
	_in_person_advice_index = 0

	if is_instance_valid(_gen_dialogue) and _gen_dialogue != null and _gen_dialogue.has_method(&"reset_session"):
		_gen_dialogue.call(&"reset_session", false)

	var gs: GameStateScript = _game_state()
	_was_freeroam = (gs != null and gs.is_freeroam)
	if gs != null:
		gs.advisor_cues_seen.clear()

	if was_active:
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.advisor_dismissed.emit()


# ==============================================================================
# Public Media, Catalog & Inspection API (Wave 1 + M3D + Squad 5D)
# ==============================================================================

func get_portrait_texture(expression: StringName) -> Texture2D:
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expression):
		return null
	if _portrait_cache.has(expression):
		var cached: Variant = _portrait_cache[expression]
		if cached is Texture2D:
			return cached as Texture2D
	var path: String = get_portrait_path(expression)
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path)
	if loaded is Texture2D:
		_portrait_cache[expression] = loaded
		return loaded as Texture2D
	return null


func get_voice_stream(clip_id: StringName) -> AudioStream:
	_ensure_catalog()
	if clip_id == &"":
		return null
	if SchemasScript.ALL_WITT_CUE_IDS.has(clip_id) or _cue_catalog.has(clip_id):
		if _voice_cache.has(clip_id):
			var cached: Variant = _voice_cache[clip_id]
			if cached is AudioStream:
				return cached as AudioStream
		var path: String = get_audio_path(clip_id)
		if path.is_empty() or _has_double_witt_prefix(path) or not ResourceLoader.exists(path):
			return null
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is AudioStream:
			_voice_cache[clip_id] = loaded
			return loaded as AudioStream
		return null

	_ensure_campaign_catalog()
	if _campaign_catalog.has(clip_id):
		return get_campaign_voice_stream(clip_id)
	return null


func get_all_expression_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SchemasScript.ALL_WITT_EXPRESSIONS)
	return out


func get_all_clip_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SchemasScript.ALL_WITT_CUE_IDS)
	return out


func get_expression_for_cue(cue_id: StringName) -> StringName:
	_ensure_catalog()
	if _cue_catalog.has(cue_id):
		var spec: SchemasScript.AdvisorCueSpec = _cue_catalog[cue_id] as SchemasScript.AdvisorCueSpec
		if spec != null and SchemasScript.ALL_WITT_EXPRESSIONS.has(spec.expression):
			return spec.expression
	return CUE_EXPRESSION_MAP.get(cue_id, EXPR_CALM) as StringName


func get_portrait_path(expression: StringName) -> String:
	_ensure_catalog()
	if _portrait_paths.has(expression):
		var manifest_path: String = _portrait_paths[expression] as String
		if _is_safe_asset_path(manifest_path, PORTRAIT_DIR + "/", ".jpg"):
			return manifest_path
	return SchemasScript.get_witt_portrait_path(expression)


func get_audio_path(clip_id: StringName) -> String:
	_ensure_catalog()
	if clip_id == &"":
		return ""
	if _cue_audio_paths.has(clip_id):
		var manifest_path: String = _cue_audio_paths[clip_id] as String
		if _is_safe_asset_path(manifest_path, AUDIO_DIR + "/", ".ogg"):
			return manifest_path
	return SchemasScript.get_witt_audio_path(clip_id)


func get_cue_spec(cue_id: StringName) -> SchemasScript.AdvisorCueSpec:
	_ensure_catalog()
	if _cue_catalog.has(cue_id):
		return _cue_catalog[cue_id] as SchemasScript.AdvisorCueSpec
	return null


func is_cue_active() -> bool:
	return _active_cue_id != &""


func is_speaking() -> bool:
	return is_cue_active()


func get_active_cue_id() -> StringName:
	return _active_cue_id


func get_queued_cue_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_cue_queue)
	return out


func get_queue_size() -> int:
	return _cue_queue.size()


func is_manifest_loaded() -> bool:
	_ensure_catalog()
	return _manifest_loaded


func is_campaign_manifest_loaded() -> bool:
	_ensure_campaign_catalog()
	return _campaign_manifest_loaded


func get_cue_cooldown_remaining(cue_id: StringName) -> float:
	if cue_id == &"" or not _cooldown_remaining.has(cue_id):
		return 0.0
	var cd_val: float = SchemasScript.safe_float(_cooldown_remaining[cue_id], 0.0)
	return maxf(0.0, cd_val) if is_finite(cd_val) else 0.0


func get_display_name() -> String:
	_ensure_catalog()
	return _display_name


func get_channel_label() -> String:
	_ensure_catalog()
	return _channel_label


func validate_media_assets() -> Dictionary:
	_ensure_catalog()
	var missing_portraits: Array[StringName] = []
	var missing_clips: Array[StringName] = []
	var double_prefix_paths: Array[String] = []
	var distinct_textures: Array[Texture2D] = []
	var portraits_loaded: int = 0
	var clips_loaded: int = 0

	for expr_id: StringName in SchemasScript.ALL_WITT_EXPRESSIONS:
		var p_path: String = get_portrait_path(expr_id)
		if _has_double_witt_prefix(p_path):
			double_prefix_paths.append(p_path)
		var tex: Texture2D = get_portrait_texture(expr_id)
		if tex != null:
			portraits_loaded += 1
			if not distinct_textures.has(tex):
				distinct_textures.append(tex)
		else:
			missing_portraits.append(expr_id)

	for clip_id: StringName in SchemasScript.ALL_WITT_CUE_IDS:
		var a_path: String = get_audio_path(clip_id)
		if _has_double_witt_prefix(a_path):
			double_prefix_paths.append(a_path)
		var stream: AudioStream = get_voice_stream(clip_id)
		if stream != null:
			clips_loaded += 1
		else:
			missing_clips.append(clip_id)

	var story_one_shots_valid: bool = true
	for story_id: StringName in STORY_ONE_SHOT_CUES:
		var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(story_id)
		if spec == null or not spec.one_shot:
			story_one_shots_valid = false
			break
	for repeat_id: StringName in REPEATABLE_CUES:
		var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(repeat_id)
		if spec == null or spec.one_shot:
			story_one_shots_valid = false
			break

	var all_ok: bool = (
		_manifest_loaded
		and portraits_loaded == SchemasScript.ALL_WITT_EXPRESSIONS.size()
		and distinct_textures.size() == SchemasScript.ALL_WITT_EXPRESSIONS.size()
		and clips_loaded == SchemasScript.ALL_WITT_CUE_IDS.size()
		and double_prefix_paths.is_empty()
		and story_one_shots_valid
	)

	return {
		"ok": all_ok,
		"manifest_loaded": _manifest_loaded,
		"portraits_loaded": portraits_loaded,
		"portraits_expected": SchemasScript.ALL_WITT_EXPRESSIONS.size(),
		"distinct_portraits": distinct_textures.size(),
		"voice_clips_loaded": clips_loaded,
		"voice_clips_expected": SchemasScript.ALL_WITT_CUE_IDS.size(),
		"missing_portraits": missing_portraits,
		"missing_clips": missing_clips,
		"double_prefix_paths": double_prefix_paths,
		"story_one_shots_valid": story_one_shots_valid,
	}


func validate_campaign_media_assets() -> Dictionary:
	_ensure_campaign_catalog()
	var all_ids: Array[StringName] = get_all_campaign_clip_ids()
	var missing_clips: Array[StringName] = []
	var loaded_count: int = 0
	for cid: StringName in all_ids:
		var st: AudioStream = get_campaign_voice_stream(cid)
		if st != null and is_finite(st.get_length()) and st.get_length() > 0.5:
			loaded_count += 1
		else:
			missing_clips.append(cid)
	return {
		"ok": _campaign_manifest_loaded and missing_clips.is_empty() and loaded_count >= CANONICAL_CAMPAIGN_CLIP_IDS.size(),
		"campaign_manifest_loaded": _campaign_manifest_loaded,
		"clips_loaded": loaded_count,
		"clips_expected": all_ids.size(),
		"missing_clips": missing_clips,
	}


# ==============================================================================
# Internal Cue Activation, Queueing, Cooldowns & Audio Routing
# ==============================================================================

func _has_seen_one_shot(cue_id: StringName) -> bool:
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.has_seen_advisor_cue(cue_id)
	return SchemasScript.safe_bool(_local_one_shots_seen.get(cue_id, false), false)


func _mark_cue_seen(cue_id: StringName) -> void:
	if cue_id == &"":
		return
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.mark_advisor_cue_seen(cue_id)
		return
	_local_one_shots_seen[cue_id] = true


func _tick_cooldowns(delta: float) -> void:
	if _cooldown_remaining.is_empty():
		return
	var expired: Array[StringName] = []
	for key_var: Variant in _cooldown_remaining.keys():
		var cid: StringName = SchemasScript.safe_string_name(key_var, &"")
		if cid == &"":
			continue
		var cur_cd: float = SchemasScript.safe_float(_cooldown_remaining[key_var], 0.0)
		var remaining: float = (cur_cd if is_finite(cur_cd) else 0.0) - delta
		if remaining <= 0.0:
			expired.append(cid)
		else:
			_cooldown_remaining[cid] = remaining
	for cid: StringName in expired:
		_cooldown_remaining.erase(cid)


func _remove_from_queue(cue_id: StringName) -> void:
	var idx: int = _cue_queue.find(cue_id)
	while idx != -1:
		_cue_queue.remove_at(idx)
		idx = _cue_queue.find(cue_id)


func _enqueue_cue(cue_id: StringName, priority: int) -> void:
	if _cue_queue.has(cue_id):
		return
	var insert_idx: int = _cue_queue.size()
	for i: int in range(_cue_queue.size()):
		var existing_spec: SchemasScript.AdvisorCueSpec = get_cue_spec(_cue_queue[i])
		var existing_prio: int = existing_spec.priority if existing_spec != null else 0
		if priority > existing_prio:
			insert_idx = i
			break
	_cue_queue.insert(insert_idx, cue_id)
	while _cue_queue.size() > MAX_QUEUE_SIZE:
		_cue_queue.pop_back()


func _dequeue_next_valid() -> bool:
	while not _cue_queue.is_empty():
		var next_id: StringName = _cue_queue.pop_front()
		var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(next_id)
		if spec == null:
			continue
		if spec.one_shot and _has_seen_one_shot(next_id):
			continue
		if get_cue_cooldown_remaining(next_id) > 0.0:
			continue
		_activate_cue(spec, true, false, &"", true)
		return true
	return false


func _finish_active_cue_on_timer() -> void:
	_stop_voice_audio()
	_active_cue_id = &""
	_active_priority = -1
	_active_remaining_sec = 0.0
	_active_from_consult = false
	if _dequeue_next_valid():
		return
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_dismissed.emit()


func _trigger_organic_cue(cue_id: StringName) -> bool:
	_ensure_catalog()
	if cue_id == &"":
		return false
	var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(cue_id)
	if spec == null:
		return false
	if spec.one_shot and _has_seen_one_shot(cue_id):
		return false
	if get_cue_cooldown_remaining(cue_id) > 0.0:
		return false
	if _active_cue_id == cue_id and not _active_from_consult:
		return false
	_remove_from_queue(cue_id)
	_activate_cue(spec, true, false, &"", true)
	return true


func _activate_cue(
	spec: SchemasScript.AdvisorCueSpec,
	mark_seen: bool,
	from_consult: bool,
	expression_override: StringName = &"",
	apply_cooldown: bool = true
) -> void:
	# Always stop previous voice first so at most 1 AudioStreamPlayer is ever playing.
	_stop_voice_audio_for_replacement()

	var resolved_expr: StringName = spec.expression
	if expression_override != &"" and SchemasScript.ALL_WITT_EXPRESSIONS.has(expression_override):
		resolved_expr = expression_override
	elif not SchemasScript.ALL_WITT_EXPRESSIONS.has(resolved_expr):
		resolved_expr = EXPR_CALM

	var resolved_duration: float = clampf(spec.duration_sec, 0.5, 60.0)
	var resolved_clip: StringName = spec.audio_clip_id if spec.audio_clip_id != &"" else spec.cue_id
	var clean_line: String = _sanitize_subtitle_text(spec.line_text)

	_active_cue_id = spec.cue_id
	_active_priority = spec.priority
	_active_remaining_sec = resolved_duration
	_active_from_consult = from_consult
	_dequeue_delay_sec = 0.0

	if apply_cooldown and spec.cooldown_sec > 0.0:
		_cooldown_remaining[spec.cue_id] = spec.cooldown_sec

	if mark_seen:
		_mark_cue_seen(spec.cue_id)

	_play_voice_for_clip(resolved_clip)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_message.emit(
			ADVISOR_ID,
			resolved_expr,
			clean_line,
			resolved_clip,
			resolved_duration
		)


func _ensure_fallback_voice_player() -> AudioStreamPlayer:
	if is_instance_valid(_voice_player) and _voice_player != null:
		return _voice_player
	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = FALLBACK_VOICE_PLAYER_NAME
	_voice_player.autoplay = false
	var bus_idx: int = AudioServer.get_bus_index(VOICE_ADVISOR_BUS)
	_voice_player.bus = VOICE_ADVISOR_BUS if bus_idx != -1 else &"Master"
	add_child(_voice_player)
	return _voice_player


func _stop_voice_audio_for_replacement() -> void:
	if is_instance_valid(_voice_player) and _voice_player != null and _voice_player.playing:
		_voice_player.stop()
	if _audio_delegated_to_synth:
		var synth: Node = _audio_synthesizer()
		if synth != null and synth.has_method(&"stop_advisor_voice"):
			synth.call(&"stop_advisor_voice")
		_audio_delegated_to_synth = false


func _stop_voice_audio() -> void:
	if is_instance_valid(_voice_player) and _voice_player != null:
		if _voice_player.playing:
			_voice_player.stop()
		_voice_player.stream = null
	var synth: Node = _audio_synthesizer()
	if _audio_delegated_to_synth:
		if synth != null and synth.has_method(&"stop_advisor_voice"):
			synth.call(&"stop_advisor_voice")
		_audio_delegated_to_synth = false
	if _fallback_ducked_music:
		if synth != null and synth.has_method(&"unduck_music"):
			synth.call(&"unduck_music", MUSIC_UNDUCK_FADE_SEC)
		_fallback_ducked_music = false


func _play_voice_stream_object(stream: AudioStream) -> void:
	if not is_inside_tree():
		return
	if stream == null:
		_stop_voice_audio()
		return

	var synth: Node = _audio_synthesizer()
	if synth != null and synth.has_method(&"play_advisor_voice"):
		# Strictly 1 argument (stream) for zero-mismatch compatibility across Wave 1 & M3B signatures.
		var handled: Variant = synth.call(&"play_advisor_voice", stream)
		if handled is bool and handled:
			if is_instance_valid(_voice_player) and _voice_player != null and _voice_player.playing:
				_voice_player.stop()
			if _fallback_ducked_music and synth.has_method(&"unduck_music"):
				synth.call(&"unduck_music", MUSIC_UNDUCK_FADE_SEC)
			_audio_delegated_to_synth = true
			_fallback_ducked_music = false
			return

	var player: AudioStreamPlayer = _ensure_fallback_voice_player()
	var bus_idx: int = AudioServer.get_bus_index(VOICE_ADVISOR_BUS)
	player.bus = VOICE_ADVISOR_BUS if bus_idx != -1 else &"Master"
	player.stop()
	player.stream = stream
	player.play()
	_audio_delegated_to_synth = false

	if synth != null and synth.has_method(&"duck_music"):
		synth.call(&"duck_music", MUSIC_DUCK_DB, MUSIC_DUCK_FADE_SEC)
		_fallback_ducked_music = true


func _play_voice_for_clip(clip_id: StringName) -> void:
	if not is_inside_tree():
		return
	var stream: AudioStream = get_voice_stream(clip_id)
	_play_voice_stream_object(stream)


# ==============================================================================
# Contextual [K] Consult Selection (Legacy Fallback)
# ==============================================================================

func _mission_id_to_cue(mission_id: StringName) -> StringName:
	match mission_id:
		SchemasScript.MISSION_M01:
			return CUE_M01_WAKEUP
		SchemasScript.MISSION_M02:
			return CUE_M02_SPIRE
		SchemasScript.MISSION_M03:
			return CUE_M03_WALC_STEALTH
		SchemasScript.MISSION_M04:
			return CUE_M04_FOUNTAIN_PETE
		SchemasScript.MISSION_M05:
			return CUE_M05_LAWSON_SIEGE
		SchemasScript.MISSION_M06:
			return CUE_M06_FINAL_CHOICE
	return &""


func _select_consult_cue() -> Dictionary:
	var gs: GameStateScript = _game_state()
	if gs != null:
		# 1. Survival urgency: low HP
		if is_finite(gs.hp) and is_finite(gs.max_hp) and gs.max_hp > 0.0 and gs.hp > 0.0:
			if (gs.hp / gs.max_hp) < LOW_HP_RATIO_THRESHOLD and _last_consult_cue_id != CUE_LOW_HP:
				return {"cue_id": CUE_LOW_HP, "expression": EXPR_CONCERNED}

		# 2. High Heat danger (4★+)
		if gs.heat_stars >= HIGH_HEAT_STAR_THRESHOLD and _last_consult_cue_id != CUE_HEAT_HIGH:
			return {"cue_id": CUE_HEAT_HIGH, "expression": EXPR_CONCERNED}

		# 3. Active campaign mission briefing
		if not gs.is_freeroam and gs.current_mission_id != &"":
			var mission_cue: StringName = _mission_id_to_cue(gs.current_mission_id)
			if mission_cue != &"" and _last_consult_cue_id != mission_cue:
				return {"cue_id": mission_cue, "expression": get_expression_for_cue(mission_cue)}

		# 4. Free-Roam / post-ending rotation
		if gs.is_freeroam or gs.ending_choice != &"":
			var fr_entry: Dictionary = _FREEROAM_CONSULT_ROTATION[_consult_rotation_index % _FREEROAM_CONSULT_ROTATION.size()]
			_consult_rotation_index += 1
			return fr_entry

		# 5. Landmark proximity hint (first consult near key landmark)
		if gs.player_position.is_finite() and _consult_rotation_index == 0:
			var pos: Vector3 = gs.player_position
			if pos.distance_to(SchemasScript.POS_WALC) <= LANDMARK_PROXIMITY_RADIUS_M and _last_consult_cue_id != CUE_M03_WALC_STEALTH:
				_consult_rotation_index += 1
				return {"cue_id": CUE_M03_WALC_STEALTH, "expression": EXPR_PROFILE_LEFT}
			if pos.distance_to(SchemasScript.POS_LAWSON_CS) <= LANDMARK_PROXIMITY_RADIUS_M and _last_consult_cue_id != CUE_M05_LAWSON_SIEGE:
				_consult_rotation_index += 1
				return {"cue_id": CUE_M05_LAWSON_SIEGE, "expression": EXPR_PROFILE_RIGHT}
			if pos.distance_to(SchemasScript.POS_ENGINEERING_FOUNTAIN) <= LANDMARK_PROXIMITY_RADIUS_M and _last_consult_cue_id != CUE_M04_FOUNTAIN_PETE:
				_consult_rotation_index += 1
				return {"cue_id": CUE_M04_FOUNTAIN_PETE, "expression": EXPR_CONCERNED}

	# 6. General contextual rotation across all 6 canonical expressions
	var entry: Dictionary = _GENERAL_CONSULT_ROTATION[_consult_rotation_index % _GENERAL_CONSULT_ROTATION.size()]
	_consult_rotation_index += 1
	return entry


func _resolve_active_mission_id(gs: GameStateScript) -> StringName:
	if gs != null:
		if gs.is_freeroam:
			return &""
		if gs.current_mission_id != &"":
			return gs.current_mission_id
	if is_inside_tree():
		var mm: Node = get_node_or_null("/root/MissionManager")
		if mm != null:
			if mm.has_method(&"get_active_mission_id"):
				var raw_active: Variant = mm.call(&"get_active_mission_id")
				if raw_active is StringName and (raw_active as StringName) != &"":
					return raw_active as StringName
			elif mm.has_method(&"get_current_mission_id"):
				var raw_cur: Variant = mm.call(&"get_current_mission_id")
				if raw_cur is StringName and (raw_cur as StringName) != &"":
					return raw_cur as StringName
	return &""


func _select_in_person_advice_entry(context: Dictionary) -> Dictionary:
	var gs: GameStateScript = _game_state()
	var hub_loc: StringName = SchemasScript.safe_string_name(
		context.get("hub_location", &"bhee_courtyard"),
		&"bhee_courtyard"
	)

	if gs != null:
		# 1. Urgent Low HP (< 45%)
		if is_finite(gs.hp) and is_finite(gs.max_hp) and gs.max_hp > 0.0 and gs.hp > 0.0:
			if (gs.hp / gs.max_hp) < IN_PERSON_LOW_HP_RATIO_THRESHOLD:
				return _IN_PERSON_LOW_HP_POOL[_in_person_advice_index % _IN_PERSON_LOW_HP_POOL.size()]

		# 2. High Heat (>= 3 stars)
		if gs.heat_stars >= IN_PERSON_HIGH_HEAT_STAR_THRESHOLD:
			return _IN_PERSON_HIGH_HEAT_POOL[_in_person_advice_index % _IN_PERSON_HIGH_HEAT_POOL.size()]

	# 3. Active campaign mission M01-M06 tactical pool
	var active_mission: StringName = _resolve_active_mission_id(gs)
	if active_mission != &"" and _IN_PERSON_MISSION_POOLS.has(active_mission):
		var mission_pool: Array = _IN_PERSON_MISSION_POOLS[active_mission] as Array
		if not mission_pool.is_empty():
			return mission_pool[_in_person_advice_index % mission_pool.size()] as Dictionary

	# 4. Underground Junction 4B hub or Free-Roam encouraging rotation
	if hub_loc == &"junction_4b":
		return _IN_PERSON_TUNNEL_POOL[_in_person_advice_index % _IN_PERSON_TUNNEL_POOL.size()]

	return _IN_PERSON_FREEROAM_POOL[_in_person_advice_index % _IN_PERSON_FREEROAM_POOL.size()]


# ==============================================================================
# EventBus Signal Handlers & Free-Roam Edge Detection
# ==============================================================================

func _poll_freeroam_transition() -> void:
	var gs: GameStateScript = _game_state()
	if gs == null:
		return
	if gs.is_freeroam and not _was_freeroam:
		_was_freeroam = true
		if _freeroam_dedup_remaining_sec <= 0.0:
			if _trigger_organic_cue(CUE_FREEROAM_WELCOME):
				_freeroam_dedup_remaining_sec = FREEROAM_DEDUP_SEC
	elif not gs.is_freeroam:
		_was_freeroam = false


func _on_mission_started(mission_id: StringName, _title: String, objective_text: String) -> void:
	if is_instance_valid(_gen_dialogue) and _gen_dialogue != null and _gen_dialogue.has_method(&"notify_objective_advanced"):
		_gen_dialogue.call(&"notify_objective_advanced")
	match mission_id:
		SchemasScript.MISSION_M01:
			trigger_cue(CUE_M01_WAKEUP, false)
		SchemasScript.MISSION_M02:
			trigger_cue(CUE_M02_SPIRE, false)
		SchemasScript.MISSION_M03:
			trigger_cue(CUE_M03_WALC_STEALTH, false)
		SchemasScript.MISSION_M04, SchemasScript.MISSION_M05, SchemasScript.MISSION_M06:
			_on_mission_objective_updated(mission_id, 0, objective_text, Vector3.ZERO)


func _on_mission_completed(mission_id: StringName, _reward_credits: int) -> void:
	match mission_id:
		SchemasScript.MISSION_M01:
			trigger_cue(CUE_M01_COMPLETE, false)
		SchemasScript.MISSION_M03:
			trigger_cue(CUE_M03_VANCE_REVEAL, false)


func _on_mission_objective_updated(
	mission_id: StringName,
	step_index: int,
	objective_text: String,
	_waypoint: Vector3
) -> void:
	if is_instance_valid(_gen_dialogue) and _gen_dialogue != null and _gen_dialogue.has_method(&"notify_objective_advanced"):
		_gen_dialogue.call(&"notify_objective_advanced")
	var lower: String = objective_text.to_lower()
	match mission_id:
		SchemasScript.MISSION_M03:
			if (
				step_index >= 3
				or lower.contains("vance")
				or lower.contains("override")
				or lower.contains("exfiltrate")
				or lower.contains("reveal")
				or lower.contains("junction 4b")
			):
				trigger_cue(CUE_M03_VANCE_REVEAL, false)
		SchemasScript.MISSION_M04:
			if (
				step_index >= 2
				or lower.contains("pete")
				or lower.contains("school_spirit")
				or lower.contains("school spirit")
				or lower.contains("valve")
				or lower.contains("geyser")
				or lower.contains("brittle")
				or lower.contains("flash-freeze")
			):
				trigger_cue(CUE_M04_FOUNTAIN_PETE, false)
		SchemasScript.MISSION_M05:
			if (
				step_index >= 2
				or lower.contains("board_the_special")
				or lower.contains("locomotive")
				or lower.contains("board")
				or lower.contains("special")
				or lower.contains("train")
			):
				trigger_cue(CUE_M05_LAWSON_SIEGE, false)
		SchemasScript.MISSION_M06:
			if (
				step_index >= 3
				or lower.contains("final_submission")
				or lower.contains("final submission")
				or lower.contains("final")
				or lower.contains("choice")
				or lower.contains("anvil")
				or lower.contains("shunt")
				or lower.contains("dongle")
				or lower.contains("ending")
			):
				trigger_cue(CUE_M06_FINAL_CHOICE, false)


func _on_heat_level_changed(stars: int, heat_score: float) -> void:
	if not is_finite(heat_score) or heat_score < 0.0:
		return
	if stars >= HIGH_HEAT_STAR_THRESHOLD:
		_trigger_organic_cue(CUE_HEAT_HIGH)


func _on_player_health_changed(current: float, maximum: float, _armor: float) -> void:
	if not is_finite(current) or not is_finite(maximum) or maximum <= 0.0:
		return
	if current > 0.0 and (current / maximum) < LOW_HP_RATIO_THRESHOLD:
		_trigger_organic_cue(CUE_LOW_HP)


func _on_aurelius_broadcast(
	speaker: String,
	line_text: String,
	_priority: int,
	_duration_sec: float
) -> void:
	if is_instance_valid(_gen_dialogue) and _gen_dialogue != null and _gen_dialogue.has_method(&"record_aurelius_broadcast"):
		_gen_dialogue.call(&"record_aurelius_broadcast", speaker, line_text)
	var combined: String = (speaker + " " + line_text).to_lower()
	if (
		combined.contains("vo_pa_aur_12")
		or combined.contains("groundskeeping")
		or combined.contains("bluegrass")
		or combined.contains("grass")
		or combined.contains("lawn")
		or combined.contains("turf")
		or combined.contains("grounds")
	):
		_trigger_organic_cue(CUE_GRASS_VIOLATION)
		return
	if combined.contains("vo_pa_aur_17") or combined.contains("vance_override"):
		trigger_cue(CUE_M03_VANCE_REVEAL, false)


func _on_ending_triggered(ending_id: StringName) -> void:
	if ending_id == &"":
		return
	if _trigger_organic_cue(CUE_FREEROAM_WELCOME):
		_freeroam_dedup_remaining_sec = FREEROAM_DEDUP_SEC
