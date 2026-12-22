# 「スクリプト制御」の頭書きの残りの欄の試験（#2673 段階5d）。
# ファイル・フォルダ・書体・図形・文字・値・色の一覧・--dialog:・まとまり・区切り線・非表示の条件を調べる。
extends SceneTree

# 編集画面を最初に読む（ほかを先に読むと、終了時に資源が残った知らせが出る）。
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Motion := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")
const Rows := preload("res://scripts/strategy/cutscene_script_settings_rows.gd")
const Header := preload("res://scripts/strategy/cutscene_script_header.gd")

const TITLE := "スクリプト制御"
const BASE := "user://s5more"
const SOURCE := """--file@pic:画像
--folder@dir:場所
--file:
--font@face:書体,MS ゴシック
--figure@shape:図形,円
--text@body:本文,"一行目\\n二"
--string@word:言葉,abc
--value@pos:座標,{1,2.5}
--colorlist@cols:一|二,0xff0000|0x00ff00,4
--colorlist@fix:固定,0x0000ff,3,fixed
--colorlist@soft:薄い,0x80112233,2,alpha|undefined
obj.ox = #pic + #dir * 1000 + #word + pos[2] * 10 + #cols * 100000 + #fix * 1000000 + (cols[1].col == 255 and 0.5 or 0)"""
const DIALOG := """--dialog:チェック/chk,local c=1;色/col,local k=0xff0000;図/fig,f="円";字/font,n="Arial";数,local v=5;表,t={1,{2},a="x\\"y"}
obj.ox = c + v + (k == 255 and 10 or 0) + (t[1] or 0) * 100"""
const HIDES := """--check@sw:切替,0
--select@mode:種類=1,一=1,二=2
--file@pic:画像
--track@a:A,0,10,1
--group:まとめ,true
--track@b:B,0,10,2
--group@inner:中,false
--track@c:C,0,10,3
--group
--track@d:D,0,10,4
--separator@line:区切り
--check0:旧,0
--hide@a:sw==1
--hide@a:mode>1
--hide@b:pic==0
--hide@inner:mode==2
--hide@line:input==1
--hide@d:nothing==1
--hide@d:output~=1
obj.ox = a"""
const TWINS := """--group:詳細,true
--track@a:A,0,10,1
--group:詳細,true
--track@b:B,0,10,2
obj.ox = a + b"""

var passed := 0
var failed := 0
var host: Board


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	_files()
	var old_root := Assets.root
	Assets.root = BASE + "/data"
	await _fields_and_values(true)
	await _fields_and_values(false)
	await _paths()
	await _typed()
	await _dialog()
	await _colors()
	await _hide_and_group()
	await _twin_groups()
	await _locked()
	_literals()
	Assets.root = old_root
	Assets.clear()
	_cleanup()
	host.free()
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _settle() -> void:
	for i in 4:
		await process_frame


func _effect(source: String, saved: Variant = null) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	if saved != null:
		item["script_values"] = saved
	return item


# 帯に付けた効果（attached）か、単独の効果帯を持つ作品を開いて選ぶ。
func _open(source: String, attached: bool, saved: Variant = null) -> void:
	var word := {"id": "word", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0,
		"properties": {"x": 960.0, "y": 540.0, "text": "霧"}}
	var tracks := [word]
	if attached:
		word["attached_effects"] = [_effect(source, saved)]
	else:
		var band := _effect(source, saved)
		band.merge({"id": "band", "start": 0.0, "end": 4.0, "layer": 2}, true)
		tracks.append(band)
	host.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": tracks})
	host.select_track(0 if attached else 1)
	host.seek(1.0)
	await _settle()


func _item(attached: bool) -> Dictionary:
	return host.shot.tracks[0].attached_effects[0] if attached else host.shot.tracks[1]


func _group(attached: bool) -> String:
	return "attached_0" if attached else "object"


func _find(name: String) -> Node:
	return host._fields.find_child(name, true, false)


func _part(attached: bool, name: String) -> Control:
	return _find("StoryScript_%s_%s" % [_group(attached), name]) as Control


func _box(attached: bool) -> Control:
	return _find("StoryScriptSettings_" + _group(attached)) as Control


func _body(attached: bool) -> TextEdit:
	return _find("StoryFilter_%sスクリプト" % ("attached_0_" if attached else "")) as TextEdit


func _reset_button(attached: bool) -> Button:
	return _find("StoryScriptReset_" + _group(attached)) as Button


