# 勢力の番を、CPU の考えで最後まで一気に進める（画面なし。戦闘は簡単な計算）。試験と「全部 CPU で進める」に使う
extends RefCounted


static func run_turn(c) -> int:
	var fid: String = c.current_faction()
	var acts := 0
	for guard in 200:
		var a: Dictionary = c.cpu_next(fid)
		if a["type"] == "end":
			break
		acts += 1
		if a["type"] == "attack":
			var at: Dictionary = c.make_attack(a["persons"], a["to"])
			if at["defenders"].is_empty():
				c.apply_battle(at, {"winner": "attack", "survivors": {}})
			else:
				c.apply_battle(at, c.quick_battle(at))
		else:
			c.cpu_exec(fid, a)
		if c.game_over != "":
			break
	c.end_faction_turn()
	return acts
