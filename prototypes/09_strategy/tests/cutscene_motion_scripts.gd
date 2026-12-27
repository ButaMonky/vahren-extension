extends SceneTree

# トラックバー移動スクリプト（*.tra2）：読み込み・頭書き・obj.getpoint・失敗時の直線・保存の確かめ・メニュー（#1563）。
# 試験の文はこの試験のために書いたもので、AviUtl2 の同梱スクリプトは使わない。

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Motion := preload("res://scripts/strategy/cutscene_motion.gd")
const Scripts := preload("res://scripts/strategy/cutscene_motion_scripts.gd")
const ScriptRoot := preload("res://scripts/strategy/cutscene_script_root.gd")
const MovementMenu := preload("res://scripts/strategy/cutscene_movement_menu.gd")
const Keys := preload("res://scripts/keyframes.gd")

const SOURCE := """@等速の写し
local at = obj.getpoint("index")
local n = math.floor(at)
local a, b = obj.getpoint(n), obj.getpoint(n + 1)
return a + (b - a) * (at - n)
@ゆれ
--param:幅,10
--param:周期,2
local width, period = obj.getpoint("param")
return obj.getpoint(0) + width * math.sin(obj.getpoint("time") / period * math.pi * 2)
@二点
--twopoint
return obj.getpoint(0) + (obj.getpoint(1) - obj.getpoint(0)) * obj.getpoint("index")
@加減
--speed:1,0
return (obj.getpoint("accelerate") and 1 or 0) * 10 + (obj.getpoint("decelerate") and 1 or 0)
@数え
return obj.getpoint("num") * 100 + obj.getpoint("time", 1)
@関連
local i, n = obj.getpoint("link")
return i * 10000 + n * 1000 + obj.getpoint(0, -1)
@止まらない
while true do end
@文字
return "abc"
@書き誤り
return (
@外
return (io == nil and os == nil and dofile == nil and require == nil and load == nil) and 1 or 0
@選ぶ
--param:種別/select/直線=1/曲線=2,2
--param:使う/check,1
--param:量,3.5
local kind, use, amount = obj.getpoint("param")
return kind * 100 + use * 10 + amount
@時間
--timecontrol
return obj.getpoint("timecontrol", "value") * 1000 + obj.getpoint("timecontrol", "time", 1)
@コマ
return obj.getpoint("frame_s") * 10000 + obj.getpoint("frame_e") + obj.getpoint("framerate") / 1000
"""

var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)


func near(a: Variant, b: float, label: String, tolerance := 0.0001) -> void:
	var ok := (a is float or a is int) and absf(float(a) - b) <= tolerance
	check(ok, "%s (%s / %s)" % [label, a, b])