# 行の名前の欄の文字。
func _caption(attached: bool, name: String) -> String:
	var node: Node = _part(attached, name)
	while node != null and not (node is HBoxContainer and node.get_child_count() == 4 and node.get_child(1) is Button):
		node = node.get_parent()
	return "" if node == null else (node.get_child(1) as Button).text


# 下見で使う姿勢の x（効果を順に掛けた結果）。
func _x(attached: bool) -> float:
	var shot: Dictionary = host.shot
	var pose := {"x": 960.0, "y": 540.0}
	var found := Cuts._band_effects(shot, 1.0, 4.0, {}, [])
	Motion.apply("text", shot.tracks[0], pose, 1.0, 4.0, found.get("word", []), shot)
	return pose.x - 960.0


func _files() -> void:
	for folder: String in ["/data/sub", "/outside"]:
		DirAccess.make_dir_recursive_absolute(BASE + folder)
	for path: String in ["/data/sub/a.png", "/outside/b.png", "/data/memo.txt"]:
		FileAccess.open(BASE + path, FileAccess.WRITE).store_string("x")


func _cleanup() -> void:
	for path: String in ["/data/sub/a.png", "/outside/b.png", "/data/memo.txt", "/data/sub", "/data", "/outside", ""]:
		DirAccess.remove_absolute(BASE + path)


func _full(path: String) -> String:
	return ProjectSettings.globalize_path(BASE + path)


# 欄のボタンを押して、開いた選択の窓。
func _chooser(attached: bool, name: String) -> FileDialog:
	(_part(attached, name) as Button).pressed.emit()
	await _settle()
	return host.find_child("StoryScriptFileDialog", true, false) as FileDialog


func _choose(attached: bool, name: String, path: String) -> void:
	var dialog := await _chooser(attached, name)
	if dialog.file_mode == FileDialog.FILE_MODE_OPEN_DIR:
		dialog.dir_selected.emit(_full(path))
	else:
		dialog.file_selected.emit(_full(path))
	await _settle()


# 入力欄に打って、欄を離れる。
func _type(attached: bool, name: String, text: String) -> void:
	var edit := _part(attached, name)
	edit.grab_focus()
	edit.set("text", text)
	edit.release_focus()
	await _settle()


func _value(attached: bool, name: String) -> Variant:
	return _item(attached).get("script_values", {}).get(name)


