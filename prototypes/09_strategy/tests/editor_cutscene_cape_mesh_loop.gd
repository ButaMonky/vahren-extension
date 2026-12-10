# 演出から開いたマントの任意メッシュを編集し、移した作品の画素を確かめる。
extends "res://tests/editor_cutscene_motion_copy.gd"

const PROJECT_FIXTURE := "res://../../docs/codex/reports/cape-mesh-loop/作品"
const RIG_ASSET := "assets/river_guide.json"
const EDITED_RIG := "assets/river_guide_heavier_hem.json"
const WIND_AT := 1.22
const NEXT_AT := 1.58
const START := 0.6
const PERIOD := 1.6
const HEM := 6
const CAPE_DIMENSIONS := Vector2(60, 64)
const NEAR_AREA := Rect2(Vector2(175, 285), Vector2(650, 670))
const FAR_AREA := Rect2(Vector2(895, 285), Vector2(650, 670))
const SWATCHES := [Vector2(11, 30), Vector2(18, 26), Vector2(32, 24), Vector2(23, 41), Vector2(35, 46)]
var _expected: Dictionary = {}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://cape-mesh-loop-%d" % Time.get_ticks_usec())
	var project := OS.get_environment("VAHREN_CAPE_MESH_PROJECT")
	if project.is_empty():
		project = ProjectSettings.globalize_path(PROJECT_FIXTURE).simplify_path()
	var source := folder.path_join("author")
	if _check(_copy_sample(project, source), "編集できる作品と独自の表裏絵を試験用に複製") and await _edit_cape(source):
		await _receive_cape(folder, source)
	_remove(folder)
	print("マントの制作から移設　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _copy_sample(project: String, source: String) -> bool:
	if not FileAccess.file_exists(project.path_join(SCENARIO)):
		return false
	DirAccess.make_dir_recursive_absolute(source.path_join("assets"))
	for file: String in DirAccess.get_files_at(project.path_join("assets")):
		if DirAccess.copy_absolute(project.path_join("assets").path_join(file),
				source.path_join("assets").path_join(file)) != OK:
			return false
	return DirAccess.copy_absolute(project.path_join(SCENARIO), source.path_join(SCENARIO)) == OK


func _edit_cape(source: String) -> bool:
	var doc := Editor.Document.new()
	var path := source.path_join(SCENARIO)
	if not _check(doc.open(path) == OK, "独自の川渡しの作品を開く：" + doc.problem):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	var old := source.path_join(RIG_ASSET)
	var bytes := FileAccess.get_file_as_bytes(old)
	var edit := Workbench.new()
	root.add_child(edit)
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit.edit_shot(shot, doc.data, doc.data.events[0].id, doc.data.events[0].nodes[0].id)
	edit.seek(START)
	var first := _mesh_stamp(edit._canvas)
	var base := await _pixels()
	edit.seek(START + PERIOD)
	var repeated := _mesh_stamp(edit._canvas)
	_check(_same_mesh(first, repeated), "1.6秒後に手前と奥の布がループの同じ形に戻る")
	if _headed():
		var same := await _pixels()
		_check(_crop(base, edit._canvas, NEAR_AREA) == _crop(same, edit._canvas, NEAR_AREA)
			and _crop(base, edit._canvas, FAR_AREA) == _crop(same, edit._canvas, FAR_AREA),
			"ループの継ぎ目に手前と奥の画素を保つ")
	edit.seek(WIND_AT)
	var before := _mesh_stamp(edit._canvas)
	var original_image := await _pixels()
	if not _check(before.has("near") and before.has("far") and before.near[HEM].distance_to(first.near[HEM]) > 4.0,
			"風が強い姿勢で裾が動く"):
		edit.queue_free()
		await process_frame
		return false
	edit.select_track(Workbench.KeyTools.track_index(edit.shot, "far"))
	if not edit._settings_open:
		_open_motion_settings(edit)
	await process_frame
	if not _check(_open_window(edit, _headed()), "奥の立ち絵を演出の時刻から開く"):
		edit.queue_free()
		await process_frame
		return false
	var far_window := edit.find_child("StoryMotionEditorWindow", true, false) as Window
	var far_maker = far_window.get_node("StoryMotionEditorMaker")
	_check(far_maker.facing == "far" and far_maker.clip_id == "river_wind"
		and is_equal_approx(far_maker.playhead, WIND_AT - START)
		and _same_vertices(_maker_points(far_maker), before.far), "奥の布の頂点と0.62秒の姿勢を引き継ぐ")
	_press(far_maker, "保存せず演出に戻る")
	await process_frame

	edit.select_track(Workbench.KeyTools.track_index(edit.shot, "near"))
	await process_frame
	if not _check(_open_window(edit, _headed()), "手前の立ち絵を同じ演出時刻から開く"):
		edit.queue_free()
		await process_frame
		return false
	var window := edit.find_child("StoryMotionEditorWindow", true, false) as Window
	var maker = window.get_node("StoryMotionEditorMaker")
	_check(maker.facing == "near" and maker.clip_id == "river_wind"
		and is_equal_approx(maker.playhead, WIND_AT - START)
		and _same_vertices(_maker_points(maker), before.near), "手前の布の頂点と0.62秒の姿勢を引き継ぐ")
	var expected := await _weight_hem(maker, before.near)
	if expected.is_empty():
		edit.queue_free()
		await process_frame
		return false
	var saved := source.path_join(EDITED_RIG)
	_check(_save_copy(maker, saved), "裾を整えた動きは別名で保存して演出へ戻す")
	await process_frame
	await process_frame
	var after := _mesh_stamp(edit._canvas)
	var edited_image := await _pixels()
	_check(is_equal_approx(edit.time, WIND_AT) and edit._current().id == "near"
		and _same_vertices(after.near, expected) and _same_vertices(after.far, before.far),
		"元の時刻へ戻り、選んだ手前の裾だけ形を変える")
	if _headed():
		_check(_crop(original_image, edit._canvas, NEAR_AREA) != _crop(edited_image, edit._canvas, NEAR_AREA)
			and _crop(original_image, edit._canvas, FAR_AREA) == _crop(edited_image, edit._canvas, FAR_AREA),
			"手前だけ画素を変え、同じ素材を使う奥の帯は保つ")
		var capture := OS.get_environment("VAHREN_CAPE_MESH_CAPTURE")
		if not capture.is_empty():
			# 公開用の見本では、試験機の保存先が出る欄を閉じて撮る。
			_open_motion_settings(edit)
			_check((await _pixels()).save_png(capture) == OK, "川の場面と両向きの作者画面を保存する")
			_open_motion_settings(edit)
	for WIND_AT: float in [WIND_AT, NEXT_AT]:
		edit.seek(WIND_AT)
		_expected[WIND_AT] = {"mesh": _mesh_stamp(edit._canvas)}
		if _headed():
			_expected[WIND_AT].pixels = _cloth_swatches(edit._canvas, await _pixels())
			_check(_expected[WIND_AT].pixels.size() == 10, "実画面の布の色を両向き五点ずつ記録")
	_drag_cape(edit._timeline, NEXT_AT, WIND_AT)
	_check(is_equal_approx(edit.time, WIND_AT) and _same_mesh(_mesh_stamp(edit._canvas), after),
		"再生線を逆へドラッグすると同じ布の形へ戻る")
	if _headed():
		var returned := await _pixels()
		_check(_crop(edited_image, edit._canvas, NEAR_AREA) == _crop(returned, edit._canvas, NEAR_AREA)
			and _crop(edited_image, edit._canvas, FAR_AREA) == _crop(returned, edit._canvas, FAR_AREA),
			"逆シークで手前・奥の領域が画素一致")
	_check(FileAccess.get_file_as_bytes(old) == bytes and shot.tracks[Workbench.KeyTools.track_index(shot, "far")].source == old,
		"元のリグと奥の参照を保つ")
	_check(edit.undo_edit() and _same_mesh(_mesh_stamp(edit._canvas), before)
		and edit.redo_edit() and _same_mesh(_mesh_stamp(edit._canvas), after), "帯の差し替えを一回で取り消し、やり直す")
	var write := doc.save(path)
	edit.queue_free()
	await process_frame
	var reopened := Editor.Document.new()
	return _check(write == OK and reopened.open(path) == OK and
		reopened.data.events[0].nodes[0].shot.tracks.any(func(track: Dictionary) -> bool:
			return track.id == "near" and track.source == saved), "新しい動きを割り当てた演出を保存し直して開く")


func _weight_hem(maker: Control, original: PackedVector2Array) -> PackedVector2Array:
	_choose_id(maker, "MotionEditPhase", "setup")
	var row := _find_part(maker._tree.get_root(), "cloak")
	if not _check(row != null, "組み立てでマントの画像を選べる"):
		return PackedVector2Array()
	row.select(0)
	maker._tree.item_selected.emit()
	var open := maker.find_child("MotionWeightBrushOpen", true, false) as Button
	if not _check(open != null, "任意メッシュの骨の重みを塗る窓を開く"):
		return PackedVector2Array()
	open.pressed.emit()
	var dialog := maker.find_child("MotionWeightBrushDialog", true, false) as ConfirmationDialog
	if not _check(dialog != null and _choose_id(dialog, "MotionWeightBrushBone", "sway_edge"),
			"風を受ける裾の骨を選ぶ"):
		return PackedVector2Array()
	var vertex := dialog.find_child("MotionWeightBrushVertex", true, false) as OptionButton
	vertex.select(HEM)
	vertex.item_selected.emit(HEM)
	var field := dialog.find_child("MotionWeightBrushValue", true, false) as SpinBox
	_check(is_equal_approx(field.value, 35.0), "裾の7番頂点に35％の重みが入っている")
	field.value = 95.0
	dialog.confirmed.emit()
	await process_frame
	_choose_id(maker, "MotionEditPhase", "motion")
	var moved := _maker_points(maker)
	_check(moved.size() == 10 and moved[HEM].distance_to(original[HEM]) > 2.0 and
		moved[2].is_equal_approx(original[2]) and is_equal_approx(maker.playhead, WIND_AT - START),
		"95％にすると同じ0.62秒で裾だけ曲がり、肩の留め具は動かない")
	return moved


func _find_part(item: TreeItem, id: String) -> TreeItem:
	if item == null:
		return null
	if item.get_metadata(0) == ["part", id]:
		return item
	for child: TreeItem in item.get_children():
		var found := _find_part(child, id)
		if found != null:
			return found
	return null


func _choose_id(parent: Node, name: String, id: String) -> bool:
	var options := parent.find_child(name, true, false) as OptionButton
	if options == null:
		return false
	for i in options.item_count:
		if options.get_item_metadata(i) == id:
			options.select(i)
			options.item_selected.emit(i)
			return true
	return false


func _drag_cape(line: Control, from: float, target: float) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(line.pixel(from), 10.0)
	line._gui_input(click)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(line.pixel(target), 10.0)
	line._gui_input(drag)
	click.position = drag.position
	click.pressed = false
	line._gui_input(click)


func _maker_points(maker: Control) -> PackedVector2Array:
	for part: Dictionary in maker.current_pose().parts:
		if part.id == "cloak":
			return Rig.topology_positions(part, CAPE_DIMENSIONS)
	return PackedVector2Array()


func _mesh_stamp(canvas: Control) -> Dictionary:
	var result := {}
	for frame: Dictionary in canvas._pose.get("portraits", []):
		var visual: Dictionary = frame.pose
		var pose := Rig.sample(canvas._rig(frame.source), visual.clip, visual.get("clip_offset", frame.offset), visual.facing)
		for part: Dictionary in pose.parts:
			if part.id == "cloak":
				result[frame.id] = Rig.topology_positions(part, CAPE_DIMENSIONS)
	return result


func _same_mesh(a: Dictionary, b: Dictionary) -> bool:
	return a.has("near") and a.has("far") and b.has("near") and b.has("far") \
		and _same_vertices(a.near, b.near) and _same_vertices(a.far, b.far)

func _same_vertices(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if a.size() != b.size() or a.is_empty():
		return false
	for i in a.size():
		if not a[i].is_equal_approx(b[i]):
			return false
	return true

func _crop(image: Image, canvas: Control, area: Rect2) -> PackedByteArray:
	var start := Vector2i(_stage_at(canvas, area.position))
	var end := Vector2i(_stage_at(canvas, area.end))
	return image.get_region(Rect2i(start, end - start)).get_data()


# 三角形の中にある画素の中心を、メッシュを変形した後の舞台へ投影する。
func _cloth_swatches(canvas: Control, screen: Image) -> PackedColorArray:
	var result := PackedColorArray()
	for frame: Dictionary in canvas._pose.get("portraits", []):
		var p: Dictionary = frame.pose
		var pose := Rig.sample(canvas._rig(frame.source), p.clip, p.get("clip_offset", frame.offset), p.facing)
		for part: Dictionary in pose.parts:
			if part.id != "cloak":
				continue
			var points := Rig.topology_positions(part, CAPE_DIMENSIONS)
			for swatch: Vector2 in SWATCHES:
				var pos := _mesh_screen_point(part, points, (swatch + Vector2(0.5, 0.5)) / CAPE_DIMENSIONS)
				if pos.is_finite():
					var ink := _at(screen, _stage_at(canvas, Vector2(p.x, p.y) + pos * float(p.scale)))
					result.append(ink)
	return result


func _mesh_screen_point(part: Dictionary, positions: PackedVector2Array, uv: Vector2) -> Vector2:
	var indices: PackedInt32Array = part.topology_indices
	var uvs: PackedVector2Array = part.topology_uvs
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var ab := uvs[b] - uvs[a]
		var ac := uvs[c] - uvs[a]
		var WIND_AT := uv - uvs[a]
		var det := ab.cross(ac)
		var s := WIND_AT.cross(ac) / det
		var t := ab.cross(WIND_AT) / det
		if s >= 0.0 and t >= 0.0 and s + t <= 1.0:
			return positions[a] + s * (positions[b] - positions[a]) + t * (positions[c] - positions[a])
	return Vector2.INF


func _receive_cape(folder: String, source: String) -> void:
	var doc := Editor.Document.new()
	var outgoing := folder.path_join("outgoing")
	var moved := folder.path_join("received")
	if not _check(doc.open(source.path_join(SCENARIO)) == OK and doc.export_portable(outgoing) == OK,
			"画像と向きの違うリグを作品に同梱：" + doc.problem):
		return
	if not _check(DirAccess.rename_absolute(outgoing, moved) == OK
			and DirAccess.rename_absolute(source, folder.path_join("offline")) == OK
			and doc.open(moved.path_join(SCENARIO)) == OK, "作者の素材を外して移設先の作品を開く"):
		return
	var player := Player.new()
	player.project = doc.data
	root.add_child(player)
	if not _check(player.begin(doc.data.events[0], {}), "移設先で実際の戦略イベントを再生する"):
		player.queue_free()
		return
	player.set_process(false)
	for WIND_AT: float in [WIND_AT, NEXT_AT]:
		player._canvas.seek(WIND_AT)
		_check(_same_mesh(_expected[WIND_AT].mesh, _mesh_stamp(player._canvas)), "移設先でも両向きの全頂点が一致")
		if _headed():
			var swatches := _cloth_swatches(player._canvas, await _pixels())
			_check(swatches == _expected[WIND_AT].pixels, "移設先でも両向きの布の色が一致")
	player.queue_free()
	await process_frame
