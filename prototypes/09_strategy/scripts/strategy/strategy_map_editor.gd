# 戦略地図。シナリオの拠点を直接動かし、拠点を選んで道と退却路を描く。
extends Control

signal close_requested
signal play_requested(scenario: Dictionary)

const Document := preload("scenario_authoring.gd")
const StrategyData := preload("strategy_data.gd")
const EventEditor := preload("scenario_event_editor.gd")
const FactionEditor := preload("scenario_faction_editor.gd")
const ProjectInspector := preload("scenario_project_inspector.gd")
const AssetRepairEditor := preload("scenario_asset_repair_editor.gd")
const Composition := preload("cutscene_composition.gd")
const ScriptRoot := preload("cutscene_script_root.gd")
const CutsceneTrackBar := preload("cutscene_track_bar.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const BattleTime := preload("res://scripts/battle_time.gd")
const BattleObjectives := preload("res://scripts/battle_objectives.gd")
const MotionRig := preload("res://scripts/motion_rig.gd")
const TerrainData := preload("res://scripts/effect_data.gd")
const PreviewFootprint := preload("res://scripts/map_footprint.gd")
const PreviewSurface := preload("res://scripts/map_surface.gd")
const BundledPath := preload("res://scripts/strategy/bundled_path.gd")
const DEFAULT := "res://data/strategy/scenario.json"
const ACTIONS := {"select": "選ぶ・動かす", "add": "拠点を足す", "road": "道を引く",
	"closed_road": "開通待ち", "retreat": "退却路を引く"}
const MAP_HISTORY_LIMIT := 40

var doc := Document.new()
# #1319：イベント編集で削除した場面の保管。同じ作品を編集しているあいだ、画面を開き直しても残す（作品ファイルには保存しない）。
var _deleted_scene_hold: Array = []
var initial_data := {}
var initial_portable_work := {}
# 試遊から戻る時に、保存先と未保存の印を復元する（#1183）。work_session() の値。
var initial_session := {}
var portable_work := {}
var selected := ""
var action := "select"
var map_canvas: MapCanvas
var _inspector: VBoxContainer
var _status: Label
var _actions := {}
var _path := ""
# 開いた／最後に保存した時点の保存先ファイルの指紋。空なら比較しない（#1267）。
var _disk_hash := ""
var _conflict_dialog: ConfirmationDialog
var _edit_state := EventEditor.EditState.new()
var _dirty: bool:
	get: return _edit_state.is_dirty() or not _same_map_state(doc.data, _map_saved)
var _map_saved := {}
var _map_undo: Array[Dictionary] = []
var _map_redo: Array[Dictionary] = []
var _undo_button: Button
var _redo_button: Button
var _edit_menu: PopupMenu
var _repair_previous: Dictionary = {}
var _title_label: Label
var _focus_name_once := false
var _shown_title := ""
var _repair_cancel: Button
var _repair_map_slot := "default"
var _battle_map_picker: Button
var _battle_switch_picker: Button
var _battle_map_event: EventEditor
var _battle_map_return: Button
var _project_issues: ProjectInspector.IssuePanel
# 終了の呼び出し。試験で差し替える（空なら get_tree().quit()）。
var quit_action := Callable()
const CONFIRM_GROUP := &"strategy_confirm_dialog"
var _quit_dialog: ConfirmationDialog
# #1207：通常保存が検査で止まったときに、作者が選んで押す下書き保存の段。
var _draft_row: HBoxContainer
var _draft_button: Button


class MapCanvas extends Control:
	const MAP_SIZE := Vector2(1500, 1080)
	const RETREAT := Color("#90e3ca")
	var panel
	var background: Texture2D
	var zoom := 1.0
	var pan := Vector2.ZERO
	var drag := ""
	var drag_offset := Vector2.ZERO
	var drag_before := {}
	var hover := Vector2(-1, -1)  # 道を引く時の仮の線の先（画面の座標）
	var show_regions := false     # #852：拠点のまわりを地方ごとの色で薄く塗る

	# 地方の名前から決まった色を作る（同じ名前はいつも同じ色）。
	static func region_color(region: String) -> Color:
		return Color.from_hsv(float(hash(region) & 0xffff) / 65536.0, 0.55, 0.95, 0.30)

	# 小さい背景でも従来の座標範囲は残し、大きい背景の端まで拠点を編集する。
	func map_size() -> Vector2:
		return MAP_SIZE if background == null else MAP_SIZE.max(background.get_size())

	func _rect() -> Rect2:
		var bounds := map_size()
		var scale := minf(size.x / bounds.x, size.y / bounds.y) * zoom
		var extent := bounds * maxf(0.01, scale)
		return Rect2((size - extent) * 0.5 + pan, extent)

	func map_to_local(point: Vector2) -> Vector2:
		var rect := _rect()
		return rect.position + point * rect.size / map_size()

	func local_to_map(point: Vector2) -> Vector2:
		var rect := _rect()
		return (point - rect.position) * map_size() / rect.size

	func _at_base(point: Vector2) -> String:
		var result := ""
		var best := 20.0
		for base: Dictionary in panel.doc.data.get("bases", []):
			var distance := point.distance_to(map_to_local(Vector2(base.x, base.y)))
			if distance < best:
				result = base.id
				best = distance
		return result

	func _get_cursor_shape(point: Vector2) -> CursorShape:
		if panel.action != "select":
			return CURSOR_ARROW
		if not drag.is_empty():
			return CURSOR_DRAG
		return CURSOR_MOVE if not _at_base(point).is_empty() else CURSOR_ARROW


	func _gui_input(event: InputEvent) -> void:
		# 道を引く道具：Esc か右クリックで始点を外す（#851）。
		if panel.is_linking() and not panel.selected.is_empty():
			var cancel_key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
			var cancel_click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
			if cancel_key or cancel_click:
				panel.clear_link_start()
				accept_event()
				return
		if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed:
			if event.keycode in [KEY_Z, KEY_Y]:
				panel._change_map_history(event.keycode == KEY_Y or event.shift_pressed)
				accept_event()
				return
		if event is InputEventMouseButton:
			if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var anchor := local_to_map(event.position)
				var multiplier := 1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
				zoom = clampf(zoom * multiplier, 0.7, 4.0)
				pan += event.position - map_to_local(anchor)
				queue_redraw()
				accept_event()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					grab_focus()
					var base := _at_base(event.position)
					var point := local_to_map(event.position)
					panel.map_pressed(base, point)
					if panel.action == "select" and not base.is_empty():
						drag = base
						drag_before = panel._map_state()
						var entry: Dictionary = panel.doc.get_base(base)
						drag_offset = point - Vector2(entry.x, entry.y)
				else:
					if not drag_before.is_empty():
						panel._record_map_edit(drag_before)
						drag_before = {}
					drag = ""
				accept_event()
		elif event is InputEventMouseMotion:
			if panel.is_linking() and not panel.selected.is_empty():
				hover = event.position
				queue_redraw()
			if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
				pan += event.relative
				queue_redraw()
				accept_event()
			elif not drag.is_empty() and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				if panel.doc.move_base(drag, (local_to_map(event.position) - drag_offset).clamp(Vector2.ZERO, map_size())):
					queue_redraw()
				accept_event()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#161b22"))
		if background != null:
			draw_texture_rect(background, _rect(), false, Color(0.75, 0.75, 0.75))
		if panel.doc.data.is_empty():
			return
		var positions := {}
		for base: Dictionary in panel.doc.data.bases:
			positions[base.id] = map_to_local(Vector2(base.x, base.y))
		for link: Array in panel.doc.data.roads:
			var a: Vector2 = positions[link[0]]
			var b: Vector2 = positions[link[1]]
			if panel.doc.road_is_closed(link[0], link[1]):
				draw_dashed_line(a, b, Color("#e8ca8f"), 2.5, 8.0)
			else:
				draw_line(a, b, Color("#26232a"), 6.0, true)
				draw_line(a, b, Color("#e8ca8f"), 2.5, true)
		for link: Array in panel.doc.data.get("retreat_routes", []):
			var a: Vector2 = positions[link[0]]
			var b: Vector2 = positions[link[1]]
			var v := (b - a).normalized()
			a += v.orthogonal() * 5.0
			b += v.orthogonal() * 5.0
			draw_dashed_line(a, b, RETREAT, 2.5, 8.0)
			var tip := a.lerp(b, 0.7)
			draw_colored_polygon(PackedVector2Array([tip + v * 9, tip - v * 5 + v.orthogonal() * 5,
				tip - v * 5 - v.orthogonal() * 5]), RETREAT)
		# 始点からマウスまで伸びる仮の線。
		if panel.is_linking() and positions.has(panel.selected) and hover.x >= 0.0:
			draw_dashed_line(positions[panel.selected], hover, Color(1, 1, 1, 0.75), 2.0, 6.0)
		if show_regions:
			for base: Dictionary in panel.doc.data.bases:
				var region := String(base.get("region", "")).strip_edges()
				if not region.is_empty():
					draw_circle(positions[base.id], 46.0, region_color(region))
		var font := get_theme_default_font()
		var factions := {}
		for f: Dictionary in panel.doc.data.factions:
			factions[f.id] = Color.from_string(String(f.get("color", "")), Color("#a2a9b3"))
		for base: Dictionary in panel.doc.data.bases:
			var point: Vector2 = positions[base.id]
			draw_circle(point, 12, Color("#191d26"))
			draw_circle(point, 8, factions.get(base.get("owner", ""), Color("#c0c4ce")))
			if base.id == panel.selected:
				draw_arc(point, 15, 0, TAU, 28, Color.WHITE, 2.0, true)
				if panel.is_linking():
					draw_arc(point, 20, 0, TAU, 32, Color("#ffd75e"), 2.0, true)
		var labels := label_layout(positions, font)
		for base: Dictionary in panel.doc.data.bases:
			if not labels.has(base.id):
				continue
			var spot: Rect2 = labels[base.id]
			var baseline := spot.position + Vector2(0, font.get_ascent(16))
			draw_string_outline(font, baseline, base.name, 0, -1, 16, 5, Color("#161b22"))
			draw_string(font, baseline, base.name, 0, -1, 16, Color.WHITE)

	# 名前の札が重ならないよう、下・上・右・左の順に空いている場所へ置く（地図ソフトと同じ考え方）。
	# 選んでいる拠点を先に置く。どこも空いていない札は描かず、拡大して空けばまた出る。
	# 画面の端からはみ出す場所も使わない。
	func label_layout(positions: Dictionary, font: Font) -> Dictionary:
		var order: Array = panel.doc.data.bases.duplicate()
		order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a.id == panel.selected and b.id != panel.selected)
		var marks: Array[Rect2] = []
		for base: Dictionary in order:
			var point: Vector2 = positions[base.id]
			marks.append(Rect2(point - Vector2(13, 13), Vector2(26, 26)))
		var placed: Array[Rect2] = []
		var result := {}
		var height := font.get_height(16)
		for base: Dictionary in order:
			var point: Vector2 = positions[base.id]
			var width := font.get_string_size(base.name, 0, -1, 16).x
			var tries := [Vector2(-width / 2.0, 15), Vector2(-width / 2.0, -15 - height),
				Vector2(17, -height / 2.0), Vector2(-17 - width, -height / 2.0)]
			var chosen := Rect2()
			var found := false
			for offset: Vector2 in tries:
				var rect := Rect2(point + offset, Vector2(width, height))
				if not _hits(rect, placed, marks, point):
					chosen = rect
					found = true
					break
			if not found:
				continue
			placed.append(chosen)
			result[base.id] = chosen
		return result

	func _hits(rect: Rect2, placed: Array[Rect2], marks: Array, own: Vector2) -> bool:
		if not Rect2(Vector2.ZERO, size).encloses(rect):
			return true
		var padded := rect.grow(2.0)
		for other: Rect2 in placed:
			if padded.intersects(other):
				return true
		for mark: Rect2 in marks:
			if not mark.has_point(own) and padded.intersects(mark):
				return true
		return false


