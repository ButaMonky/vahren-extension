# スクリプト制御の input（#2673 段階7）：1コマ分のマウスの状態（写し）を持ち、文に渡す。画面の部品は持たない。
# 写しは Lua に渡すので鍵は文字（String）。`snapshot.x = …` の形は鍵が StringName になるので使わない。
extends RefCounted

const BUTTONS := ["left", "right", "middle"]

# 今から動かす文に渡す写し。空なら決まった値（neutral）。
static var _current := {}
# 遅れて追う効果の覚え（null なら持たない）と、入れ子の場面の道順（#2673 段階7c）。
static var _store: Variant = null
static var _scope := ""


static func neutral() -> Dictionary:
	var buttons := {}
	for name: String in BUTTONS:
		buttons[name] = {"down": false, "pressed": false, "released": false, "count": 0, "x": 0.0, "y": 0.0}
	return {"x": 0.0, "y": 0.0, "inside": false, "seen": false, "clock": 0.0, "buttons": buttons}


# store は遅れの覚え。null なら覚えを持たず、遅れ 0 と同じに動く。scope は入れ子の場面の道順。
static func use(snapshot: Dictionary, store: Variant = null, scope := "") -> void:
	_current = snapshot
	_store = store
	_scope = scope


static func current() -> Dictionary:
	return neutral() if _current.is_empty() else _current


# 目標へ追い付く途中の値を返す。key は帯と効果の番号。覚えの形は
# {鍵: {"offset": Vector2, "clock": float, "moving": bool, "used": bool}}
static func follow(key: String, target: Vector2, delay: float) -> Vector2:
	if not _store is Dictionary:
		return target
	var full := _scope + "|" + key
	var clock := float(current().get("clock", 0.0))
	var offset := Vector2.ZERO
	var elapsed := 0.0
	var entry: Variant = _store.get(full)
	if entry is Dictionary and entry["used"]:
		# この採時で本体が計算済み。残像・モーションブラーの過去の時刻の呼び出しは覚えを書き換えない。
		return target if delay <= 0.0 else entry["offset"]
	if entry is Dictionary:
		offset = entry["offset"]
		if clock != float(entry["clock"]):
			# 追い付いた後の動き始めは1コマ分にする（長く止まった後の瞬間移動を防ぐ）。
			elapsed = maxf(0.0, clock - float(entry["clock"])) if entry["moving"] else 1.0 / 60.0
	if delay <= 0.0:
		offset = target
	elif elapsed > 0.0:
		offset += (target - offset) * (1.0 - pow(0.05, elapsed / delay))
		if offset.distance_to(target) < 0.5:
			offset = target
	_store[full] = {"offset": offset, "clock": clock, "moving": offset.distance_to(target) >= 0.5, "used": true}
	return offset


static func forget(key: String) -> void:
	if _store is Dictionary:
		_store.erase(_scope + "|" + key)


# 画面の出来事を集めて写しにする。point は画面の座標（中心が 0,0）。
class Collector extends RefCounted:
	var _point := Vector2.ZERO
	var _inside := false
	var _buttons := {}
	var _seen := false
	var _clock := 0.0

	func _init() -> void:
		reset()

	func move(point: Vector2, inside: bool) -> void:
		_point = point
		_inside = inside
		_seen = true

	# 実際の時間を進める（遅れて追う効果が使う）。reset() では戻さない。
	func tick(delta: float) -> void:
		_clock += maxf(0.0, delta)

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
		return {"x": _point.x, "y": _point.y, "inside": _inside, "seen": _seen, "clock": _clock,
			"buttons": _buttons.duplicate(true)}
