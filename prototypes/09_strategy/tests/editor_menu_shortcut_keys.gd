# #1563 上のメニューのキー：AviUtl2 2.1.21a と同じ操作の並びと既定キー、メニューの右に出るキー、
# キーの処理が無かった操作をキーから行えること、変えたキー・消したキーの扱いを確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Shortcuts := preload("res://scripts/strategy/cutscene_shortcuts.gd")
const MENU := "res://scripts/strategy/cutscene_main_menu.json"
const EX_ONLY := ["オブジェクトを上のレイヤーに移動", "オブジェクトを下のレイヤーに移動"]

var passed := 0
var failed := 0
var board: Board
var bar: Node


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	for i in 3:
		await process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _event(text: String) -> InputEventKey:
	var code := OS.find_keycode_from_string(text)
	var event := InputEventKey.new()
	event.keycode = code & KEY_CODE_MASK
	event.shift_pressed = code & KEY_MASK_SHIFT != 0
	event.ctrl_pressed = code & KEY_MASK_CTRL != 0
	event.alt_pressed = code & KEY_MASK_ALT != 0
	event.pressed = true
	return event


func _key(text: String) -> void:
	root.push_input(_event(text), true)


func _labels(entries: Array, found: Dictionary) -> void:
	for entry: Array in entries:
		if not String(entry[0]).is_empty():
			found[entry[0]] = true
		_labels(entry[2], found)


# 表の操作は、Ex だけの2つを除いて全部メニューにある名前で、重ならない。
func _table() -> void:
	var labels := {}
	_labels(JSON.parse_string(FileAccess.get_file_as_string(MENU)), labels)
	var names := Shortcuts.names()
	var seen := {}
	for command: String in names:
		_check(not seen.has(command), "表に1回だけ " + command)
		seen[command] = true
		_check(labels.has(command) or EX_ONLY.has(command), "メニューにある名前 " + command)
	_check(names.size() == 141, "AviUtl2 の登録順の139操作＋Ex の2操作 %d" % names.size())
	_check(names[0] == "次のフレームに移動" and names[names.size() - 3] == "再生バッファの最大まで取得してシーン再生", "並びは AviUtl2 の登録順")
	var base := Shortcuts.defaults()
	_check(base["オブジェクトを切り取りして詰める"] == ["Ctrl+Shift+X", ""], "既定 Ctrl+Shift+X")
	_check(base["選択範囲を切り取りして詰める"] == ["Shift+Delete", ""], "既定 Shift+Delete")
	_check(base["メディアを上に移動"] == ["Kp 8", ""], "テンキーの既定は前のまま")
	_check(Shortcuts.conflicts(base).is_empty(), "既定のキーで重なりの注意は出ない（L は分け合う）")
	_check(Shortcuts.commands_for("L") == ["オブジェクトのアンカー操作をロック", "現在のレイヤーをロック"], "L は2つの操作に付く")
	var doubled := Shortcuts.defaults()
	doubled["キャッシュを破棄"] = ["L", ""]
	_check(Shortcuts.conflicts(doubled).has("L"), "分け合う組以外が加わると注意を出す")
	# 渡した既定の表を書き換えても、次の既定は変わらない。
	base["キャッシュを破棄"] = ["Q", ""]
	_check(Shortcuts.defaults()["キャッシュを破棄"] == ["F5", ""], "既定の表は写して渡す")


func _item(menu: PopupMenu, path: Array) -> Array:
	var current := menu
	for i in path.size():
		current.about_to_popup.emit()
		for index in current.item_count:
			if current.get_item_text(index) != path[i]:
				continue
			if i == path.size() - 1:
				return [current, index]
			current = current.get_node(current.get_item_submenu(index)) as PopupMenu
			break
	return []


func _shown(top: int, path: Array) -> String:
	var found := _item((bar.get_child(top) as MenuButton).get_popup(), path)
	if found.is_empty():
		return "?"
	var shortcut: Shortcut = found[0].get_item_shortcut(found[1])
	return "" if shortcut == null else shortcut.get_as_text()


