# 空の戦場から、地図と崩落の台本を同じ作者の入口で作る。
extends "res://tests/editor_gimmick_bridge_preview.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const BRIDGE := "南水路の木橋"
const AREA := "橋の足場"
const EVENT := "南水路の崩落"
const LUA := "return units_on_footing() >= 20"
const DECK := Rect2i(22, 10, 3, 10)
const ATTACK := Rect2i(19, 12, 3, 8)
const DEFEND := Rect2i(23, 12, 5, 8)
const FIRST := Vector2i(22, 14)
const LAST := Vector2i(21, 14)
const PHASE_ONE := Rect2i(23, 14, 1, 1)
const PHASE_TWO := Rect2i(22, 14, 1, 1)
const RECEIVING_FOLDER := "別のフォルダー"
const RECEIVED_MAP := "移動後の橋.work.json"


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("vahren-bridge-from-empty-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	if await _make_map() and await _make_event():
		await _preview()
		var exported := await _roundtrip()
		if not exported.is_empty():
			await _battle(exported)
	var receiving := temp_dir.path_join(RECEIVING_FOLDER)
	if DirAccess.dir_exists_absolute(receiving):
		DirAccess.remove_absolute(receiving.path_join(RECEIVED_MAP))
		DirAccess.remove_absolute(receiving)
	await finish("空の地図から作る木橋の崩落")


# 共有デスクトップのポインターは動かさず、ウィンドウに入力を送る。
func motion(pos: Vector2, previous: Vector2, held := false, ctrl := false, shift := false, alt := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.relative = pos - previous
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.alt_pressed = alt
	root.push_input(event, true)
	await settle()


func _make_map() -> bool:
	await choose("ファイル", "新規作成")
	var new_map := dialog("新しい地図")
	if new_map == null:
		return false
	var sizes := new_map.find_children("*", "SpinBox", true, false)
	sizes[0].value = 40
	sizes[1].value = 30
	new_map.confirmed.emit()
	await settle()
	OldWater.block_on_map(ed.map)
	check("草地だけの40×30を新規作成し、物・区域・配置・イベントは空", ed.map.width == 40 and ed.map.height == 30
		and ed.map.objects.is_empty() and ed.map.areas.is_empty() and ed.map.deploy.is_empty() and ed.gimmick_docs.is_empty())
	ed.set_view_mode("top")
	ed.camera.zoom = Vector2.ONE
	ed.look_at_cell(Vector2(20, 15))
	ed.camera.force_update_scroll()
	_tab("地形")
	await settle()
	await key(KEY_N)
	var water := ed.find_child("PaletteTile_water", true, false) as Button
	if water == null:
		check("水の見本がある", false)
		return false
	water.pressed.emit()
	for step in 3:
		if ed.brush_diameter > 1:
			await key(KEY_BRACKETLEFT)
	for x in range(22, 25):
		await _map_drag(Vector2i(x, 0), Vector2i(x, 29))
	check("地形の鉛筆で幅3マスの水路を描く", ed.map.effective_terrain_at(FIRST) == "water"
		and ed.map.effective_terrain_at(LAST) == "grass" and ed.map.effective_terrain_at(Vector2i(24, 29)) == "water"
		and not ed.map.can_step(LAST, FIRST, "foot"))

	_tab("物")
	await settle()
	var palette := ed.find_child("ObjectPalette", true, false) as Control
	if palette == null:
		check("物のパレットが表示される", false)
		return false
	var wood := palette.find_child("ObjectPaletteTile_bridge_wood", true, false) as Button
	if wood == null:
		_emit_button(palette, "PaletteAdd")
		var search := palette.find_child("TerrainChoiceSearch", true, false) as LineEdit
		search.text = "bridge_wood"
		search.text_changed.emit(search.text)
		var materials := palette.find_child("PaletteTerrainList", true, false) as ItemList
		if materials.item_count != 1:
			check("一覧から木の橋を選べる", false)
			return false
		materials.select(0)
		_emit_button(palette, "PaletteAddSelected")
		await settle()
		wood = palette.find_child("ObjectPaletteTile_bridge_wood", true, false) as Button
	if wood == null:
		check("木の橋をパレットに出せる", false)
		return false
	wood.pressed.emit()
	var methods := ed.find_child("ObjectModeChoice", true, false) as OptionButton
	if not _pick(methods, "直線に並べる"):
		return false
	for x in range(22, 25):
		await _map_drag(Vector2i(x, DECK.position.y), Vector2i(x, DECK.end.y - 1))
	check("木の橋を30個置くと水路を歩いて渡れる", _object_count("bridge_wood") == 30 and ed.map.can_step(LAST, FIRST, "foot"))
	var modes := ed.find_child("ObjectModeChoice", true, false) as OptionButton
	if not _pick(modes, "物を選ぶ"):
		return false
	await tap(pos_at(Vector2i(23, 14)))
	var name_field := ed.find_child("ObjectEventName", true, false) as LineEdit
	if name_field == null:
		check("置いた橋を選ぶとイベント名の欄が出る", false)
		return false
	_submit(name_field, BRIDGE)
	check("橋にイベント用の名前を付ける", ed.map.object_by_event_name(BRIDGE).get("id", "") == "bridge_wood")

	_tab("区域・配置")
	await settle()
	var area_tool = _region_tool("tool_area")
	await _map_drag(DECK.position, DECK.end - Vector2i.ONE)
	_submit(area_tool._name_edit, AREA)
	check("区域をドラッグして橋全体に名前を付ける", ed.map.areas.get(AREA) == DECK)
	var deploy = _region_tool("tool_deploy")
	await _map_drag(ATTACK.position, ATTACK.end - Vector2i.ONE)
	_submit(deploy._name_edit, "攻めの西岸")
	_emit_button(deploy._opt_box, "青")
	await _map_drag(DEFEND.position, DEFEND.end - Vector2i.ONE)
	_submit(deploy._name_edit, "守りのたもと")
	_emit_button(deploy._opt_box, "守り側")
	_emit_button(deploy._opt_box, "赤")
	check("作者が攻め・守りの開始位置を別々に指定",
		_deployment("attack", 0, ATTACK) and _deployment("defend", 1, DEFEND))
	return _object_count("bridge_wood") == 30 and ed.map.areas.has(AREA)


func _make_event() -> bool:
	_tab("ギミック")
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	_emit_button(ed, "GimmickEventNew")
	_submit(ed.find_child("GimmickEventName", true, false), EVENT)
	var area := ed.find_child("GimmickTriggerArea", true, false) as OptionButton
	var object := ed.find_child("GimmickTriggerObject", true, false) as OptionButton
	if not _pick(area, AREA) or not _pick(object, BRIDGE):
		return false
	var source := ed.find_child("GimmickTriggerLua", true, false) as CodeEdit
	source.text = LUA
	_emit_button(ed, "GimmickTriggerApply")
	check("空のイベントに区域・橋・20人の条件を適用", tool.doc().name == EVENT and _condition(tool.doc()))

	_add_track(tool, "sprite")
	var sprite := _field(tool, "絵") as OptionButton
	if not _pick(sprite, "木橋の崩落", true):
		return false
	_number(tool, "1秒のコマ数", 16.0)
	_emit_button(tool._props, "コマと道筋を編集…")
	var anim = dialog("アニメーションのコマと道筋")
	if anim == null:
		return false
	var anim_tabs: TabContainer = anim.find_children("*", "TabContainer", true, false)[0]
	anim_tabs.current_tab = 1
	anim.points.select(0)
	anim.points.item_selected.emit(0)
	anim.seconds.value = 0.75
	anim.coord_x.value = 23.5
	anim.coord_y.value = 14.5
	anim.points.select(1)
	anim.points.item_selected.emit(1)
	anim.seconds.value = 1.25
	anim.coord_x.value = 23.5
	anim.coord_y.value = 14.5
	anim.confirmed.emit()
	anim.hide()
	await settle()
	check("既存の連番を新しい帯で選び、崩落の位置と時刻を道筋欄で指定",
		tool.tracks()[0].get("anim") == "bridge_collapse" and _shape(tool.tracks()[0].paths[0]) == [0.75, 23.5, 1.25])

	_add_track(tool, "object_change")
	_number(tool, "差し替える時刻（秒）", 1.0)
	if not _pick(_field(tool, "区域（物の指定が空のとき）"), AREA) 			or not _pick(_field(tool, "変更前の素材で絞る"), "木の橋") 			or not _pick(_field(tool, "変更後の素材"), "崩落した橋の板"):
		return false
	for phase: Array in [[4, PHASE_ONE], [6, PHASE_TWO]]:
		tool.select(0)
		tool._set_timeline_view(2)
		tool._frame_sheet.choose_frame(int(phase[0]))
		var count: int = tool.tracks().size()
		_emit_button(tool._frame_sheet, "表示中のコマに当たり判定を追加")
		if tool.tracks().size() != count + 1:
			check("追加できるコマ %d: time=%s order=%s path=%s" % [phase[0], tool.time,
				tool._frame_sheet.current_order(), tool._frame_sheet._selected_path(tool.tracks()[0])], false)
			return false
		_number(tool, "1秒あたりのダメージ", 100.0)
		_emit_button(_field(tool, "範囲"), "地図で引く")
		var rect: Rect2i = phase[1]
		await _map_drag(rect.position, rect.end - Vector2i.ONE)
	check("絵のコマの時間から別の戦闘刻みへ、判定2本を追加", _tracks_are_set(tool)
		and is_equal_approx(tool.tracks()[2].t0 * 30.0, 30.0) and is_equal_approx(tool.tracks()[2].t1 * 30.0, 32.0)
		and is_equal_approx(tool.tracks()[3].t0 * 30.0, 34.0) and is_equal_approx(tool.tracks()[3].t1 * 30.0, 36.0))
	return tool.tracks().size() == 4


# 目盛り自身へローカルのドラッグを送り、OS のポインター位置に依存させない。
func scrub(tool, at: float) -> void:
	var timeline: Control = tool._timeline
	var first := Vector2(timeline.t_to_x(maxf(0.1, tool.time)), 10)
	var final := Vector2(timeline.t_to_x(at), 10)
	if not Rect2(Vector2.ZERO, timeline.size).has_point(final):
		check("目盛り上で指定できる時刻 %.2f" % at, false)
		return
	var down := InputEventMouseButton.new()
	down.position = first
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	timeline._gui_input(down)
	var event := InputEventMouseMotion.new()
	event.position = final
	event.relative = final - first
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(event)
	var up := InputEventMouseButton.new()
	up.position = final
	up.button_index = MOUSE_BUTTON_LEFT
	timeline._gui_input(up)
	await settle()


func _preview() -> void:
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	ed.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.43,
		"centers": {"top": Vector2(23, 14), "iso": Vector2(23, 14)},
		"zooms": {"top": 0.95, "iso": 0.88}})
	ed.minimap.hide()
	await settle()
	_emit_button(tool._panel, "全体を表示")
	await scrub(tool, 0.60)
	var before := await view_bytes()
	check("崩落前は30個の足場を歩けて判定なし", _object_count("bridge_wood") == 30
		and ed.map.can_step(LAST, FIRST, "foot") and _active(tool).is_empty())
	await scrub(tool, 1.03)
	var first := await view_bytes()
	check("崩落の最初で足場が消え、先の範囲だけが当たる",
		_object_count("bridge_debris") == 30 and not ed.map.can_step(LAST, FIRST, "foot") and _active(tool) == [PHASE_ONE])
	await scrub(tool, 1.14)
	var second := await view_bytes()
	check("真上と斜めで崩落と二つの判定の違いを確認",
		first[0] != before[0] and first[1] != before[1] and first[0] != second[0]
		and first[1] != second[1] and _active(tool) == [PHASE_TWO])
	await scrub(tool, 1.35)
	check("崩落後は判定が終わり、崩落した板が残る", _active(tool).is_empty() and _object_count("bridge_debris") == 30)
	await scrub(tool, 1.03)
	check("逆方向に戻すと最初の判定と両画面の画素が一致", await view_bytes() == first and _active(tool) == [PHASE_ONE])
	var capture := OS.get_environment("VAHREN_BRIDGE_FROM_EMPTY_CAPTURE")
	if not capture.is_empty():
		check("真上・斜めの崩落を1枚に保存", root.get_texture().get_image().save_png(capture) == OK)
	await scrub(tool, 0.60)
	check("さらに戻すと足場と両画面の画素も元に戻る", await view_bytes() == before
		and ed.map.can_step(LAST, FIRST, "foot") and _active(tool).is_empty())
	tool.stop()


