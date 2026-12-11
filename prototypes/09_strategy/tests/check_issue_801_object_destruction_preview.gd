# 同じ破壊条件の個別下見・全体下見・試験戦闘を照合する。
extends SceneTree

const Board := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const CONDITIONAL := "入口が壊れた感触"
const TIMED := "別時刻の段差"
const TARGET := "入口の雪だるま"
const OTHER := "奥の雪だるま"
const CONDITIONAL_CELL := Vector2i(10, 3)
const TIMED_CELL := Vector2i(11, 3)
const DELTA := 3
const BASE_HEIGHT := 4
const PROFILE_PREFIX := "vahren-object-preview-"
const PROFILE_ARG := "object_preview_profile="

var passed := 0
var failed := 0
var profile_arg := ""


class TrialEditor extends "res://scripts/editor/editor_main.gd":
	var launch_args := PackedStringArray()

	# 起動引数を受け取り、試験側が画面なしの戦闘プロセスへ渡す。
	func _launch_test_battle(args: PackedStringArray) -> int:
		launch_args = args.duplicate()
		return 1


# ゲームの初期化が終わってから作者側または戦闘側を起動する。
func _initialize() -> void:
	_run.call_deferred()


# エディターと試験戦闘の両プロセスを、他のセーブデータがない専用領域で動かす。
func _run() -> void:
	var trial := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(PROFILE_ARG):
			profile_arg = arg
		elif arg.begins_with("editor_preview="):
			trial = true
	if profile_arg.is_empty() and not trial:
		_run_isolated()
		return
	var expected := Marshalls.base64_to_utf8(profile_arg.trim_prefix(PROFILE_ARG)).replace("\\", "/")
	var actual := OS.get_user_data_dir().replace("\\", "/")
	if not expected.get_file().begins_with(PROFILE_PREFIX) or not actual.to_lower().begins_with(expected.to_lower() + "/"):
		push_error("試験専用のプロフィールを確認できません")
		quit(1)
		return
	if trial:
		await _trial()
	else:
		await _editor()
	print("OBJECT_PREVIEW_COUNTS=%d,%d" % [passed, failed])
	quit(int(failed != 0))