func _ready() -> void:
	ScriptRoot.set_editor(_script_work_root)
	var title_timer := Timer.new()
	title_timer.wait_time = 0.4
	title_timer.autostart = true
	title_timer.timeout.connect(refresh_title)
	add_child(title_timer)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var surface := ColorRect.new()
	surface.color = Color("#232932")
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(surface)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["top", "left", "bottom", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	_build_author_menu(layout)
	var tools := HBoxContainer.new()
	layout.add_child(tools)
	_repair_cancel = _button(tools, "修復を取り消す…", _request_cancel_repair)
	_repair_cancel.hide()
	var group := ButtonGroup.new()
	for key: String in ACTIONS:
		var b := _button(tools, ACTIONS[key], set_action.bind(key))
		b.toggle_mode = true
		b.button_group = group
		_actions[key] = b
	tools.add_child(VSeparator.new())
	_undo_button = _button(tools, "元に戻す", _change_map_history.bind(false))
	_undo_button.name = "StrategyMapUndo"
	_undo_button.tooltip_text = "拠点・道・退却路の編集を元に戻します。地図上でCtrl+Z。"
	_redo_button = _button(tools, "やり直す", _change_map_history.bind(true))
	_redo_button.name = "StrategyMapRedo"
	_redo_button.tooltip_text = "戻した地図の編集をやり直します。地図上でCtrl+Y。"
	_battle_map_return = _button(tools, "戦闘場面に戻る", _return_to_battle_scene)
	_battle_map_return.name = &"StrategyReturnToBattleScene"
	_battle_map_return.hide()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(spacer)
	_title_label = _label(tools, "新しい作品", 15)
	_title_label.name = "StrategyEditorFile"
	_title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(body)
	map_canvas = MapCanvas.new()
	map_canvas.panel = self
	map_canvas.clip_contents = true
	map_canvas.focus_mode = Control.FOCUS_CLICK
	map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_canvas.custom_minimum_size = Vector2(440, 330)
	body.add_child(map_canvas)
	map_canvas.resized.connect(map_canvas.queue_redraw)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 300
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_inspector)
	_project_issues = ProjectInspector.IssuePanel.new()
	_project_issues.name = &"StrategyProjectInspectDock"
	_project_issues.docked = true
	_project_issues.hide()
	_project_issues.refresh_requested.connect(_refresh_project_issues)
	_project_issues.fix_requested.connect(_follow_current_project_issue)
	layout.add_child(_project_issues)
	_status = _label(layout, "", 16)
	_draft_row = HBoxContainer.new()
	_draft_row.name = &"StrategyRepairDraftRow"
	layout.add_child(_draft_row)
	_draft_button = _button(_draft_row, "修復用の下書きとして別に保存…", _request_repair_draft)
	_draft_button.name = &"StrategyRepairDraftSave"
	_draft_button.tooltip_text = "検査で保存できない今の状態を、正常な作品とは別の下書きファイルに残します。\n下書きは制作専用で、ゲーム登録・通常の読み込み・配布には使えません。"
	_draft_row.hide()
	if initial_data.is_empty():
		_load(DEFAULT)
	else:
		doc.begin_trial_edit(initial_data, initial_portable_work)
		_set_document(DEFAULT)
		portable_work = initial_portable_work
		_restore_session(initial_session)
	set_action("select")


# 試遊へ出る前の作業状態。戻った時に保存先と未保存の印を元へ戻すために使う。
func work_session() -> Dictionary:
	return {"path": _path, "map_saved": _map_saved.duplicate(true), "dirty": _dirty,
		"portable_work": portable_work.duplicate(true), "disk_hash": _disk_hash, "draft": doc.draft.duplicate()}


func _restore_session(session: Dictionary) -> void:
	if session.is_empty():
		return
	_path = String(session.get("path", _path))
	_map_saved = session.get("map_saved", _map_saved).duplicate(true)
	_disk_hash = String(session.get("disk_hash", ""))
	portable_work = session.get("portable_work", portable_work).duplicate(true)
	# 下書きを編集中に試遊へ出た場合も、戻ったら下書きとして扱う（#1207）。
	doc.draft = session.get("draft", {}).duplicate()
	_refresh_draft_controls()
	# 演出の取り消し履歴は戻さないが、未保存の印は失わない。
	if bool(session.get("dirty", false)):
		_edit_state.other_dirty = true
	refresh_title()


func set_action(value: String) -> void:
	if not ACTIONS.has(value):
		return
	action = value
	_actions[value].set_pressed_no_signal(true)
	map_canvas.hover = Vector2(-1, -1)
	map_canvas.queue_redraw()
	_status.text = {
		"select": "拠点をドラッグして動かす　　中ドラッグ：地図を動かす　　ホイール：拡大・縮小",
		"add": "地図をクリックして拠点を足す",
		"road": "始点の拠点を押してください（押した次の拠点と道でつなぎ、つないだ先が次の始点になります）",
		"closed_road": "道の片方の端の拠点を押してください（次に押した拠点との道を開通待ちに切り替えます）",
		"retreat": "退却元の拠点を押してください（次に押した拠点へ退却の矢印を足す・外す）",
	}[value]
	# つなぐ道具に替えた時に選んでいた拠点は、そのまま始点になる（足した拠点からすぐ道を引ける）。
	if is_linking() and not doc.get_base(selected).is_empty():
		_status.text = "始点：%s。つなぐ先の拠点を押してください（右クリック・Esc で始点を外す）" % _base_name(selected)


func map_pressed(id: String, point: Vector2) -> void:
	_repair_map_slot = "default"
	var before := {}
	if action == "add":
		if not Rect2(Vector2.ZERO, map_canvas.map_size()).has_point(point):
			return
		before = _map_state()
		var added := doc.add_base(next_base_name(), point, "town", "")
		if not added.is_empty():
			selected = added
			# 足した直後は名前の欄を選んだ状態にする（#850）。Enter で確定し、そのまま次を足せる。
			_focus_name_once = true
	elif is_linking():
		# 決まり（#851）：始点が無ければ押した拠点が始点。始点があれば、押した拠点とつなぎ（もう一度なら外す）、
		# つないだ先が次の始点になる。始点をもう一度押しても始点のまま。何も無い所を押すと始点を外す。
		if id.is_empty():
			clear_link_start()
			return
		if id == selected:
			_status.text = "始点：%s のままです。つなぐ先の拠点を押してください（右クリック・Esc で始点を外す）" % _base_name(id)
		elif selected.is_empty():
			selected = id
			_status.text = "始点：%s。つなぐ先の拠点を押してください（右クリック・Esc で始点を外す）" % _base_name(id)
		else:
			before = _map_state()
			var from := selected
			if action == "closed_road":
				var closed := not doc.road_is_closed(from, id)
				if doc.set_road_closed(from, id, closed):
					_status.text = ("開通待ちにしました（イベントのLua変更で開けます）。" if closed else "最初から通れる道に戻しました。")
				else:
					_status.text = "先に、この二つの拠点を結ぶ道を引いてください。"
			else:
				var key := "roads" if action == "road" else "retreat_routes"
				var links: Array = doc.data.get(key, [])
				var enabled := [from, id] not in links and (action == "retreat" or [id, from] not in links)
				if action == "road":
					doc.set_road(from, id, enabled)
				else:
					doc.set_retreat(from, id, enabled)
				var what := "道" if action == "road" else "退却路"
				_status.text = "%s–%s の%sを%s。続けて %s からつなげます（右クリック・Esc で終わる）" % [
					_base_name(from), _base_name(id), what, "足しました" if enabled else "外しました", _base_name(id)]
			selected = id
	elif not id.is_empty():
		selected = id
	elif action == "select":
		selected = ""
	if not before.is_empty():
		_record_map_edit(before)
	_refresh()


# 新しい拠点の名前の初期値。「拠点1」「拠点2」…のうち、まだ使っていない一番小さい番号（#850）。
func next_base_name() -> String:
	var used := {}
	for base: Dictionary in doc.data.get("bases", []):
		used[String(base.get("name", ""))] = true
	var number := 1
	while used.has("拠点%d" % number):
		number += 1
	return "拠点%d" % number


func is_linking() -> bool:
	return action in ["road", "retreat", "closed_road"]


# 道を引く道具の始点を外す。
func clear_link_start() -> void:
	selected = ""
	set_action(action)
	_refresh()


func _base_name(id: String) -> String:
	return String(doc.get_base(id).get("name", id))


func mark_dirty() -> void:
	_edit_state.other_dirty = true


# 地図だけの履歴を持つ。変更していない作品データや画像は複製しない。
func _map_state() -> Dictionary:
	var state := {"bases": doc.data.get("bases", []).duplicate(true),
		"roads": doc.data.get("roads", []).duplicate(true), "selected": selected}
	if doc.data.has("map_image"):
		state["map_image"] = doc.data.map_image
	for key in ["retreat_routes", "closed_roads"]:
		if doc.data.has(key):
			state[key] = doc.data[key].duplicate(true)
	return state


func _same_map_state(a: Dictionary, b: Dictionary) -> bool:
	if a.get("map_image") != b.get("map_image"):
		return false
	if a.get("roads", []) != b.get("roads", []) or a.get("retreat_routes") != b.get("retreat_routes"):
		return false
	if a.get("closed_roads", []) != b.get("closed_roads", []):
		return false
	var left: Array = a.get("bases", [])
	var right: Array = b.get("bases", [])
	if left.size() != right.size():
		return false
	for i in left.size():
		if left[i].id != right[i].id or left[i].x != right[i].x or left[i].y != right[i].y:
			return false
	return true


func _record_map_edit(before: Dictionary) -> void:
	if not _repair_previous.is_empty() or _same_map_state(doc.data, before):
		return
	_map_undo.append({"before": before, "after": _map_state()})
	if _map_undo.size() > MAP_HISTORY_LIMIT:
		_map_undo.pop_front()
	_map_redo.clear()
	_refresh_map_history()


func _refresh_map_history() -> void:
	_undo_button.disabled = not _repair_previous.is_empty() or _map_undo.is_empty()
	_redo_button.disabled = not _repair_previous.is_empty() or _map_redo.is_empty()
	_edit_menu.set_item_disabled(0, _undo_button.disabled)
	_edit_menu.set_item_disabled(1, _redo_button.disabled)


func _change_map_history(forward: bool) -> void:
	var source := _map_redo if forward else _map_undo
	if source.is_empty() or not _repair_previous.is_empty() or not map_canvas.drag.is_empty():
		return
	var change: Dictionary = source.back()
	var expected: Dictionary = change.before if forward else change.after
	var target: Dictionary = change.after if forward else change.before
	if not _same_map_state(doc.data, expected):
		_status.text = "別の操作で地図が変わったため、履歴を適用できません。"
		return
	if not _apply_map_state(target, expected):
		_status.text = "本拠地・人材・イベントが使っている拠点を履歴で消すことはできません。"
		return
	source.pop_back()
	var destination := _map_undo if forward else _map_redo
	destination.append(change)
	_refresh_map_history()
	_refresh()
	_status.text = "地図の編集をやり直しました。" if forward else "地図の編集を元に戻しました。"


func _apply_map_state(state: Dictionary, previous: Dictionary) -> bool:
	var target_ids := {}
	for base: Dictionary in state.bases:
		target_ids[base.id] = true
	# 後から人材やイベントが参照した拠点は、通常の削除と同じ条件で保護する。
	var disappearing := {}
	for base: Dictionary in doc.data.bases:
		if target_ids.has(base.id):
			continue
		var check := Document.new()
		check.data = doc.data.duplicate()
		check.data.bases = doc.data.bases.duplicate()
		if not check.remove_base(base.id):
			return false
		disappearing[base.id] = base.duplicate(true)
	# 消える拠点は現在の名前・地図などを退避し、反対向きの履歴で復元する。
	for i in previous.bases.size():
		var id: String = previous.bases[i].id
		if disappearing.has(id):
			previous.bases[i] = disappearing[id]
	var restored := []
	for saved: Dictionary in state.bases:
		var base := doc.get_base(saved.id)
		if base.is_empty():
			base = saved.duplicate(true)
		base.x = saved.x
		base.y = saved.y
		restored.append(base)
	doc.data.bases = restored
	doc.data.roads = state.roads.duplicate(true)
	for key in ["retreat_routes", "closed_roads"]:
		if state.has(key):
			doc.data[key] = state[key].duplicate(true)
		else:
			doc.data.erase(key)
	if state.get("map_image") != previous.get("map_image"):
		if state.has("map_image"):
			doc.data.map_image = state.map_image
		else:
			doc.data.erase("map_image")
		map_canvas.background = StrategyData.map_texture(String(state.get("map_image", "")))
	selected = state.selected
	_repair_map_slot = "default"
	return true