func _roundtrip() -> String:
	var work := temp_dir.path_join("橋の作業.work.json")
	var receiving := temp_dir.path_join(RECEIVING_FOLDER)
	DirAccess.make_dir_absolute(receiving)
	var moved := receiving.path_join(RECEIVED_MAP)
	var exported := temp_dir.path_join("橋の試戦.json")
	await key(KEY_S, true, true)
	var save := dialog("地図を保存") as FileDialog
	if save == null:
		return ""
	save.file_selected.emit(work)
	save.hide()
	await settle()
	check("作業ファイルを移動", DirAccess.rename_absolute(work, moved) == OK)
	await key(KEY_W, true)
	await key(KEY_O, true)
	var reopen := dialog("地図を開く") as FileDialog
	if reopen == null:
		return ""
	reopen.file_selected.emit(moved)
	reopen.hide()
	await settle()
	_tab("ギミック")
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	check("移動先から開き直して木橋、区域、配置、条件と全トラックが残る", _object_count("bridge_wood") == 30
		and ed.map.can_step(LAST, FIRST, "foot") and ed.map.areas.get(AREA) == DECK
		and _deployment("attack", 0, ATTACK) and _deployment("defend", 1, DEFEND)
		and tool.doc().name == EVENT and _condition(tool.doc()) and _tracks_are_set(tool))
	await key(KEY_E, true, true)
	var game_file := dialog("ゲーム用の地図を書き出す") as FileDialog
	if game_file == null:
		return ""
	game_file.file_selected.emit(exported)
	game_file.hide()
	await settle()
	check("制作用とは別のゲーム用ファイルを書き出す", FileAccess.file_exists(exported))
	return exported if FileAccess.file_exists(exported) else ""