func _fields_and_values(attached: bool) -> void:
	var tag := "付けた効果" if attached else "効果帯"
	await _open(SOURCE, attached)
	var original := host.shot.duplicate(true)
	for name: String in ["pic", "dir", "file", "face", "shape", "body", "word", "pos", "cols_0", "cols_1", "fix_0",
			"fix_1", "fix_2", "soft_0", "soft_0_unset", "soft_0_alpha", "cols_add", "cols_remove", "soft_add"]:
		_check(_part(attached, name) != null and _part(attached, name).is_visible_in_tree(), tag + " 欄 " + name)
	_check(_part(attached, "fix_add") == null and _part(attached, "fix_remove") == null, tag + " fixed はボタンなし")
	for pair: Array in [["pic", "画像"], ["file", "ファイル"], ["face", "書体"], ["pos", "座標"], ["cols_0", "一"],
			["cols_1", "二"], ["fix_2", "固定"]]:
		_check(_caption(attached, pair[0]) == pair[1], "%s 項目名 %s: %s" % [tag, pair[0], _caption(attached, pair[0])])
	_check((_part(attached, "pic") as Button).text == "（未選択）", tag + " 未選択")
	var face := _part(attached, "face") as OptionButton
	var shape := _part(attached, "shape") as OptionButton
	_check(face.get_item_metadata(face.selected) == "MS ゴシック", tag + " 書体の既定")
	_check(shape.get_item_metadata(shape.selected) == "円" and shape.item_count == Assets.FIGURE_NAMES.size(), tag + " 図形")
	_check((_part(attached, "body") as TextEdit).text == "一行目\n二", tag + " 複数行の既定")
	_check((_part(attached, "word") as LineEdit).text == "abc", tag + " 1行の既定")
	_check((_part(attached, "pos") as LineEdit).text == "{1,2.5}", tag + " 値の既定 " + (_part(attached, "pos") as LineEdit).text)
	_check(host.shot == original and not host.can_undo_edit(), tag + " 欄を作るだけでは変わらない")
	var base := _x(attached)
	_check(base == 3.0 + 25.0 + 200000.0 + 3000000.0, tag + " 既定の姿勢 %s" % base)
	# 欄に入って出るだけでは保存しない。
	for name: String in ["body", "word", "pos"]:
		_part(attached, name).grab_focus()
		_part(attached, name).release_focus()
	_check(not _item(attached).has("script_values"), tag + " 打ち替えなければ保存しない")
	await _choose(attached, "pic", "/data/sub/a.png")
	_check(_value(attached, "pic") == "sub/a.png" and (_part(attached, "pic") as Button).text == "a.png", tag + " ファイル")
	_check(_x(attached) == base + 9.0, tag + " ファイルが文に届く %s" % _x(attached))
	await _choose(attached, "dir", "/data/sub")
	_check(_value(attached, "dir") == "sub" and _x(attached) == base + 9.0 + 3000.0, tag + " フォルダ")
	await _type(attached, "word", "abcde")
	_check(_value(attached, "word") == "abcde" and _x(attached) == base + 3011.0, tag + " 文字")
	await _type(attached, "body", "x\ny")
	_check(_value(attached, "body") == "x\ny", tag + " 複数行")
	await _type(attached, "pos", "{4, 7}")
	_check(_value(attached, "pos") == "{4, 7}" and _x(attached) == base + 3011.0 + 45.0, tag + " 値")
	shape.item_selected.emit(2)
	await _settle()
	_check(_value(attached, "shape") == Assets.FIGURE_NAMES[2], tag + " 図形を選ぶ")
	var source := _part(attached, "cols_0").find_children("*", "ColorPickerButton", true, false)[0] as ColorPickerButton
	source.color_changed.emit(Color.BLUE)
	await _settle()
	_check(_value(attached, "cols") == [{"col": 255, "pos": 0.0}, {"col": 65280, "pos": 1.0}], tag + " 色の一覧 %s" % [
		_value(attached, "cols")])
	_check(_x(attached) == base + 3056.5, tag + " 色が文に届く %s" % _x(attached))
	_check(Cuts.validate(host.shot).is_empty(), tag + " 作品の検査")
	var changed := host.shot.duplicate(true)
	var count: int = host.get_edit_history().position
	_check(count == 7, tag + " 変更1回で履歴1件 %d" % count)
	for i in count:
		host.undo_edit()
	await _settle()
	_check(host.shot == original and (_part(attached, "word") as LineEdit).text == "abc"
		and (_part(attached, "pic") as Button).text == "（未選択）", tag + " 取り消すと欄も戻る")
	for i in count:
		host.redo_edit()
	await _settle()
	_check(host.shot == changed and (_part(attached, "body") as TextEdit).text == "x\ny", tag + " やり直し")
	# JSON を往復しても同じに出て、同じに効く。
	var saved: Variant = JSON.parse_string(JSON.stringify(_item(attached).script_values))
	await _open(SOURCE, attached, saved)
	_check(_x(attached) == base + 3056.5 and (_part(attached, "cols_0").get("code") == "#0000ff")
		and (_part(attached, "pos") as LineEdit).text == "{4, 7}", tag + " JSON 往復 %s" % _x(attached))


func _paths() -> void:
	await _open(SOURCE, true)
	await _choose(true, "pic", "/outside/b.png")
	_check(not _item(true).has("script_values") and not host.can_undo_edit()
		and (_part(true, "pic") as Button).text == "（未選択）", "外のファイルは保存しない")
	_check("作品のデータのフォルダの中に置いてから" in host._track_status.tooltip_text, "置き場所の案内")
	await _choose(true, "dir", "/outside")
	await _choose(true, "pic", "/data/sub/../../outside/b.png")
	await _choose(true, "pic", "/data/memo.txt")
	_check(not _item(true).has("script_values"), "外のフォルダ・.. ・読めない種類も保存しない")
	await _choose(true, "dir", "/data")
	_check(_value(true, "dir") == ".", "基準のフォルダ自身")
	await _choose(true, "file", "/data/sub/a.png")
	_check(_value(true, "file") == "sub/a.png", "旧 --file:")
	var dialog := await _chooser(true, "file")
	dialog.custom_action.emit(&"clear")
	await _settle()
	_check(_value(true, "file") == "" and (_part(true, "file") as Button).text == "（未選択）", "解除")
	_check(host.find_child("StoryScriptFileDialog", true, false) == null, "窓は残らない")


