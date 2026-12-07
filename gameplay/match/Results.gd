extends RefCounted
## Builds the end-of-match "Transcript" dictionary (no class_name; preload this file).
##
##   Results.build(ctx) -> Dictionary
## ctx = {outcome:"victory"|"defeat"|"abandoned", mode, duration_sec, sectors_liberated, sectors_total,
##        sectors:Array[String ids], bosses_defeated:Array[String display names],
##        players:{peer:int -> {name, color, bb_final, bb_earned, bb_spent, kills, weakpoint_kills, assists,
##                              downs, deaths, revives, objectives, damage_dealt, boss_damage}}}
## Result keys (frontend_to_match_results_api.md): outcome, mode, difficulty, duration_sec, sectors_liberated,
## sectors_total, bosses_defeated, players{peer:{name,color,kills,boss_damage,bb_earned,revives,downs,deaths,
## weakpoint_kills,damage_dealt, + bb_spent,bb_final,assists,objectives,grade,grade_comment,score}},
## plus extras: total_time (m:ss), sectors, title, team_grade, team_comment, gpa.

const GRADES: Array = [
	# [min_score, letter, gpa, comments...]
	[95.0, "A+", 4.0, ["Dean's List. The robots are filing a grade appeal.", "Valedictorian of violence. Hail Purdue."]],
	[88.0, "A", 4.0, ["Straight A's. Your advisor finally remembers your name.", "Curve-breaker. Classmates are furious."]],
	[82.0, "A-", 3.7, ["Solid A-. One more revive and it was a full A.", "Almost perfect. Like the WALC's Wi-Fi."]],
	[76.0, "B+", 3.3, ["B+. Respectable. Your parents will mention it at dinner.", "Strong showing, slightly late homework."]],
	[70.0, "B", 3.0, ["B. Showed up, shot robots, went home.", "Firmly above average. Like Purdue's football record."]],
	[64.0, "B-", 2.7, ["B-. The TA-Bot wrote 'see me' in red.", "Passing, with feedback. So much feedback."]],
	[58.0, "C+", 2.3, ["C+. C's get degrees, and you got some robots.", "Participation trophy, polished edition."]],
	[50.0, "C", 2.0, ["C. Attendance was the main contribution.", "Mid. Very, very mid."]],
	[40.0, "D", 1.0, ["D. Technically passing in some departments.", "Did you read the syllabus? The syllabus said 'shoot'."]],
	[0.0, "F", 0.0, ["F. Dropped the class. No refund.", "See you next semester. Same robots, same lasers."]],
]


static func difficulty_for(mode: StringName) -> String:
	match String(mode):
		"short":
			return "easy"
		"dead":
			return "hard"
	return "normal"


static func format_time(sec: float) -> String:
	var s: int = maxi(0, int(round(sec)))
	return "%d:%02d" % [s / 60, s % 60]


## 0..100 contribution score for one player, relative to the team.
static func score_player(p: Dictionary, team: Dictionary, outcome: String) -> float:
	var n: int = maxi(1, team.size())
	var tot_kills: float = 0.0
	var tot_dmg: float = 0.0
	for k: Variant in team:
		var q: Dictionary = team[k]
		tot_kills += float(q.get("kills", 0))
		tot_dmg += float(q.get("damage_dealt", 0.0))
	var kill_share: float = float(p.get("kills", 0)) / maxf(1.0, tot_kills) * n   # 1.0 = fair share
	var dmg_share: float = float(p.get("damage_dealt", 0.0)) / maxf(1.0, tot_dmg) * n
	var score: float = 0.0
	match outcome:
		"victory":
			score += 62.0
		"defeat":
			score += 28.0
		_:
			score += 15.0
	score += clampf(kill_share, 0.0, 2.0) * 7.0           # up to +14
	score += clampf(dmg_share, 0.0, 2.0) * 4.0            # up to +8
	score += minf(float(p.get("revives", 0)) * 2.5, 10.0)
	score += minf(float(p.get("objectives", 0)) * 0.8, 6.0)
	score += minf(float(p.get("weakpoint_kills", 0)) * 0.3, 4.0)
	score += minf(float(p.get("assists", 0)) * 0.2, 3.0)
	score -= float(p.get("downs", 0)) * 2.0
	score -= float(p.get("deaths", 0)) * 4.0
	return clampf(score, 0.0, 100.0)


static func grade_for(score: float) -> Array:
	for g: Array in GRADES:
		if score >= float(g[0]):
			return g
	return GRADES[GRADES.size() - 1]


static func comment_for(g: Array, salt: int) -> String:
	var lines: Array = g[3]
	return str(lines[absi(salt) % lines.size()])


static func build(ctx: Dictionary) -> Dictionary:
	var outcome: String = str(ctx.get("outcome", "abandoned"))
	var mode: StringName = StringName(str(ctx.get("mode", "full")))
	var dur: float = float(ctx.get("duration_sec", 0.0))
	var src_players: Dictionary = ctx.get("players", {})
	var players: Dictionary = {}
	var score_sum: float = 0.0
	var peers: Array = src_players.keys()
	peers.sort()
	for peer: Variant in peers:
		var p: Dictionary = src_players[peer]
		var sc: float = score_player(p, src_players, outcome)
		score_sum += sc
		var g: Array = grade_for(sc)
		var bb_earned: int = int(p.get("bb_earned", 0))
		var bb_spent: int = int(p.get("bb_spent", 0))
		players[int(peer)] = {
			"name": str(p.get("name", "Student %d" % int(peer))),
			"color": int(p.get("color", 0)),
			"kills": int(p.get("kills", 0)),
			"weakpoint_kills": int(p.get("weakpoint_kills", 0)),
			"assists": int(p.get("assists", 0)),
			"downs": int(p.get("downs", 0)),
			"deaths": int(p.get("deaths", 0)),
			"revives": int(p.get("revives", 0)),
			"objectives": int(p.get("objectives", 0)),
			"damage_dealt": float(p.get("damage_dealt", 0.0)),
			"boss_damage": float(p.get("boss_damage", 0.0)),
			"bb_earned": bb_earned,
			"bb_spent": bb_spent,
			"bb_final": int(p.get("bb_final", bb_earned - bb_spent)),
			"score": snappedf(sc, 0.1),
			"grade": str(g[1]),
			"gpa": float(g[2]),
			"grade_comment": comment_for(g, int(peer) * 7 + int(dur)),
		}
	var team_score: float = score_sum / maxf(1.0, float(players.size())) if not players.is_empty() else (60.0 if outcome == "victory" else 20.0)
	var tg: Array = grade_for(team_score)
	var title: String = "TRANSCRIPT: CAMPUS RECLAIMED" if outcome == "victory" else ("TRANSCRIPT: WITHDRAWN (W)" if outcome == "defeat" else "TRANSCRIPT: INCOMPLETE (I)")
	return {
		"outcome": outcome,
		"mode": String(mode),
		"difficulty": difficulty_for(mode),
		"duration_sec": dur,
		"total_time": format_time(dur),
		"sectors_liberated": int(ctx.get("sectors_liberated", 0)),
		"sectors_total": int(ctx.get("sectors_total", 0)),
		"sectors": (ctx.get("sectors", []) as Array).duplicate(),
		"bosses_defeated": (ctx.get("bosses_defeated", []) as Array).duplicate(),
		"players": players,
		"title": title,
		"team_grade": str(tg[1]),
		"gpa": float(tg[2]),
		"team_comment": comment_for(tg, int(dur)),
	}