func _refresh() -> void:
	_battle_map_picker = null
	_battle_switch_picker = null
	for child in _inspector.get_children():
		_inspector.remove_child(child)
		child.queue_free()
	var base := doc.get_base(selected)

	_label(_inspector, "拠点", 21)
	if base.is_empty():
		_label(_inspector, "地図の拠点を選ぶ", 16)
		_button(_inspector, "地図の絵を替える…", _choose_background)
	else:
		var id_label := _label(_inspector, "ID：" + String(base.id), 13)
		id_label.name = "StrategyBaseId"
		id_label.modulate = Color(1, 1, 1, 0.55)
		id_label.tooltip_text = "保存やイベントで使う名前です。表示には使いません。"
		var name_field := _line("名前", base.name, func(value: String): base.name = value)
		name_field.name = "StrategyBaseName"
		name_field.text_submitted.connect(func(_text: String): name_field.release_focus())
		if _focus_name_once:
			_focus_name_once = false
			name_field.grab_focus()
			name_field.select_all()
		_region_field(base)
		_options("形", {"castle": "城", "fort": "砦", "town": "町", "village": "村"},
			String(base.get("kind", "town")), _set_base_kind.bind(base))
		if base.get("kind") == "castle":
			_fortress_visibility_setting(base)
		var owners := {"": "なし"}
		for f: Dictionary in doc.data.factions:
			owners[f.id] = f.name
		var owner := _options("持ち主", owners, String(base.get("owner", "")), _change_base_owner.bind(base))
		owner.name = "StrategyBaseOwner"
		_monthly_income_setting(base)
		_garrison_capacity_setting(base)
		_fortification_setting(base)
		var battle_map := String(base.get("maps", {}).get(_repair_map_slot, ""))
		var map_label := "戦う地図" if _repair_map_slot == "default" else "戦う地図（%s）" % _repair_map_slot
		_show_battle_map_preview(map_label, battle_map)
		_battle_map_picker = _button(_inspector, "ゲーム用の地図を選ぶ…",
			_choose_battle_map.bind(base, battle_map, _repair_map_slot))
		_battle_map_picker.name = "StrategyBaseMapPicker"
		_chapter_battlefield_settings(base)
		_battle_time_setting(base)
		_battle_ai_script_settings(base)
		_battle_objectives_setting(base)
		_battle_switch_settings(base)
		_button(_inspector, "この拠点を削除…", _confirm_remove)
	map_canvas.queue_redraw()


# 作品全体の名前と出撃上限を、拠点の設定と独立して変更する。
func _open_project_settings() -> void:
	var settings := ConfirmationDialog.new()
	settings.name = "StrategyProjectSettings"
	settings.title = "作品の設定"
	settings.ok_button_text = "適用"
	settings.cancel_button_text = "キャンセル"
	var form := VBoxContainer.new()
	settings.add_child(form)
	_label(form, "シナリオ名", 16)
	var field := LineEdit.new()
	field.name = "StrategyProjectName"
	field.text = String(doc.data.get("name", ""))
	field.custom_minimum_size.x = 420
	form.add_child(field)
	settings.register_text_enter(field)
	var main := _sortie_limit_field(form, "出撃する本隊の部隊数上限（0は無制限）",
			&"StrategyMainSortieLimit", "main_sortie_limit")
	var support := _sortie_limit_field(form, "援軍の派遣元1拠点あたりの部隊数上限（0は無制限）",
			&"StrategyReinforcementOriginLimit", "reinforcement_origin_limit")
	var starts := _person_start_fields(form)
	settings.confirmed.connect(_apply_project_settings.bind(field, main, support, starts, settings))
	settings.canceled.connect(settings.queue_free)
	add_child(settings)
	settings.popup_centered()
	field.grab_focus()
	field.select_all()


func _sortie_limit_field(form: Container, title: String, node_name: StringName, key: String) -> SpinBox:
	_label(form, title, 16)
	var field := SpinBox.new()
	field.name = node_name
	field.max_value = StrategyData.Core.SORTIE_LIMIT_MAX
	field.step = 1
	field.rounded = true
	field.value = doc.data.get(key, 0)
	form.add_child(field)
	return field


func _person_start_fields(form: Container) -> VBoxContainer:
	_label(form, "本人として開始できる人材（複数選択）", 16)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	form.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "StrategyPersonStarts"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var initial: Array = doc.data.get("person_starts", [])
	var problems := Document.person_start_problems(doc.data)
	var people := {}
	for person: Dictionary in doc.data.persons:
		people[person.get("id")] = person
	# 既存の登録を先頭に並べ、元の順序を保つ。削除後も登録を外せる。
	var ids := initial.duplicate()
	for id in problems:
		if problems[id] == "" and id not in initial:
			ids.append(id)
	for id in ids:
		var person: Dictionary = people.get(id, {})
		var row := HBoxContainer.new()
		list.add_child(row)
		var choice := CheckBox.new()
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.set_meta("person_id", id)
		choice.button_pressed = id in initial
		var reason: String = problems.get(id, "人材が見つかりません。")
		var status := "在野" if person.get("faction", "") == "" else "家臣"
		choice.text = "%s（%s）" % [person.get("name", id), status] if reason.is_empty() else "%s（要確認）" % id
		choice.tooltip_text = str(id) if reason.is_empty() else reason
		choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(choice)
		choice.toggled.connect(_show_person_intro.bind(row, id))
		if choice.button_pressed:
			_show_person_intro(true, row, id)
	if ids.is_empty():
		_label(list, "開始できる人材がいません。", 15)
	scroll.custom_minimum_size.y = minf(144, list.get_combined_minimum_size().y)
	return list


func _show_person_intro(checked: bool, row: Container, id: String) -> void:
	var selector := row.get_node_or_null("PersonIntro") as OptionButton
	if selector != null:
		selector.visible = checked
		return
	if not checked:
		return
	selector = OptionButton.new()
	selector.name = "PersonIntro"
	selector.tooltip_text = "この人材で遊び始めたときに開く章"
	selector.fit_to_longest_item = false
	selector.custom_minimum_size.x = 160
	selector.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	selector.add_item("開始時の章：なし")
	selector.set_item_metadata(0, "")
	var previous: String = doc.data.get("person_intro_events", {}).get(id, "")
	for event: Dictionary in doc.data.get("events", []):
		selector.add_item(String(event.get("name", event.id)))
		var index := selector.item_count - 1
		selector.set_item_metadata(index, event.id)
		if event.id == previous:
			selector.select(index)
	if not previous.is_empty() and selector.selected == 0:
		selector.add_item("%s（章が見つかりません）" % previous)
		var missing := selector.item_count - 1
		selector.set_item_metadata(missing, previous)
		selector.select(missing)
	row.add_child(selector)


# 適用時にだけ変更し、省略できる項目を使わない旧作品の保存形式を保つ。
func _apply_project_settings(field: LineEdit, main: SpinBox, support: SpinBox, starts: VBoxContainer, settings: ConfirmationDialog) -> void:
	var changed := field.text != String(doc.data.get("name", ""))
	if changed:
		doc.data.name = field.text
	var limits := {"main_sortie_limit": main, "reinforcement_origin_limit": support}
	for key: String in limits:
		var input: SpinBox = limits[key]
		input.apply()
		var count := int(input.value)
		if count == doc.data.get(key, 0):
			continue
		if count == 0:
			doc.data.erase(key)
		else:
			doc.data[key] = count
		changed = true
	var selected_starts: Array[String] = []
	var intros := {}
	for choice: CheckBox in starts.find_children("*", "CheckBox", true, false):
		if not choice.button_pressed:
			continue
		var id: String = choice.get_meta("person_id")
		selected_starts.append(id)
		var intro := choice.get_parent().get_node("PersonIntro") as OptionButton
		var event_id: String = intro.get_selected_metadata()
		if not event_id.is_empty() or doc.data.get("person_intro_events", {}).get(id) == "":
			intros[id] = event_id
	if selected_starts != doc.data.get("person_starts", []):
		if selected_starts.is_empty():
			doc.data.erase("person_starts")
		else:
			doc.data.person_starts = selected_starts
		changed = true
	if intros != doc.data.get("person_intro_events", {}):
		if intros.is_empty():
			doc.data.erase("person_intro_events")
		else:
			doc.data.person_intro_events = intros
		changed = true
	if changed:
		mark_dirty()
	settings.queue_free()


# ファイル名と地図名を見て、選んだ戦場を判断できるようにする。
func _show_battle_map_preview(heading: String, reference: String) -> void:
	_label(_inspector, heading, 15)
	var caption := _label(_inspector, "未指定", 15)
	caption.name = "StrategyBaseMapName"
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if reference.is_empty():
		return
	var resolved := DataLoader.battle_map_path(reference)
	caption.text = reference.get_file()
	caption.tooltip_text = reference
	var file := FileAccess.open(resolved, FileAccess.READ)
	if file == null:
		caption.text += "　見つかりません"
		return
	if file.get_length() > 16 * 1024 * 1024:
		caption.text += "　下見の上限を超えています"
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not _is_exported_map(json.data):
		caption.text += "　下見を表示できません"
		return
	var data: Dictionary = json.data
	var image := _battle_map_preview(data)
	if image == null:
		caption.text += "　下見を表示できません"
		return
	var title := String(data.get("name", "")).strip_edges()
	if not title.is_empty():
		var title_label := _label(_inspector, title, 17)
		title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_label.tooltip_text = title
		_inspector.move_child(title_label, caption.get_index())
	var preview := TextureRect.new()
	preview.name = "StrategyBaseMapThumbnail"
	preview.custom_minimum_size = Vector2(0, 88)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.texture = ImageTexture.create_from_image(image)
	_inspector.add_child(preview)