# 子プロセスにだけユーザー領域を分離し、試験全体の結果を表示する。
func _run_isolated() -> void:
	var profile := OS.get_temp_dir().path_join(PROFILE_PREFIX + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(profile) != OK:
		push_error("試験用のプロフィールを作れません")
		quit(1)
		return
	var original := {}
	for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
		original[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	var command := PackedStringArray(["--headless", "--audio-driver", "Dummy",
		"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path,
		"--quit-after", "3600", "--", PROFILE_ARG + Marshalls.utf8_to_base64(profile)])
	_collect_child(command, "下見を含む試験が終了する")
	for key: String in original:
		if String(original[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, original[key])
	print("下見と試戦の照合　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 二つの下見を切り替え、下見の途中で試戦と作業保存へ渡す。
func _editor() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := TrialEditor.new()
	editor.files.recent_path = "user://object-preview-recent-%d.json" % OS.get_process_id()
	root.add_child(editor)
	await process_frame
	editor._open_dict(_board())
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(0)
	await process_frame
	var before: Dictionary = editor.map_for_save().duplicate(true)
	var base_cond: int = editor.map.h_at(CONDITIONAL_CELL)
	var base_timed: int = editor.map.h_at(TIMED_CELL)
	tool.seek(0.7)
	_check(tool._preview and not tool.ensemble_preview and editor.map.h_at(CONDITIONAL_CELL) == base_cond + DELTA
		and editor.map.h_at(TIMED_CELL) == base_timed and not tool._preview_runner.gimmicks[0].data.has("trigger"),
		"個別下見は選んだ台本だけを条件なしで再生する")
	_check(_target_is_intact(editor.map)
		and editor.map_for_save() == before, "個別下見で物の破壊や編集元への変更は起きない")

	var ensemble := editor.find_child("GimmickEnsemblePreview", true, false) as CheckButton
	if not _check(ensemble != null and ensemble.is_visible_in_tree(), "全体下見の切替が表示される"):
		return
	ensemble.button_pressed = true
	tool.seek(0.8)
	_check(tool.ensemble_preview and editor.map.h_at(CONDITIONAL_CELL) == base_cond
		and editor.map.h_at(TIMED_CELL) == base_timed + DELTA,
		"全体下見は時刻指定の段差だけを再生する")
	_check(tool._ensemble_notice.visible and "待機中" in tool._ensemble_notice.text
		and CONDITIONAL in tool._ensemble_notice.text, "条件付きの台本を名前付きの待機として案内する")
	tool.seek(0.0)
	_check(editor.map.h_at(TIMED_CELL) == base_timed, "巻き戻すと時刻指定の段差も戻る")
	tool.seek(0.8)
	var start: Button
	var band := editor.find_child("HeightMenuBar", true, false)
	if band != null:
		for child in band.get_children():
			if child is Button and child.text == "試験戦闘":
				start = child
				break
	if not _check(start != null and start.is_visible_in_tree(), "全体下見から試験戦闘を選べる"):
		return
	start.pressed.emit()
	var token := ""
	for arg: String in editor.launch_args:
		if arg.begins_with("editor_preview="):
			token = arg.trim_prefix("editor_preview=")
	if not _check(token.length() == 32 and token.is_valid_hex_number(), "試験戦闘の一時地図を出力する"):
		return
	var snapshot_path := "user://editor_preview_%s.json" % token
	var snapshot: Dictionary = Data.load_json(snapshot_path)
	_check(snapshot == JSON.parse_string(Board.dict_to_text(before)),
		"下見で変えた地形を混ぜず、元の配置とLua条件を試戦へ渡す")
	_run_trial(editor.launch_args)
	_check(not FileAccess.file_exists(snapshot_path), "試戦が一時地図を読み取って消費する")
	_check(tool._preview and tool.ensemble_preview and editor.map.h_at(TIMED_CELL) == base_timed + DELTA
		and _target_is_intact(editor.map),
		"試戦で壊れた物の状態は作者の下見に混ざらない")
	var path := "user://object-preview-%d.work.json" % OS.get_process_id()
	_check(editor.map_for_save() == before and editor._save(path), "試戦後も編集中の元の地図を保存する")
	ensemble.button_pressed = false
	if _check(editor._read_tab(path, false) >= 0, "地図を開き直す"):
		var reopened: Dictionary = JSON.parse_string(Board.dict_to_text(editor.map_for_save()))
		var expected: Dictionary = JSON.parse_string(Board.dict_to_text(before))
		_check(reopened == expected, "破壊前の配置・地形・条件が作業ファイルに残る")
	for file: String in [path, editor.files.recent_path]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	editor.queue_free()
	await process_frame


# 製品が作った起動引数を使い、表示と音なしで通常試戦のシーンを動かす。
func _run_trial(args: PackedStringArray) -> void:
	var command := PackedStringArray(["--headless", "--audio-driver", "Dummy",
		"--script", get_script().resource_path, "--quit-after", "1200"])
	for arg: String in args:
		if arg != "res://scenes/main.tscn":
			command.append(arg)
	command.append(profile_arg)
	_collect_child(command, "試験戦闘が破壊・待ち時間・一度の発動を検証して終了する")


# 終了コードと確認件数を受け取り、スクリプトの途中停止も失敗に含める。
func _collect_child(command: PackedStringArray, label: String) -> void:
	var output := []
	var result := OS.execute(OS.get_executable_path(), command, output, true)
	var log := "".join(output)
	var counts := RegEx.create_from_string("OBJECT_PREVIEW_COUNTS=([0-9]+),0").search(log)
	if _check(result == 0 and counts != null and not log.contains("SCRIPT ERROR") and not log.contains("\nERROR:"), label):
		passed += counts.get_string(1).to_int()
	else:
		print(log)


# 試戦の地図は通常の戦闘シーンが一時地図から読み取る。
func _trial() -> void:
	var battle := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	battle.paused = true
	root.add_child(battle)
	battle.set_process(false)
	await process_frame
	var sim = battle.sim
	if not _check(sim != null and sim.structures.list.size() == 2
		and sim.map.h_at(CONDITIONAL_CELL) == BASE_HEIGHT and sim.map.h_at(TIMED_CELL) == BASE_HEIGHT,
		"試戦の最初は地形が平らで、名前付きの二つの物が配置される"):
		battle.queue_free()
		return
	battle.paused = false
	var target := _item(sim.structures.list, TARGET)
	var other := _item(sim.structures.list, OTHER)
	if not _check(not target.is_empty() and not other.is_empty(), "試戦に同種で名前の異なる配置がある"):
		battle.queue_free()
		return
	while other.state != "broken" and sim.tick < 29 and sim.winner == -1:
		battle._process(sim.dt)
	_check(other.state == "broken" and target.state == "normal" and sim.battle_signals().is_empty(),
		"別の物を先に壊しても選んだ台本は発動しない")
	while target.state != "broken" and sim.tick < 65 and sim.winner == -1:
		battle._process(sim.dt)
	var broke: int = sim.tick
	_check(target.state == "broken" and sim.battle_signals().is_empty() and sim.map.h_at(CONDITIONAL_CELL) == BASE_HEIGHT,
		"選んだ物は壊れたが、待ち時間の前には台本が発動しない")
	for i in 6:
		battle._process(sim.dt)
	_check(sim.battle_signals().is_empty(), "遅延の途中では未発動")
	battle._process(sim.dt)
	_check(sim.tick == broke + 7 and sim.battle_signals() == ["OBJECT_PREVIEW_SIGNAL"], "破壊を読んだ後6刻みで合図を出す")
	for i in 18:
		battle._process(sim.dt)
	var triggered: Array = sim.gimmicks.gimmicks.filter(
		func(entry: Dictionary) -> bool: return entry.data.get("name") == CONDITIONAL)
	_check(triggered.size() == 1 and sim.map.h_at(CONDITIONAL_CELL) == BASE_HEIGHT + DELTA
		and sim.map.h_at(TIMED_CELL) == BASE_HEIGHT + DELTA,
		"対象の台本が一度だけ発動し、試戦の地形に両方の段差が出る")
	battle.queue_free()
	await process_frame


# 作者地図に対象が存在し、元の物として残っていることを確かめる。
func _target_is_intact(map: Board) -> bool:
	var target := map.object_by_event_name(TARGET)
	return target.get("id") == "snowman_sample" and target.get("state", "normal") == "normal"


# 名前付きの物を戦闘内の配置から読み取る。
func _item(rows: Array, event_name: String) -> Dictionary:
	for item: Dictionary in rows:
		if item.ob.get("event_name", "") == event_name:
			return item
	return {}


# 同じ地図に条件台本と時刻指定の対照を置く。
func _board() -> Dictionary:
	var raw := Board.blank_dict(24, 18)
	raw.name = "破壊条件の下見"
	raw.objects = [
		{"id": "snowman_sample", "x": 16, "y": 11, "team": 1, "event_name": TARGET},
		{"id": "snowman_sample", "x": 7, "y": 5, "team": 1, "event_name": OTHER},
	]
	raw.deploy = [
		{"name": "西の出撃", "role": "attack", "dir": "west", "hold": true, "rect": [[1,3],[3,5]]},
		{"name": "東の守備", "role": "defend", "hold": true, "rect": [[19,13],[21,15]]},
	]
	raw.gimmicks = ["conditional", "timed"]
	raw.gimmick_scripts = {
		"conditional": {"name": CONDITIONAL, "start": {"type": "time", "t": 0.2},
			"trigger": {"object": TARGET, "lua": "return object_destroyed()"},
			"result_signal": "OBJECT_PREVIEW_SIGNAL", "tracks": [_step_track(CONDITIONAL_CELL)]},
		"timed": {"name": TIMED, "start": {"type": "time", "t": 0.0}, "tracks": [
			_step_track(TIMED_CELL),
			{"type": "hazard", "dps": 180.0, "shape": "circle",
				"center": [7.5, 5.5], "radius": 0.2, "t0": 0.2, "t1": 0.6},
			{"type": "hazard", "dps": 180.0, "shape": "circle",
				"center": [16.5, 11.5], "radius": 0.2, "t0": 1.0, "t1": 1.4},
		]},
	}
	return raw


# 地形の変化を下見と試戦の両方で読み取れるようにする。
func _step_track(cell: Vector2i) -> Dictionary:
	return {"type": "terrain", "t0": 0.2, "duration": 0.1, "ease": "linear",
		"cells": [[cell.x, cell.y, DELTA, "", 0.0]]}


# 確認事項ごとに成否を記録する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
