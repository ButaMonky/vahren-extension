# 章が変える拠点や道を、同じ縮尺の地図で前後比較する。
# 選択用に開いたときは、未公開の拠点や閉じた道の ID も選べる。
extends VBoxContainer

signal base_picked(id: String)
signal road_picked(from_id: String, to_id: String)

const MAP_SIZE := Vector2(1500.0, 1080.0)
const MAP_INK := Color("#17222d")
const ROAD_INK := Color("#e5d397")
const DIFFERENCE_INK := Color("#78e2c0")
const HIDDEN_INK := Color("#f4b879")
const LABEL_INK := Color("#f8fbff")
const BASE_KINDS := {"town": "町", "city": "市街", "fort": "砦", "castle": "城", "forest": "森", "ruin": "遺跡"}

var changed_base_ids: Array[String] = []
var changed_road_pairs: Array = []
var _background: Texture2D
var _map_bounds := MAP_SIZE
var _zoom := 1.0
var _pan_ratio := Vector2.ZERO
var _panes: Array[Control] = []


# 同じ地図座標と拡大率で表示する。選択用の場合は前の地図だけを出す。
func show_maps(before: Dictionary, after: Dictionary, background: Texture2D = null, picking := false) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_panes.clear()
	_background = background
	_map_bounds = MAP_SIZE.max(background.get_size()) if background != null else MAP_SIZE
	_reset_camera()
	var old_bases := _index_bases(before)
	var new_bases := _index_bases(after)
	var old_roads := _index_roads(before)
	var new_roads := _index_roads(after)
	var closed_roads := _index_roads({"roads": before.get("closed_roads", [])})
	changed_base_ids.clear()
	changed_road_pairs.clear()
	if not picking:
		_compare_bases(old_bases, new_bases)
		var old_directions := _road_directions(before)
		var new_directions := _road_directions(after)
		for link: Array in old_roads:
			if not new_roads.has(link) or old_directions.get(link, 0) != new_directions.get(link, 0):
				changed_road_pairs.append(link)
		for link: Array in new_roads:
			if not old_roads.has(link):
				changed_road_pairs.append(link)
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	var legend := Label.new()
	legend.text = "拠点や道をクリックして ID を確認" if picking else "緑の印＝変化　橙の点線＝この時点では表示・通行なし　矢印＝進める向き"
	legend.size_flags_horizontal = SIZE_EXPAND_FILL
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toolbar.add_child(legend)
	var reset := Button.new()
	reset.text = "全体を表示"
	reset.tooltip_text = "ホイールで拡大・縮小。中ボタンを押したまま移動します。"
	reset.pressed.connect(_reset_camera)
	toolbar.add_child(reset)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)
	if picking:
		_add_pane(columns, "地図から参照する", "WorldMapPicker", old_bases, {}, old_roads, closed_roads, before, true)
	else:
		_add_pane(columns, "変更前", "WorldMapBefore", old_bases, new_bases, old_roads, {}, before, false)
		_add_pane(columns, "変更後", "WorldMapAfter", new_bases, old_bases, new_roads, {}, after, false)


# ID で参照できる形にする。座標と表示で使う欄を地図の範囲に含める。
func _index_bases(snapshot: Dictionary) -> Dictionary:
	var result := {}
	for base: Dictionary in snapshot.get("bases", []):
		var id := String(base.get("id", ""))
		if id.is_empty():
			continue
		result[id] = base
		_map_bounds = _map_bounds.max(Vector2(base.get("x", 0), base.get("y", 0)) + Vector2(18, 18))
	return result


# 道の端の順番を入れ替えても、同じ道として照合する。
func _index_roads(snapshot: Dictionary) -> Dictionary:
	var result := {}
	for route: Array in snapshot.get("roads", []):
		if route.size() != 2:
			continue
		var pair := [String(route[0]), String(route[1])]
		pair.sort()
		result[pair] = true
	return result


# 片方向の道を、共通の両端に対する向きで覚える。
func _road_directions(snapshot: Dictionary) -> Dictionary:
	var result := {}
	for route: Array in snapshot.get("directed_roads", []):
		if route.size() != 2:
			continue
		var pair := [String(route[0]), String(route[1])]
		pair.sort()
		var facing := 1 if route[0] == pair[0] else 2
		result[pair] = int(result.get(pair, 0)) | facing
	for pair in result.keys():
		if result[pair] == 3:
			result.erase(pair)
	return result


# 画面上で変わる属性を比べ、同じ場所に印を付ける。
func _compare_bases(before: Dictionary, after: Dictionary) -> void:
	var ids := before.duplicate()
	ids.merge(after)
	for id: String in ids:
		var first: Dictionary = before.get(id, {})
		var last: Dictionary = after.get(id, {})
		for field: String in ["visible", "name", "owner", "kind", "x", "y"]:
			if first.get(field, true if field == "visible" else null) != last.get(field, true if field == "visible" else null):
				changed_base_ids.append(id)
				break


