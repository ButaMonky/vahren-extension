# #1350：拠点の「目印の部隊を倒す」で、通常の出撃の戦場にその目印の部隊がいないとき、作品の検査で「注意」を出す。
# 条件は消さず、保存・配布は止めない。「人材を倒す」には出さない。通常出撃で作る部隊の目印と照合する。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const Objectives := preload("res://scripts/battle_objectives.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORKSHOP := "res://data/strategy/city_workshop.json"
const TARGET_BASE := "workshop_city"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data: Dictionary = Loader.load_json(WORKSHOP)
	_check(_mark_rows(Inspector.inspect(data)).is_empty(), "勝ち条件のない見本には注意を出さない")
	var base := _base(data, TARGET_BASE)
	var person: String = data.persons[0].id
	base[Objectives.BASE_FIELD] = [{"kind": "defeat", "person": person, "winner": "attack"},
		{"kind": "defeat", "mark": "存在しない隊長", "winner": "attack"}]
	var rows := _mark_rows(Inspector.inspect(data))
	_check(rows.size() == 1, "目印の条件だけを1件示し、人材を倒す条件には出さない")
	if rows.size() == 1:
		var message := String(rows[0].message)
		_check("拠点「%s」" % base.name in message and "2 番目" in message and "目印「存在しない隊長」" in message
			and "目印が付かない" in message, "対象の拠点・何番目・目印名・理由を示す：" + message)
		_check(Inspector.severity_of(rows[0]) == "warning" and rows[0].route == "base" and rows[0].id == TARGET_BASE
			and rows[0].objective_index == 1, "注意として、その拠点を開ける行にする")
	_check(Inspector.export_problem(data).is_empty(), "注意だけなので配布の書き出しは止めない")

	# 保存と再読込で条件を消さず、注意も同じく出る。
	var path := "user://issue-1350-%d.json" % Time.get_ticks_usec()
	var doc := Document.new()
	doc.data = data
	_check(doc.save(path) == OK, "目印の条件があっても保存できる：" + doc.problem)
	var reopened := Document.new()
	_check(reopened.open(path) == OK, "厳格な再読込も通る：" + reopened.problem)
	var kept: Array = _base(reopened.data, TARGET_BASE).get(Objectives.BASE_FIELD, [])
	_check(kept.size() == 2 and kept[1].get("mark") == "存在しない隊長", "保存後も条件をそのまま保つ")
	_check(_mark_rows(Inspector.inspect(reopened.data)).size() == 1, "再読込した作品でも同じ注意を出す")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	# 「人材を倒す」に変えると注意が消える。
	kept[1] = {"kind": "defeat", "person": person, "winner": "defend"}
	_check(_mark_rows(Inspector.inspect(reopened.data)).is_empty(), "人材を倒す条件に変えると注意が消える")

	# 実際の通常出撃で作る部隊にも目印はなく、検査が照合する目印の一覧と一致する。
	var core = StrategyData.make_core()
	core.new_game(690)
	core.bases["b15"][Objectives.BASE_FIELD] = [{"kind": "defeat", "mark": "boss", "winner": "attack"}]
	var stage := StrategyBattle.build_stage(core, core.make_attack(["p01"], "b15"), "attack")
	var marks := {}
	for squad: Dictionary in stage.squads:
		if squad.has("mark"):
			marks[squad.mark] = true
	_check(stage.get(Objectives.RULE_FIELD, []).size() == 1 and marks == Objectives.sortie_marks(core.bases["b15"]),
		"通常出撃の部隊の目印と、検査で照合する目印が同じ")
	var scenario: Dictionary = core.scenario.duplicate(true)
	_base(scenario, "b15")[Objectives.BASE_FIELD] = [{"kind": "defeat", "mark": "boss", "winner": "attack"}]
	rows = _mark_rows(Inspector.inspect(scenario))
	_check(rows.size() == 1 and rows[0].id == "b15", "同じ作品の検査でも、その拠点に注意を出す")
	print("勝ち条件の目印が戦場にいない注意（#1350）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _base(data: Dictionary, id: String) -> Dictionary:
	for entry: Dictionary in data.bases:
		if entry.id == id:
			return entry
	return {}


func _mark_rows(found: Array[Dictionary]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for issue: Dictionary in found:
		if "の部隊を倒す）は成立しません" in String(issue.get("message", "")):
			rows.append(issue)
	return rows


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗：", label)
	return ok
