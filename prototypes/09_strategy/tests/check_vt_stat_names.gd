# #1482 段階①「土台」：原作ヴァーレントゥーガと同じ能力の名前（attack・defense・move ほか）を受け付ける。
#   新しい名前だけの兵種が古い名前の兵種と同じ値・同じ戦闘になる、新しい欄が保存・読み直しで残る、
#   新方式（"combat": "vt"）の作品では speed を移動の速さとして読まない、を確かめる。計算の式は変えない。
# 使い方：godot --headless --path . --script res://tests/check_vt_stat_names.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")
const Growth := preload("res://scripts/growth.gd")
const Equipment := preload("res://scripts/strategy/scenario_equipment.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const NEW_FIELDS := {"mp": 30, "magic": 12, "magdef": 7, "dext": 9, "hprec": 1, "mprec": 2, "brave": 60,
	"consti": {"火": 3, "毒": 10}, "summon_max": 4, "custom": {"luck": 5}}
var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	data = Loader.load_all()
	_normalize()
	_growth_and_equipment()
	_battle_same()
	_vt_speed()
	_strategy_strength()
	_save_and_reopen()
	print("原作の能力の名前　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 古い名前の歩兵を、新しい名前だけで書き直した兵種（新しい欄つき）。
func _renamed(old: Dictionary) -> Dictionary:
	var out := {}
	for key: String in old:
		match key:
			"atk": out["attack"] = old[key]
			"def": out["defense"] = old[key]
			"speed": out["move"] = old[key]
			"move": out["movetype"] = old[key]
			_: out[key] = old[key]
	out.merge(NEW_FIELDS.duplicate(true), true)
	return out


func _same_stats(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["hp", "atk", "def", "speed", "move", "range", "cooldown", "radius"]:
		if a.get(key) != b.get(key):
			return false
	return true


# 読み替えの規則（新しい名前を優先、古い名前だけの兵種はそのまま、元の辞書は書き換えない）。
func _normalize() -> void:
	var old: Dictionary = data.units.soldier
	var renamed := _renamed(old)
	var keep := renamed.duplicate(true)
	var view := UnitStats.unit_def(renamed)
	_check(_same_stats(view, old), "新しい名前だけの兵種が古い名前と同じ値になる")
	_check(renamed == keep, "読み替えで作者の辞書を書き換えない")
	for key: String in NEW_FIELDS:
		_check(view.get(key) == NEW_FIELDS[key], "新しい欄 %s を捨てずに保持する" % key)
	_check(is_same(UnitStats.unit_def(old), old), "古い名前だけの兵種は同じ辞書のまま（照合値を変えない）")
	var both := old.merged({"attack": 99, "defense": 33}, true)
	var picked := UnitStats.unit_def(both)
	_check(picked.atk == 99 and picked.def == 33, "新しい名前と古い名前が両方あれば新しい名前を優先")
	_check(is_same(UnitStats.unit_def(view, true), view), "そろえた兵種をもう一度通しても変わらない")
	var units := Loader.units_for({"unit_defs": {"vt_soldier": renamed}})
	_check(_same_stats(units.vt_soldier, old) and _same_stats(units.soldier, old), "作品の兵種も units_for で読み替える")


# 成長（growth・growth_pct・growth_max・兵ごとの伸ばした分・battle_bonuses）と装備も新しい名前を受け付ける。
func _growth_and_equipment() -> void:
	var old := {"hp": 60, "atk": 14, "def": 4, "speed": 2.0, "growth": {"hp": 5, "atk": 2, "speed": 0.1},
		"growth_pct": {"def": 50}, "growth_max": {"atk": 30}}
	var renamed := {"hp": 60, "attack": 14, "defense": 4, "move": 2.0, "growth": {"hp": 5, "attack": 2, "move": 0.1},
		"growth_pct": {"defense": 50}, "growth_max": {"attack": 30}}
	var view := UnitStats.unit_def(renamed)
	_check(Growth.stats_at(view, 12) == Growth.stats_at(old, 12), "成長の表を新しい名前で書いても同じ能力")
	_check(Growth.stats_at(old, 12, {"growth": {"attack": 1}}) == Growth.stats_at(old, 12, {"growth": {"atk": 1}}),
		"人材の成長の上書きも新しい名前を受け付ける")
	_check(Growth.rank_bonus_problem({"attack": 2, "move": 0.5}).is_empty()
		and Growth.rank_bonus([1, 0, {"attack": 2, "move": 0.5}]) == Growth.rank_bonus([1, 0, {"atk": 2, "speed": 0.5}]),
		"兵ごとの伸ばした分も新しい名前を受け付ける")
	_check(Growth.normalize_ranks([[2, 0, {"attack": 3}]], 1) == [[2, 0, {"attack": 3}]], "兵ごとの伸ばした分は書いた名前のまま残す")
	_check(Equipment.bonuses_problem({"attack": 5, "defense": 2, "move": 0.5}).is_empty(), "装備・人材の能力補正も新しい名前を受け付ける")
	_check(not Equipment.bonuses_problem({"magic": 5}).is_empty(), "補正に未対応の能力は今どおり誤り")
	var gear := [{"name": "剣", "slot": "weapon", "bonuses": {"attack": 5}, "resist": {}}]
	var via_new := Equipment.apply(old, gear, {"defense": 2})
	var via_old := Equipment.apply(old, [{"name": "剣", "slot": "weapon", "bonuses": {"atk": 5}, "resist": {}}], {"def": 2})
	_check(via_new.atk == via_old.atk and via_new.def == via_old.def and via_new.atk == 19.0, "装備込みの能力が同じになる")


# 青の隊長（兵2人）と、動かない赤の的。units を差し替えて同じ戦闘になるかを見る。
func _fixture(units: Dictionary, rules: Dictionary) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, rules, data.objects)
	var blue := {"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0],
		"troops": [{"type": "soldier", "count": 2}]}
	var stage := {"_owners": ["captain", "enemy"], "squads": [blue,
		{"team": 1, "leader": "vt_dummy", "x": 12.0, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 41, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 120刻み攻めさせて、赤が受けたダメージと照合値を返す。
func _run_battle(units: Dictionary, rules: Dictionary) -> Array:
	var sim := _fixture(units, rules)
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var start: float = sim.hp[enemy]
	sim.order_attack(sim.stage_squad_ids[0], sim.stage_squad_ids[1])
	for i in 120:
		if sim.winner != -1:
			break
		sim.step()
	return [start - float(sim.hp[enemy]), sim.checksum()]


# 攻めさせて 60 刻み（まだ当たらない間）歩かせ、全員の位置を返す（ダメージの式に左右されない比べ方）。
func _run_moves(units: Dictionary, rules: Dictionary) -> PackedVector2Array:
	var sim := _fixture(units, rules)
	sim.order_attack(sim.stage_squad_ids[0], sim.stage_squad_ids[1])
	for i in 60:
		sim.step()
	return sim.pos


# 移動の命令で敵から離れる方へ60刻み歩かせ、青（隊長と兵2人）の位置を返す。
func _run_walk(units: Dictionary, rules: Dictionary) -> PackedVector2Array:
	var sim := _fixture(units, rules)
	sim.order_move(sim.stage_squad_ids[0], Vector2(2.5, 18.5))
	for i in 60:
		sim.step()
	return sim.pos.slice(0, 3)


func _units_with(soldier: Dictionary) -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["vt_dummy"] = data.units.soldier.merged({"name": "的", "hp": 5000}, true)
	units["soldier"] = soldier
	return units


# 旧方式：新しい名前だけの歩兵でも、古い名前の歩兵と同じ戦闘（ダメージ・照合値）になる。
func _battle_same() -> void:
	var plain := _run_battle(_units_with(data.units.soldier.duplicate(true)), data.rules)
	var renamed := _run_battle(_units_with(_renamed(data.units.soldier)), data.rules)
	_check(float(plain[0]) > 0.0 and plain == renamed, "新しい名前の兵種でも同じ戦闘になる（%s / %s）" % [str(plain), str(renamed)])


# 新方式の作品では speed は行動の速さ：移動には使わず、move（無ければ既定）を移動に使う。旧方式は今どおり。
func _vt_speed() -> void:
	var soldier: Dictionary = data.units.soldier
	var vt_view := UnitStats.unit_def({"hp": 60, "attack": 14, "speed": 250, "move": 2.0}, true)
	_check(vt_view.speed == 2.0 and vt_view.get(UnitStats.ACTION_SPEED) == 250, "新方式：move を移動の速さにし、speed は行動の速さとして別に持つ")
	var no_move := UnitStats.unit_def({"hp": 60, "attack": 14, "speed": 250}, true)
	_check(no_move.speed == UnitStats.DEFAULT_MOVE and no_move.move == "foot", "新方式：move が無ければ移動の速さは既定")
	_check(UnitStats.unit_def({"hp": 60, "atk": 14, "speed": 3.0}).speed == 3.0, "旧方式：speed は今どおり移動の速さ")
	_check(UnitStats.vt_combat({"combat": "vt"}) and UnitStats.vt_combat({"rules": {"combat": "vt"}})
		and not UnitStats.vt_combat({}), "作品の combat を読む")
	var vt_units := Loader.units_for({"combat": "vt", "unit_defs": {"vt_fast": {"name": "速", "hp": 60, "attack": 14, "speed": 250}}})
	_check(vt_units.vt_fast.speed == UnitStats.DEFAULT_MOVE and vt_units.soldier.speed == UnitStats.DEFAULT_MOVE,
		"新方式の作品は units_for でも speed を移動に読まない")
	# 戦闘：新方式の rules で、行動の速さ 250・move 2.0 の歩兵は、旧方式の speed 2.0 の歩兵と同じ動き。
	var vt_rules: Dictionary = data.rules.duplicate(true)
	vt_rules["combat"] = "vt"
	var vt_soldier := _renamed(soldier)
	vt_soldier["speed"] = 250
	var units := _units_with(vt_soldier)
	units["vt_dummy"]["move"] = soldier.speed
	units["vt_dummy"]["movetype"] = soldier.move
	# 段階②a（#1482）から新方式はダメージの式が、段階②b から狙いを決める間（行動のゲージ）が変わるので、
	# 敵から離れる移動の命令で歩いた青の位置だけを比べる。
	var old_run := _run_walk(_units_with(soldier.duplicate(true)), data.rules)
	var vt_run := _run_walk(units, vt_rules)
	_check(old_run == vt_run, "新方式の戦闘で speed（行動の速さ）が移動の速さにならない（%s / %s）" % [str(old_run), str(vt_run)])
	var authored := {"attack": 1, "speed": 250}
	_check(UnitStats.authored_key(authored, "atk") == "attack" and UnitStats.authored_key(authored, "speed", true) == "move"
		and UnitStats.authored_key({"speed": 2.0, "move": "foot"}, "speed") == "speed"
		and UnitStats.move_type_key({"move": 2.0}) == "movetype" and UnitStats.move_type_key({"move": "foot"}) == "move",
		"兵種の編集画面は作者が書いた名前へ書き戻す")


# 戦略の強さの見積もりも、新しい名前の兵種で同じになる。
func _strategy_strength() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	doc["unit_defs"] = {"vt_soldier": _renamed(data.units.soldier)}
	var core = Strategy.make_core(doc)
	_check(core.unit_strength("vt_soldier") == core.unit_strength("soldier") and core.unit_strength("soldier") > 0.0,
		"強さの見積もりが同じ")


# 作品の保存と読み直しで、新しい名前と新しい欄がそのまま残る（検査も通る）。
func _save_and_reopen() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	var unit := _renamed(data.units.soldier)
	unit["name"] = "原作名の歩兵"
	doc["unit_defs"] = {"vt_soldier": unit}
	var problem := Document.validate(doc)
	_check(problem.is_empty(), "新しい名前・新しい欄の兵種で作品の検査が通る　%s" % problem)
	var bad := doc.duplicate(true)
	bad.unit_defs.vt_soldier["attack"] = -5
	_check("vt_soldier" in Document.validate(bad), "新しい名前の値も今と同じ範囲で確かめる")
	var vt_doc := doc.duplicate(true)
	vt_doc["combat"] = "vt"
	vt_doc.unit_defs.vt_soldier["speed"] = 250
	_check(Document.validate(vt_doc).is_empty(), "新方式の作品では speed 250（行動の速さ）でも移動の範囲で止めない")
	var saver := Document.new()
	saver.data = doc
	var path := "user://check-vt-stat-names-%d.json" % Time.get_ticks_usec()
	var reopened := Document.new()
	var ok := saver.save(path) == OK and reopened.open(path) == OK
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	# JSON では数がすべて小数になるので、同じ形に直して比べる。
	var expected: Variant = JSON.parse_string(JSON.stringify(doc.unit_defs))
	_check(ok and reopened.data.unit_defs == expected, "保存・読み直しで兵種の新しい名前と新しい欄が残る　%s" % (
		JSON.stringify(reopened.data.get("unit_defs")) if ok else "保存できない"))
	if ok:
		var units := Loader.units_for(reopened.data)
		_check(_same_stats(units.vt_soldier, data.units.soldier), "読み直した兵種も同じ値で戦闘に渡る")


func _check(ok: bool, label: String) -> bool:
	print(("ok " if ok else "NG ") + label)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok
