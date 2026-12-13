# #1493 原作式の技 段階2：弾の基本（docs/codex/tasks/CLASSIC-SKILL.md §2）。自作の数値だけを使う。
#   入口から辿れる部品に番号を振る（別の技の部品・輪）、C++ へ渡す形、射程、
#   戦闘で弓兵の原作式の矢が飛んで当たる、弾が画面用に取れる、部品が読めない技は普通の兵として出る。
# 使い方：godot --headless --path . --script res://tests/check_classic_missile.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Sample := preload("res://tests/check_classic_skill.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	_resolve()
	_native_shape()
	if _check(ClassDB.class_has_method("BattleNative", "supports_classic_skill"), "戦闘ライブラリが原作式の技に対応している"):
		data = Loader.load_all()
		_battle_arrow()
		_unreadable_skill()
	print("check_classic_missile: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func arrow() -> Dictionary:
	return {"name": "試しの矢", "kind": "classic", "entry": "shot",
		"parts": {"shot": {"func": "missile", "str": {"type": "attack", "pct": 100}, "check": 256, "range": 320,
			"speed": 10, "w": 8, "h": 8}}}


func _resolve() -> void:
	var skills := {"bolt": Sample.bolt(), "slash_kit": Sample.slash_kit()}
	var flat := Classic.resolve(skills.bolt, "bolt", skills)
	_check(flat.get("entry") == 0 and (flat.get("parts", []) as Array).size() == 3, "入口から辿れる部品は3つ（別の技の部品も含む）")
	_check(flat.parts[0].get("note") == "矢をまっすぐ飛ばす" and flat.parts[2].get("func") == "sword", "番号は見つけた順（入口が0）")
	_check(flat.next == [[0, 0, [1]], [1, 0, [2]]], "つなぎは [部品, 一覧, 行き先] の番号：%s" % [flat.next])
	_check(is_equal_approx(float(flat.check), 300.0) and is_equal_approx(float(flat.range_min), 0.0), "入口の check と range_min")
	var loop := Sample.bolt()
	loop.parts.spark.next = ["shot", "bolt#spark"]
	var looped := Classic.resolve(loop, "bolt", {"bolt": loop})
	_check((looped.parts as Array).size() == 2 and looped.next[1] == [1, 0, [0, 1]], "輪は同じ番号を指す（自分の技ID#部品名も同じ）")
	var broken := Sample.bolt()
	broken.parts.spark.next = ["nothing"]
	_check(Classic.resolve(broken, "bolt", {"bolt": broken}).is_empty(), "参照の誤りがあれば空")
	var orderly := Sample.bolt()
	orderly.parts.shot["next2"] = ["spark"]
	var two := Classic.resolve(orderly, "bolt", {"bolt": orderly, "slash_kit": Sample.slash_kit()})
	_check([0, 1, [1]] in two.next, "next2 は一覧の番号 1")


func _native_shape() -> void:
	var part: Dictionary = Sample.bolt().parts.spark.duplicate(true)
	part["onehit"] = false
	var out := Classic.native_part(part, {"thunder": 3})
	_check(out.func == 2 and out.str_type == 1 and out.str_pct == 30, "func と威力の元は番号に直す")
	_check(out.get("bom") == true and out.get("next_last") == true and not out.has("onehit"), "真偽は true のものだけ渡す")
	_check(out.get("resize_w") == 4 and not out.has("note") and not out.has("next"), "段階4の欄（resize_w）は渡し、説明・参照は渡さない")
	var bolt_part := Classic.native_part(Sample.bolt().parts.shot, {"thunder": 3})
	_check(bolt_part.attr == 3 and Classic.native_part({"attr": "nope"}, {}).attr == -1, "属性は名前の表で番号に（無い名前は −1）")
	_check(is_equal_approx(Classic.reach_tiles(Sample.bolt()), 300.0 / 32.0), "射程は入口の check ÷ 32（マス）")
	_check(is_equal_approx(Classic.reach_tiles(Sample.slash_kit()), 80.0 / 32.0), "check が無ければ range")


func _types() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["cm_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	units["cm_archer"] = data.units.archer.merged({"name": "原作式の弓", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	return units


func _battle(skill: Dictionary, classic: Dictionary) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var archer := {"team": 0, "leader": "cm_archer", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
		"leader_skill": skill}
	if not classic.is_empty():
		archer["leader_classic"] = classic
	var dummy := {"team": 1, "leader": "cm_dummy", "x": 11, "y": 8, "facing": [-1, 0], "hold": true, "troops": []}
	var stage := {"_owners": ["cm_a", "cm_b"], "_attack_team": 0, "squads": [archer, dummy],
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, _types(), rules, 43, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _battle_arrow() -> void:
	var skill := arrow()
	var sim := _battle(skill, Classic.resolve(skill, "cm_arrow", {"cm_arrow": skill}))
	_check(sim.classic_enabled, "原作式の技を持つ型が登録された")
	var archer: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var hits := 0
	var seen_shot := false
	var shape_ok := true
	for i in 150:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		if not shots.is_empty():
			seen_shot = true
			shape_ok = shape_ok and shots.size() % 8 == 0 and int(shots[7]) == archer and is_equal_approx(shots[5], 8.0)
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == 0 and int(ev[k + 1]) == archer:
				hits += 1
	_check(seen_shot, "弾が画面用に取れる")
	_check(shape_ok, "弾は 8 つ組（部品・位置・向き・幅・高さ・撃った人）")
	_check(hits >= 2, "原作式の矢が5マス先の的に当たる（%d 回）" % hits)


func _unreadable_skill() -> void:
	var skill := arrow()
	var sim := _battle(skill, {})
	_check(not sim.classic_enabled, "部品を読めない技は登録しない（普通の兵として出る）")
	for i in 30:
		sim.step()
	_check(true, "部品を読めない技でも戦闘は進む")
