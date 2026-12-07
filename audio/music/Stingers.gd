extends RefCounted
## BOILER DOWN music stingers: short composed one-shots, rendered offline through MusicDeck (custom bars).
## Events use the composer layout [start_step, dur_steps, inst, midi, vel, layer]; 16 steps per bar.
## No class_name (project rule).

const StyleBank := preload("res://audio/music/StyleBank.gd")
const MusicTheory := preload("res://audio/music/MusicTheory.gd")

const IDS := [&"wave_clear", &"sector_won", &"sector_lost", &"boss_down", &"player_down", &"level_up", &"victory", &"defeat"]
## Stingers that always use their own key (match-end screens); the others follow the current music key.
const FIXED_KEY := {&"victory": 56, &"defeat": 45}


static func has_stinger(id: StringName) -> bool:
	return IDS.has(id)


## Returns {bpm:float, bars:Array[{events, sig, info}], state:StringName}
static func build(id: StringName, key_root: int = 52) -> Dictionary:
	var root: int = int(FIXED_KEY.get(id, key_root))
	while root > 57:
		root -= 12
	while root < 45:
		root += 12
	var bpm := 120.0
	var ev: Array = []
	var bars := 1
	var D := StyleBank.L_DRUMS
	var T := StyleBank.L_TOP
	var P := StyleBank.L_PAD
	var A := StyleBank.L_ARP
	var Ld := StyleBank.L_LEAD
	var Bs := StyleBank.L_BASS
	var kit := StyleBank.KIT_SYNTHWAVE
	match id:
		&"wave_clear":
			bpm = 132.0
			var ch: Array = MusicTheory.chord_tones(root + 12, &"major", 0, 3, &"add9")
			for i in range(8):
				ev.append([float(i), 1.5, StyleBank.PLUCK, int(ch[i % ch.size()]) + 12 * (i / ch.size()), 0.55 + 0.05 * i, A])
			ev.append([8.0, 8.0, StyleBank.BELL, root + 31, 0.6, Ld])
			ev.append([8.0, 8.0, StyleBank.PAD_WARM, root + 12, 0.45, P])
			ev.append([8.0, 8.0, StyleBank.PAD_WARM, root + 16, 0.4, P])
			ev.append([8.0, 8.0, StyleBank.PAD_WARM, root + 19, 0.4, P])
			ev.append([8.0, 4.0, StyleBank.CRASH, kit, 0.4, T])
			bars = 2
		&"sector_won":
			bpm = 120.0
			ev.append([0.0, 1.0, StyleBank.KICK, kit, 1.0, D])
			ev.append([0.0, 8.0, StyleBank.CRASH, kit, 0.7, T])
			for m in [0, 7, 12]:
				ev.append([0.0, 2.0, StyleBank.BRASS, root + m, 0.8, Ld])
			ev.append([3.0, 1.0, StyleBank.SNARE, kit, 0.7, D])
			for m in [-1, 5, 11]:
				ev.append([4.0, 2.0, StyleBank.BRASS, root + m + 2, 0.7, Ld])
			ev.append([8.0, 1.0, StyleBank.KICK, kit, 1.0, D])
			for m in [0, 4, 7, 12, 16]:
				ev.append([8.0, 12.0, StyleBank.BRASS, root + m, 0.75, Ld])
			ev.append([8.0, 12.0, StyleBank.BASS_SAW, root - 12, 0.8, Bs])
			ev.append([8.0, 12.0, StyleBank.CARILLON, root + 24, 0.5, Ld])
			bars = 2
		&"sector_lost":
			bpm = 90.0
			var line: Array = [7, 3, 2, 0]
			for i in range(4):
				ev.append([float(i * 3), 4.0, StyleBank.BELL, root + 12 + int(line[i]), 0.6, Ld])
			for m in [0, 3, 7]:
				ev.append([0.0, 14.0, StyleBank.PAD_CHOIR, root + m, 0.45, P])
			ev.append([12.0, 10.0, StyleBank.BASS_SUB, root - 12, 0.8, Bs])
			ev.append([12.0, 1.0, StyleBank.TOM_L, kit, 0.8, D])
			bars = 2
		&"boss_down":
			bpm = 110.0
			kit = StyleBank.KIT_HEAVY
			ev.append([0.0, 1.0, StyleBank.KICK, kit, 1.0, D])
			ev.append([0.0, 16.0, StyleBank.CRASH, kit, 0.9, T])
			for m in [0, 7, 12, 16, 19]:
				ev.append([0.0, 16.0, StyleBank.BRASS, root + m, 0.7, Ld])
			ev.append([0.0, 16.0, StyleBank.BASS_DIST, root - 12, 0.8, Bs])
			for i in range(3):
				ev.append([float(4 + i * 4), 8.0, StyleBank.CARILLON, root + 24 - i * 5, 0.6, A])
			for s in [12.0, 13.0, 14.0, 15.0]:
				ev.append([s, 1.0, StyleBank.TOM_L if s > 13.5 else StyleBank.TOM_H, kit, 0.7, D])
			ev.append([16.0, 1.0, StyleBank.KICK, kit, 1.0, D])
			for m in [0, 4, 7, 12]:
				ev.append([16.0, 14.0, StyleBank.PAD_WARM, root + 12 + m, 0.5, P])
			bars = 3
		&"player_down":
			bpm = 100.0
			ev.append([0.0, 12.0, StyleBank.CARILLON_CORRUPT, root, 0.75, Ld])
			for m in [0, 1, 6]:
				ev.append([0.0, 12.0, StyleBank.PAD_CHOIR, root + 12 + m, 0.35, P])
			ev.append([0.0, 12.0, StyleBank.BASS_SUB, root - 12, 0.8, Bs])
			ev.append([0.0, 1.0, StyleBank.KICK, StyleBank.KIT_SOFT, 0.9, D])
			bars = 1
		&"level_up":
			bpm = 140.0
			var sc: Array = MusicTheory.chord_tones(root + 12, &"lydian", 0, 5)
			for i in range(12):
				ev.append([float(i), 2.0, StyleBank.BELL, int(sc[i % sc.size()]) + 12 * (i / sc.size()), 0.45 + 0.03 * i, A])
			ev.append([12.0, 12.0, StyleBank.PAD_GLASS, root + 24, 0.5, P])
			ev.append([12.0, 12.0, StyleBank.PAD_GLASS, root + 28, 0.45, P])
			ev.append([12.0, 4.0, StyleBank.CRASH, StyleBank.KIT_SOFT, 0.35, T])
			bars = 2
		&"victory":
			# "All hail our own Purdue!" (public domain, 1912) on brass + carillon, harmonized.
			bpm = 104.0
			for m in StyleBank.HAIL_PURDUE_CADENCE:
				var note: int = MusicTheory.degree_to_midi(root + 12, &"major", int(m[2]))
				ev.append([float(m[0]), float(m[1]), StyleBank.BRASS, note, 0.85, Ld])
				ev.append([float(m[0]), float(m[1]), StyleBank.CARILLON, note + 12, 0.45, Ld])
				ev.append([float(m[0]), float(m[1]), StyleBank.BRASS, MusicTheory.degree_to_midi(root + 12, &"major", int(m[2]) - 2), 0.55, Ld])
			for c in [[0.0, 4], [8.0, 3], [16.0, 0]]:
				for t in MusicTheory.chord_tones(root, &"major", int(c[1]), 3):
					ev.append([float(c[0]), 8.0 if float(c[0]) < 16.0 else 14.0, StyleBank.PAD_WARM, int(t) + 12, 0.45, P])
				ev.append([float(c[0]), 8.0 if float(c[0]) < 16.0 else 14.0, StyleBank.BASS_SAW, MusicTheory.degree_to_midi(root - 12, &"major", int(c[1])), 0.75, Bs])
			for s in [0.0, 4.0, 8.0, 12.0]:
				ev.append([s, 1.0, StyleBank.KICK, kit, 0.8, D])
			for s in [12.0, 13.0, 14.0, 15.0]:
				ev.append([s, 1.0, StyleBank.SNARE, kit, 0.5 + 0.1 * (s - 12.0), D])
			ev.append([16.0, 1.0, StyleBank.KICK, kit, 1.0, D])
			ev.append([16.0, 16.0, StyleBank.CRASH, kit, 0.8, T])
			bars = 3
		&"defeat":
			bpm = 76.0
			var degs: Array = [0, 5, 3, 4]
			for i in range(4):
				var t0: float = float(i * 4)
				for t in MusicTheory.chord_tones(root, &"minor", int(degs[i]), 3):
					ev.append([t0, 4.5 if i < 3 else 14.0, StyleBank.PAD_CHOIR, int(t) + 12, 0.42, P])
				ev.append([t0, 4.0 if i < 3 else 14.0, StyleBank.BASS_SUB, MusicTheory.degree_to_midi(root - 12, &"minor", int(degs[i])), 0.7, Bs])
			var mel: Array = [7, 5, 3, 2]
			for i in range(4):
				ev.append([float(i * 4) + 1.0, 3.0, StyleBank.BELL, MusicTheory.degree_to_midi(root + 12, &"minor", int(mel[i])), 0.5, Ld])
			ev.append([12.0, 12.0, StyleBank.CARILLON_CORRUPT, root, 0.5, Ld])
			bars = 2
		_:
			return {}
	# split the flat event list into bar records (events may start in later bars)
	var bar_sec: float = 240.0 / bpm
	var recs: Array = []
	for b in range(bars + 2):  # +2 silent bars for release / delay tails
		recs.append({"events": [], "sig": 0, "info": {"bar": b, "bpm": bpm, "bar_sec": bar_sec, "silent": false, "section": &"stinger", "key_root": root, "mode": &"major", "swing": 0.0}})
	for e in ev:
		var b: int = int(float(e[0]) / 16.0)
		var e2: Array = (e as Array).duplicate()
		e2[0] = float(e[0]) - 16.0 * b
		(recs[mini(b, recs.size() - 1)]["events"] as Array).append(e2)
	return {"bpm": bpm, "bars": recs, "n_bars": bars + 2, "key_root": root}
