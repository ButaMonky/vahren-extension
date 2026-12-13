# #1800 迫真戦記の移植テスト（stage=hakushin）で「光の弾が消えない」「動かなくなるユニットがいる」の再発を防ぐ試験。
#   作者の移植データはリポジトリに無いので、自作の数値で同じ形の原作式の技（kind "classic"）を作って確かめる。
#   ・time（続く時間）を書かない投げる弾（throw）が外れて落ちても、画面に止まったまま残らない。
#   ・time を書かない止まった弾（speed 0、ここでは射程の終わりに出る弾ける部品）が外れても残らない。
#   ・range（射程）も time も書かないまっすぐの弾が外れても、地図の外へ遠く出たら消える。
#   ・決着したら飛んでいた弾も消える（ほかの弾と同じ。決着の後は戦闘が進まないので、残ると止まったまま残る）。
#   ・弾が増え続けないので、撃ち手は狙える敵がいる限り技を使い続ける（弾の数の上限に届いて立ち止まらない）。
#   ・対照：狙える敵がいない待機の部隊が動かないのは当然として扱う（止まって当然の場面と区別できる）。
# 使い方：godot --headless --path . --script res://tests/check_issue_1800_hakushin_stuck.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const SIZE := Vector2i(40, 28)
const CHECK_PX := 320.0          # 撃ち手の技の check（px）。1マス＝32px なので 10 マス
const SECONDS := 45
const RATE := 30
const STUCK_SAMPLES := 4         # 1秒ごとの写しで、同じ所に同じ弾が4回続いたら（3秒止まったら）止まったままとみなす
const MARGIN_TILES := 8.5        # C++ が地図の外の弾を消す余裕（256px）より少し外

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "supports_classic_skill"), "戦闘ライブラリが原作式の技に対応している"):
		data = Loader.load_all()
		_run()
	print("check_issue_1800_hakushin_stuck: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# time を書かない技（原作のデータを写すと、よく time が無い）。
func _skills() -> Dictionary:
	return {
		"t1800_throw": {"name": "投げる（time なし）", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "movetype": "throw", "str": {"type": "attack", "pct": 100}, "check": CHECK_PX,
				"speed": 4, "w": 12, "h": 12}}},
		"t1800_burst": {"name": "射程の終わりで弾ける（time なし）", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": CHECK_PX, "range": 288, "speed": 8,
				"w": 12, "h": 12, "next": ["burst"], "next_last": true},
			"burst": {"func": "missile", "str": {"type": "magic", "pct": 50}, "speed": 0, "w": 40, "h": 40, "bom": true}}},
		"t1800_far": {"name": "どこまでも飛ぶ（range・time なし）", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "str": {"type": "magic", "pct": 100}, "check": CHECK_PX, "speed": 6, "w": 12, "h": 12}}},
	}