func _typed() -> void:
	await _open(SOURCE, true, {"pos": "{9,9}"})
	var edit := _part(true, "pos") as LineEdit
	_check(edit.text == "{9,9}", "保存した値を出す")
	for bad: String in ["{1,", "os.exit()", ""]:
		await _type(true, "pos", bad)
		_check(_value(true, "pos") == "{9,9}" and edit.text == "{9,9}" and not host.can_undo_edit(),
			"読めない値は保存せず戻す: " + bad)
	edit.grab_focus()
	edit.text = "3"
	edit.text_submitted.emit("3")
	await _settle()
	_check(not edit.has_focus() and _value(true, "pos") == "3", "Enter で確定")


func _dialog() -> void:
	await _open(DIALOG, true)
	for name: String in ["c", "k", "f", "n", "v", "t"]:
		_check(_part(true, name) != null, "dialog の欄 " + name)
	_check(_part(true, "c") is CheckBox and _part(true, "f") is OptionButton and _part(true, "n") is OptionButton
		and _part(true, "t") is LineEdit, "dialog の欄の種類")
	var text := (_part(true, "t") as LineEdit).text
	_check(text == "{1,{2},a=\"x\\\"y\"}", "表の既定の書き方 " + text)
	_check(_x(true) == 106.0, "dialog の既定 %s" % _x(true))
	(_part(true, "c") as CheckBox).button_pressed = false
	await _type(true, "v", "8")
	await _type(true, "t", "{3}")
	_check(_item(true).script_values == {"c": false, "v": "8", "t": "{3}"} and _x(true) == 308.0,
		"dialog の値 %s %s" % [_item(true).script_values, _x(true)])


func _colors() -> void:
	await _open(SOURCE, true)
	var add := _part(true, "cols_add") as Button
	_check(not add.disabled and not (_part(true, "cols_remove") as Button).disabled, "2色は足せて減らせる")
	for count: int in [3, 4]:
		(_part(true, "cols_add") as Button).pressed.emit()
		await _settle()
		_check(_value(true, "cols").size() == count and _part(true, "cols_%d" % (count - 1)) != null, "足す %d" % count)
	_check(_value(true, "cols")[3].col == 65280 and _caption(true, "cols_3") == "二", "直前の色の写しと名前")
	_check((_part(true, "cols_add") as Button).disabled, "最大で止まる")
	(_part(true, "cols_add") as Button).pressed.emit()
	await _settle()
	_check(_value(true, "cols").size() == 4, "最大を超えない")
	for i in 3:
		(_part(true, "cols_remove") as Button).pressed.emit()
		await _settle()
	_check(_value(true, "cols").size() == 1 and _part(true, "cols_1") == null
		and (_part(true, "cols_remove") as Button).disabled, "1色で止まる")
	(_part(true, "cols_remove") as Button).pressed.emit()
	await _settle()
	_check(_value(true, "cols").size() == 1, "1色より減らない")
	host.undo_edit()
	await _settle()
	_check(_value(true, "cols").size() == 2 and _part(true, "cols_1") != null, "減らすのを取り消す")
	var fixed := _part(true, "fix_2").find_children("*", "ColorPickerButton", true, false)[0] as ColorPickerButton
	fixed.color_changed.emit(Color.RED)
	await _settle()
	_check(_value(true, "fix").size() == 3 and _value(true, "fix")[2].col == 0xff0000
		and _value(true, "fix")[0].col == 255, "固定は最大数")
	(_part(true, "soft_0_alpha") as SpinBox).value = 255.0
	await _settle()
	_check(_value(true, "soft")[0].col == 0xff112233, "一覧の不透明度")
	(_part(true, "soft_0_unset") as CheckBox).button_pressed = true
	await _settle()
	_check(_value(true, "soft").size() == 1 and not _value(true, "soft")[0].has("col")
		and _part(true, "soft_0").get("code") == "", "一覧の未指定")
	(_part(true, "soft_0_unset") as CheckBox).button_pressed = false
	await _settle()
	_check(_value(true, "soft")[0].col == 0x80112233, "未指定を外すと既定の色")
	_reset_button(true).pressed.emit()
	await _settle()
	_check(not _item(true).has("script_values") and _part(true, "cols_1") != null, "既定に戻す")


func _shown(name: String) -> bool:
	return _part(true, name).is_visible_in_tree()


