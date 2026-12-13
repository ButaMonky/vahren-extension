# #1813 動き方の型（move_style）の試験。#1800 の「隊長が遠くで止まり、部下が隊形のまま立ち尽くす」場面を自作の数値で作る。
#   ・型を書かない戦闘は、今まで（この変更の前のライブラリ）と同じ結果になる（照合値を前のライブラリで記録した値と比べる）。
#     "ex" をはっきり書いても同じ。
#   ・"classic"（原作の動き、解析資料 §22）：隊長が遠くから撃っていても部隊ごと目標へ進み、近接の兵は自分で敵を追って戦い、
#     射撃の兵は近づかれると下がる。敵が部隊の届く所にいるのに、隊形のまま止まり続ける兵がいない。
#   ・"ex" では今までどおり（近接の兵は隊形のまま止まる。直す前の動きが残っていることの確かめ）。
#   ・指定の強さ：部隊の欄 > 兵種の欄 > 戦闘の欄 > "ex"。知らない名前は日本語の問題として出し、"ex" で動かす。
#   ・途中保存（F5）から読み戻すと、そのまま続けた戦闘と同じ位置・体力になる。
# 使い方：godot --headless --path . --script res://tests/check_issue_1813_move_style.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const MoveStyles := preload("res://scripts/move_styles.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const SIZE := Vector2i(40, 24)
const SEED := 1813
const RATE := 30
const TICKS := 40 * RATE
const FROZEN_TICKS := 5 * RATE     # この間ずっと動かず攻撃もしない兵を「固まった」と数える
const SQUAD_REACH := 10.0          # 隊長の射程（マス）。中心どうしがこれ＋1 マス（体の大きさの分）以内なら「部隊の届く所に敵がいる」
# 型を書かない戦闘の照合値（この変更の前のライブラリ 72616acc で記録。同じ編成・種・刻み数）。
const BASE_EX_HASH := "tick=1200 winner=-1 hash=70dd9b19d1ab5c56"

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	if ClassDB.class_has_method("BattleNative", "set_squad_move_style"):
		_run()
	else:
		# 前のライブラリでの照合値の記録用（型の仕組みが無い）。
		var sim := _fixture({})
		for i in TICKS:
			sim.step()
		print("base checksum: ", sim.checksum())
		failed += 1
	print("check_issue_1813_move_style: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _types(foe_style := "") -> Dictionary:
	var chip: Dictionary = data.units.soldier.chip
	var foe := {"name": "敵の歩兵", "hp": 150, "atk": 5, "def": 0, "speed": 1.2, "move": "foot", "range": 0.3,
		"radius": 0.35, "cooldown": 1.0, "ranged": false, "chip": chip}
	if not foe_style.is_empty():
		foe["move_style"] = foe_style
	return {
		# 隊長：遠くから撃つ（射程 10 マス）。今の動き（ex）では、敵が射程に入ると足を止める。
		"t1813_caster": {"name": "遠くから撃つ隊長", "hp": 400, "atk": 6, "def": 0, "speed": 1.2, "move": "foot",
			"range": SQUAD_REACH, "ranged": true, "radius": 0.4, "cooldown": 1.5, "chip": chip},
		"t1813_blade": {"name": "近接の兵", "hp": 120, "atk": 8, "def": 0, "speed": 1.4, "move": "foot", "range": 0.3,
			"ranged": false, "radius": 0.35, "cooldown": 1.0, "chip": chip},
		# 射撃の兵：原作の欄 escape_range（96px＝3マス）より近づかれたら escape_run（64px＝2マス）下がる。
		"t1813_bow": {"name": "射撃の兵", "hp": 80, "atk": 5, "def": 0, "speed": 1.3, "move": "foot", "range": 4.0,
			"ranged": true, "radius": 0.35, "cooldown": 1.2, "escape_range": 96, "escape_run": 64, "chip": chip},
		"t1813_foe": foe,
	}


# options：stage_style（戦闘の欄）、styles（部隊ごとの欄 [味方, 敵]）、foe_style（敵の兵種の欄）。
func _fixture(options: Dictionary) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(SIZE.x, SIZE.y), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "t1813_caster", "x": 4, "y": 12, "facing": [1, 0],
			"troops": [{"type": "t1813_blade", "count": 4}, {"type": "t1813_bow", "count": 3}]},
		# 敵はその場を守る（隊長が射程の所で止まると、ex では両方が待ち続ける形になる）。
		{"team": 1, "leader": "t1813_foe", "x": 30, "y": 12, "facing": [-1, 0], "hold": true,
			"troops": [{"type": "t1813_foe", "count": 5}]},
	]
	var styles: Array = options.get("styles", [])
	for i in styles.size():
		if not String(styles[i]).is_empty():
			squads[i]["move_style"] = styles[i]
	var stage := {"squads": squads}
	if options.has("stage_style"):
		stage["move_style"] = options.stage_style
	if options.get("vt", false):
		stage["combat"] = "vt"   # 新方式（行動のゲージ）。迫真戦記の移植と同じ方式
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	var defs := _types(String(options.get("foe_style", "")))
	if options.get("vt", false):
		# 新方式の speed は行動の速さ（原作と同じ 100 前後）、歩く速さは move の数。
		for id: String in defs:
			defs[id] = defs[id].merged({"move": defs[id].speed, "speed": 100}, true)
	sim.setup(map, stage, defs, rules, SEED, [], data.effects, data.move_types)
	return sim