# 戦闘を読み込まず、地形行から最大160×96画素だけを真上から描く。
func _battle_map_preview(data: Dictionary) -> Image:
	var dimensions: Variant = data.get("size")
	var rows: Variant = data.get("terrain")
	var palette: Variant = data.get("terrain_palette")
	if not dimensions is Array or dimensions.size() != 2 or not rows is Array or not palette is Dictionary:
		return null
	if typeof(dimensions[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(dimensions[1]) not in [TYPE_INT, TYPE_FLOAT]:
		return null
	if dimensions[0] < 1 or dimensions[0] > 4096 or dimensions[1] < 1 or dimensions[1] > 4096:
		return null
	var size_map := Vector2i(int(dimensions[0]), int(dimensions[1]))
	if rows.size() != size_map.y:
		return null
	var ratio := minf(1.0, minf(160.0 / size_map.x, 96.0 / size_map.y))
	var thumb := Vector2i(maxi(1, roundi(size_map.x * ratio)), maxi(1, roundi(size_map.y * ratio)))
	var terrain_defs := TerrainData.terrains_v2(DataLoader.load_json("res://data/terrains.json"))
	var aliases := {}
	terrain_defs = DataLoader.TerrainAssets.definitions(data, terrain_defs, preload("res://scripts/library.gd").ROOT, aliases)
	terrain_defs = TerrainData.apply_overrides(terrain_defs, DataLoader.TerrainAssets.map_overrides(data, aliases))
	var colors := {}
	for id: String in terrain_defs:
		colors[id] = Color.from_string(String(terrain_defs[id].get("color", "")), Color("#808080"))
	var cover := PreviewSurface.decode(data.get("cover"), size_map.x * size_map.y)
	var saved_holes: Variant = data.get("void", [])
	var holes: Array = []
	if saved_holes is Array:
		for span: Variant in saved_holes:
			if span is Array and span.size() == 2 and typeof(span[0]) in [TYPE_INT, TYPE_FLOAT] \
					and typeof(span[1]) in [TYPE_INT, TYPE_FLOAT]:
				holes.append(span)
	var empty := PreviewFootprint.decode(holes, size_map.x * size_map.y)
	var image := Image.create_empty(thumb.x, thumb.y, false, Image.FORMAT_RGBA8)
	for y in thumb.y:
		var source_y := mini(size_map.y - 1, floori((y + 0.5) * size_map.y / thumb.y))
		var row: Variant = rows[source_y]
		if not row is String or row.length() != size_map.x:
			return null
		for x in thumb.x:
			var source_x := mini(size_map.x - 1, floori((x + 0.5) * size_map.x / thumb.x))
			var cell := source_y * size_map.x + source_x
			if not empty.is_empty() and empty[cell] != 0:
				continue
			var ground: Variant = cover.get(cell, palette.get(row[source_x], ""))
			var id: String = aliases.get(String(ground), String(ground))
			image.set_pixel(x, y, colors.get(id, Color("#808080")))
	return image


# 城の公開設定は城の種類にだけ使う。
func _set_base_kind(kind: String, base: Dictionary) -> void:
	var was_castle: bool = base.get("kind") == "castle"
	base.kind = kind
	if kind != "castle":
		base.erase("hidden_until_revealed")
	if was_castle != (kind == "castle"):
		_refresh()


# 作者は非公開の城も配置して、進軍元から道を引ける。
func _fortress_visibility_setting(base: Dictionary) -> void:
	var hidden := CheckBox.new()
	hidden.name = &"StrategyHiddenFortress"
	hidden.text = "台本で公開するまで隠す"
	hidden.button_pressed = bool(base.get("hidden_until_revealed", false))
	hidden.disabled = not _repair_previous.is_empty()
	hidden.tooltip_text = "最初は城と道が現れません。台本の reveal_fortress で進軍元を一つ選びます。"
	hidden.toggled.connect(func(value: bool):
		if value:
			base["hidden_until_revealed"] = true
		else:
			base.erase("hidden_until_revealed")
		mark_dirty())
	_inspector.add_child(hidden)


# この拠点を持つ勢力が毎月受け取る額を、既存の収入の項目に保存する。
func _fortification_setting(base: Dictionary) -> void:
	_label(_inspector, "城壁・門の耐久（100%が標準）", 15)
	var value := SpinBox.new()
	value.name = &"StrategyBaseFortification"
	value.min_value = StrategyData.Core.MIN_FORTIFICATION_PERCENT
	value.max_value = StrategyData.Core.MAX_FORTIFICATION_PERCENT
	value.step = 1
	value.suffix = "%"
	value.value = int(base.get("fortification_percent", 100))
	value.tooltip_text = "守備側が所有する門と城カテゴリの耐久物に適用します。"
	value.editable = _repair_previous.is_empty()
	value.value_changed.connect(func(percent: float):
		if percent == 100:
			base.erase("fortification_percent")
		else:
			base.fortification_percent = int(percent)
		mark_dirty())
	_inspector.add_child(value)


func _garrison_capacity_setting(base: Dictionary) -> void:
	_label(_inspector, "駐留上限（0は無制限）", 15)
	var capacity := SpinBox.new()
	capacity.name = &"StrategyBaseGarrisonCapacity"
	capacity.max_value = StrategyData.Core.MAX_GARRISON_CAPACITY
	capacity.step = 1
	capacity.suffix = "部隊"
	capacity.tooltip_text = "移動・登用などで新しく受け入れられる部隊数です。すでにいる部隊は上限を下げても残ります。"
	capacity.editable = _repair_previous.is_empty()
	capacity.value = int(base.get("garrison_capacity", 0))
	capacity.value_changed.connect(func(value: float):
		if value == 0:
			base.erase("garrison_capacity")
		else:
			base.garrison_capacity = int(value)
		mark_dirty())
	_inspector.add_child(capacity)


func _monthly_income_setting(base: Dictionary) -> void:
	_label(_inspector, "月ごとの収入", 15)
	var income := SpinBox.new()
	income.name = &"StrategyBaseIncome"
	income.max_value = 9999999
	income.step = 1
	income.allow_lesser = true
	income.allow_greater = true
	income.suffix = "金"
	income.tooltip_text = "この拠点を持つ勢力の毎月の収入です。負の値なら支出になります。"
	income.editable = _repair_previous.is_empty()
	income.value = int(base.get("income", 0))
	income.value_changed.connect(func(value: float):
		base.income = int(value)
		mark_dirty())
	_inspector.add_child(income)


# 拠点の戦場で使う制限時間。0なら既存の作品と同じ既定に戻す。
func _battle_time_setting(base: Dictionary) -> void:
	_label(_inspector, "戦闘の制限時間（0は既定の5分）", 15)
	var time := SpinBox.new()
	time.name = &"StrategyBattleTimeLimit"
	time.min_value = 0
	time.max_value = BattleTime.MAX_AUTHORED_SECONDS
	time.step = 1
	time.suffix = "秒"
	time.value = BattleTime.authored_seconds(base.get(BattleTime.BASE_FIELD))
	time.editable = _repair_previous.is_empty()
	time.value_changed.connect(_set_battle_time.bind(base))
	_inspector.add_child(time)


# 戦闘の AI の Lua ファイル（攻め手・守り手）。空なら勢力の設定を使い、それも空なら組み込みの作戦だけで戦う。
func _battle_ai_script_settings(base: Dictionary) -> void:
	_label(_inspector, "この拠点の戦いで使う AI ファイル（Lua）。空なら勢力の設定を使います", 15)
	for key: String in ["ai_script_attack", "ai_script_defend"]:
		var is_attack := key == "ai_script_attack"
		_label(_inspector, "攻め手" if is_attack else "守り手", 15)
		var field := LineEdit.new()
		field.name = "StrategyBattleAiScriptAttack" if is_attack else "StrategyBattleAiScriptDefend"
		field.placeholder_text = "例：ai/hold_and_flank.lua"
		field.text = String(base.get(key, ""))
		field.editable = _repair_previous.is_empty()
		field.text_changed.connect(_set_battle_ai_script.bind(base, key))
		_inspector.add_child(field)


# 空にしたら欄ごと消す（空欄は「勢力の設定を使う」）。
func _set_battle_ai_script(value: String, base: Dictionary, key: String) -> void:
	var path := value.strip_edges()
	if path.is_empty():
		base.erase(key)
	else:
		base[key] = path
	mark_dirty()


# 戦闘の勝ち条件。全滅・時間切れのほかに、どれか1つが成立した時点で決着する。
func _battle_objectives_setting(base: Dictionary) -> void:
	_label(_inspector, "戦闘の勝ち条件（全滅・時間切れのほかに）", 15)
	var section := VBoxContainer.new()
	section.name = &"StrategyBattleObjectives"
	_inspector.add_child(section)
	_fill_battle_objectives(section, base)


func _fill_battle_objectives(section: VBoxContainer, base: Dictionary) -> void:
	for child in section.get_children():
		section.remove_child(child)
		child.queue_free()
	var entries: Array = base.get(BattleObjectives.BASE_FIELD, [])
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var row := HBoxContainer.new()
		section.add_child(row)
		var remove := Button.new()
		remove.text = "削除"
		remove.pressed.connect(func():
			entries.remove_at(i)
			if entries.is_empty():
				base.erase(BattleObjectives.BASE_FIELD)
			mark_dirty()
			_fill_battle_objectives(section, base))
		# 作成欄があるのは「倒す」だけ。他の種類に目印を書き込むと条件が無効になる。
		if entry.get("kind") in ["destroy", "take", "hold"]:
			var labels := _readonly_battle_objective_labels(entry)
			for column: int in labels.size():
				var label := Label.new()
				label.text = labels[column]
				row.add_child(label)
				# 対象名だけが欄全体を押し広げないよう、長いときは全文をツールチップへ。
				if column == 1 and label.get_combined_minimum_size().x > 256.0:
					label.custom_minimum_size.x = 256.0
					label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
					label.tooltip_text = label.text
			row.add_child(remove)
			continue
		var kind := OptionButton.new()
		kind.add_item("人材を倒す")
		kind.add_item("目印の部隊を倒す")
		kind.select(0 if entry.has("person") else 1)
		kind.disabled = not _repair_previous.is_empty()
		row.add_child(kind)
		if entry.has("person"):
			var people := OptionButton.new()
			var selected := -1
			for person: Dictionary in doc.data.get("persons", []):
				people.add_item("%s（%s）" % [person.get("name", person.get("id")), person.get("id")])
				people.set_item_metadata(people.item_count - 1, person.get("id"))
				if person.get("id") == entry.person:
					selected = people.item_count - 1
			if selected < 0:
				people.add_item("（%s：登録されていません）" % entry.person)
				people.set_item_metadata(people.item_count - 1, entry.person)
				selected = people.item_count - 1
			people.select(selected)
			people.item_selected.connect(func(index: int):
				entry.person = people.get_item_metadata(index)
				mark_dirty())
			row.add_child(people)
		else:
			var mark := LineEdit.new()
			mark.placeholder_text = "目印の名前"
			mark.text = String(entry.get("mark", ""))
			mark.custom_minimum_size.x = 140
			mark.text_changed.connect(func(value: String):
				entry.mark = value
				mark_dirty())
			row.add_child(mark)
		kind.item_selected.connect(func(index: int):
			entry.erase("person")
			entry.erase("mark")
			if index == 0:
				var first: Array = doc.data.get("persons", [])
				entry.person = String(first[0].get("id", "")) if not first.is_empty() else "?"
			else:
				entry.mark = "boss"
			mark_dirty()
			_fill_battle_objectives(section, base))
		var winner := OptionButton.new()
		winner.add_item("倒したら攻め側の勝ち")
		winner.add_item("倒したら守り側の勝ち")
		winner.select(0 if entry.get("winner") == "attack" else 1)
		winner.item_selected.connect(func(index: int):
			entry.winner = "attack" if index == 0 else "defend"
			mark_dirty())
		row.add_child(winner)
		row.add_child(remove)
	var add := Button.new()
	add.text = "＋ 勝ち条件を足す"
	add.disabled = not _repair_previous.is_empty() or entries.size() >= BattleObjectives.MAX_ENTRIES
	add.pressed.connect(func():
		var people: Array = doc.data.get("persons", [])
		var list: Array = base.get_or_add(BattleObjectives.BASE_FIELD, [])
		list.append({"kind": "defeat", "person": String(people[0].get("id", "")) if not people.is_empty() else "?", "winner": "attack"})
		mark_dirty()
		_fill_battle_objectives(section, base))
	section.add_child(add)


# 既存の非撃破条件は、戦闘が実際に参照する対象を編集なしで示す。
func _readonly_battle_objective_labels(entry: Dictionary) -> PackedStringArray:
	var side := "攻め側の勝ち" if entry.get("winner") == "attack" else "守り側の勝ち"
	match entry.get("kind"):
		"destroy":
			return ["物を壊す", "物：%s" % entry.get("object", ""), side]
		"take":
			var target := "物：%s" % entry.object if entry.has("object") else "地点：%s" % entry.get("point", "")
			return ["確保する", target, side]
		"hold":
			return ["区域を占領する", "区域：%s" % entry.get("area", ""), side]
	return []


# 既定値に戻した場合は、拠点に秒数を書き込まない。
func _set_battle_time(seconds: float, base: Dictionary) -> void:
	if seconds == 0.0:
		base.erase(BattleTime.BASE_FIELD)
	else:
		base[BattleTime.BASE_FIELD] = int(seconds)
	mark_dirty()


func _chapter_battlefield_settings(base: Dictionary) -> void:
	var section := VBoxContainer.new()
	_inspector.add_child(section)
	var toggle := CheckButton.new()
	toggle.text = "次の出撃で使う戦場"
	toggle.tooltip_text = "ここで戦場を登録し、章のLuaの set_battlefield で切り替えます。"
	_inspector.add_child(toggle)
	_inspector.move_child(toggle, section.get_index())
	var maps: Dictionary = base.get("maps", {})
	var slots: Array[String] = []
	for slot: String in maps:
		if slot.begins_with("chapter:"):
			slots.append(slot)
	slots.sort()
	var target := LineEdit.new()
	target.name = &"StrategyChapterBattlefieldId"
	target.placeholder_text = "戦場ID（例 rebuilt）"
	target.tooltip_text = "英数字と下線を使えます。先頭は英字か下線です。"
	target.editable = _repair_previous.is_empty()
	section.add_child(target)
	var add := _button(section, "戦場を登録…", func():
		var id := target.text.strip_edges()
		if not id.is_valid_identifier():
			_status.text = "戦場IDは英字か下線で始め、英数字と下線で指定してください。"
			return
		var slot := "chapter:" + id
		_choose_battle_map(base, String(maps.get(slot, "")), slot))
	add.name = &"StrategyChapterBattlefieldAdd"
	add.disabled = not _repair_previous.is_empty()
	for slot: String in slots:
		var id := slot.trim_prefix("chapter:")
		var path := String(maps[slot])
		var row := HBoxContainer.new()
		section.add_child(row)
		var button := _button(row, id + " を選び直す…", _choose_battle_map.bind(base, path, slot))
		button.tooltip_text = path
		var remove := _button(row, "削除", func():
			maps.erase(slot)
			mark_dirty()
			_refresh())
		remove.disabled = not _repair_previous.is_empty()
		var label := _label(section, path.get_file(), 14)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.tooltip_text = path
	toggle.button_pressed = not slots.is_empty()
	section.visible = toggle.button_pressed
	toggle.toggled.connect(func(visible: bool): section.visible = visible)


func _battle_switch_settings(base: Dictionary) -> void:
	var slot := Document.Assets.BATTLE_SWITCH_SLOT
	_inspector.add_child(HSeparator.new())
	var enabled := CheckButton.new()
	enabled.name = &"StrategyBattleSwitchEnabled"
	enabled.text = "戦闘中に地図を切り替える"
	enabled.button_pressed = base.has(slot)
	enabled.disabled = not _repair_previous.is_empty()
	enabled.toggled.connect(func(active: bool):
		if active:
			base[slot] = {"after_sec": 3.0, "map": ""}
		else:
			base.erase(slot)
		mark_dirty()
		_refresh())
	_inspector.add_child(enabled)
	if not enabled.button_pressed:
		return
	var config: Dictionary = base[slot]
	_label(_inspector, "開始から切替まで", 15)
	var time := SpinBox.new()
	time.name = &"StrategyBattleSwitchAfter"
	time.min_value = 0.0
	time.max_value = Document.BATTLE_SWITCH_MAX_SECONDS
	time.step = 0.01
	time.suffix = "秒"
	time.value = config.after_sec
	time.editable = _repair_previous.is_empty()
	time.value_changed.connect(func(seconds: float):
		config.after_sec = seconds
		mark_dirty())
	_inspector.add_child(time)
	var current := String(config.map)
	var label := _label(_inspector, "切替先　" + ("未指定" if current.is_empty() else current.get_file()), 15)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.tooltip_text = current
	_battle_switch_picker = _button(_inspector, "切替先の地図を選ぶ…",
		_choose_battle_map.bind(base, current, slot))
	_battle_switch_picker.name = &"StrategyBattleSwitchMapPicker"


# 地方は、ほかの拠点で使っている地方から選べる。新しい地方は名前を打てば作れる。
func _region_field(base: Dictionary) -> void:
	_label(_inspector, "地方", 15)
	var row := HBoxContainer.new()
	var field := LineEdit.new()
	field.name = "StrategyBaseRegion"
	field.text = String(base.get("region", ""))
	field.placeholder_text = "新しい地方の名前"
	field.tooltip_text = "同じ地方の拠点は、天気などを共有します。"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_changed.connect(func(text: String):
		base.region = text
		mark_dirty())
	row.add_child(field)
	var picker := MenuButton.new()
	picker.name = "StrategyBaseRegionPicker"
	picker.text = "選ぶ ▾"
	picker.flat = false
	picker.tooltip_text = "ほかの拠点で使っている地方から選びます。"
	var regions: Array[String] = []
	for other: Dictionary in doc.data.bases:
		var region := String(other.get("region", "")).strip_edges()
		if not region.is_empty() and region not in regions:
			regions.append(region)
	regions.sort()
	var popup := picker.get_popup()
	for region in regions:
		var count := 0
		for other: Dictionary in doc.data.bases:
			if String(other.get("region", "")) == region:
				count += 1
		popup.add_item("%s（%d 拠点）" % [region, count])
		popup.set_item_metadata(popup.item_count - 1, region)
	picker.disabled = regions.is_empty()
	popup.index_pressed.connect(func(index: int):
		var region: String = popup.get_item_metadata(index)
		field.text = region
		base.region = region
		mark_dirty())
	row.add_child(picker)
	_inspector.add_child(row)
	# #852：地方が何に使われるかを書き、地図の上で地方ごとに色分けして見られるようにする。
	var help := _label(_inspector, "同じ地方の拠点は、毎月の天気が同じになります（天気は戦闘の天気のマップギミックにも効きます）。center・north・east・south・west は、ゲームの画面では中央・北・東・南・西と出ます。", 13)
	help.name = "StrategyBaseRegionHelp"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tint := CheckBox.new()
	tint.name = "StrategyRegionTint"
	tint.text = "地図で地方を色分けする"
	tint.button_pressed = map_canvas.show_regions
	tint.toggled.connect(func(on: bool):
		map_canvas.show_regions = on
		map_canvas.queue_redraw())
	_inspector.add_child(tint)


func _line(title: String, value: String, change: Callable) -> LineEdit:
	_label(_inspector, title, 15)
	var field := LineEdit.new()
	field.text = value
	field.text_changed.connect(func(text: String):
		change.call(text)
		mark_dirty()
		map_canvas.queue_redraw())
	_inspector.add_child(field)
	return field


func _options(title: String, items: Dictionary, value: String, change: Callable) -> OptionButton:
	_label(_inspector, title, 15)
	var field := OptionButton.new()
	var keys := items.keys()
	for key: String in keys:
		field.add_item(items[key])
	field.select(keys.find(value))
	field.item_selected.connect(func(index: int):
		change.call(keys[index])
		mark_dirty()
		map_canvas.queue_redraw())
	_inspector.add_child(field)
	return field


# 入力中（Enter前）の数値欄を確定してから保存する。画面に見えている値と保存内容を合わせる（#1271）。
func _commit_focused_number(use_cutscene_formula := false) -> void:
	var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var field := owner.get_parent() as SpinBox if owner is LineEdit else null
	if field != null and field.get_line_edit() == owner:
		# 通常・別名保存では Enter と同じく、SpinBox が ^ を排他的論理和と解釈する前に計算する（#1644）。
		if use_cutscene_formula and field is CutsceneTrackBar:
			(field as CutsceneTrackBar)._apply_formula()
		field.apply()


# 上書き保存。保存先がない・同梱の見本（res://）・修復中は、名前を付けて保存にする。
func _quick_save() -> void:
	_commit_focused_number(true)
	_save_in_place()


# 通常保存（保存先＝いま開いているファイル）。同梱の見本は上書きせず別名保存へ回す。
# 利用者がファイル窓で明示した別名保存は _save(path, true) を使い、ここを通らない。
func _save_in_place() -> void:
	if not doc.draft.is_empty():
		_save_draft_as_work()
		return
	if _path.is_empty() or BundledPath.is_bundled(_path) or not _repair_previous.is_empty():
		_show_file(true)
		return
	_save(_path)


func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.ctrl_pressed and key.keycode == KEY_S:
		if key.shift_pressed:
			_choose_file(true)
		else:
			_quick_save()
		get_viewport().set_input_as_handled()


# 題名にファイル名と未保存の印（＊）を出す。毎フレームではなく、ときどき確かめる。
func refresh_title() -> void:
	if _title_label == null:
		return
	var file := "新しい作品" if _path.is_empty() else _path.get_file()
	var drafting := not doc.draft.is_empty()
	if drafting:
		var source := String(doc.draft.get("source", ""))
		file = "【下書きを編集中・制作専用】%s（元：%s）" % [file, source if not source.is_empty() else "なし"]
	var shown := "%s%s" % [file, "　＊未保存" if _dirty else ""]
	if shown != _shown_title:
		_shown_title = shown
		_title_label.text = shown
		_title_label.tooltip_text = "未保存の変更があります（Ctrl+S で保存）" if _dirty else (_path if not _path.is_empty() else "")
		if drafting:
			_title_label.tooltip_text = "修復用の下書きを編集中です。作品名「%s」、下書きの保存日時 %s。\n［保存］は下書きを上書きせず、検査が通るときだけ通常の作品として名前を付けて保存します。" % [
				String(doc.draft.get("name", "")), String(doc.draft.get("saved_at", ""))]
			_title_label.add_theme_color_override("font_color", Color("#ffd29b"))
		else:
			_title_label.remove_theme_color_override("font_color")


func _label(parent: Container, value: String, fs: int) -> Label:
	var node := Label.new()
	node.text = value
	node.add_theme_font_size_override("font_size", fs)
	parent.add_child(node)
	return node


# 保存と試遊は上段に置き、ほかの操作は作者が探す用途ごとにまとめる。
func _build_author_menu(layout: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.name = "StrategyMenuBar"
	layout.add_child(bar)
	_label(bar, "戦略地図", 23)
	_author_menu(bar, "StrategyFileMenu", "ファイル", [
		["新規", _request_new], ["開く…", _choose_file.bind(false)],
		["保存", _quick_save], ["名前を付けて保存…", _choose_file.bind(true)],
		["作品を書き出す…", _choose_portable_folder], ["作品の設定…", _open_project_settings],
		["閉じる", _close],
	])
	_edit_menu = _author_menu(bar, "StrategyEditMenu", "編集", [
		["元に戻す", _change_map_history.bind(false)], ["やり直す", _change_map_history.bind(true)],
	])
	_author_menu(bar, "StrategyDataMenu", "データ", [
		["勢力…", _open_factions], ["人材…", _open_people], ["人材の動き…", _open_person_motion], ["人材の顔…", _open_person_portraits],
		["兵種と配属…", _open_unit_roster], ["装備…", _open_equipment],
		["技を作る…", _open_combat_skills], ["効果を作る…", _open_effects],
	])
	_author_menu(bar, "StrategyEventMenu", "イベント", [["イベントを作る", _open_events]])
	_author_menu(bar, "StrategyToolsMenu", "ツール", [
		["背景画像…", _choose_background], ["作品の検査…", _inspect_project],
		["Lua関数一覧…", func(): add_child(preload("lua_author_reference.gd").new())],
	])
	bar.add_child(VSeparator.new())
	var save := _button(bar, "保存", _quick_save)
	save.name = "StrategyQuickSave"
	save.tooltip_text = "今のファイルに上書きします（Ctrl+S）。まだ保存先がなければ、保存先を選びます。"
	var play := _button(bar, "試遊", _play)
	play.name = "StrategyPlay"
	play.tooltip_text = "いまの作品を遊び、戦略画面や戦闘を確認します。"


# 項目の番号から、元の操作を呼び出す。キー操作の入力はエディターで受け取る。
func _author_menu(bar: HBoxContainer, id: String, caption: String, commands: Array) -> PopupMenu:
	var menu := MenuButton.new()
	menu.name = id
	menu.text = caption
	menu.focus_mode = Control.FOCUS_ALL
	menu.set_disable_shortcuts(true)
	bar.add_child(menu)
	var popup := menu.get_popup()
	for j in commands.size():
		var label: String = commands[j][0]
		popup.add_item(label, j)
		if label == "保存":
			popup.set_item_accelerator(j, KEY_MASK_CTRL | KEY_S)
	popup.id_pressed.connect(_run_author_command.bind(commands))
	return popup


# 表示と同じ順のコマンドを、ポップアップの選択から直接呼ぶ。
func _run_author_command(index: int, commands: Array) -> void:
	var action: Callable = commands[index][1]
	action.call()


func _button(parent: Container, title: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 32
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _confirm_remove() -> void:
	var id := selected
	_confirm("「%s」を削除しますか？　つながった道も削除します。" % doc.get_base(id).name,
		func():
			var before := _map_state()
			if not doc.remove_base(id):
				_status.text = "本拠地または人材がいる拠点は削除できません。"
				return
			selected = ""
			_record_map_edit(before)
			_refresh())


# 今の作品に変更がある場合は、捨てる前に選び直せるようにする。
func _request_new() -> void:
	if not _repair_previous.is_empty():
		_status.text = "修復を完了するか、修復を取り消してから新規作成してください。"
		return
	if _dirty:
		_confirm("保存していない変更があります。新しい作品を作りますか？", _show_new_background)
	else:
		_show_new_background()


# 背景が決まるまでは開いている作品を切り替えない。
func _show_new_background(problem := "") -> void:
	var dialog := AcceptDialog.new()
	dialog.name = &"StrategyNewMapBackground"
	dialog.title = "新しい作品"
	dialog.ok_button_text = "取り消す"
	var choices := VBoxContainer.new()
	choices.custom_minimum_size.x = 360
	dialog.add_child(choices)
	_label(choices, "戦略地図の背景を選ぶ" if problem.is_empty() else problem, 17)
	_button(choices, "地図の絵を選ぶ…", func():
		dialog.hide()
		dialog.queue_free()
		_choose_background(true))
	_button(choices, "見本の島で始める", _start_new_from_choice.bind(dialog, "strategy/world.png"))
	_button(choices, "白紙で始める", _start_new_from_choice.bind(dialog, ""))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


func _start_new_from_choice(dialog: AcceptDialog, background: String) -> void:
	dialog.hide()
	dialog.queue_free()
	_begin_new(background)


func _begin_new(background := "strategy/world.png", texture: Texture2D = null) -> void:
	doc.begin_new()
	doc.data.map_image = background
	_set_document("", texture)
	set_action("select")
	_status.text = "新しい作品を開きました。「拠点を足す」で地図に最初の拠点を置けます。"


func _open_factions(faction_id := "") -> void:
	var window := FactionEditor.new()
	window.document = doc
	window.edited.connect(mark_dirty)
	window.confirmed.connect(_refresh)
	window.canceled.connect(_refresh)
	add_child(window)
	var index := _entry_index(doc.data.factions, faction_id)
	if index >= 0:
		window._select_faction(index)
	window.popup_centered()


func _change_base_owner(owner: String, base: Dictionary) -> void:
	if doc.set_base_owner(base, owner):
		_status.text = "前の持ち主の本拠地の指定を外しました。"


func _choose_file(save: bool) -> void:
	if save:
		_commit_focused_number(true)
	if not save and not _repair_previous.is_empty():
		_status.text = "修復を完了するか、修復を取り消してから別の作品を開いてください。"
		return
	if not save and _dirty:
		_confirm("保存していない変更があります。別のシナリオを開きますか？", _show_file.bind(false))
	else:
		_show_file(save)


func _show_file(save: bool) -> void:
	var dialog := FileDialog.new()
	dialog.title = "戦略シナリオを保存" if save else "戦略シナリオを開く"
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; 戦略シナリオ"])
	dialog.current_dir = ProjectSettings.globalize_path("user://" if _path.is_empty() else _path.get_base_dir())
	if save:
		dialog.current_file = "scenario.json"
		# 下書きからの保存は、元の作品（下書きと同じフォルダーの source）を既定の名前にする（#1207）。
		var source := String(doc.draft.get("source", ""))
		if not doc.draft.is_empty() and not source.is_empty():
			dialog.current_file = source
	dialog.file_selected.connect(func(path: String):
		dialog.hide()
		dialog.queue_free()
		if save:
			_save(path, true)
		else:
			_load(path))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


# 親を選び、シナリオ名で新しい持ち運び用フォルダーを作る。
func _choose_portable_folder() -> void:
	var dialog := FileDialog.new()
	dialog.title = "作品を書き出す先の親フォルダーを選ぶ"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	if not _path.is_empty():
		dialog.current_dir = ProjectSettings.globalize_path(_path).get_base_dir()
	dialog.dir_selected.connect(_export_portable_folder)
	dialog.dir_selected.connect(func(_path_selected: String): dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


# 同じ名前のフォルダーがあるときは、上書きせず「名前 (2)」「名前 (3)」…の空いた名前を選ぶ。
const EXPORT_NUMBER_LIMIT := 99


static func _free_export_folder(parent: String, leaf: String) -> String:
	for number in range(1, EXPORT_NUMBER_LIMIT + 1):
		var candidate := parent.path_join(leaf if number == 1 else "%s (%d)" % [leaf, number])
		if not DirAccess.dir_exists_absolute(candidate) and not FileAccess.file_exists(candidate):
			return candidate
	return ""


# 外部素材をまとめ、別のPCで開くファイルの場所を案内する。
func _export_portable_folder(parent: String) -> void:
	# #1399：作品の検査で誤りが1つでもあると、配布版は遊べない所が残る。作業用の保存は妨げず、書き出しだけ止める。
	# （#1365 の「選べる選択肢がない場面」も、この共通の検査に含まれる。）
	var problem := ProjectInspector.export_problem(doc.data, doc._portable_root)
	if not problem.is_empty():
		_status.text = "作品を書き出せません。　" + problem
		return
	var name := String(doc.data.name).strip_edges().validate_filename().left(72).rstrip(" .")
	var folder := _free_export_folder(parent, "作品-" + name)
	if folder.is_empty():
		_status.text = "同じ名前の作品フォルダーが%d個まであるため書き出せません。別の保存先を選んでください。" % EXPORT_NUMBER_LIMIT
		return
	if doc.export_portable(folder) == OK:
		_finish_repair()
		_status.text = "作品を書き出しました。フォルダー名は「%s」です。「開く…」で、この作品フォルダーの「シナリオ.json」を選べます。　%s" % [folder.get_file(), folder]
	else:
		_status.text = doc.problem


func _load(path: String) -> void:
	if not _repair_previous.is_empty():
		return
	var candidate := Document.new()
	# 読み込みは別の文書で試し、失敗時には編集中の作品を保つ。
	if candidate.open_for_editing(path) != OK:
		_status.text = candidate.problem if not candidate.problem.is_empty() else "シナリオを開けませんでした。"
		return
	if candidate.repairing_assets:
		_repair_previous = {"doc": doc, "path": _path, "edit_state": _edit_state,
			"selected": selected, "action": action, "zoom": map_canvas.zoom, "pan": map_canvas.pan,
			"status": _status.text, "map_saved": _map_saved, "map_undo": _map_undo, "map_redo": _map_redo,
			"portable_work": portable_work, "disk_hash": _disk_hash}
		_repair_cancel.show()
	doc = candidate
	_set_document(path)
	if candidate.repairing_assets:
		_status.text = "欠落素材を修復中です。修復版は別名で保存してください。"
		_inspect_project.call_deferred()
	elif not candidate.draft.is_empty():
		_status.text = _draft_opened_message(path)
		if not _normal_save_problem().is_empty():
			_inspect_project.call_deferred()
	elif not Document.validate(candidate.data, true).is_empty():
		# 制作画面では、読み込めた場面や次章の参照切れを作品の検査に案内する。
		_status.text = "行き先が見つからない場面があります。作品の検査から直してください。"
		_inspect_project.call_deferred()


# 修復開始前の文書と選択を戻し、作業中の変更は保存しない。
func _request_cancel_repair() -> void:
	if not _repair_previous.is_empty():
		_confirm("修復を取り消して、開く前の作品へ戻りますか？", _cancel_repair)


func _cancel_repair() -> void:
	var previous := _repair_previous
	doc.discard_asset_repair()
	_finish_repair(false)
	doc = previous.doc
	_set_document(previous.path)
	_disk_hash = String(previous.get("disk_hash", ""))
	portable_work = previous.portable_work
	_edit_state = previous.edit_state
	_map_saved = previous.map_saved
	_map_undo = previous.map_undo
	_map_redo = previous.map_redo
	_refresh_map_history()
	selected = previous.selected
	set_action(previous.action)
	map_canvas.zoom = previous.zoom
	map_canvas.pan = previous.pan
	_refresh()
	_status.text = previous.status


func _finish_repair(refresh := true) -> void:
	if _repair_previous.is_empty():
		return
	_repair_previous = {}
	_repair_cancel.hide()
	_repair_map_slot = "default"
	_refresh_map_history()
	if refresh:
		_refresh()


func _set_document(path: String, texture: Texture2D = null) -> void:
	_project_issues.reset()
	_deleted_scene_hold = []  # 別の作品に切り替えたら、前の作品の復元候補を混ぜない（#1319）
	if is_instance_valid(_battle_map_event):
		_battle_map_event.queue_free()
	_battle_map_event = null
	_battle_map_return.hide()
	_path = path
	_disk_hash = _file_hash(path)
	portable_work = Document.Assets.portable_identity(path) if doc.data.get("portable_assets") == 1 else {}
	_edit_state = EventEditor.EditState.new()
	selected = ""
	_repair_map_slot = "default"
	_map_saved = _map_state()
	_map_undo = []
	_map_redo = []
	map_canvas.drag = ""
	map_canvas.drag_before = {}
	_refresh_map_history()
	map_canvas.background = texture if texture != null else StrategyData.map_texture(String(doc.data.get("map_image", "")))
	map_canvas.zoom = 1.0
	map_canvas.pan = Vector2.ZERO
	_refresh_draft_controls()
	_refresh()
	_status.text = "開きました　" + path


# ファイルの指紋。無ければ空文字。
func _file_hash(path: String) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_sha256(path)


# 開いた／前回保存した後に、保存先が別の経路で変わっていたら確認する（#1267）。
func _save(path: String, explicit: bool = false) -> void:
	if path == _path and not _disk_hash.is_empty() and _file_hash(path) != _disk_hash:
		_show_save_conflict(path, explicit)
		return
	_write_save(path)


func _show_save_conflict(path: String, explicit: bool = false) -> void:
	if is_instance_valid(_conflict_dialog):
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "StrategySaveConflict"
	dialog.exclusive = false
	dialog.dialog_text = "このファイルは、開いた後に別の方法で変更されたか、なくなっています。\nそのまま上書きすると、先に保存された変更が失われます。\n（別名で保存すれば、どちらも残ります）"
	dialog.ok_button_text = "別名で保存…"
	dialog.cancel_button_text = "やめる"
	dialog.add_button("このまま上書き", false, "overwrite")
	dialog.confirmed.connect(_show_file.bind(true))
	dialog.custom_action.connect(_conflict_overwrite.bind(dialog, path, explicit))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	_conflict_dialog = dialog
	add_child(dialog)
	dialog.popup_centered()


func _conflict_overwrite(action_name: StringName, dialog: ConfirmationDialog, path: String, explicit: bool = false) -> void:
	if action_name != &"overwrite":
		return
	dialog.hide()
	dialog.queue_free()
	if not explicit and BundledPath.is_bundled(path):
		_show_file(true)  # 同梱の見本は上書きしない
		return
	_write_save(path)


func _write_save(path: String) -> void:
	var left_draft := String(doc.draft.get("path", ""))
	var result := doc.save(path)
	if result != OK:
		if result == ERR_INVALID_DATA and _repair_previous.is_empty():
			_inspect_project()
		_status.text = doc.problem if not doc.problem.is_empty() else "シナリオを保存できませんでした。"
		if result == ERR_INVALID_DATA and not doc.repairing_assets:
			_offer_repair_draft()
		return
	_path = path
	_disk_hash = _file_hash(path)
	portable_work = Document.Assets.portable_identity(path) if doc.data.get("portable_assets") == 1 else {}
	_mark_document_saved()
	_finish_repair()
	_refresh_draft_controls()
	_status.text = "保存しました　" + path
	if not left_draft.is_empty():
		_status.text += "　修復用の下書き「%s」はそのまま残しています。不要になったら削除してください。" % left_draft.get_file()
	refresh_title()


# 保存した内容を、未保存の印と取り消し履歴の基準にする。
func _mark_document_saved() -> void:
	_edit_state.mark_saved()
	_map_saved = _map_state()
	for child in get_children():
		if child is EventEditor and child.edit_state == _edit_state and not child.is_queued_for_deletion():
			child.mark_edit_saved()


# --- #1207 修復用の下書き ---------------------------------------------------
# 通常の作品として保存するときと同じ検査。空なら通常保存できる。
func _normal_save_problem() -> String:
	var problem := doc.validate_assets()
	if problem.is_empty():
		problem = Document.validate(doc.data)
	return problem


# 下書きの段は、下書きを編集中か、通常保存が検査で止まったときだけ見せる。
func _refresh_draft_controls() -> void:
	if _draft_button == null:
		return
	var drafting := not doc.draft.is_empty()
	_draft_button.text = "下書きに上書き保存" if drafting else "修復用の下書きとして別に保存…"
	_draft_row.visible = drafting
	_shown_title = ""
	refresh_title()


# 保存拒否の案内に、作者が選べる下書き保存を添える。勝手には作らない。
func _offer_repair_draft() -> void:
	_refresh_draft_controls()
	_draft_row.show()
	var hint := "［下書きに上書き保存］で、この下書きを更新できます。" if not doc.draft.is_empty() \
		else "［修復用の下書きとして別に保存…］で、正常な作品はそのままに今の状態を別のファイルへ残せます。"
	_status.text += "　" + hint


# 下書きを編集中の［保存］。下書きは上書きせず、検査が通るときだけ通常の作品として名前を付けて保存する。
func _save_draft_as_work() -> void:
	var problem := _normal_save_problem()
	if problem.is_empty():
		_show_file(true)
		return
	if _repair_previous.is_empty():
		_inspect_project()
	_status.text = "下書きを編集中です。検査の問題が残っているため、通常の作品としては保存できません。　" + problem
	_offer_repair_draft()


func _request_repair_draft() -> void:
	_commit_focused_number()
	if doc.repairing_assets:
		_status.text = "欠落素材の修復中は下書きを作れません。修復を終えるか、修復を取り消してください。"
		return
	var problem := _normal_save_problem()
	if problem.is_empty():
		_status.text = "検査を通るため、下書きは不要です。［保存］で通常の作品として保存してください。"
		return
	if not doc.draft.is_empty():
		var own := String(doc.draft.path)
		if FileAccess.file_exists(own) and not _disk_hash.is_empty() and _file_hash(own) != _disk_hash:
			_confirm_draft_overwrite(own, problem, "この下書きは、開いた後に別の方法で変更されています。上書きしますか？")
		else:
			_write_draft(own, problem)
		return
	if _path.is_empty() or BundledPath.is_bundled(_path):
		_choose_draft_file(problem)
		return
	var target := Document.draft_path_for(ProjectSettings.globalize_path(_path))
	if FileAccess.file_exists(target):
		if not Document.is_draft_file(target):
			_status.text = "「%s」は下書きではないため上書きしません。下書きの保存先を選んでください。" % target.get_file()
			_choose_draft_file(problem)
		else:
			_confirm_draft_overwrite(target, problem, "同じ名前の下書き「%s」が既にあります。上書きしますか？\n（元の正常な作品「%s」は変わりません）" % [target.get_file(), _path.get_file()])
		return
	_write_draft(target, problem)


# 保存先が未定・同梱の見本のときは、下書きの置き場所を作者に選ばせる。
func _choose_draft_file(problem: String) -> void:
	var dialog := FileDialog.new()
	dialog.name = &"StrategyRepairDraftFile"
	dialog.title = "修復用の下書きを保存（制作専用）"
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; 修復用の下書き"])
	var folder := "user://" if _path.is_empty() or BundledPath.is_bundled(_path) else _path.get_base_dir()
	dialog.current_dir = ProjectSettings.globalize_path(folder)
	dialog.current_file = Document.draft_path_for("scenario.json" if _path.is_empty() else _path.get_file())
	dialog.file_selected.connect(func(path: String):
		dialog.hide()
		dialog.queue_free()
		_write_draft(path, problem))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


func _confirm_draft_overwrite(path: String, problem: String, message: String) -> void:
	var dialog := _confirm(message, _write_draft.bind(path, problem))
	dialog.name = &"StrategyRepairDraftOverwrite"
	dialog.ok_button_text = "下書きを上書き"
	dialog.cancel_button_text = "やめる"


func _write_draft(path: String, problem: String) -> void:
	var source := String(doc.draft.get("source", ""))
	var source_hash := String(doc.draft.get("source_sha256", ""))
	if doc.draft.is_empty() and not _path.is_empty():
		source = _path.get_file()
		source_hash = _file_hash(_path)
	if doc.save_draft(path, source, source_hash, problem) != OK:
		_status.text = doc.problem if not doc.problem.is_empty() else "下書きを保存できませんでした。"
		return
	_path = String(doc.draft.path)
	_disk_hash = _file_hash(_path)
	_mark_document_saved()
	_refresh_draft_controls()
	_status.text = "修復用の下書きを保存しました（制作専用）：%s　元の作品「%s」は変更していません。問題を直したら［保存］で通常の作品として保存してください。" % [
		_path, source if not source.is_empty() else "なし"]


# 開いた下書きが、どの作品のものかを示す。元の作品が下書きの後に変わっていれば知らせる。
func _draft_opened_message(path: String) -> String:
	var info := doc.draft
	var source := String(info.get("source", ""))
	var text := "修復用の下書きを開きました（制作専用）。元の作品：%s　作品名：%s　下書きの保存日時：%s" % [
		source if not source.is_empty() else "なし", String(info.get("name", "")), String(info.get("saved_at", ""))]
	if not String(info.get("work_id", "")).is_empty():
		text += "　作品ID：" + String(info.work_id)
	var original := ProjectSettings.globalize_path(path).get_base_dir().path_join(source)
	if not source.is_empty() and FileAccess.file_exists(original) and not String(info.get("source_sha256", "")).is_empty() \
			and _file_hash(original) != String(info.source_sha256):
		text += "\n注意：元の作品は、この下書きを作った後に変更されています。上書きする前に内容を確かめてください。"
	if not String(info.get("problem", "")).is_empty():
		text += "\n下書きを作ったときの問題：" + String(info.problem)
	return text + "\n問題を直してから［保存］で、通常の作品として名前を付けて保存できます。"


func _play() -> void:
	var validation := doc.validate_assets()
	if validation.is_empty():
		validation = Document.validate(doc.data)
	if validation.is_empty():
		validation = doc.validate_switch_maps()
	if not validation.is_empty():
		if _repair_previous.is_empty():
			_inspect_project()
		_status.text = validation
		return
	var owners := {}
	for base: Dictionary in doc.data.bases:
		owners[base.get("owner", "")] = true
	if not doc.data.factions.any(func(faction: Dictionary):
			return not faction.get("neutral", false) and owners.has(faction.get("id", ""))):
		_status.text = "試遊するには、拠点を持つ勢力を一つ以上作ってください。"
		return
	play_requested.emit(doc.data.duplicate(true))


# ウィンドウの［×］など、OSの終了要求。未保存なら［閉じる］と同じ確認を出す（#1266）。
# 編集中は自動終了を止め、エディターが消えたら元に戻す。タイトル等の終了は変えない。
func _enter_tree() -> void:
	get_tree().auto_accept_quit = false


func _exit_tree() -> void:
	ScriptRoot.set_editor(Callable())
	get_tree().auto_accept_quit = true


# スクリプト制御が読むフォルダ：今の文書の持ち出し作品の場所（持ち出しでなければ空）。
func _script_work_root() -> String:
	return doc._portable_root


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_request_quit()


func _request_quit() -> void:
	if is_instance_valid(_quit_dialog):
		return
	if _needs_quit_confirm():
		_show_quit_confirm()
	else:
		_quit_app()


func _needs_quit_confirm() -> bool:
	return _dirty or not _repair_previous.is_empty() or _has_pending_person_draft()


# 人材窓の、まだ作品へ入れていない下書き（新規・複製）。窓の判定を再利用する。
func _has_pending_person_draft() -> bool:
	for child in get_children():
		if child.has_method("_has_pending") and not child.is_queued_for_deletion() and child._has_pending():
			return true
	return false


func _quit_app() -> void:
	if quit_action.is_valid():
		quit_action.call()
	else:
		get_tree().quit()


func _show_quit_confirm() -> void:
	# 開いている［閉じる］等の確認窓は、この確認に一本化する（二重に出さない）。
	for child in get_children():
		if child.is_in_group(CONFIRM_GROUP):
			child.hide()
			child.queue_free()
	var dialog := ConfirmationDialog.new()
	dialog.name = "StrategyQuitConfirm"
	# 人材窓など別の exclusive な窓が開いていても出せるよう、非 exclusive にする。
	dialog.exclusive = false
	dialog.dialog_text = "保存していない変更があります。終了しますか？"
	dialog.ok_button_text = "捨てて終了"
	dialog.cancel_button_text = "やめる"
	if not _path.is_empty():
		dialog.add_button("保存して終了", false, "save")
		dialog.custom_action.connect(_quit_custom_action.bind(dialog))
	dialog.confirmed.connect(_quit_app)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	_quit_dialog = dialog
	add_child(dialog)
	dialog.popup_centered()


func _quit_custom_action(action_name: StringName, dialog: ConfirmationDialog) -> void:
	if action_name != &"save":
		return
	if BundledPath.is_bundled(_path):
		# 同梱の見本は上書きしない。確認窓は閉じて別名保存へ（保存できても終了はしない）
		dialog.hide()
		dialog.queue_free()
		_show_file(true)
		return
	_save(_path)
	if _needs_quit_confirm():
		return  # 保存できなかった時（や人材の下書きが残る時）は終了せず、確認窓は開いたまま。再度選べる
	dialog.queue_free()
	_quit_app()


# カットエディターの上のメニュー「ファイル」から呼ばれる（#1563）。AviUtl2 の「プロジェクト」を作品に読み替える。
# 新規・開くは作品を入れ替えるので、先にイベント編集を閉じてから、いつもの確認つきの操作を呼ぶ。
func cutscene_file_command(command: String) -> void:
	# Enter 前の数値欄の値も作品に入れてから、未保存かどうかを判断する（入れないと確認なしで消える）。
	_commit_focused_number(true)
	match command:
		"save":
			_quick_save()
		"save_as":
			_choose_file(true)
		"close":
			_close_event_editors()
		"new":
			_close_event_editors()
			_request_new()
		"open":
			_close_event_editors()
			_choose_file(false)
		"quit":
			_request_quit()
		"save_quit":
			# 保存先が決まっていない・同梱の見本・修復中・修復用の下書きなら、いつもの保存だけにする（終了はしない）。
			if _path.is_empty() or BundledPath.is_bundled(_path) or not _repair_previous.is_empty() or not doc.draft.is_empty():
				_quick_save()
				return
			_save(_path)
			# 本当に書けたとき（食い違いの確認窓が出ず、ファイルが今の中身と一致）だけ終了する。
			var written := not is_instance_valid(_conflict_dialog) and FileAccess.file_exists(_path) \
					and not _disk_hash.is_empty() and _file_hash(_path) == _disk_hash
			if not written:
				return
			if _has_pending_person_draft():
				_status.text = "保存しました。人材の窓に、まだ作品へ入れていない下書きがあるので終了しません。"
				return
			if not _needs_quit_confirm():
				_quit_app()
		"restart":
			if _needs_quit_confirm():
				_status.text = "保存していない変更があります。保存してから再起動してください。"
				return
			# 制作画面を閉じても終了しない作り（quit_action あり）では、終了したときに急に再起動しないよう断る。
			if quit_action.is_valid():
				_status.text = "この画面の閉じ方では再起動できません。終了してから開き直してください。"
				return
			OS.set_restart_on_exit(true, OS.get_cmdline_args())
			_quit_app()


# 開いているイベント編集（カットエディターを含む）を、×で閉じたときと同じ手順で閉じる。
func _close_event_editors() -> void:
	for child in get_children():
		if child is EventEditor and not child.is_queued_for_deletion():
			child.close_requested.emit()


func _close() -> void:
	if not _repair_previous.is_empty():
		_request_cancel_repair()
		return
	if _dirty:
		_confirm("保存していない変更があります。閉じますか？", close_requested.emit)
	else:
		close_requested.emit()


func _confirm(title: String, callback: Callable) -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.add_to_group(CONFIRM_GROUP)
	dialog.dialog_text = title
	dialog.confirmed.connect(callback)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()
	return dialog


# 作った人材を作品に反映した時だけ、シナリオを変更済みにする。
func _open_people(person_id := "") -> void:
	var window := preload("scenario_person_editor.gd").new()
	window.document = doc
	window.edited.connect(mark_dirty)
	window.combat_skill_requested.connect(_open_combat_skills.bind(window))
	add_child(window)
	var index := _entry_index(doc.data.persons, person_id)
	if index >= 0:
		window._list.select(index)
		window._select_person(index)
	window.popup_centered(Vector2i(730, 395))


# この作品だけの兵種を作り、隊長と配下に別々に割り当てる。
func _open_unit_roster(person_id := "") -> void:
	var window := preload("unit_roster_editor.gd").new()
	window.scenario = doc.data
	window.edited.connect(mark_dirty)
	add_child(window)
	var pick := window.find_child("RosterPerson", true, false) as OptionButton
	for i in pick.item_count:
		if pick.get_item_metadata(i) == person_id:
			pick.select(i)
			window._refresh_assignments()
			break
	window.popup_centered()


# 装備の定義も人材の初期装備も、同じ作品に保存する。
func _open_equipment(equipment_id := "", person_id := "") -> void:
	var window := preload("scenario_equipment_editor.gd").new()
	window.scenario = doc.data
	window.selected_equipment = equipment_id
	window.selected_person = person_id
	window.edited.connect(mark_dirty)
	add_child(window)
	window.popup_centered()


# 共通ライブラリの設定と分けて、この作品だけで使う効果を編集する。
func _open_effects() -> void:
	var window := preload("scenario_effect_editor.gd").new()
	window.scenario = doc.data
	window.edited.connect(mark_dirty)
	add_child(window)
	# 画面の 85% に収める（下の端が見えなくならないように、#842）。
	window.popup_centered_clamped(Vector2i(820, 620), 0.85)


# 人材から来た場合だけ、技を閉じると元の人材の窓に戻す。
func _open_combat_skills(person_id := "", skill_id := "", return_to: Window = null) -> void:
	var window := preload("combat_skill_editor.gd").new()
	window.unit_defs = DataLoader.units_for(doc.data)
	window.scenario = doc.data
	window.edited.connect(mark_dirty)
	add_child(window)
	var index := _entry_index(doc.data.persons, person_id)
	if index >= 0:
		window._people.select(index)
		window.focus_classic_preview_person(person_id)
		window._status()
	for i in window._skills.item_count:
		if window._skills.get_item_metadata(i) == skill_id:
			window._skills.select(i)
			window._show_skill(skill_id)
			break
	if is_instance_valid(return_to):
		return_to.hide()
		window.ok_button_text = "人材に戻る"
		window.tree_exited.connect(_resume_person_after_combat_skill.bind(return_to, person_id), CONNECT_DEFERRED)
	window.popup_centered()


# 技の窓の終了後に、同じ人材の窓へ表示を戻す。
func _resume_person_after_combat_skill(window: Window, person_id: String) -> void:
	if is_instance_valid(window) and window.is_inside_tree() and not window.is_queued_for_deletion():
		window.resume_person(person_id)


func _open_person_portraits() -> void:
	var people: Array = doc.data.get("persons", [])
	if people.is_empty():
		_status.text = "このシナリオには人材がいません。"
		return
	var window := preload("scenario_person_portrait_editor.gd").new()
	window.people = people
	window.portraits_changed.connect(mark_dirty)
	add_child(window)
	window.popup_centered()


func _open_person_motion() -> void:
	var people: Array = doc.data.get("persons", [])
	if people.is_empty():
		_status.text = "このシナリオには人材がいません。"
		return
	var window := AcceptDialog.new()
	window.title = "人材の戦闘の動き"
	window.ok_button_text = "閉じる"
	window.canceled.connect(window.queue_free)
	window.confirmed.connect(window.queue_free)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 440
	window.add_child(content)
	_label(content, "人材", 16)
	var pick := OptionButton.new()
	for person: Dictionary in people:
		pick.add_item("%s（%s）" % [person.get("name", person.id), person.id])
	content.add_child(pick)
	_label(content, "戦闘で使う動き", 16)
	var value := _label(content, "", 16)
	value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var status := _label(content, "", 14)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var refresh := func():
		var path := String(people[pick.selected].get("leader_motion", ""))
		value.text = "兵種の既定の動き" if path.is_empty() else path.get_file()
		value.tooltip_text = path
		status.text = ""
	pick.item_selected.connect(func(_index: int): refresh.call())
	_button(content, "ボーン・動きのファイルを選ぶ…", func():
		_choose_person_motion(window, people[pick.selected], refresh, status))
	_button(content, "兵種の既定に戻す", func():
		if people[pick.selected].erase("leader_motion"):
			mark_dirty()
		refresh.call())
	add_child(window)
	pick.select(0)
	refresh.call()
	window.popup_centered()


func _choose_person_motion(window: AcceptDialog, person: Dictionary, refresh: Callable, status: Label) -> void:
	var dialog := FileDialog.new()
	dialog.title = "人材の動きのファイルを選ぶ"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; ボーン・動き"])
	var current := String(person.get("leader_motion", ""))
	if not current.is_empty():
		dialog.current_dir = ProjectSettings.globalize_path(current).get_base_dir()
	dialog.file_selected.connect(func(path: String):
		var rig := MotionRig.load_file(path)
		if rig.is_empty():
			status.text = "ボーン・動きで保存したJSONを選んでください。"
		else:
			person.leader_motion = ProjectSettings.localize_path(path)
			mark_dirty()
			refresh.call()
			status.text = String(rig.get("name", path.get_file())) + " を割り当てました。"
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	window.add_child(dialog)
	dialog.popup_centered_ratio(0.65)


func _open_events(event_id := "", node_id := "", track_index := -1, seek_time := -1.0,
		issue: Dictionary = {}) -> EventEditor:
	var events := _battle_map_event
	if is_instance_valid(events):
		_return_to_battle_scene(event_id.is_empty())
	else:
		events = EventEditor.new()
		events.scenario = doc.data
		events.edit_state = _edit_state
		events.share_deleted_scenes(_deleted_scene_hold)  # #1319：地図との往復でも復元候補を残す
		events.battle_map_requested.connect(_focus_battle_map.bind(events))
		events.close_requested.connect(func():
			events._shot.end_edit_session()
			events.queue_free())
		add_child(events)
	var target := issue if not issue.is_empty() else {"id": event_id, "node": node_id, "track": track_index, "time": seek_time}
	_focus_event_issue(events, target)
	return events


# 戦闘場面を保持し、出撃先の拠点と既定の戦場選択欄を開く。
func _focus_battle_map(base_id: String, events: EventEditor) -> void:
	var base := doc.get_base(base_id)
	if base.is_empty():
		return
	_battle_map_event = events
	events.hide()
	_battle_map_return.show()
	set_action("select")
	selected = base_id
	_repair_map_slot = "default"
	var point := map_canvas.map_to_local(Vector2(base.x, base.y))
	map_canvas.pan += map_canvas.size * 0.5 - point
	_refresh()
	var scroll := _inspector.get_parent() as ScrollContainer
	scroll.ensure_control_visible.call_deferred(_battle_map_picker)
	_battle_map_picker.grab_focus.call_deferred()


# 同じイベント編集窓を再表示し、出撃先の欄へフォーカスを戻す。
func _return_to_battle_scene(focus_destination := true) -> void:
	var events := _battle_map_event
	_battle_map_event = null
	_battle_map_return.hide()
	if is_instance_valid(events):
		events.show()
		if focus_destination:
			events.refresh_battle_destination()


# 該当場面と直接編集できる帯を、既存の演出画面で選ぶ。
func _focus_event_issue(events: EventEditor, issue: Dictionary, refresh := false) -> void:
	if not is_instance_valid(events) or events.is_queued_for_deletion() or events.edit_state != _edit_state:
		return
	var entries: Array = doc.data.get("events", [])
	var index := _entry_index(entries, String(issue.get("id", "")))
	if index < 0:
		return
	var scene := _entry_index(entries[index].get("nodes", []), String(issue.get("node", "")))
	if events.event_index != index or events.node_index != scene:
		events.select_event(index, maxi(scene, 0))
	elif refresh:
		events._rebuild()
	if scene >= 0:
		events.focus_shot_issue(issue)


# 欠落素材の修復を続ける間だけ、専用の窓を開く。
func _inspect_project() -> void:
	if not _repair_previous.is_empty():
		var missing := doc.asset_issues()
		if not missing.is_empty():
			var window := ProjectInspector.new()
			window.issues = missing
			window.repair_title = String(doc.data.name)
			window.fix_requested.connect(_follow_repair_issue.bind(_edit_state), CONNECT_DEFERRED)
			add_child(window)
			window.popup_centered(Vector2i(720, 360))
			return
	_refresh_project_issues()
	_project_issues.show()


func _refresh_project_issues() -> void:
	_project_issues.replace_issues(ProjectInspector.inspect(doc.data, doc._portable_root))


# 配布物の修復窓からも、押された時点の使用箇所を引き直す。
func _follow_repair_issue(issue: Dictionary, opened_state: EventEditor.EditState) -> void:
	if opened_state != _edit_state:
		return
	var current := ProjectInspector.current_issue(doc.asset_issues(), issue)
	if current.is_empty():
		_inspect_project()
		_status.text = "変更を検査に反映しました。一覧から場所を選び直してください。"
		return
	_go_to_project_issue(current)


# 修正や帯の並べ替えで古くなった行から、別の場所へ誤って移らない。
func _follow_current_project_issue(issue: Dictionary) -> void:
	var rows := ProjectInspector.inspect(doc.data, doc._portable_root)
	var current := ProjectInspector.current_issue(rows, issue)
	if current.is_empty():
		_project_issues.replace_issues(rows)
		_status.text = "変更を検査に反映しました。一覧から場所を選び直してください。"
		return
	_go_to_project_issue(current)


# 一覧にあった場所を、作者が普段使う編集画面で選ぶ。
func _go_to_project_issue(issue: Dictionary) -> void:
	var id: String = issue.id
	match issue.route:
		"base", "repair_map", "repair_battle_switch", "repair_embedded":
			var base := doc.get_base(id)
			if not base.is_empty():
				set_action("select")
				selected = id
				_repair_map_slot = String(issue.get("map_slot", issue.get("slot", "default")))
				if _repair_map_slot == Document.Assets.BATTLE_SWITCH_SLOT:
					_repair_map_slot = "default"
				var point := map_canvas.map_to_local(Vector2(base.x, base.y))
				map_canvas.pan += map_canvas.size * 0.5 - point
				_refresh()
				if issue.route == "repair_map" or (issue.route == "base" and issue.has("map_slot")):
					_status.text = issue.message
					_battle_map_picker.grab_focus.call_deferred()
					var scroll := _inspector.get_parent() as ScrollContainer
					scroll.ensure_control_visible.call_deferred(_battle_map_picker)
				elif issue.route == "repair_battle_switch" and _battle_switch_picker != null:
					_status.text = issue.message
					_battle_switch_picker.grab_focus.call_deferred()
					var scroll := _inspector.get_parent() as ScrollContainer
					scroll.ensure_control_visible.call_deferred(_battle_switch_picker)
				elif issue.route == "repair_embedded":
					_open_asset_repair(issue)
		"repair_event", "repair_rig", "repair_background", "repair_faction", "repair_person_portrait":
			_open_asset_repair(issue)
		"event_particle_image":
			var events := _open_events(id, issue.node, -1, -1.0, issue)
			var opened_state := _edit_state
			events.edited.connect(func():
				if opened_state != _edit_state:
					return
				if _project_issues.visible:
					_refresh_project_issues()
				if not _repair_previous.is_empty():
					_report_repair_progress())
		"new_base": set_action("add")
		"faction": _open_factions(id)
		"person": _open_people(id)
		"roster": _open_unit_roster(id)
		"skill": _open_combat_skills(id)
		"skill_definition": _open_combat_skills("", id)
		"equipment_definition": _open_equipment(id)
		"person_equipment": _open_equipment("", id)
		"event":
			if issue.has("asset_route"):
				_open_asset_repair(issue)
			else:
				var events := _open_events(id, issue.node, -1, -1.0, issue)
				if issue.has("choice_index"):
					events.focus_choice_destination(issue.choice_index)
				else:
					events.focus_battle_field(String(issue.get("field", "")))


# 演出の使用箇所を開き、元の参照を示す窓で差し替える。
func _open_asset_repair(issue: Dictionary) -> void:
	var preview: EventEditor = null
	if issue.has("node") and issue.route != "repair_embedded":
		preview = _open_events(issue.id, issue.node, -1, -1.0, issue)
		if issue.get("respect_track_lock", false) and issue.get("track_locked", false):
			return
		if issue.has("track_path"):
			# 古い形式の埋め込み帯は、編集画面で段を移行した後の使用箇所を覚える。
			var track := Composition.track_at_path(preview._shot.shot, issue.track_path)
			if track.is_empty():
				return
			issue = issue.duplicate()
			issue.track_identity = Composition.UseIdentity.new(track)
	var window := AssetRepairEditor.new()
	window.issue = issue
	window.apply_replacement = _apply_asset_replacement.bind(issue, preview, _edit_state)
	add_child(window)
	window.popup_centered(Vector2i(610, 260))


func _apply_asset_replacement(path: String, replace_all: bool, issue: Dictionary, preview: EventEditor,
		opened_state: EventEditor.EditState) -> String:
	if opened_state != _edit_state:
		return "作品が変わりました。作品の検査を開き直してください。"
	var repaired := doc.repair_embedded_map_asset(issue, path, replace_all) if issue.has("map_revision") \
		else doc.repair_asset(issue, path, replace_all)
	if not repaired:
		if _project_issues.visible:
			_refresh_project_issues()
		return doc.problem
	mark_dirty()
	if issue.route == "repair_background":
		map_canvas.background = StrategyData.map_texture(String(doc.data.get("map_image", "")))
	map_canvas.queue_redraw()
	_focus_event_issue.call_deferred(preview, issue, true)
	if _project_issues.visible:
		_refresh_project_issues()
	_report_repair_progress()
	return ""


func _report_repair_progress() -> void:
	var left := doc.asset_issues().size()
	if left > 0:
		_status.text = "残りの欠落箇所 %d 件" % left
	elif doc.repairing_assets:
		_status.text = "欠落素材を修復しました。別名で保存するか、作品を書き出してください。"
	else:
		_status.text = "欠落素材を修復しました。"


func _entry_index(rows: Array, id: String) -> int:
	if not id.is_empty():
		for i in rows.size():
			if rows[i] is Dictionary and rows[i].get("id") == id:
				return i
	return -1



func _choose_battle_map(base: Dictionary, current_path: String, slot := "default") -> void:
	var dialog := FileDialog.new()
	dialog.title = "切替先の地図を選ぶ" if slot == Document.Assets.BATTLE_SWITCH_SLOT else "戦う地図を選ぶ"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; ゲーム用の地図"])
	var start := "res://data/maps" if current_path.is_empty() else DataLoader.battle_map_path(current_path).get_base_dir()
	dialog.current_dir = ProjectSettings.globalize_path(start)
	dialog.file_selected.connect(func(path: String):
		_apply_battle_map(path, base, slot)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


# 開けない戦場の指定欄は、その拠点のその季節だけを入れ替える。
func _apply_battle_map(path: String, base: Dictionary, slot: String) -> void:
	var switching := slot == Document.Assets.BATTLE_SWITCH_SLOT
	if not _repair_previous.is_empty():
		var route := "repair_battle_switch" if switching else "repair_map"
		for issue in doc.asset_issues():
			if issue.route == route and issue.id == base.id and issue.slot == slot:
				if not doc.repair_asset(issue, path):
					_status.text = doc.problem
					return
				mark_dirty()
				_refresh()
				_report_repair_progress()
				return
	if switching:
		if not base.get(slot) is Dictionary:
			return
		var problem := Document.Assets.new().replacement_map_problem(path)
		if not problem.is_empty():
			_status.text = problem
			return
		base[slot].map = ProjectSettings.localize_path(path)
		mark_dirty()
		_refresh()
		_status.text = "戦闘中の切替先を指定しました　" + path.get_file()
		return
	var problem := Document.Assets.new().replacement_map_problem(path) if slot.begins_with("chapter:") \
		else Document.Assets.exported_battle_map_problem(path)
	if not problem.is_empty():
		_status.text = problem
		return
	var maps: Dictionary = base.get("maps", {})
	maps[slot] = ProjectSettings.localize_path(path)
	base.maps = maps
	mark_dirty()
	_refresh()
	_status.text = ("章で使う戦場を登録しました　" if slot.begins_with("chapter:") else "戦う地図を指定しました　") + path.get_file()


func _is_exported_map(data: Variant) -> bool:
	if not data is Dictionary or data.get("format") != "vahren-map" or data.has("editor_layers"):
		return false
	var version = data.get("version")
	return version == 1 or version == 2


func _choose_background(for_new := false) -> void:
	var dialog := FileDialog.new()
	dialog.title = "戦略地図の背景を選ぶ"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.png ; PNG画像"])
	dialog.file_selected.connect(func(path: String):
		var localized := ProjectSettings.localize_path(path)
		var texture := StrategyData.map_texture(localized)
		dialog.hide()
		dialog.queue_free()
		if texture == null:
			if for_new:
				_show_new_background("背景のPNGを開けませんでした。")
			else:
				_status.text = "背景のPNGを開けませんでした。"
		elif for_new:
			_begin_new(localized, texture)
		elif doc.data.get("map_image") != localized:
			var before := _map_state()
			doc.data.map_image = localized
			map_canvas.background = texture
			_record_map_edit(before)
			map_canvas.queue_redraw()
			_refresh()
			_status.text = "地図の絵を替えました。")
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)