# マップエディターの試験戦闘は8人なので、既存の戦略シナリオからこの戦場へ出撃する。
func _battle(path: String) -> void:
	ed.hide()
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_city_workshop(true)
	game._start_new("blue")
	var intro: Control = game._story_view
	intro._advance()
	intro._advance()
	intro._footer.get_child(1).pressed.emit()
	intro._footer.get_child(1).pressed.emit()
	var core = game.core
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 41902
	core.weather["center"] = "clear"
	var stage := Battle.build_stage(core, attack, "attack")
	stage.map = path
	game._fight(attack, stage)
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	var named: Dictionary = sim.map.object_by_event_name(BRIDGE)
	var buildings := {}
	for building: Dictionary in sim.structures.list:
		buildings[building.unit] = true
	var start := -1
	var teams := Vector2i.ZERO
	var maximum := 0
	var first_threshold := -1
	var fired := 0
	var visual_without_hazard := false
	while sim.winner == -1 and sim.tick < 9200:
		var footing: Vector2i = sim.gimmicks._count_units(DECK, named, buildings)[2]
		maximum = maxi(maximum, footing.x + footing.y)
		if first_threshold < 0 and footing.x + footing.y >= 20:
			first_threshold = sim.tick + 1
		sim.step()
		for cue: Dictionary in sim.gimmicks.gimmicks:
			if cue.data.name == EVENT and cue.start == sim.tick:
				start = cue.start
				teams = footing
				fired += 1
		if start >= 0 and sim.tick == start + 31:
			battle.gimmick_view.update(sim.tick * sim.dt, 0.0, false)
			var items: Array = battle.gimmick_view._items
			visual_without_hazard = items.any(func(item): return item.tr.get("anim") == "bridge_collapse") \
				and not items.any(func(item): return item.tr.get("type") == "hazard")
	check("通常戦闘では崩落の絵を登録し、判定の囲いを描画しない", visual_without_hazard)
	check("通常戦闘で攻守が橋に乗り、20人以上の最初の刻みに一度だけ発動", fired == 1 and start == first_threshold
		and teams.x > 0 and teams.y > 0 and teams.x + teams.y >= 20)
	check("通常戦闘で橋の歩ける足場が消え、戦いが決着", named.get("id") == "bridge_debris"
		and not sim.map.can_step(LAST, FIRST, "foot") and sim.winner >= 0)
	print("橋の発動 %d刻み（攻%d・守%d、最大%d）、決着 %d刻み、勝者 %d" % [start, teams.x, teams.y, maximum, sim.tick, sim.winner])
	root.get_node("Bridge").core = null


