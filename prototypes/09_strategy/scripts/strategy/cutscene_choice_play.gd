# 演出の中の選択画面（帯 choice）段階B：止まっている間の選び方。
# カーソルの動き・マウスの当たり・決めた後の行き先と結果を、画面なしで計算する。
extends RefCounted

const Choice := preload("cutscene_choice.gd")
const Keys := preload("res://scripts/keyframes.gd")
const HIT_PADDING := 8.0
const LOOK_NUMBERS := ["x", "y", "scale", "rotation", "opacity"]


# 止まっている間の選択の状態。
class Session:
	var band := ""
	var cursor := 0
	var selected := -1
	var timer := 0.0
	var wait := 0.0

	func is_decided() -> bool:
		return selected >= 0


static func open(track: Dictionary) -> Session:
	var session := Session.new()
	session.band = String(track.get("id", ""))
	var properties := Choice.filled_properties(track.get("properties", {}))
	session.cursor = clampi(int(properties.default_index), 0, maxi(0, track.get("items", []).size() - 1))
	return session


# 決定に使う入力（Enter・矢印・左クリック）か。決めた後もこれだけは選択画面で止め、ほかは通す。
static func is_control(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.button_index == MOUSE_BUTTON_LEFT
	if not (event is InputEventKey or event is InputEventAction):
		return false
	for action in ["ui_accept", "ui_up", "ui_down", "ui_left", "ui_right"]:
		if event.is_action(action):
			return true
	return false


# 戦略・戦闘で同じ描画位置を使い、選択と決定後の入力を扱う。
static func handle_input(session: Session, track: Dictionary, canvas: Control, event: InputEvent,
		redraw: Callable, decide: Callable) -> bool:
	if session.is_decided():
		return is_control(event)
	if (event is InputEventKey or event is InputEventAction) and event.pressed and not event.is_echo():
		if event.is_action_pressed("ui_accept"):
			decide.call(session.cursor)
			return true
		var dir := Vector2.ZERO
		if event.is_action_pressed("ui_up"):
			dir = Vector2.UP
		elif event.is_action_pressed("ui_down"):
			dir = Vector2.DOWN
		elif event.is_action_pressed("ui_left"):
			dir = Vector2.LEFT
		elif event.is_action_pressed("ui_right"):
			dir = Vector2.RIGHT
		if dir != Vector2.ZERO:
			var frame: Dictionary = canvas.choice_frame(session.band)
			if not frame.is_empty():
				session.cursor = neighbor(centers(track, frame.pose), session.cursor, dir)
				redraw.call()
			return true
	elif event is InputEventMouseMotion:
		# #1352：当たりは見えている位置。今のカーソルに当たっている間は入れ替えない。
		var hit: int = canvas.choice_hit(session.band, event.global_position, session.cursor)
		if hit >= 0 and hit != session.cursor:
			session.cursor = hit
			redraw.call()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hit: int = canvas.choice_hit(session.band, event.global_position, session.cursor)
		if hit >= 0:
			session.cursor = hit
			decide.call(hit)
		return true  # 項目の外のクリックでは待ちを解かない
	return false


# 結果の名前（空なら帯の id）。
static func result_name(track: Dictionary) -> String:
	var name := String(track.get("properties", {}).get("result_name", ""))
	return name if not name.is_empty() else String(track.get("id", ""))


# 決めた項目が「選んだ」の見た目へ変わる秒数（そのあいだ止まったまま）。
static func selected_seconds(track: Dictionary, index: int) -> float:
	return float(Choice.filled_item(track.items[index]).looks.selected.duration)


# 項目の中心（舞台の座標）。pose は帯のその時刻の設定（x・y のずらしを含む）。
static func centers(track: Dictionary, pose: Dictionary) -> Array[Vector2]:
	var shift := Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0)))
	var result: Array[Vector2] = []
	for entry: Dictionary in track.get("items", []):
		var look: Dictionary = Choice.filled_item(entry).looks.normal
		result.append(Vector2(float(look.x), float(look.y)) + shift)
	return result


# 矢印キーの向き dir（単位ベクトル）で一番近い項目。無ければ今のまま。
static func neighbor(points: Array[Vector2], from: int, dir: Vector2) -> int:
	var best := from
	var best_score := INF
	for index in points.size():
		if index == from:
			continue
		var delta := points[index] - points[from]
		var along := delta.dot(dir)
		if along <= 0.0:
			continue
		var score := along + 2.0 * absf(delta.cross(dir))
		if score < best_score:
			best_score = score
			best = index
	return best