func _group_button(name: String) -> Button:
	return _find("StoryScriptGroup_attached_0_" + name) as Button


func _hide_and_group() -> void:
	await _open(HIDES, true)
	var heading := _group_button("4")
	var inner := _group_button("inner")
	var line := _find("StoryScriptSeparator_attached_0_line") as Control
	_check(heading != null and heading.text == "▼ まとめ" and inner != null and inner.text == "▶ 中", "見出しと開閉の既定")
	_check(_shown("a") and not _shown("b"), "ファイル未選択で B を隠す")
	_check(not _shown("c") and _shown("d") and _shown("check0"), "閉じたまとまりと、その後ろ")
	_check(not line.is_visible_in_tree(), "区切り線も隠せる")
	_check(not host.can_undo_edit(), "出すだけでは変わらない")
	inner.pressed.emit()
	_check(_shown("c") and inner.text == "▼ 中", "まとまりを開く")
	_check(not host.can_undo_edit() and not _item(true).has("script_values"), "開閉は保存しない")
	await _choose(true, "pic", "/data/sub/a.png")
	_check(_shown("b"), "ファイルを選ぶと出る")
	heading.pressed.emit()
	_check(not _shown("b") and _shown("c") and heading.text == "▶ まとめ", "閉じるのは次のまとまりまで")
	(_part(true, "sw") as CheckBox).button_pressed = true
	await _settle()
	_check(not _shown("a"), "チェックで隠す")
	(_part(true, "sw") as CheckBox).button_pressed = false
	await _settle()
	_check(_shown("a"), "外すと出る")
	(_part(true, "mode") as OptionButton).item_selected.emit(1)
	await _settle()
	_check(not _shown("a"), "同じ名前の条件はどれか1つで隠す")
	_check(not _group_button("inner").is_visible_in_tree() and _shown("c") and not _shown("b"),
		"隠れた --group@ の所で前のまとまりは終わり、後ろの項目は残る")
	_check(_shown("d") and not line.is_visible_in_tree(), "読めない左辺は無視し、input は 1")
	host.undo_edit()
	await _settle()
	_check(_group_button("4").text == "▶ まとめ" and _group_button("inner").is_visible_in_tree() and _shown("a"),
		"欄を作り直しても開閉は残り、条件は戻る")
	_group_button("4").pressed.emit()
	_check(_shown("b"), "開き直す")


# 同じ名前のまとまりが2つあっても、別々に開閉する。
func _twin_groups() -> void:
	await _open(TWINS, true)
	var first := _group_button("0")
	var second := _group_button("2")
	_check(first != null and second != null and _shown("a") and _shown("b"), "同じ名前のまとまり：既定は両方開く")
	first.pressed.emit()
	_check(not _shown("a") and _shown("b") and first.text == "▶ 詳細" and second.text == "▼ 詳細",
		"同じ名前のまとまり：上を閉じても下は開いたまま")
	second.pressed.emit()
	_check(not _shown("a") and not _shown("b") and first.text == "▶ 詳細" and second.text == "▶ 詳細",
		"同じ名前のまとまり：下も別に閉じる")


func _locked() -> void:
	await _open(SOURCE, false, {"word": "keep"})
	var shot := host.shot.duplicate(true)
	var shape := _part(false, "shape") as OptionButton
	var picked := shape.selected
	var dialog := await _chooser(false, "pic")
	var add := _part(false, "cols_add") as Button
	host.shot.tracks[1].locked = true
	dialog.file_selected.emit(_full("/data/sub/a.png"))
	shape.select(3)
	shape.item_selected.emit(3)
	add.pressed.emit()
	await _type(false, "word", "new")
	await _type(false, "body", "new")
	shot.tracks[1].locked = true
	_check(host.shot == shot and not host.can_undo_edit(), "施錠した帯では変わらない")
	_check(shape.selected == picked and (_part(false, "word") as LineEdit).text == "keep"
		and (_part(false, "pic") as Button).text == "（未選択）"
		and (_part(false, "body") as TextEdit).text == "一行目\n二", "施錠で拒まれた欄は元の表示")


func _literals() -> void:
	for value: Variant in [1, -2.5, true, "a\"b\\c\nd", {1: 2, 2: {1: "x"}, "k": false}]:
		var read := Header.read_literal(Rows._literal(value))
		_check(read.ok and read.value == value, "既定値の書き方が読み戻せる %s" % Rows._literal(value))