# 見出しの下に、拡大した地図がはみ出さない表示領域を作る。
func _add_pane(columns: HBoxContainer, caption: String, pane_name: String, bases: Dictionary,
		other_bases: Dictionary, roads: Dictionary, closed_roads: Dictionary, snapshot: Dictionary, picking: bool) -> void:
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = SIZE_EXPAND_FILL
	layout.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_child(layout)
	var title := Label.new()
	title.text = caption
	layout.add_child(title)
	var viewport_clip := Control.new()
	viewport_clip.custom_minimum_size = Vector2(140, 210)
	viewport_clip.size_flags_vertical = SIZE_EXPAND_FILL
	viewport_clip.clip_contents = true
	layout.add_child(viewport_clip)
	var pane := WorldMapPane.new()
	pane.name = pane_name
	pane.preview = self
	pane.bases = bases
	pane.other_bases = other_bases
	pane.roads = roads
	pane.closed_roads = closed_roads
	pane.directions = _road_directions(snapshot)
	pane.picking = picking
	for faction: Dictionary in snapshot.get("factions", []):
		var id := String(faction.get("id", ""))
		pane.factions[id] = Color.from_string(String(faction.get("color", "")), Color("#b9c9d4"))
		pane.faction_names[id] = String(faction.get("name", id))
	viewport_clip.add_child(pane)
	pane.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panes.append(pane)


# 前と後の両方に、拡大と移動を同じ値で反映する。
func _reset_camera() -> void:
	_zoom = 1.0
	_pan_ratio = Vector2.ZERO
	_refresh_maps()


# 各地図を描き直す。
func _refresh_maps() -> void:
	for pane: Control in _panes:
		pane.queue_redraw()


