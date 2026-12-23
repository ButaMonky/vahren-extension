# スクリプト制御の input（#2673 段階7）：1コマ分のマウスの状態（写し）を持ち、文に渡す。画面の部品は持たない。
# 写しは Lua に渡すので鍵は文字（String）。`snapshot.x = …` の形は鍵が StringName になるので使わない。
extends RefCounted

const BUTTONS := ["left", "right", "middle"]

# 今から動かす文に渡す写し。空なら決まった値（neutral）。
static var _current := {}


static func neutral() -> Dictionary:
	var buttons := {}
	for name: String in BUTTONS:
		buttons[name] = {"down": false, "pressed": false, "released": false, "count": 0, "x": 0.0, "y": 0.0}
	return {"x": 0.0, "y": 0.0, "inside": false, "buttons": buttons}


static func use(snapshot: Dictionary) -> void:
	_current = snapshot


static func current() -> Dictionary:
	return neutral() if _current.is_empty() else _current


# 画面の出来事を集めて写しにする。point は画面の座標（中心が 0,0）。
class Collector extends RefCounted:
	var _point := Vector2.ZERO
	var _inside := false
	var _buttons := {}

	func _init() -> void:
		reset()

	func move(point: Vector2, inside: bool) -> void:
		_point = point
		_inside = inside

	# 窓の外：位置は最後の値のまま、ボタンは全部離した扱い。
	func leave() -> void:
		_inside = false
		release_all()

	func press(button: String, point: Vector2) -> void:
		if not _buttons.has(button):
			return
		var state: Dictionary = _buttons[button]
		state["down"] = true
		state["pressed"] = true
		state["count"] = int(state["count"]) + 1
		state["x"] = point.x
		state["y"] = point.y

	# 押した合図を受けていないボタンは何もしない。
	func release(button: String) -> void:
		if not _buttons.has(button) or not _buttons[button]["down"]:
			return
		_buttons[button]["down"] = false
		_buttons[button]["released"] = true

	func release_all() -> void:
		for name: String in _buttons:
			release(name)

	# 回数とボタンを消す。位置と inside は残す。
	func reset() -> void:
		for name: String in BUTTONS:
			_buttons[name] = {"down": false, "pressed": false, "released": false, "count": 0, "x": 0.0, "y": 0.0}

	# 写しを返し、pressed・released の印を消す。
	func take() -> Dictionary:
		var result := peek()
		for name: String in _buttons:
			_buttons[name]["pressed"] = false
			_buttons[name]["released"] = false
		return result

	func peek() -> Dictionary:
		return {"x": _point.x, "y": _point.y, "inside": _inside, "buttons": _buttons.duplicate(true)}