# 戦闘を進めて、固まった兵・追った兵・下がった兵を数える。
func _play(sim: Sim, ticks: int) -> Dictionary:
	var ours: Array[int] = []
	for u in sim.n:
		if sim.team[u] == 0:
			ours.append(u)
	var leader: int = ours[0]
	var still_since := {}
	var anchor := {}
	var frozen := 0
	var frozen_blades := 0
	var hits := {}
	var chased := {}
	var escaped := {}
	var enemy_hp_start := 0.0
	for u in sim.n:
		if sim.team[u] == 1:
			enemy_hp_start += sim.hp[u]
	for tick in ticks:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == 0:
				hits[int(ev[k + 1])] = tick
		var enemy_near := false
		for o in sim.n:
			if sim.team[o] == 1 and sim.alive[o] and sim.pos[o].distance_to(sim.pos[leader]) <= SQUAD_REACH + 1.0:
				enemy_near = true
		for u: int in ours:
			if not sim.alive[u]:
				continue
			if sim.native.has_method("get_unit_move_state"):
				var state: PackedInt32Array = sim.native.get_unit_move_state(u)
				if state[0] != 0:
					chased[u] = true
				if state[1] != 0:
					escaped[u] = true
			if not anchor.has(u) or sim.pos[u].distance_to(anchor[u]) > 0.1 or int(hits.get(u, -1)) == tick or not enemy_near:
				anchor[u] = sim.pos[u]
				still_since[u] = tick
			elif tick - int(still_since[u]) >= FROZEN_TICKS:
				frozen += 1
				if sim.utype[u] == sim.type_ids.find("t1813_blade"):
					frozen_blades += 1
				still_since[u] = tick
	var blades_hit := 0
	var bows: Array[int] = []
	for u: int in ours:
		var kind: String = sim.type_ids[sim.utype[u]]
		if kind == "t1813_blade" and hits.has(u):
			blades_hit += 1
		if kind == "t1813_bow":
			bows.append(u)
	var enemy_hp := 0.0
	for u in sim.n:
		if sim.team[u] == 1:
			enemy_hp += maxf(0.0, sim.hp[u])
	return {"frozen": frozen, "frozen_blades": frozen_blades, "blades_hit": blades_hit, "chased": chased.size(),
		"escaped": escaped.size(), "bows_escaped": bows.filter(func(u: int) -> bool: return escaped.has(u)).size(),
		"enemy_hp_lost": enemy_hp_start - enemy_hp}


