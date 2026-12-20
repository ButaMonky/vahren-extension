# #1563 「設定」→「共通操作の設定」。演出エディター全体のマウス操作を切り替える。
# ・ホイールクリックで右クリック操作：ホイール（中ボタン）の押下・ドラッグを右ボタンとして渡す。
#   ただし、もともとホイールドラッグに自分の役目がある部品（レイヤー編集＝タイムライン、プレビュー映像面、カメラの案内図）は元の動作のまま。
# ・Altキー+左クリックで右クリック操作：Alt を押しながらの左クリック・ドラッグを右ボタンとして渡す。
# どちらも既定は「切」。設定は user:// に保存し、この編集画面の中だけで効く。
extends Node

const DIALOG := "res://scripts/strategy/cutscene_common_ops_dialog.gd"
const WHEEL := "wheel_as_right"
const ALT := "alt_left_as_right"
# 中ボタンを自分で使う部品。カーソルがこの上（子を含む）にあるときは中ボタンを読み替えない。
const KEEP_MIDDLE := [preload("cutscene_camera_guide.gd")]

const MEDIA := {"move":"メディア移動量", "scale":"メディア拡大量", "rotation":"メディア回転量"}
static var _media := {}
const MOVES := {"A": "5f", "B": "1", "C": "30", "D": "60"}
static var _moves := MOVES.duplicate()
static var path := "user://cutscene_common_ops.cfg"
static var _values := {}
static var _loaded := false

var board: Control
# 読み替え中の元のボタン。押してから離すまで同じ読み替えを続ける。
var _source := MOUSE_BUTTON_NONE
# 読み替えたイベントを流し直している間。自分の出したイベントは二度読み替えない。
var _pushing := false


static func values() -> Dictionary:
	if not _loaded:
		load_settings()
	return _values.duplicate()


static func enabled(key: String) -> bool:
	return bool(values().get(key, false))


static func load_settings() -> void:
	_values = {WHEEL: false, ALT: false}
	_moves = MOVES.duplicate()
	_media.clear()
	_loaded = true
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return
	for key: String in _values:
		var value: Variant = config.get_value("mouse", key, false)
		_values[key] = value is bool and value
	for slot: String in MOVES:
		var text := str(config.get_value("frames", slot, MOVES[slot]))
		if valid_move(text):
			_moves[slot] = text
	for key: String in MEDIA:
		var step := str(config.get_value("media", key, "1"))
		if valid_step(step):
			_media[key] = step


static func valid_step(text: String) -> bool:
	return text.is_valid_float() and is_finite(text.to_float()) and text.to_float() > 0


static func media_step(prop: String) -> float:
	if not _loaded:
		load_settings()
	return float(_media.get("move" if prop in ["x","y"] else prop, "1"))


static func valid_move(text: String) -> bool:
	if text.ends_with("f"):
		var count := text.trim_suffix("f")
		return count.is_valid_int() and count.to_int() > 0
	return text.is_valid_float() and is_finite(text.to_float()) and text.to_float() > 0


static func frame_step(slot: String, fps: float) -> int:
	if not _loaded:
		load_settings()
	var text: String = _moves[slot]
	if text.ends_with("f"):
		return text.trim_suffix("f").to_int()
	return maxi(1, roundi(text.to_float() * fps))


static func save(settings: Dictionary, moves: Dictionary = {}, media: Dictionary = {}) -> bool:
	if not _loaded:
		load_settings()
	var config := ConfigFile.new()
	for key in [WHEEL, ALT]:
		config.set_value("mouse", key, bool(settings.get(key, false)))
	var updated := _moves.duplicate()
	for slot: String in MOVES:
		var text := str(moves.get(slot, _moves[slot]))
		if not valid_move(text):
			return false
		updated[slot] = text
		config.set_value("frames", slot, text)
	var amounts := _media.duplicate()
	for key: String in MEDIA:
		var step := str(media.get(key, amounts.get(key, "1")))
		if not valid_step(step):
			return false
		amounts[key] = step
		config.set_value("media", key, step)
	if config.save(path) != OK:
		return false
	_media = amounts
	_moves = updated
	_values = {WHEEL: bool(settings.get(WHEEL, false)), ALT: bool(settings.get(ALT, false))}
	_loaded = true
	return true


static func open_dialog(target: Control) -> void:
	var dialog := target.get_node_or_null(^"StoryCommonOpsDialog") as ConfirmationDialog
	if dialog == null:
		dialog = load(DIALOG).new()
		dialog.name = &"StoryCommonOpsDialog"
		target.add_child(dialog)
	dialog.edit(values(), _moves, _media)


