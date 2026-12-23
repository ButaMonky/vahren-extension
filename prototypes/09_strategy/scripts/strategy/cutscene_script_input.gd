# スクリプト制御の input（#2673 段階7）：1コマ分のマウス・キー・コントローラーの状態（写し）を持ち、文に渡す。画面の部品は持たない。
# 写しは Lua に渡すので鍵は文字（String）。`snapshot.x = …` の形は鍵が StringName になるので使わない。
extends RefCounted

const BUTTONS := ["left", "right", "middle"]
const STICK_DEADZONE := 0.2  # これ未満の傾きは 0, 0
const HALF := 0.5  # スティックを方向として読む・引き金を押したと読む境目
const STICK_AXES := {"left": [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], "right": [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]}
# 左スティックの軸 → [負の向きの名前, 正の向きの名前]。右スティックは名前なし。
const AXIS_NAMES := {JOY_AXIS_LEFT_X: ["left", "right"], JOY_AXIS_LEFT_Y: ["up", "down"]}
const TRIGGER_NAMES := {JOY_AXIS_TRIGGER_LEFT: "pad_lt", JOY_AXIS_TRIGGER_RIGHT: "pad_rt"}
const PAD_NAMES := {JOY_BUTTON_A: "ok", JOY_BUTTON_B: "cancel", JOY_BUTTON_X: "pad_x", JOY_BUTTON_Y: "pad_y",
	JOY_BUTTON_BACK: "pad_back", JOY_BUTTON_START: "pad_start", JOY_BUTTON_LEFT_SHOULDER: "pad_l",
	JOY_BUTTON_RIGHT_SHOULDER: "pad_r", JOY_BUTTON_DPAD_UP: "up", JOY_BUTTON_DPAD_DOWN: "down",
	JOY_BUTTON_DPAD_LEFT: "left", JOY_BUTTON_DPAD_RIGHT: "right"}
const KEY_NAME_LISTS := {KEY_ENTER: ["ok", "enter"], KEY_KP_ENTER: ["ok", "enter"], KEY_SPACE: ["ok", "space"],
	KEY_ESCAPE: ["cancel"], KEY_UP: ["up"], KEY_DOWN: ["down"], KEY_LEFT: ["left"], KEY_RIGHT: ["right"],
	KEY_SHIFT: ["shift"], KEY_CTRL: ["ctrl"], KEY_TAB: ["tab"], KEY_BACKSPACE: ["backspace"]}

# 今から動かす文に渡す写し。空なら決まった値（neutral）。
static var _current := {}
# 遅れて追う効果の覚え（null なら持たない）と、入れ子の場面の道順（#2673 段階7c）。
static var _store: Variant = null
static var _scope := ""


static func neutral() -> Dictionary:
	var buttons := {}
	for name: String in BUTTONS:
		buttons[name] = {"down": false, "pressed": false, "released": false, "count": 0, "x": 0.0, "y": 0.0}
	return {"x": 0.0, "y": 0.0, "inside": false, "seen": false, "clock": 0.0, "buttons": buttons,
		"keys": {}, "sticks": {"left": {"x": 0.0, "y": 0.0}, "right": {"x": 0.0, "y": 0.0}}}


# キー・コントローラーの出来事 → [{"source": 元を区別する文字, "names": 名前の配列, "down": 押したか}]。
# 表に無い出来事・自動の繰り返し（echo）は空の配列。左スティックの1回の動きは逆向きの2件になる。
static func key_change(event: InputEvent) -> Array:
	if event is InputEventKey:
		return _keyboard_change(event)
	if event is InputEventJoypadButton:
		if not PAD_NAMES.has(event.button_index):
			return []
		return [_change("pad%d:b%d" % [event.device, event.button_index], [PAD_NAMES[event.button_index]], event.pressed)]
	if event is InputEventJoypadMotion:
		var source := "pad%d:a%d" % [event.device, event.axis]
		if TRIGGER_NAMES.has(event.axis):
			return [_change(source + "+", [TRIGGER_NAMES[event.axis]], event.axis_value > HALF)]
		if AXIS_NAMES.has(event.axis):
			return [_change(source + "-", [AXIS_NAMES[event.axis][0]], event.axis_value < -HALF),
				_change(source + "+", [AXIS_NAMES[event.axis][1]], event.axis_value > HALF)]
	return []


static func _change(source: String, names: Array, down: bool) -> Dictionary:
	return {"source": source, "names": names.duplicate(), "down": down}