# 割り当てたキーが項目の右に出る。キーの無い項目には出ない。押しても二重に動かない。
func _menu_text() -> void:
	_check(_shown(1, ["オブジェクトを切り出し"]) == "Ctrl+T", "編集＞切り出しに Ctrl+T " + _shown(1, ["オブジェクトを切り出し"]))
	_check(_shown(1, ["オブジェクトをコピー"]) == "Ctrl+C", "コピーに Ctrl+C")
	_check(_shown(1, ["やり直し"]) == "Ctrl+Shift+Z", "やり直しは1つ目のキー")
	_check(_shown(1, ["移動", "次のフレームに移動"]) == "Right", "入れ子の項目にも出る")
	_check(_shown(1, ["メディア操作", "メディアを右に移動"]) == "Kp 6", "テンキー")
	_check(_shown(1, ["オブジェクトを左側に詰める"]) == "", "キーの無い操作には出ない")
	_check(_shown(2, ["プレビュー再生", "再生バッファの最大まで取得して再生"]) == "Ctrl+Shift+Space", "表示＞プレビュー再生")
	_check(_shown(0, ["プロジェクトを保存"]) == "Ctrl+S", "ファイル＞保存")
	var found := _item((bar.get_child(1) as MenuButton).get_popup(), ["オブジェクトをコピー"])
	_check(found[0].is_item_shortcut_disabled(found[1]), "メニュー側ではキーを受け取らない（表示だけ）")
	var map := Shortcuts.bindings()
	map["オブジェクトを左側に詰める"] = ["Ctrl+K", ""]
	map["オブジェクトを切り出し"] = ["", ""]
	Shortcuts.save(map)
	_check(_shown(1, ["オブジェクトを左側に詰める"]) == "Ctrl+K", "変えたキーを開くたびに出す")
	_check(_shown(1, ["オブジェクトを切り出し"]) == "", "消したキーは出さない")
	Shortcuts.save(Shortcuts.defaults())


func _reset_shot() -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "a", "name": "A", "layer": 2, "kind": "text", "start": 0.0, "end": 4.0, "properties": {"text": "A", "x": 960.0, "y": 540.0}}]})
	board.select_track(0)
	board.pause()
	board.seek(1.0)
	board._timeline.grab_focus()


