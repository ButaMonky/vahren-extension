extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const BEFORE := "maps/st_field.json"
const AFTER := "maps/st_castle.json"
const TARGET := "pass"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/bridge_repair.json")
	var receiver: Dictionary
	for base: Dictionary in doc.bases:
		if base.id == TARGET:
			receiver = base
			base.maps = {"default": BEFORE, "winter": "maps/st_field_winter.json", "chapter:rebuilt": AFTER}
	var core = Strategy.make_core(doc)
	core.new_game(939)
	_check(_stage_map(core) == BEFORE, "工事前は通常の地図で出撃する")
	_check(not _effect(core, 'redevelop_town("pass", "新しい町", "city")\nset_battlefield("pass", "missing")')
		and core.bases[TARGET].name == receiver.name, "存在しない戦場が混ざった効果全体を取り消す")
	_check(_effect(core, 'redevelop_town("pass", "新しい町", "city")\nset_battlefield("pass", "rebuilt")')
		and core.bases[TARGET].name == "新しい町" and _stage_map(core) == AFTER,
		"章から拠点名と次の出撃の地図を変更する")
	_check(not receiver.has("chapter_battlefield"), "作者の原本に選択状態を残さない")
	var restored = Strategy.make_core(doc)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	_check(restored.from_dict(saved).is_empty() and _stage_map(restored) == AFTER, "保存を開くと次の出撃も新しい地図になる")
	_check(Battle.map_for_base(restored.bases[TARGET], "winter") == AFTER,
		"章で指定した戦場は季節別の設定に優先する")
	var corrupted := saved.duplicate(true)
	for base: Dictionary in corrupted.bases:
		if base.id == TARGET:
			base.maps["chapter:rebuilt"] = BEFORE
	_check(not restored.from_dict(corrupted).is_empty() and _stage_map(restored) == AFTER,
		"元作品と違うファイルへの参照を読み込まない")
	_check(_effect(restored, 'set_battlefield("pass", "")') and _stage_map(restored) == BEFORE,
		"通常の地図の選択に戻せる")
	_check(Battle.map_for_base(restored.bases[TARGET], "winter") == "maps/st_field_winter.json",
		"解除すると元の季節別地図を選ぶ")
	_check(_effect(restored, 'set_battlefield("pass", "rebuilt")\nset_battlefield("pass", "")')
		and _stage_map(restored) == BEFORE, "同じ場面の変更を記述順に反映する")
	print("章の戦場差し替え 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _stage_map(core) -> String:
	return Battle.build_stage(core, {"from": "port", "to": TARGET, "seed": 1, "attackers": [], "defenders": []}, "attack").map


func _effect(core, source: String) -> bool:
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	return flow.start({"id": "test", "name": "再開発", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "end"},
		{"id": "end", "kind": "end", "text": "完了"},
	]})


func _check(ok: bool, line: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + line)
