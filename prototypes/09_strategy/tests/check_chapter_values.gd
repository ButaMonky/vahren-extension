# 章をまたぐ記録の読み書き・保存・取り消しを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/bridge_repair.json")
	var core = Strategy.make_core(doc)
	core.new_game(937)
	var saved_before: Dictionary = core.to_dict().duplicate(true)
	_check(not saved_before.has("chapter_values"), "値のない戦略は従来の保存形式を使う")
	var set_source := 'set_chapter_value("同盟", "北岬")\nset_chapter_value("回数", 2)\nset_chapter_value("警告", false)\nset_chapter_value("回数", chapter_value("回数") + 1)'
	_check(_effect(core, set_source, 'return chapter_value("同盟") == "北岬" and chapter_value("回数") == 3 and chapter_value("警告") == false'),
		"文字列・整数・偽を記録し、同じLuaと次の自動分岐に渡す")
	if not core.to_dict().has("chapter_values"):
		_check(false, "記録を戦略の保存に含める")
		_finish()
		return
	_check(_effect(core, 'clear_chapter_value("警告")', 'return chapter_value("警告") == nil'),
		"消した記録は偽と区別できる")
	_check(not _effect(core, 'set_chapter_value("回数", 20)\nset_chapter_value("不正", {})')
		and core.chapter_values.get("回数") == 3, "不正な型を含む章の変更を一括で取り消す")
	_check(not _effect(core, 'set_chapter_value("回数", 1.25)') and core.chapter_values.get("回数") == 3,
		"小数は拒否する")
	_check(not _effect(core, 'set_chapter_value("回数", 4)\nset_base_visible("missing", false)')
		and core.chapter_values.get("回数") == 3, "同じ処理の別の不正操作でも記録を取り消す")
	var denied: Variant = Flow.evaluate_condition('set_chapter_value("回数", 9)\nreturn true', {"world": _facts(core)})
	_check(denied is String and core.chapter_values.get("回数") == 3, "条件から戦略セーブの値を書けない")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var restored = Strategy.make_core(doc)
	_check(restored.from_dict(saved).is_empty() and typeof(restored.chapter_values.get("回数")) == TYPE_INT
		and _effect(restored, 'set_chapter_value("再開した", true)', 'return chapter_value("回数") == 3 and chapter_value("同盟") == "北岬"'),
		"別の章で保存を読み直しても整数の型と値を使える")
	var malformed := saved.duplicate(true)
	malformed.chapter_values["回数"] = 1.0e100
	_check(not restored.from_dict(malformed).is_empty() and restored.chapter_values.get("回数") == 3,
		"保存された範囲外の数値を拒否し現在の進行を残す")
	var large := ""
	for i in 129:
		large += 'set_chapter_value("記録%d", true)\n' % i
	_check(not _effect(restored, large) and not restored.chapter_values.has("記録0"), "記録数の上限を超えると一括で拒否する")
	_check(restored.from_dict(saved_before).is_empty() and restored.chapter_values.is_empty(),
		"記録欄のない旧セーブも開ける")
	core.new_game(938)
	_check(core.chapter_values.is_empty(), "新しいプレイに以前の記録を持ち越さない")
	_finish()


func _facts(core) -> Dictionary:
	var stored: Variant = core.get("chapter_values")
	return {"chapter_values": stored if stored is Dictionary else {}}


func _effect(core, source: String, expected := "return true") -> bool:
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = _facts.bind(core)
	return flow.start({"id": "test", "name": "章", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "branch"},
		{"id": "branch", "kind": "branch", "lua": expected, "yes": "ok", "no": "bad"},
		{"id": "ok", "kind": "end", "text": "成功"},
		{"id": "bad", "kind": "end", "text": "失敗"},
	]}) and flow.current_id == "ok"


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)


func _finish() -> void:
	print("章の記録 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