# 前はキーの処理が無かった操作を、AviUtl2 の既定キーで行う。
func _default_keys() -> void:
	_reset_shot()
	await _settle()
	var range: RefCounted = board._timeline.frame_range
	_key("BracketLeft")
	board.seek(2.0)
	_key("BracketRight")
	_check(range.anchor >= 0 and range.endpoint(board._timeline, true) == 60 and range.endpoint(board._timeline, false) == 120,
		"[ と ] で選択の開始・終了 %s %s" % [range.endpoint(board._timeline, true), range.endpoint(board._timeline, false)])
	var level: int = board._timeline.scale_level()
	_key("AsciiCircum")
	_check(board._timeline.scale_level() == level + 1, "^ でレイヤーのズームイン")
	_key("BackSlash")
	_check(board._timeline.scale_level() == level, "￥ でズームアウト")
	var layer := int(board.shot.tracks[0].layer)
	board._timeline.grab_focus()
	_key("L")
	_check(board._layer_is_locked(layer), "レイヤー編集で L は現在のレイヤーをロック")
	_key("L")
	_check(not board._layer_is_locked(layer), "もう一度 L で解除")
	# レイヤー編集の外では L はアンカー操作のロックだけ（レイヤーはロックしない）。
	board._timeline.release_focus()
	_check(board._menu_shortcut(_event("L")) and not board._layer_is_locked(layer), "物を選んでいないと外の L は何もしない")
	board.select_track(0)
	board._timeline.release_focus()
	_check(board._menu_shortcut(_event("L")), "外では L をアンカーへ")
	_check(board._anchor_locks.has("a") and not board._layer_is_locked(layer), "外の L はアンカーをロックし、レイヤーは触らない")
	board._menu_shortcut(_event("L"))
	_check(not board._anchor_locks.has("a"), "もう一度で解除")
	board._timeline._key_range_start = 0.5
	level = board._timeline.scale_level()
	_check(board._menu_shortcut(_event("AsciiCircum")) and board._timeline.scale_level() == level, "キーの範囲をつかんでいる途中は動かさない")
	board._timeline._key_range_start = -1.0
	board.select_track(0)
	board._timeline.grab_focus()
	board.seek(1.0)
	_key("Ctrl+Shift+X")
	_check(board.shot.tracks.is_empty(), "Ctrl+Shift+X で切り取りして詰める")
	_check(not board._band_clipboard.is_empty(), "切り取った物は貼り付けられる")
	_key("Ctrl+Z")
	_check(board.shot.tracks.size() == 1, "元に戻す")
	board._show_track_status("")
	board._timeline.grab_focus()
	_key("F5")
	_check(String(board._track_status.text).contains("キャッシュを破棄"), "F5 でキャッシュを破棄")
	var before: int = board.get_edit_history().position
	_key("Ctrl+Shift+Space")
	_check(board._playing, "Ctrl+Shift+Space で再生")
	_key("Space")
	_check(not board._playing, "Space で止める（前からの処理）")
	_check(board.get_edit_history().position == before, "再生のキーで作品は変わらない")
	# 帯をつかんでいる途中は、メニューのキーは何もしない。
	board._timeline._band_id = "a"
	level = board._timeline.scale_level()
	_check(board._menu_shortcut(_event("AsciiCircum")) and board._timeline.scale_level() == level, "ドラッグ中は動かさない")
	board._timeline._band_id = ""


# 変えたキー・消した既定のキー。キーの処理が前からある操作は今までどおり読み替えで動く。
func _reassigned() -> void:
	var map := Shortcuts.bindings()
	map["ズームイン(レイヤー)"] = ["Ctrl+K", ""]
	map["キャッシュを破棄"] = ["", ""]
	map["現在のフレームを選択開始フレームにする"] = ["", ""]
	_check(Shortcuts.save(map), "保存")
	_reset_shot()
	board._timeline.frame_range.clear()
	var level: int = board._timeline.scale_level()
	_key("AsciiCircum")
	_check(board._timeline.scale_level() == level, "外した既定キーでは動かない")
	_key("Ctrl+K")
	_check(board._timeline.scale_level() == level + 1, "付けたキーで動く")
	_key("BracketLeft")
	_check(board._timeline.frame_range.anchor < 0, "外した [ では選択を始めない")
	board._show_track_status("")
	_key("F5")
	_check(not String(board._track_status.text).contains("キャッシュを破棄"), "外した F5 では何もしない")
	_check(not board._menu_shortcut(_event("S")), "S（分割）は前からの処理に任せる")
	_check(not board._menu_shortcut(_event("Q")), "どこにも付いていないキーは扱わない")
	# 既定キーのある操作から外し、既定キーの無い操作へ付け直したキーは、前の処理では動かない。
	map = Shortcuts.bindings()
	map["オブジェクトを削除"] = ["", ""]
	map["オブジェクトを左側に詰める"] = ["Delete", ""]
	Shortcuts.save(map)
	_check(Shortcuts.translate(_event("Delete")) == null, "前の処理へは渡さない")
	Shortcuts.save(Shortcuts.defaults())


func _run() -> void:
	Shortcuts.path = "user://test_menu_shortcut_keys_%d.cfg" % Time.get_ticks_usec()
	Shortcuts.load_settings()
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	_table()
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reset_shot()
	await _settle()
	bar = board.find_child("StoryMainMenu", true, false)
	_menu_text()
	await _default_keys()
	_reassigned()
	board.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Shortcuts.path))
	print("メニューのキー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