func _tab(caption: String) -> void:
	var tabs := ed.find_child("ModeTabs", true, false) as TabBar
	for i in tabs.tab_count:
		if tabs.get_tab_title(i) == caption:
			tabs.current_tab = i
			return
	check("作業タブ：" + caption, false)


func _region_tool(id: String):
	var index: int = ed._tool_numbers[id]
	ed._tool_buttons[index].pressed.emit()
	return ed.tools[index]


func _map_drag(from: Vector2i, to: Vector2i) -> void:
	var a := pos_at(from)
	var b := pos_at(to)
	await motion(a, Vector2.ZERO)
	mouse(a, true)
	drag_event(a, b)
	await settle()
	mouse(b, false)
	await settle()


func _emit_button(container: Node, caption: String) -> void:
	if container != null:
		for button: Button in container.find_children("*", "Button", true, false):
			if (button.name == caption or button.text == caption) and button.is_visible_in_tree():
				button.pressed.emit()
				return
	check("作者のボタン：" + caption, false)


func _submit(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_submitted.emit(value)


func _pick(control: OptionButton, caption: String, partial := false) -> bool:
	if control != null:
		for i in control.item_count:
			var label := control.get_item_text(i)
			if label == caption or (partial and label.contains(caption)):
				control.select(i)
				control.item_selected.emit(i)
				return true
	check("選択欄：" + caption, false)
	return false


func _add_track(tool, kind: String) -> void:
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == kind:
			tool._add_track.get_popup().id_pressed.emit(i)
			return


func _field(tool, caption: String) -> Control:
	var panel: Control = tool._props
	for i in panel.get_child_count() - 1:
		var child := panel.get_child(i) as Label
		if child != null and child.text == caption:
			return panel.get_child(i + 1) as Control
	check("設定欄：" + caption, false)
	return null


func _number(tool, caption: String, value: float) -> void:
	var field := _field(tool, caption) as Range
	if field != null:
		field.value = value


func _object_count(id: String) -> int:
	return ed.map.objects.filter(func(item): return item.id == id).size()


func _deployment(role: String, team: int, area: Rect2i) -> bool:
	return ed.map.deploy.any(func(item): return item.role == role and int(item.team) == team and item.rect == area)


func _condition(event: Dictionary) -> bool:
	return event.get("trigger") == {"area": AREA, "object": BRIDGE, "lua": LUA}


func _shape(path: Array) -> Array:
	return [path[0][0], path[0][1], path[1][0]]


func _tracks_are_set(tool) -> bool:
	var tracks: Array = tool.tracks()
	return tracks.size() == 4 and tracks[0].anim == "bridge_collapse" and int(tracks[0].fps) == 16 and tracks[1].area == AREA 		and tracks[1].from == "bridge_wood" and tracks[1].to == "bridge_debris" 		and _rect(tracks[2].rect) == PHASE_ONE and _rect(tracks[3].rect) == PHASE_TWO


func _active(tool) -> Array:
	return tool.tracks().filter(func(tr): return tr.type == "hazard" and Schema.hazard_active_at(tr, tool._ptick, 30)) 		.map(func(tr): return _rect(tr.rect))


func _rect(points: Array) -> Rect2i:
	var start := Vector2i(points[0][0], points[0][1])
	return Rect2i(start, Vector2i(points[1][0], points[1][1]) - start + Vector2i.ONE)