# 編集画面に1つ置く（メニューの帯の子）。タブを別窓に分けたときは、その窓にも同じものを置く。
static func create(target: Control) -> Node:
	var node: Node = (load("res://scripts/strategy/cutscene_common_ops.gd") as GDScript).new()
	node.name = &"StoryCommonOps"
	node.board = target
	return node


func _ready() -> void:
	if get_viewport() == board.get_viewport() and not get_tree().node_added.is_connected(_window_added):
		get_tree().node_added.connect(_window_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_window_added):
		get_tree().node_added.disconnect(_window_added)


# 別窓にした編集パネルにも読み替えを置く。メニューや確認画面の窓には置かない。
func _window_added(node: Node) -> void:
	if node is Window and node.get_parent() == board._panel_layout and node.name.begins_with("StoryWindow_"):
		node.add_child(create(board))


# _input の段階で読み替え、元のイベントは処理済みにする。
# 読み替えた右ボタンのイベントは同じ窓へすぐ流し直すので、各部品の右クリック・右ドラッグの処理がそのまま動く。
func _input(event: InputEvent) -> void:
	if _pushing or not is_instance_valid(board) or not board.is_visible_in_tree():
		return
	var converted: InputEvent = null
	# 離す操作が開いたメニューなど別の窓へ行った場合は、押したままの印が消えた時点で読み替えを終える。
	if _source != MOUSE_BUTTON_NONE and event is InputEventMouse and not event.button_mask & _source_bit() \
			and not (event is InputEventMouseButton and event.button_index == _source):
		_source = MOUSE_BUTTON_NONE
	if event is InputEventMouseButton:
		converted = _button(event)
	elif event is InputEventMouseMotion and _source != MOUSE_BUTTON_NONE:
		converted = event.duplicate()
		converted.button_mask = _mask(event.button_mask)
	if converted == null:
		return
	var viewport := get_viewport()
	_pushing = true
	viewport.push_input(converted, true)
	_pushing = false
	viewport.set_input_as_handled()


func _button(event: InputEventMouseButton) -> InputEventMouseButton:
	var index := event.button_index
	# 前回の離しが別窓に届いていても、新しい押下は現在の修飾キーと設定で判定する。
	if event.pressed and index == _source:
		_source = MOUSE_BUTTON_NONE
	if event.pressed and _source == MOUSE_BUTTON_NONE:
		if index == MOUSE_BUTTON_MIDDLE and enabled(WHEEL) and _inside(true):
			_source = MOUSE_BUTTON_MIDDLE
		elif index == MOUSE_BUTTON_LEFT and event.alt_pressed and enabled(ALT) and _inside(false):
			_source = MOUSE_BUTTON_LEFT
		else:
			return null
	elif index != _source:
		return null
	var result := event.duplicate() as InputEventMouseButton
	result.button_index = MOUSE_BUTTON_RIGHT
	result.button_mask = _mask(event.button_mask)
	# Alt は右クリックの代わりの合図なので、受け取る側には Alt なしの右クリックとして渡す。
	if _source == MOUSE_BUTTON_LEFT:
		result.alt_pressed = false
	if not event.pressed:
		_source = MOUSE_BUTTON_NONE
	return result


func _source_bit() -> int:
	return MOUSE_BUTTON_MASK_MIDDLE if _source == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_LEFT


# 元のボタンの印を右ボタンの印に置き換える。
func _mask(mask: int) -> int:
	var bit := _source_bit()
	return mask & ~bit | MOUSE_BUTTON_MASK_RIGHT if mask & bit else mask


# カーソルの下がこの編集画面の中か。中ボタンは、ホイールドラッグを自分で使う部品の上なら対象外。
func _inside(middle: bool) -> bool:
	var control := get_viewport().gui_get_hovered_control()
	if control == null or not (control == board or board.is_ancestor_of(control)):
		return false
	if not middle:
		return true
	var timeline: Variant = board.get("_timeline")
	for node: Node in [control] + _ancestors(control):
		if node == timeline or node == board._preview_stage or KEEP_MIDDLE.has(node.get_script()):
			return false
	return true


func _ancestors(node: Node) -> Array:
	var result := []
	var parent := node.get_parent()
	while parent and parent != board:
		result.append(parent)
		parent = parent.get_parent()
	return result