class WorldMapPane extends Control:
	var preview
	var picking := false
	var bases := {}
	var other_bases := {}
	var roads := {}
	var closed_roads := {}
	var directions := {}
	var factions := {}
	var faction_names := {}


	# 下の操作と描画に使う、この地図の位置と大きさ。
	func _map_rect() -> Rect2:
		var bounds: Vector2 = preview._map_bounds
		var extent := bounds * minf(size.x / bounds.x, size.y / bounds.y) * float(preview._zoom)
		return Rect2((size - extent) * 0.5 + extent * Vector2(preview._pan_ratio), extent)


	# 地図の座標を、この表示枠の座標へ変換する。
	func map_to_local(point: Vector2) -> Vector2:
		var rect := _map_rect()
		return rect.position + point * rect.size / Vector2(preview._map_bounds)


	# 地図上の拠点や道を拾い、共通の拡大率と表示位置を操作する。
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			var rect := _map_rect()
			if rect.has_area():
				preview._pan_ratio += event.relative / rect.size
				preview._refresh_maps()
				accept_event()
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var before := _map_rect()
				if not before.has_area():
					return
				var anchor: Vector2 = (event.position - before.position) / before.size
				var factor := 1.18 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18
				preview._zoom = clampf(preview._zoom * factor, 0.6, 6.0)
				var after := _map_rect()
				preview._pan_ratio += (event.position - after.position - anchor * after.size) / after.size
				preview._refresh_maps()
				accept_event()
			elif picking and event.button_index == MOUSE_BUTTON_LEFT:
				var id := _base_at(event.position)
				if not id.is_empty():
					preview.base_picked.emit(id)
					accept_event()
					return
				var link := _road_at(event.position)
				if not link.is_empty():
					preview.road_picked.emit(link[0], link[1])
					accept_event()


	# 小さな地図でも、まず拠点の印を優先して選ぶ。
	func _base_at(point: Vector2) -> String:
		var closest := 14.0
		var result := ""
		for id: String in bases:
			var distance := point.distance_to(_base_point(bases[id]))
			if distance < closest:
				closest = distance
				result = id
		return result


	# 端と端を結ぶ線で、最も近い道を選ぶ。
	func _road_at(point: Vector2) -> Array:
		var closest := 10.0
		var result := []
		for link: Array in roads:
			if not bases.has(link[0]) or not bases.has(link[1]):
				continue
			var nearest := Geometry2D.get_closest_point_to_segment(point,
				_base_point(bases[link[0]]), _base_point(bases[link[1]]))
			var distance := point.distance_to(nearest)
			if distance < closest:
				closest = distance
				result = link
		return result


	# 表示名と Lua で使う ID を、指した場所で見分ける。
	func _get_tooltip(at_position: Vector2) -> String:
		var id := _base_at(at_position)
		if not id.is_empty():
			var base: Dictionary = bases[id]
			if picking:
				return "%s（%s）" % [base.get("name", id), id]
			if base.get("visible", true) or id in preview.changed_base_ids:
				var owner: String = faction_names.get(base.get("owner", ""), "所属なし")
				var kind: String = BASE_KINDS.get(base.get("kind", ""), "拠点")
				return "%s（%s）\n%s・%s" % [base.get("name", id), id, kind,
					owner if base.get("visible", true) else "非公開"]
		if not picking:
			return "ホイールで拡大・縮小。中ボタンを押したまま移動します。"
		var road := _road_at(at_position)
		if not road.is_empty():
			return "%s ― %s" % [road[0], road[1]]
		return "拠点や道をクリックして ID を確認します。"


	# 道を先、拠点を後に描き、横に並べても印が読めるようにする。
	func _draw() -> void:
		if preview == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), MAP_INK)
		if preview._background != null:
			draw_texture_rect(preview._background, _map_rect(), false, Color(0.65, 0.65, 0.65))
		for link: Array in roads:
			_draw_road(link, closed_roads.has(link))
		for link: Array in preview.changed_road_pairs:
			if not roads.has(link):
				_draw_road(link, true)
		for base: Dictionary in bases.values():
			_draw_base(base, bool(base.get("visible", true)))
		for id: String in preview.changed_base_ids:
			if not bases.has(id) and other_bases.has(id):
				_draw_base(other_bases[id], false)


	# 道の変化は実線と点線の違いでも読めるようにする。
	func _draw_road(link: Array, ghost: bool) -> void:
		var first: Dictionary = bases.get(link[0], other_bases.get(link[0], {}))
		var last: Dictionary = bases.get(link[1], other_bases.get(link[1], {}))
		if first.is_empty() or last.is_empty():
			return
		var a := _base_point(first)
		var b := _base_point(last)
		if ghost:
			draw_dashed_line(a, b, HIDDEN_INK, 2.5, 7.0)
			return
		draw_line(a, b, MAP_INK, 5.0, true)
		var color := DIFFERENCE_INK if link in preview.changed_road_pairs else ROAD_INK
		draw_line(a, b, color, 2.5, true)
		var facing: int = directions.get(link, 0)
		if facing != 0 and a.distance_to(b) >= 20.0:
			var direction := (b - a).normalized() * (1.0 if facing == 1 else -1.0)
			var tip := (a + b) * 0.5 + direction * 5.0
			var foot := tip - direction * 10.0
			var side := direction.orthogonal() * 5.0
			var triangle := PackedVector2Array([tip, foot + side, foot - side])
			draw_colored_polygon(triangle, color)


	# 名前・持ち主・公開状態の変化に印を付ける。隠れた地点は中抜きにする。
	func _draw_base(base: Dictionary, visible_base: bool) -> void:
		var id := String(base.get("id", ""))
		var changed: bool = id in preview.changed_base_ids
		if not visible_base and not picking and not changed:
			return
		var point := _base_point(base)
		var color: Color = factions.get(base.get("owner", ""), Color("#c6d0d8"))
		draw_circle(point, 8.0, MAP_INK)
		if visible_base:
			match base.get("kind", ""):
				"city":
					draw_rect(Rect2(point - Vector2(5, 5), Vector2(10, 10)), color)
				"fort", "castle":
					draw_rect(Rect2(point - Vector2(5, 2), Vector2(10, 6)), color)
					for x: float in [-5.0, -1.0, 3.0]:
						draw_rect(Rect2(point + Vector2(x, -5.0), Vector2(2, 3)), color)
				_:
					draw_circle(point, 5.0, color)
		else:
			draw_arc(point, 5.5, 0.0, TAU, 16, HIDDEN_INK, 1.7, true)
		if changed:
			draw_arc(point, 10.0, 0.0, TAU, 24, DIFFERENCE_INK if visible_base else HIDDEN_INK, 2.0, true)
		var font := get_theme_default_font()
		var caption := String(base.get("name", id))
		var label_width := minf(170.0, font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x)
		var offset := Vector2(12, 5) if point.x + 12 + label_width <= size.x else Vector2(-12 - label_width, 5)
		var ink := LABEL_INK if visible_base else HIDDEN_INK
		draw_string_outline(font, point + offset, caption, HORIZONTAL_ALIGNMENT_LEFT, label_width, 15, 4, MAP_INK)
		draw_string(font, point + offset, caption, HORIZONTAL_ALIGNMENT_LEFT, label_width, 15, ink)


	# 拠点の位置を線と印で共用する。
	func _base_point(base: Dictionary) -> Vector2:
		return map_to_local(Vector2(base.get("x", 0), base.get("y", 0)))