# 点 point（舞台の座標）に当たる項目。重なれば後ろの項目（手前に描かれる）を優先。無ければ -1。
# #1352：shown を渡すと、項目ごとの今出ている見た目（移り変わりの途中ならその時点の x・y・大きさ・回転）
# で当たりを取る。渡さなければ「ふつう」の見た目。見えている場所だけが選べ、空いた元の場所は当たらない。
# prefer（今のカーソル）に当たっていれば、重なる手前の項目よりそちらを優先する
# （カーソルの項目が動いて別の項目に重なっても、ポインターを少し動かしただけで入れ替わらない）。
static func item_at(track: Dictionary, pose: Dictionary, point: Vector2, shown: Array = [], prefer := -1) -> int:
	var items: Array = track.get("items", [])
	if prefer >= 0 and prefer < items.size() and _hits(track, pose, point, shown, prefer):
		return prefer
	for index in range(items.size() - 1, -1, -1):
		if _hits(track, pose, point, shown, index):
			return index
	return -1


# 点 point が項目 index の板（板が無ければ文字の大きさ）に当たるか。
static func _hits(track: Dictionary, pose: Dictionary, point: Vector2, shown: Array, index: int) -> bool:
	var shift := Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0)))
	var font := float(Choice.filled_properties(track.get("properties", {})).font_size)
	var item := Choice.filled_item(track.items[index])
	var look: Dictionary = item.looks.normal
	if index < shown.size() and shown[index] is Dictionary:
		look = shown[index]
	var size := Vector2(float(item.plate.width), float(item.plate.height))
	if size.x <= 0.0 or size.y <= 0.0:
		size = Vector2(maxf(font * String(item.label).length(), font), font * 1.4)
	var scale := maxf(float(look.scale), 0.0001)
	var center := Vector2(float(look.x), float(look.y)) + shift
	var local := (point - center).rotated(-deg_to_rad(float(look.rotation))) / scale
	return absf(local.x) <= size.x * 0.5 + HIT_PADDING and absf(local.y) <= size.y * 0.5 + HIT_PADDING


# 項目ごとの見た目の移り変わり。「その見た目へ変わる時」の補間と秒（その見た目の easing・duration）で、
# 今出ている値から目標の見た目へ向かう。途中で目標が変わっても、そのときの値から続ける（跳ばない）。
class Motion:
	var looks: Array[Dictionary] = []    # 項目ごとの3つの見た目（欠けは既定で補い済み）
	var shown: Array[Dictionary] = []    # 今出ている値
	var origin: Array[Dictionary] = []   # 変わり始めの値
	var target: Array[String] = []
	var elapsed: Array[float] = []

	# 見た目の途中の値 a から b へ、補間 easing で進み具合 progress（0〜1）まで進めた値。
	static func blend_look(a: Dictionary, b: Dictionary, easing: String, progress: float) -> Dictionary:
		var k := Keys.ease_t(easing, progress)
		var result := b.duplicate()
		for key: String in LOOK_NUMBERS:
			result[key] = lerpf(float(a[key]), float(b[key]), k)
		result.color = "#" + Color(String(a.color)).lerp(Color(String(b.color)), k).to_html(true)
		return result

	func _init(track: Dictionary) -> void:
		for entry: Dictionary in track.get("items", []):
			var item_looks: Dictionary = Choice.filled_item(entry).looks
			looks.append(item_looks)
			shown.append(item_looks.normal.duplicate())
			origin.append(item_looks.normal.duplicate())
			target.append("normal")
			elapsed.append(0.0)

	# 項目ごとの目標の見た目の名前。変わった項目だけ、今の値から新しい変化を始める。
	func retarget(names: Array[String]) -> void:
		for index in mini(names.size(), target.size()):
			if names[index] == target[index]:
				continue
			origin[index] = shown[index].duplicate()
			target[index] = names[index]
			elapsed[index] = 0.0
			_update(index)

	func advance(delta: float) -> void:
		for index in target.size():
			elapsed[index] += maxf(0.0, delta)
			_update(index)

	func _update(index: int) -> void:
		var goal: Dictionary = looks[index][target[index]]
		var duration := float(goal.duration)
		var progress := 1.0 if duration <= 0.0 else clampf(elapsed[index] / duration, 0.0, 1.0)
		shown[index] = blend_look(origin[index], goal, String(goal.easing), progress)

	func is_moving() -> bool:
		for index in target.size():
			if elapsed[index] < float(looks[index][target[index]].duration):
				return true
		return false