static func _keyboard_change(event: InputEventKey) -> Array:
	if event.echo:
		return []
	var code := event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	# 文字・数字はキーボード上の位置で読む。
	var spot := event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	var source := "key:%d" % spot
	# 左右の Shift・Ctrl は別の元。
	if code == KEY_SHIFT or code == KEY_CTRL:
		source += ":%d" % event.location
	var names: Array = []
	if KEY_NAME_LISTS.has(code):
		names = KEY_NAME_LISTS[code]
	elif spot >= KEY_A and spot <= KEY_Z:
		names = [String.chr(spot).to_lower()]
	elif spot >= KEY_0 and spot <= KEY_9:
		names = [String.chr(spot)]
	elif spot >= KEY_KP_0 and spot <= KEY_KP_9:
		names = [str(spot - KEY_KP_0)]
	if names.is_empty():
		return []
	return [_change(source, names, event.pressed)]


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
	var _keys := {}  # 名前 → {down, pressed, released, count}
	var _held := {}  # 元 → {"names": 名前の配列, "counted": 台本に押したと数えたか}
	var _axes := {}  # 台の番号 → {軸: 値}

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

	# まだ押していると覚えていない元か（スティックの揺れや倒し続けは false）。
	func is_new_source(source: String) -> bool:
		return not _held.has(source)

	# 新しく押された名前を返す。覚えている元は何もしない。
	func key_press(source: String, names: Array) -> Array:
		var fresh: Array = []
		if _held.has(source):
			return fresh
		_held[source] = {"names": names.duplicate(), "counted": true}
		for name: String in names:
			if not _keys.has(name):
				_keys[name] = {"down": false, "pressed": false, "released": false, "count": 0}
			var state: Dictionary = _keys[name]
			if not state["down"]:
				state["down"] = true
				state["pressed"] = true
				state["count"] = int(state["count"]) + 1
				fresh.append(name)
		return fresh

	# 押していることだけ覚える（ゲームの部品が使った押下）。印・回数・down は立てない。
	func key_swallow(source: String, names: Array) -> void:
		if not _held.has(source):
			_held[source] = {"names": names.duplicate(), "counted": false}

	func key_release(source: String) -> void:
		if not _held.has(source):
			return
		var entry: Dictionary = _held[source]
		_held.erase(source)
		if not entry["counted"]:
			return
		for name: String in entry["names"]:
			if not _counted_holds(name):
				_keys[name]["down"] = false
				_keys[name]["released"] = true

	func _counted_holds(name: String) -> bool:
		for entry: Dictionary in _held.values():
			if entry["counted"] and name in entry["names"]:
				return true
		return false

	func axis(device: int, index: int, value: float) -> void:
		if not _axes.has(device):
			_axes[device] = {}
		_axes[device][index] = value

	# 全部離し、覚えた元を消し、スティックを 0 にする。
	func release_keys() -> void:
		for source: String in _held.keys():
			key_release(source)
		_axes.clear()

	# 傾きが一番大きい台の値。
	func _stick(side: String) -> Dictionary:
		var best := Vector2.ZERO
		for values: Dictionary in _axes.values():
			var tilt := Vector2(values.get(STICK_AXES[side][0], 0.0), values.get(STICK_AXES[side][1], 0.0))
			if tilt.length() > best.length():
				best = tilt
		best = Vector2.ZERO if best.length() < STICK_DEADZONE else best.limit_length(1.0)
		return {"x": best.x, "y": best.y}

	# 回数とボタンを消す。位置と inside、スティックは残す。
	# 押しっぱなしのキーは覚えたまま「数えていない」にする（一度離すまで押していない扱い）。
	func reset() -> void:
		_keys = {}
		for entry: Dictionary in _held.values():
			entry["counted"] = false
		for name: String in BUTTONS:
			_buttons[name] = {"down": false, "pressed": false, "released": false, "count": 0, "x": 0.0, "y": 0.0}

	# 写しを返し、pressed・released の印を消す。
	func take() -> Dictionary:
		var result := peek()
		for name: String in _buttons:
			_buttons[name]["pressed"] = false
			_buttons[name]["released"] = false
		for name: String in _keys:
			_keys[name]["pressed"] = false
			_keys[name]["released"] = false
		return result

	func peek() -> Dictionary:
		return {"x": _point.x, "y": _point.y, "inside": _inside, "seen": _seen, "clock": _clock,
			"buttons": _buttons.duplicate(true), "keys": _keys.duplicate(true),
			"sticks": {"left": _stick("left"), "right": _stick("right")}}
