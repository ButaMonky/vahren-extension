# 部隊の隊長と兵を1人ずつ描く。兵ごとに画面部品や画像を作らない。
extends Control

const COLUMNS := 8
const CELL := Vector2(44, 50)
const IMAGE_SIZE := Vector2(36, 36)
const CAPTAIN_COLOR := Color(0.98, 0.81, 0.46)
const SOLDIER_COLOR := Color(0.70, 0.73, 0.76)

var leader_texture: Texture2D
var _troop_texture: Texture2D
var _captain_name := ""
var _captain_type := ""
var _troop_name := ""
var _level := 0
var _troops := 0


# 戦略上の人材のレベルと、戦闘に渡す兵種・兵数を設定する。
func setup(captain: Texture2D, troop: Texture2D, captain_name: String, captain_type: String,
		troop_name: String, level: int, troops: int) -> void:
	leader_texture = captain
	_troop_texture = troop
	_captain_name = captain_name
	_captain_type = captain_type
	_troop_name = troop_name
	_level = level
	_troops = maxi(0, troops)
	custom_minimum_size = Vector2(CELL.x * COLUMNS, CELL.y * ceili(float(slot_count()) / COLUMNS))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_PASS
	queue_redraw()


# 隊長と、出撃データに含まれる兵のみを数える。
func slot_count() -> int:
	return _troops + 1


# 隊長を先頭の金枠で示し、兵は8枚目の次から下の段に続ける。
func _draw() -> void:
	var ui_font := get_theme_default_font()
	for i in slot_count():
		var origin := Vector2(i % COLUMNS, floori(float(i) / COLUMNS)) * CELL
		var frame := Rect2(origin + Vector2(2, 2), Vector2(38, 36))
		var color := CAPTAIN_COLOR if i == 0 else SOLDIER_COLOR
		draw_rect(frame, Color(0.09, 0.09, 0.10, 0.9))
		draw_rect(frame, Color(color, 0.75 if i == 0 else 0.32), false, 1)
		var unit := leader_texture if i == 0 else _troop_texture
		if unit != null:
			draw_texture_rect(unit, Rect2(origin + Vector2(3, 2), IMAGE_SIZE), false)
		else:
			draw_string(ui_font, origin + Vector2(0, 26), "―", HORIZONTAL_ALIGNMENT_CENTER, 42, 15, color)
		if i == 0:
			draw_string(ui_font, origin + Vector2(0, 49), "Lv%d" % _level, HORIZONTAL_ALIGNMENT_CENTER, 42, 14, color)


# ポインターを置いた1体の情報を返す。兵のレベルは戦略データに存在しない。
func _get_tooltip(at_position: Vector2) -> String:
	var col := floori(at_position.x / CELL.x)
	var row := floori(at_position.y / CELL.y)
	var slot := row * COLUMNS + col
	if col < 0 or col >= COLUMNS or row < 0 or slot >= slot_count():
		return ""
	if slot == 0:
		return "%s　隊長 Lv%d（%s）" % [_captain_name, _level, _captain_type]
	return "%s　兵 %d人目" % [_troop_name, slot]
