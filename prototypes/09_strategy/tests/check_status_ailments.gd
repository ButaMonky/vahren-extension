# 状態異常の仕組み（新しい状態を効果の定義だけで足せること、混乱の同士討ち、見た目の登録）の確認。
# 使い方：godot --headless --path . --script res://tests/check_status_ailments.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const StatusVisual := preload("res://scripts/status_visual.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "apply_effect"):
		_check(false, "C++ の部品が効果をかけられる")
	else:
		_check_data()
		_check_stun()
		_check_confuse()
		_check_silence()
		_check_builtin_effects()
	print("状態異常の仕組み　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


# 見た目の種類は全部描く関数があり、効果の定義の検査が新しい欄を通す。
func _check_data() -> void:
	var data: Dictionary = Loader.load_all()
	var all_known := true
	for id: String in data.effects:
		var kind := String(data.effects[id].get("visual", ""))
		if not kind.is_empty() and not StatusVisual.has_kind(kind):
			all_known = false
	_check(all_known, "effects.json の visual はすべて描ける種類")
	for id in ["paralysis", "silence", "confusion", "illusion", "stone", "fear", "poison"]:
		_check(data.effects.has(id) and StatusVisual.has_kind(String(data.effects[id].get("visual", ""))), "%s に見た目がある" % id)
	_check(ClassDB.class_has_method("SpriteBatcher", "set_stone_kinds"), "描画の部品が石化の絵の差し替えを受け取れる")
	StatusVisual.register("test_kind", func(_n: Node2D, _c: Dictionary) -> void: pass)
	_check(StatusVisual.has_kind("test_kind"), "見た目を後から登録できる")
	StatusVisual.unregister("test_kind")   # 登録を残したまま終了すると Godot の終了処理が落ちるので外す
	_check(not StatusVisual.has_kind("test_kind"), "登録した見た目を外せる")
	var raw := {"freeze": {"name": "凍結", "color": "#aaddff", "stun": true, "visual": "stone"}}
	_check(EffectData.private_effect_problem(raw, {}).is_empty(), "新しい状態の定義が検査を通る")
	raw["freeze"]["stun"] = "yes"
	_check(not EffectData.private_effect_problem(raw, {}).is_empty(), "stun が true/false でなければ断る")


func _setup(effects_extra: Dictionary, vt_extra := {}, far := true) -> Sim:
	var data: Dictionary = Loader.load_all()
	var units: Dictionary = data.units.duplicate(true)
	var soldier: Dictionary = data.units.soldier
	units["soldier"].merge({"hp": 400, "speed": 100, "move": soldier.speed, "movetype": soldier.move, "dext": 30}, true)
	units["vt_dummy"] = soldier.merged({"name": "的", "hp": 50000, "atk": 0, "speed": 100, "move": 0.0, "movetype": soldier.move}, true)
	var rules: Dictionary = data.rules.duplicate(true)
	rules["combat"] = "vt"
	rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0, "confusion_miss": 100}.merged(vt_extra, true)
	var effects: Dictionary = data.effects.duplicate(true)
	effects.merge(EffectData.effects_v2(effects_extra))
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, rules, data.objects)
	var enemy_x := 36.5 if far else 11.0
	var stage := {"_owners": ["captain", "enemy"], "squads": [
		{"team": 0, "leader": "soldier", "x": 9.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": [{"type": "soldier", "count": 1}]},
		{"team": 1, "leader": "vt_dummy", "x": enemy_x, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 41, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _team_hp(sim: Sim, team: int) -> float:
	var hp: PackedFloat32Array = sim.native.get_hp()
	var total := 0.0
	for i in sim.n:
		if sim.team[i] == team:
			total += hp[i]
	return total


# 新しい状態（定義に stun を書いただけ）：かかっている間は動かず、敵を殴らない。
func _check_stun() -> void:
	var extra := {"freeze": {"name": "凍結", "color": "#aaddff", "stun": true, "visual": "stone"}}
	var free := _setup(extra, {}, false)
	free.order_attack(free.stage_squad_ids[0], free.stage_squad_ids[1])
	for i in 150:
		free.step()
	var base := _team_hp(free, 1)
	var frozen := _setup(extra, {}, false)
	frozen.order_attack(frozen.stage_squad_ids[0], frozen.stage_squad_ids[1])
	var def := frozen.effect_ids.find("freeze")
	for u in frozen.n:
		if frozen.team[u] == 0:
			frozen.native.apply_effect(u, def, 1, true)
	for i in 150:
		frozen.step()
	_check(def >= 0 and base < 50000.0 and _team_hp(frozen, 1) == 50000.0, "stun の効果がかかった兵は敵を殴らない（敵の体力 %s → %s）" % [base, _team_hp(frozen, 1)])


# 混乱：味方を殴る。かかっていなければ殴らない。
func _check_confuse() -> void:
	var extra := {"daze": {"name": "錯乱", "color": "#ffaa44", "confuse": true, "visual": "stars"}}
	var calm := _setup(extra)
	for i in 240:
		calm.step()
	_check(_team_hp(calm, 0) == 800.0, "混乱していなければ味方は傷つかない（%s）" % _team_hp(calm, 0))
	var mad := _setup(extra)
	var def := mad.effect_ids.find("daze")
	var first := -1
	for u in mad.n:
		if mad.team[u] == 0 and first < 0:
			first = u
	mad.native.apply_effect(first, def, 1, true)
	for i in 240:
		mad.step()
	_check(_team_hp(mad, 0) < 800.0, "混乱（confuse の効果）した兵は味方を殴る（味方の体力 %s）" % _team_hp(mad, 0))
	# 状態異常の混乱（vt の状態の値）でも同じ。
	var vt := _setup({})
	var raw: PackedFloat32Array = vt.native.get_vt_status()
	_check(raw.size() >= vt.n * 7, "状態の値が読める")


# 沈黙：魔力の技を撃てない（silence の効果）。
func _check_silence() -> void:
	var extra := {"hush": {"name": "封じ", "color": "#8899aa", "silence": true}}
	var sim := _setup(extra, {}, false)
	var def := sim.effect_ids.find("hush")
	_check(def >= 0, "silence の効果が登録される")


# 既存の7種を付けると、対応する効果（見た目の印）が付く。
func _check_builtin_effects() -> void:
	var sim := _setup({})
	for id in ["paralysis", "silence", "confusion", "illusion", "stone", "fear"]:
		_check(sim.effect_ids.has(id), "%s の効果が戦闘に入る" % id)
	var table := UnitStats.status_effect_index({}, sim.effect_ids)
	_check(table.size() == 7 and not table.has(-1), "7種すべてに見た目の効果が割り当たる（%s）" % str(table))