func _style_of(sim: Sim, stage_index: int) -> int:
	return int(sim.native.get_squad_move_style(sim.stage_squad_ids[stage_index]))


func _run() -> void:
	var ex_id: int = MoveStyles.number("ex")
	var classic_id: int = MoveStyles.number("classic")
	_check(ex_id == 0 and classic_id == 1 and MoveStyles.number("warp") == -1,
		"型の表：ex＝0、classic＝1、知らない名前は −1")
	var probe: Object = ClassDB.instantiate("BattleNative")
	_check(MoveStyles.ids().size() == int(probe.move_style_count()), "GDScript の型の表と C++ の型の数が同じ")

	# (a) 型を書かない戦闘は今までと同じ。
	var plain := _fixture({})
	var plain_result := _play(plain, TICKS)
	var plain_hash: String = plain.checksum()
	_check(not BASE_EX_HASH.is_empty() and plain_hash == BASE_EX_HASH,
		"型を書かない戦闘の照合値が前のライブラリと同じ（%s）" % plain_hash)
	_check(_style_of(plain, 0) == ex_id and _style_of(plain, 1) == ex_id, "型を書かない部隊は ex")
	var explicit := _fixture({"stage_style": "ex"})
	_play(explicit, TICKS)
	_check(explicit.checksum() == plain_hash, "\"ex\" と書いても書かないときと同じ照合値")
	# ex の動きは今までどおり：隊長が射程の所で止まり、近接の兵は隊形のまま立ち尽くす（#1800 の場面）。
	_check(plain_result.frozen_blades >= 4 and plain_result.chased == 0,
		"ex：近接の兵は今までどおり隊形のまま止まる（固まった回 %d）" % plain_result.frozen_blades)

	# (b) classic：止まり続ける兵がいない。近接の兵は追って戦い、射撃の兵は近づかれると下がる。
	var classic := _fixture({"stage_style": "classic"})
	_check(_style_of(classic, 0) == classic_id and _style_of(classic, 1) == classic_id, "戦闘の欄 classic が両軍の部隊に入る")
	var result := _play(classic, TICKS)
	print("  classic：固まった回 %d、攻撃した近接の兵 %d/4、追った兵 %d、下がった射撃の兵 %d/3、敵の体力の減り %.0f" % [
		result.frozen, result.blades_hit, result.chased, result.bows_escaped, result.enemy_hp_lost])
	print("  ex：固まった回 %d（近接 %d）、攻撃した近接の兵 %d/4、敵の体力の減り %.0f" % [
		plain_result.frozen, plain_result.frozen_blades, plain_result.blades_hit, plain_result.enemy_hp_lost])
	_check(result.frozen == 0, "classic：敵が届く所にいるのに5秒以上止まって攻撃もしない兵がいない（%d 回）" % result.frozen)
	_check(result.blades_hit >= 3 and result.chased >= 3, "classic：近接の兵が敵を追って攻撃する（攻撃 %d 人、追った %d 人）"
		% [result.blades_hit, result.chased])
	_check(result.bows_escaped >= 1, "classic：射撃の兵は近づかれると下がる（%d 人）" % result.bows_escaped)
	_check(result.enemy_hp_lost > plain_result.enemy_hp_lost,
		"classic の方が敵に多く当てる（%.0f > %.0f）" % [result.enemy_hp_lost, plain_result.enemy_hp_lost])
	# 新方式（"combat": "vt"）の戦闘でも、classic なら固まらない（敵を探すのは行動の回ごと）。
	var vt := _fixture({"stage_style": "classic", "vt": true})
	var vt_result := _play(vt, TICKS)
	_check(vt_result.frozen == 0 and vt_result.blades_hit >= 3,
		"新方式の classic でも固まる兵がいない（固まった回 %d、攻撃した近接の兵 %d）" % [vt_result.frozen, vt_result.blades_hit])
	var again := _fixture({"stage_style": "classic"})
	_play(again, TICKS)
	_check(again.checksum() == classic.checksum(), "classic も同じ種なら同じ結果になる")

	# (c) 指定の強さ：部隊 > 兵種 > 戦闘。
	var mixed := _fixture({"stage_style": "classic", "styles": ["", "ex"]})
	_check(_style_of(mixed, 0) == classic_id and _style_of(mixed, 1) == ex_id, "部隊の欄が戦闘の欄より強い")
	var by_type := _fixture({"foe_style": "classic"})
	_check(_style_of(by_type, 0) == ex_id and _style_of(by_type, 1) == classic_id, "隊長の兵種の欄が戦闘の既定より強い")
	var squad_over_type := _fixture({"stage_style": "ex", "foe_style": "classic", "styles": ["classic", "ex"]})
	_check(_style_of(squad_over_type, 0) == classic_id and _style_of(squad_over_type, 1) == ex_id, "部隊の欄が兵種の欄より強い")
	var type_over_stage := _fixture({"stage_style": "ex", "foe_style": "classic"})
	_check(_style_of(type_over_stage, 1) == classic_id, "兵種の欄が戦闘の欄より強い")
	# 知らない名前：日本語の問題として出し、動きは ex。
	var problems := MoveStyles.stage_problems({"move_style": "warp", "squads": [{"move_style": 3}]}, {})
	_check(problems.size() == 2 and String(problems[0]).contains("warp") and String(problems[0]).contains("動き方"),
		"知らない名前・文字でない値は日本語の問題になる（%s）" % str(problems))
	_check(MoveStyles.unit_problem("x", {"move_style": "warp"}).contains("warp") and MoveStyles.unit_problem("x", {}).is_empty(),
		"兵種の欄の知らない名前も問題になる")
	var stock: Dictionary = Loader.load_json("res://data/units.json")
	var own: Dictionary = stock.soldier.duplicate(true)
	own["name"] = "動き方の確かめ"
	var bad := Authoring._validate_unit_defs({"t1813_own": own.merged({"move_style": "warp"}, true)}, stock)
	var good := Authoring._validate_unit_defs({"t1813_own": own.merged({"move_style": "classic"}, true)}, stock)
	_check(bad.contains("warp") and good.is_empty(), "作品の兵種の検査でも知らない動き方が問題になる（%s／%s）" % [bad, good])
	var unknown := _fixture({"stage_style": "warp"})
	_check(_style_of(unknown, 0) == ex_id and _style_of(unknown, 1) == ex_id, "知らない名前の戦闘は ex で動く")

	# (d) 途中保存（F5）：classic の戦闘を途中で保存し、別に作った同じ戦闘へ読み戻して続けると同じになる。
	var original := _fixture({"stage_style": "classic"})
	var restored := _fixture({"stage_style": "classic"})
	if not _check(original.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存の準備ができる"):
		return
	for i in 12 * RATE:
		original.step()
	var bytes: PackedByteArray = original.capture_checkpoint()
	_check(not bytes.is_empty() and restored.restore_checkpoint(bytes), "classic の戦闘を途中保存して読み戻せる（%s）"
		% restored.checkpoint_problem)
	_check(_style_of(restored, 0) == classic_id, "読み戻した部隊の型は classic のまま")
	for i in 15 * RATE:
		original.step()
		restored.step()
	var same := original.checksum() == restored.checksum()
	for u in original.n:
		same = same and original.pos[u].distance_to(restored.pos[u]) < 0.0001 and absf(original.hp[u] - restored.hp[u]) < 0.0001
	_check(same and original.tick == restored.tick, "読み戻した戦闘を続けると、続けた戦闘と同じ位置・体力・照合値になる")