func run() -> void:
	# 読み込み（頭書き）
	var parsed := Scripts.parse(SOURCE, "mine")
	var names := parsed.map(func(e: Dictionary) -> String: return e.name)
	check(names.size() == 13 and names[0] == "等速の写し" and names[12] == "コマ", "@ で区切った名前 %s" % [names])
	var shake: Dictionary = parsed[1]
	check(shake.params.size() == 2 and shake.params[0].label == "幅" and shake.params[0].value == 10.0 and shake.params[1].value == 2.0, "--param:項目名,初期値")
	check(parsed[2].twopoint and not parsed[0].twopoint, "--twopoint")
	check(parsed[3].speed == [true, false] and parsed[0].speed == null, "--speed:加速,減速")
	var pick: Dictionary = parsed[10]
	check(pick.params[0].kind == "select" and pick.params[0].choices == [["直線", 1.0], ["曲線", 2.0]] and pick.params[0].value == 2.0, "--param:/select")
	check(pick.params[1].kind == "check" and pick.params[1].value == 1.0 and pick.params[2].kind == "number", "--param:/check")
	check(parsed[11].timecontrol and not parsed[0].timecontrol, "--timecontrol")
	var single := Scripts.parse("--param:7\nreturn obj.getpoint(0)", "ひとつ")
	check(single.size() == 1 and single[0].name == "ひとつ" and single[0].params[0].label == "設定値" and single[0].params[0].value == 7.0, "@ が無ければファイル名で1つ")

	# 置き場所
	var folder := "user://tra2-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder.path_join("scripts"))
	var file := FileAccess.open(folder.path_join("scripts/mine.tra2"), FileAccess.WRITE)
	file.store_string(SOURCE)
	file.close()
	var other := FileAccess.open(folder.path_join("scripts/not_script.lua"), FileAccess.WRITE)
	other.store_string("return 1")
	other.close()
	ScriptRoot.set_play(folder)
	Scripts.clear()
	check(Scripts.entries().size() == 13 and not Scripts.find("ゆれ").is_empty() and Scripts.find("not_script").is_empty(), "作品の scripts/*.tra2 だけを読む")

	# 動かす
	var track := {"id": "a", "start": 2.0, "end": 8.0, "properties": {"x": 0.0, "y": 0.0, "z": 5.0}}
	var keys := [[0.0, 100.0, "script", {"name": "等速の写し"}], [2.0, 300.0, "script", {"name": "等速の写し"}], [6.0, 200.0]]
	var linear := [[0.0, 100.0], [2.0, 300.0], [6.0, 200.0]]
	for t: float in [0.0, 0.5, 1.9, 2.0, 3.3, 5.99]:
		near(Motion.sample(keys, t, "a", {}, "x", track), float(Keys.sample(linear, t)), "等速の写し t=%s" % t)
	near(Motion.sample(keys, 7.0, "a", {}, "x", track), 200.0, "最後の点の後は最後の値")
	var settings := Scripts.default_settings(Scripts.find("ゆれ"))
	check(settings == {"name": "ゆれ", "params": [10.0, 2.0], "accel": false, "decel": false}, "既定の設定 %s" % [settings])
	keys = [[0.0, 50.0, "script", settings], [6.0, 0.0]]
	near(Motion.sample(keys, 0.5, "a", {}, "x", track), 50.0 + 10.0 * sin(0.5 / 2.0 * TAU), "--param の値を使う")
	settings.params = [4.0, 1.0]
	near(Motion.sample(keys, 0.25, "a", {}, "x", track), 54.0, "設定値を変える")
	keys = [[0.0, 0.0, "script", {"name": "二点"}], [1.0, 900.0, "script", {"name": "二点"}], [4.0, 400.0]]
	near(Motion.sample(keys, 2.0, "a", {}, "x", track), 200.0, "--twopoint は中間点を無視")
	keys = [[0.0, 0.0, "script", {"name": "加減", "accel": true, "decel": false}], [4.0, 1.0]]
	near(Motion.sample(keys, 1.0, "a", {}, "x", track), 10.0, "加速・減速を読む")
	keys[0][3].decel = true
	near(Motion.sample(keys, 1.0, "a", {}, "x", track), 11.0, "減速も読む")
	keys = [[0.0, 0.0, "linear"], [1.0, 5.0, "script", {"name": "数え"}], [3.0, 7.0, "script", {"name": "数え"}], [4.0, 9.0]]
	near(Motion.sample(keys, 1.5, "a", {}, "x", track), 303.0, "同じスクリプトが続く所が1本（点の数と、点の時刻）")
	near(Motion.sample(keys, 0.5, "a", {}, "x", track), 2.5, "スクリプトでない区間はそのまま")
	var lanes := {"x": [[0.0, 40.0], [4.0, 80.0]], "y": [[0.0, 7.0, "script", {"name": "関連"}], [4.0, 9.0]]}
	near(Motion.sample(lanes.y, 1.0, "a", lanes, "y", track), 13040.0, "関連トラック（Y は 1,3、相対位置 -1 は X）")
	var z_keys := [[0.0, 7.0, "script", {"name": "関連"}], [4.0, 9.0]]
	near(Motion.sample(z_keys, 1.0, "a", lanes, "z", track), 23000.0 + 7.0, "関連トラック（Z、Y が動く時はキーの値）")
	lanes.erase("y")
	near(Motion.sample(z_keys, 1.0, "a", lanes, "z", track), 23000.0, "関連トラックにキーが無ければ物の値")
	keys = [[0.0, 0.0, "script", {"name": "選ぶ", "params": [1.0, 0.0, 2.0]}], [4.0, 1.0]]
	near(Motion.sample(keys, 1.0, "a", {}, "x", track), 102.0, "リスト・チェック・数の設定値")
	keys = [[0.0, 0.0, "script", {"name": "時間"}], [6.0, 1.0]]
	near(Motion.sample(keys, 3.0, "a", {}, "x", track), 501.0, "時間制御（曲線が無ければ等速）", 0.01)
	keys = [[0.0, 0.0, "script", {"name": "コマ"}], [6.0, 1.0]]
	near(Motion.sample(keys, 3.0, "a", {}, "x", track), 120.0 * 10000.0 + 479.0 + 0.06, "frame_s・frame_e・framerate")
	keys = [[0.0, 0.0, "script", {"name": "外"}], [6.0, 1.0]]
	near(Motion.sample(keys, 3.0, "a", {}, "x", track), 1.0, "ファイル・OS・読み込みの関数は使えない")

	# 失敗した時は直線移動
	for bad: String in ["止まらない", "文字", "書き誤り", "無い名前"]:
		keys = [[0.0, 10.0, "script", {"name": bad}], [4.0, 50.0]]
		near(Motion.sample(keys, 1.0, "a", {}, "x", track), 20.0, "失敗は直線 " + bad)
	keys = [[0.0, 10.0, "script", {"name": "等速の写し"}], [4.0, 50.0]]
	near(Motion.sample(keys, 1.0, "a", {}, "x", track), 20.0, "止まらない文の後も動く")

	# 保存の確かめ
	var shot := {"duration": 8.0, "tracks": [{"id": "t", "kind": "text", "start": 0.0, "end": 8.0, "properties": {"text": "あ"},
		"keys": {"x": [[0.0, 100.0, "script", {"name": "ゆれ", "params": [3.0, 1.0], "accel": false, "decel": true}], [4.0, 200.0]]}}]}
	check(Cuts.validate(shot).is_empty(), "スクリプトのキーを保存できる %s" % [Cuts.validate(shot)])
	for broken: Variant in [{"name": ""}, {"name": "ゆれ", "params": ["a"]}, {"name": "ゆれ", "accel": 1}, {"name": "ゆれ", "other": 1}, null, {"name": "ゆれ", "params": [INF]}]:
		var copy := shot.duplicate(true)
		copy.tracks[0].keys.x[0][3] = broken
		check(not Cuts.validate(copy).is_empty(), "正しくない設定を断る %s" % [broken])
	var tail := shot.duplicate(true)
	tail.tracks[0].keys.x[1] = [4.0, 200.0, "script", {"name": "ゆれ"}]
	check(not Cuts.validate(tail).is_empty(), "最後の点には付けられない")

	# 速さ（1回の値の計算）
	keys = [[0.0, 100.0, "script", {"name": "等速の写し"}], [2.0, 300.0, "script", {"name": "等速の写し"}], [6.0, 200.0]]
	var started := Time.get_ticks_usec()
	for i in 2000:
		Motion.sample(keys, float(i) * 0.003, "a", {}, "x", track)
	var each := float(Time.get_ticks_usec() - started) / 2000.0
	print("1回 %.1f µs" % each)
	check(each < 200.0, "1回の計算が軽い")

	await _menu()
	ScriptRoot.set_play("")
	print("passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _settle() -> void:
	for i in 3:
		await process_frame


func _menu() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await process_frame
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "tracks": [{"id": "m", "kind": "text", "start": 0.0, "end": 8.0,
		"properties": {"text": "あ"}, "keys": {"x": [[0.0, 100.0], [8.0, 300.0]]}}]})
	board.select_track(0)
	board.channel = "x"
	board.selected_key = 0
	board.seek(1.0)
	board._rebuild()
	await _settle()
	Scripts.clear()
	var menu := MovementMenu.new()
	board.add_child(menu)
	menu.setup(board, "x")
	var at := -1
	for i in menu.item_count:
		if menu.get_item_text(i) == "回転":
			at = i
	check(at >= 0 and menu.get_item_text(at + 1) == "等速の写し" and menu.get_item_id(at + 1) == MovementMenu.SCRIPT_ID, "回転の後にスクリプトが並ぶ")
	var before := board.shot.duplicate(true)
	menu.id_pressed.emit(MovementMenu.SCRIPT_ID + 1)
	await _settle()
	var key: Array = board._current().keys.x[0]
	check(key[2] == "script" and key[3] == {"name": "ゆれ", "params": [10.0, 2.0], "accel": false, "decel": false}, "メニューでスクリプトを付ける %s" % [key])
	check(Cuts.validate(board.shot).is_empty(), "付けた後も保存できる")
	var picker := board.find_child("StoryMotionMethod", true, false) as OptionButton
	check(picker != null and picker.get_item_text(picker.selected) == "ゆれ" and picker.is_item_disabled(picker.selected), "設定欄に名前を出す")
	menu.queue_free()
	menu = MovementMenu.new()
	board.add_child(menu)
	menu.setup(board, "x")
	var found := MovementMenu.SCRIPT_SETTINGS_ID in range(menu.item_count).map(func(i: int) -> int: return menu.get_item_id(i))
	check(found and menu.is_item_checked(menu.get_item_index(MovementMenu.SCRIPT_ID + 1)), "スクリプトの設定の項目と、今の方法の印")
	var dialog := MovementMenu.open_script_settings(board, board._current(), "x", ["x"])
	check(dialog != null and dialog.fields.size() == 2 and dialog.fields[0].text == "10", "設定の入力窓")
	dialog.fields[0].text = "25"
	dialog.fields[1].text = "x"
	dialog.accept()
	check(dialog.message.text.contains("数"), "数でなければ断る")
	dialog.fields[1].text = "0.5"
	dialog.accept()
	await _settle()
	key = board._current().keys.x[0]
	check(key[3].params == [25.0, 0.5], "設定値を書く %s" % [key[3]])
	check(board.undo_edit() and board._current().keys.x[0][3].params == [10.0, 2.0], "設定を元に戻す")
	check(board.undo_edit() and board.shot == before, "付けたのを元に戻す")
	menu.queue_free()
	board.queue_free()
	await _settle()
