# #1563 O10：カメラ制御の物を選んでいるとき、プレビューの右ボタンドラッグでカメラの視点を変える。
# 説明書の「カメラ制御の場合は右ボタンドラッグでカメラの視点の変更」。動かし方は推定：
#  - 右ドラッグ：目標点のまわりを回る（左右で横に回り、上下で見下ろす・見上げる）。X・Y・Z が変わる。
#  - Shift＋右ドラッグ：カメラと目標点をいっしょに画面と平行に動かす。X・Y・Z と目標X・Y・Z が変わる。
# 押して動かさずに離したときは、今までどおりプレビューの右クリックのメニュー（O5）へ渡す。
# 値の書き込みは下見の移動と同じく、キーのある時刻ならそのキー、無ければ自動キーで打つ。履歴は離したときに1回だけ積む。
# _input で受けるので、プレビューの右クリックのメニュー（cutscene_panel_layout.gd の _input）より先に届く
# （Godot は木の後ろの節から順に _input を呼ぶ。この節はプレビューの舞台の子なので、配置の節より後ろ）。
extends Node

const Cuts := preload("cutscene_sample.gd")
const Lens := preload("cutscene_camera_control.gd")
# この距離（画面の px）より動かしたらドラッグとみなす。プレビューの拡大ボタンと同じ。
const THRESHOLD := 3.0

var board: Control
var stage: Control
var _press: InputEventMouseButton = null
var _start := Vector2.ZERO
var _moved := false
var _track_id := ""
var _values := {}
var _scale := 1.0


static func attach(editor: Control, surface: Control) -> Node:
	var drag: Node = load("res://scripts/strategy/cutscene_camera_drag.gd").new()
	drag.name = &"StoryCameraControlDrag"
	drag.board = editor
	drag.stage = surface
	surface.add_child(drag)
	return drag


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			if _press == null and _can_start():
				_begin(event)
				_accept()
		elif _press != null:
			_release()
			_accept()
	elif event is InputEventMouseMotion and _press != null:
		_drag(event)
		_accept()


func _accept() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


# 停止中に、カメラ制御の物を選んでいて、ポインターがプレビューの上にあるときだけ受け持つ。
func _can_start() -> bool:
	if board == null or stage == null or not stage.is_visible_in_tree() or board._playing:
		return false
	var track: Dictionary = board._current()
	if track.get("kind") != Cuts.CAMERA_CONTROL:
		return false
	if board._timeline.lock_preview_with_layer and track.get("locked", false):
		return false
	var hovered := stage.get_viewport().gui_get_hovered_control()
	return hovered != null and (hovered == stage or stage.is_ancestor_of(hovered))


func _begin(event: InputEventMouseButton) -> void:
	_press = event.duplicate()
	_start = event.position
	_moved = false
	var track: Dictionary = board._current()
	_track_id = track.id
	_values = Cuts._track_pose(track, board._key_time(track))
	# 舞台の 1px が画面で何 px か。平行移動の量を舞台の px にそろえる。
	var canvas: Control = board._canvas
	_scale = maxf(0.0001, canvas._stage_view().x.x * canvas.get_global_transform_with_canvas().get_scale().x)


func _drag(event: InputEventMouseMotion) -> void:
	var delta: Vector2 = event.position - _start
	if not _moved and delta.length() < THRESHOLD:
		return
	var track := _track()
	if track.is_empty():
		return
	if not _moved:
		_moved = true
		board._begin_edit_group()
	var next := Lens.pan(_values, delta / _scale) if event.shift_pressed \
		else Lens.orbit(_values, -delta.x * Lens.ORBIT_DEGREES_PER_PIXEL, delta.y * Lens.ORBIT_DEGREES_PER_PIXEL)
	write(board, track, next)


func _release() -> void:
	var press := _press
	var moved := _moved
	_press = null
	_moved = false
	if moved:
		board._finish_preview_object_edit()
	elif board._panel_layout.has_method("_panel_input"):
		# 動かさなかったので、右クリックのメニューを出す側へ押した操作をそのまま渡す。
		board._panel_layout._panel_input(press, stage.get_window())


func _track() -> Dictionary:
	for track: Dictionary in board.shot.get("tracks", []):
		if track.id == _track_id:
			return track
	return {}


# 新しい値を書き込む（キーのある項目はこの時刻のキーへ。無ければ自動キーが入りのときだけ足す）。変えたら true。
# 物の直接操作は AviUtl2 と同じく区間の値を変える決まりに変えたが、カメラの経路はこの決まりのまま。
static func write(editor: Control, track: Dictionary, values: Dictionary) -> bool:
	var at: float = editor._key_time(track)
	var current := Cuts._track_pose(track, at)
	var staged: Array[Dictionary] = []
	for prop: String in values:
		var value := float(values[prop])
		if is_equal_approx(value, float(current.get(prop, 0.0))):
			continue
		var keys: Array = track.get("keys", {}).get(prop, [])
		var key: int = editor._camera_key_at(keys, at)
		if key < 0 and not keys.is_empty() and not editor._object_auto_key:
			editor._show_track_status("この時刻にはキーがありません。自動キーをオンにするか、キーを追加してください。")
			return false
		staged.append({"prop": prop, "value": value, "keys": keys, "key": key})
	if staged.is_empty():
		return false
	for edit: Dictionary in staged:
		editor._write_playhead_number(track, edit.prop, edit.value, at, edit.keys, edit.key)
	editor._show_track_status("")
	editor._changed("下見でカメラの視点を変更", editor._group_view)
	return true
