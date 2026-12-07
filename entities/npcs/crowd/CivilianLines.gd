extends RefCounted
## Local fallback bark lines for student civilians (used only when AudioDirector.bark() returns "" — i.e. the
## Audio team has no pool for the id yet). Original lines, Purdue flavoured. Pool ids match the AudioDirector ids.
## Usage: const CivilianLines := preload("res://entities/npcs/crowd/CivilianLines.gd")
##        var text: String = CivilianLines.pick(&"civ_flee", rng)

const POOLS: Dictionary = {
	&"civ_flee": [
		"Robots on the Mall! Run, it's not a fire drill!",
		"Nope. Nope. I'm transferring to IU. Kidding! Mostly!",
		"It's chasing me like a 7:30 a.m. CHM 115 lecture!",
		"Somebody tell Starship the delivery bots went feral!",
		"Get to the WALC! Nobody can find anybody in there!",
		"I did NOT pay out-of-state tuition for this!",
		"That thing just vaporized a Bird scooter! RUN!",
		"Scatter like it's the end of a Lawson exam!",
		"Out of the way! I run faster than the CityBus!",
		"Not my laptop! My whole thesis is on there!",
	],
	&"civ_cower": [
		"Hide behind the bike racks. They can't see through bike racks. Right?",
		"If I stay very still, maybe it thinks I'm a statue of John Purdue.",
		"Tell my roommate he can have my meal swipes...",
		"I'm just a sophomore, please, I haven't even declared a major!",
		"This is worse than finals week in Hicks...",
		"Okay. Breathe. Pretend it's a group project. It'll go away eventually.",
		"Mom said Purdue was 'safe and boring.' Mom lied.",
		"I'm cornered! Somebody pull a Blue Light callbox!",
		"Shh! It's scanning for anyone who skipped recitation.",
	],
	&"civ_cheer": [
		"BOILER UP! They cleared the whole sector!",
		"Hammer down, robots! Hammer DOWN!",
		"We're free! Somebody ring the Bell Tower!",
		"Dining courts are open again! I could cry!",
		"Gold and Black, baby! Ever grateful, ever true!",
		"That's the best thing to happen here since Breakfast Club Fridays!",
		"Take THAT, toaster tyrants! This is OUR campus!",
		"Wooo! Somebody start the fight song!",
		"Liberated! Finally I can get to Lawson without dodging lasers!",
		"First the robots, next the parking situation!",
	],
	&"civ_grateful": [
		"I have a midterm in Lawson, hurry up and save us! ...Wait, you did! Thank you!",
		"You saved my life. I owe you a Pete's Za, minimum.",
		"Thanks, Boilermaker! I'll name my capstone after you.",
		"Hey, you're the one who blew up the big one! Legend!",
		"I can finally walk to class without sprinting. Thank you!",
		"Seriously, thank you. I was hiding in a Ford Dining tray return for an hour.",
		"You're a hero. Ross-Ade-sized hero.",
		"If you need a study buddy, I'm in Hicks basement every night. Thank you!",
		"Thank you! I'm telling everyone in my ENGR 131 group chat!",
		"Bless you. The squirrels thank you too.",
	],
	&"civ_idle": [
		"I have a midterm in Lawson, hurry up and save us!",
		"Is the WALC open? I need a whiteboard and a miracle.",
		"Anyone else think the Engineering Fountain looks extra judgmental today?",
		"Pete's Za or Earhart dining tonight? Decisions.",
		"My lab partner hasn't replied since Tuesday. Classic.",
		"Rumor says the robots started in the ME basement.",
		"The squirrels here are bolder than the robots, honestly.",
		"Don't walk under the Bell Tower before finals. Everybody knows that.",
		"I'd skip class but the robots might be taking attendance.",
		"Who scheduled a quiz during a robot uprising?",
		"Walking across Memorial Mall used to be the scariest part of my day.",
	],
}


static func has_pool(pool_id: StringName) -> bool:
	return POOLS.has(pool_id)


static func get_pool(pool_id: StringName) -> Array:
	if POOLS.has(pool_id):
		return POOLS[pool_id]
	return []


## Deterministic pick from a pool (pass the manager's RNG). Avoids repeating `avoid_idx` when possible.
static func pick(pool_id: StringName, rng: RandomNumberGenerator, avoid_idx: int = -1) -> String:
	var pool: Array = get_pool(pool_id)
	if pool.is_empty():
		return ""
	var idx: int = pick_index(pool_id, rng, avoid_idx)
	return String(pool[idx])


static func pick_index(pool_id: StringName, rng: RandomNumberGenerator, avoid_idx: int = -1) -> int:
	var pool: Array = get_pool(pool_id)
	if pool.is_empty():
		return -1
	var n: int = pool.size()
	var idx: int = rng.randi_range(0, n - 1) if rng != null else randi() % n
	if n > 1 and idx == avoid_idx:
		idx = (idx + 1) % n
	return idx
