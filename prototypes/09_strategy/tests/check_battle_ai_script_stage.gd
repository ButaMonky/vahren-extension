# 戦略の戦闘への AI ファイルのつなぎ（#2438 段階2、docs/codex/tasks/BATTLE-AI-SCRIPT.md §9）を画面なしで確かめる。
#   ・勢力の ai_script が、その軍の陣営の ai_scripts に入る。拠点の戦闘の設定（ai_script_attack / defend）が勢力より優先。
#   ・空なら入れない。プレイヤーが操作する側には入れない。欄の無い古い作品はそのまま読める。
#   ・勢力の編集画面の欄と拠点の戦闘の設定の欄が値を保存し、空にすると欄ごと消える。
#   ・書き出しで Lua ファイルが assets に入り、開き直すとその場所に戻る。
# 使い方：godot --headless --path . --script res://tests/check_battle_ai_script_stage.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const FactionEditor := preload("res://scripts/strategy/scenario_faction_editor.gd")
const Ai := preload("res://scripts/battle_ai_script.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _core(data: Dictionary):
	var core = Strategy.make_core(data)
	core.new_game(2438)
	return core


# blue（pilot の勢力）が workshop_east（red の拠点）を攻める戦い。
func _stage(data: Dictionary, side: String) -> Dictionary:
	var core = _core(data)
	var attack: Dictionary = core.make_attack(["pilot"], "workshop_east")
	return Battle.build_stage(core, attack, side)


func _run() -> void:
	var base_data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	# 欄の無い古い作品：入らない
	var plain := _stage(base_data.duplicate(true), "attack")
	_check(not plain.has(Ai.FIELD) and not plain.has(Ai.ROOT_FIELD), "欄が無ければ ai_scripts を入れない")
	# 勢力の設定
	var data := base_data.duplicate(true)
	for f: Dictionary in data.factions:
		if f.id == "blue":
			f["ai_script"] = "ai/blue.lua"
		if f.id == "red":
			f["ai_script"] = "ai/red.lua"
	var cpu_vs_cpu := _stage(data, "")
	_check(cpu_vs_cpu.get(Ai.FIELD, {}) == {"0": {"path": "ai/blue.lua"}, "1": {"path": "ai/red.lua"}},
		"勢力の ai_script が攻め手(0)・守り手(1)に入る")
	var attack_side := _stage(data, "attack")
	_check(attack_side.get(Ai.FIELD, {}) == {"1": {"path": "ai/red.lua"}}, "プレイヤーが攻め手なら攻め手には入れない")
	var defend_side := _stage(data, "defend")
	_check(defend_side.get(Ai.FIELD, {}) == {"1": {"path": "ai/blue.lua"}}, "プレイヤーが守り手なら、CPU の攻め手は陣営1に入る（プレイヤーが常に0）")
	# 拠点の戦闘の設定が勝つ・空欄は勢力へ
	for b: Dictionary in data.bases:
		if b.id == "workshop_east":
			b["ai_script_defend"] = "ai/east_defend.lua"
			b["ai_script_attack"] = ""
	var overridden := _stage(data, "")
	_check(overridden.get(Ai.FIELD, {}) == {"0": {"path": "ai/blue.lua"}, "1": {"path": "ai/east_defend.lua"}},
		"拠点の上書きが勢力より優先。空欄の側は勢力の設定")
	# 作品フォルダー
	var core = _core(data)
	core.portable_work = {"path": "/tmp/work_x/scenario.json"}
	var attack: Dictionary = core.make_attack(["pilot"], "workshop_east")
	var rooted: Dictionary = Battle.build_stage(core, attack, "")
	_check(rooted.get(Ai.ROOT_FIELD, "") == "/tmp/work_x", "作品フォルダーを _ai_script_root に入れる")
	await _check_editors(base_data.duplicate(true))
	await _check_export(base_data.duplicate(true))
	print("戦略の戦闘への AI ファイル　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check_editors(data: Dictionary) -> void:
	root.size = Vector2i(1920, 1080)
	var work := Author.new()
	work.data = data
	var editor := FactionEditor.new()
	editor.document = work
	root.add_child(editor)
	editor.popup_centered()
	await process_frame
	var field := editor.find_child("StrategyFactionAiScript", true, false) as LineEdit
	if not _check(field != null, "勢力の編集画面に AI ファイルの欄がある"):
		editor.free()
		return
	_check(not work.data.factions[0].has("ai_script"), "開いただけでは欄を書き足さない")
	field.text = " ai/hold.lua "
	field.text_changed.emit(field.text)
	_check(work.data.factions[0].get("ai_script") == "ai/hold.lua", "入力が勢力の ai_script に保存される")
	field.text = ""
	field.text_changed.emit("")
	_check(not work.data.factions[0].has("ai_script"), "空にすると欄ごと消える")
	editor.free()


func _check_export(data: Dictionary) -> void:
	var folder := "user://ai-script-export-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var lua := ProjectSettings.globalize_path(folder).path_join("mine.lua")
	var file := FileAccess.open(lua, FileAccess.WRITE)
	file.store_string("function on_start(ai) end\n")
	file.close()
	var doc := Author.new()
	doc.data = data
	doc.data.factions[0]["ai_script"] = lua
	doc.data.bases[0]["ai_script_attack"] = lua
	var target := ProjectSettings.globalize_path(folder).path_join("out")
	if not _check(doc.export_portable(target) == OK, "AI ファイルのある作品を書き出せる"):
		print(doc.problem)
		return
	var packed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(target.path_join("シナリオ.json"))) \
		if FileAccess.file_exists(target.path_join("シナリオ.json")) else {}
	var packed_path := String(packed.get("factions", [{}])[0].get("ai_script", "")) if not packed.is_empty() else ""
	_check(packed_path.begins_with("./assets/") and packed_path.ends_with(".lua"), "勢力の AI ファイルは ./assets/ の相対参照になる")
	_check(packed_path.is_empty() or FileAccess.file_exists(target.path_join(packed_path.trim_prefix("./"))),
		"Lua ファイルが assets に入る")
	var reopened := Author.new()
	if _check(reopened.open(target.path_join("シナリオ.json")) == OK, "書き出した作品を開き直せる"):
		_check(String(reopened.data.factions[0].get("ai_script", "")) == target.path_join(packed_path.trim_prefix("./")),
			"開き直すと Lua ファイルの場所に戻る")