func _types() -> Dictionary:
	var chip: Dictionary = data.units.soldier.chip
	return {
		"t1800_shooter": {"name": "撃ち手", "hp": 100000, "attack": 20, "defense": 0, "speed": 100, "move": 1.5,
			"range": 0.4, "radius": 0.45, "cooldown": 0.6, "chip": chip},
		"t1800_runner": {"name": "走る的", "hp": 100000, "attack": 0, "defense": 0, "speed": 100, "move": 4.0,
			"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip},
	}


func _run() -> void:
	var map := Map.new()
	map.setup(Map.blank_dict(SIZE.x, SIZE.y), data.terrains, data.rules, data.objects)
	var skills := _skills()
	var squads := []
	var names := ["t1800_throw", "t1800_burst", "t1800_far"]
	for i in names.size():
		var skill: Dictionary = skills[names[i]]
		squads.append({"team": 0, "leader": "t1800_shooter", "x": 8, "y": 6 + i * 8, "facing": [1, 0], "hold": true,
			"troops": [], "leader_skill": skill, "leader_classic": Classic.resolve(skill, names[i], skills)})
	# 対照：狙える敵がいない所で待機する撃ち手（止まって当然）
	var idle: Dictionary = skills.t1800_far
	squads.append({"team": 0, "leader": "t1800_shooter", "x": 2, "y": 26, "facing": [1, 0], "hold": true,
		"troops": [], "leader_skill": idle, "leader_classic": Classic.resolve(idle, "t1800_far", skills)})
	for i in 3:
		squads.append({"team": 1, "leader": "t1800_runner", "x": 16, "y": 6 + i * 8, "facing": [-1, 0], "troops": []})
	var stage := {"_owners": ["t1800_a", "t1800_b"], "_attack_team": 0, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, _types(), rules, 1800, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	if not _check(sim.classic_enabled and sim.n == 7, "原作式の技の撃ち手4人と的3人が出る（%d 体）" % sim.n):
		return
	var shooters: Array[int] = []
	for i in 4:
		shooters.append(sim.squad_leader[sim.stage_squad_ids[i]])
	var idle_unit: int = shooters[3]
	var runners: Array[int] = []
	for i in 3:
		runners.append(sim.stage_squad_ids[4 + i])

	var reach_tiles := CHECK_PX / 32.0
	var snapshots: Array = []          # 1秒ごとの弾の写し（[部品, x, y, 撃った人] を丸めた文字の集合）
	var stuck_found := 0
	var outside_found := 0
	var most_shots := 0
	var seen_parts := {}
	var owned_before := {}
	var last_cast := {}
	var in_reach_since := {}
	var unexplained := 0
	var idle_still := true
	var idle_start: Vector2 = sim.pos[idle_unit]
	var thrown := 0
	for tick in SECONDS * RATE:
		# 的は2秒ごとに上下へ走らせる（弾がよく外れるように）。
		if tick % (2 * RATE) == 0:
			for i in runners.size():
				var up := (tick / (2 * RATE) + i) % 2 == 0
				sim.order_move(runners[i], Vector2(16 + i * 2, 3 if up else 24))
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		most_shots = maxi(most_shots, shots.size() / 8)
		var owned := {}
		for k in range(0, shots.size(), 8):
			seen_parts[int(shots[k])] = true
			var owner := int(shots[k + 7])
			owned[owner] = int(owned.get(owner, 0)) + 1
			var x := shots[k + 1]
			var y := shots[k + 2]
			if x < -MARGIN_TILES or y < -MARGIN_TILES or x > SIZE.x + MARGIN_TILES or y > SIZE.y + MARGIN_TILES:
				outside_found += 1
		for u: int in shooters:
			if int(owned.get(u, 0)) > int(owned_before.get(u, 0)):
				last_cast[u] = tick
				thrown += 1
		owned_before = owned
		# 止まって当然でない「固まり」：狙える敵（check の内側）がずっといるのに、6 秒も技を使わない撃ち手。
		for u: int in shooters:
			var near := 1e9
			for r: int in runners:
				var leader: int = sim.squad_leader[r]
				if sim.alive[leader]:
					near = minf(near, sim.pos[u].distance_to(sim.pos[leader]))
			if near <= reach_tiles - 0.5:
				if not in_reach_since.has(u):
					in_reach_since[u] = tick
				var since: int = maxi(int(in_reach_since[u]), int(last_cast.get(u, -1)))
				if tick - since > 6 * RATE:
					unexplained += 1
					in_reach_since[u] = tick
			else:
				in_reach_since.erase(u)
		idle_still = idle_still and sim.pos[idle_unit].distance_to(idle_start) < 0.01
		if tick % RATE == RATE - 1:
			var keys := {}
			for k in range(0, shots.size(), 8):
				keys["%d:%.3f:%.3f:%d" % [int(shots[k]), shots[k + 1], shots[k + 2], int(shots[k + 7])]] = true
			snapshots.append(keys)
			if snapshots.size() >= STUCK_SAMPLES:
				var tail: Array = snapshots.slice(snapshots.size() - STUCK_SAMPLES)
				for key: String in tail[0]:
					if tail.all(func(s: Dictionary) -> bool: return s.has(key)):
						stuck_found += 1
						if stuck_found <= 3:
							print("  止まったままの弾：", key, "（%d 秒目）" % ((tick + 1) / RATE))
	_check(thrown >= 30 and seen_parts.size() >= 3, "3種の技の弾が出た（撃った回数 %d、部品 %d 種）" % [thrown, seen_parts.size()])
	_check(stuck_found == 0, "外れた弾が3秒以上同じ所に止まったまま残らない（%d 件）" % stuck_found)
	_check(outside_found == 0, "地図の外へ遠く出た弾が残らない（%d 件）" % outside_found)
	_check(most_shots <= 40, "弾が増え続けない（同時に最大 %d 発）" % most_shots)
	_check(unexplained == 0, "狙える敵がいる撃ち手は技を使い続ける（6 秒以上使わなかった回 %d）" % unexplained)
	var still_shooting := 0
	for i in 3:
		if SECONDS * RATE - int(last_cast.get(shooters[i], -100000)) <= 10 * RATE:
			still_shooting += 1
	_check(still_shooting >= 2, "終わり近く（最後の10秒）にも撃ち手が技を使っている（%d 人）" % still_shooting)
	# 決着したら原作式の弾も消える（決着の後は戦闘が進まないので、残ると画面に止まったまま残る）。
	if sim.native.has_method("resolve_battle"):
		for i in 3 * RATE:
			if not sim.native.get_classic_shots().is_empty():
				break
			sim.step()
		var flying: bool = not sim.native.get_classic_shots().is_empty()
		sim.native.resolve_battle(1)
		sim.step()
		_check(flying and sim.native.get_classic_shots().is_empty(), "決着したら飛んでいた原作式の弾が消える")
	# 対照：狙える敵がいない待機の撃ち手は動かず、技も使わない（止まって当然の場面）。
	_check(idle_still and not last_cast.has(idle_unit) and not in_reach_since.has(idle_unit),
		"対照：狙える敵がいない待機の撃ち手は動かないが、固まりとは数えない")
