# #1650: same-band explicit OFF, through the real Board; no GPU read-back.
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Menu := preload("res://scripts/strategy/cutscene_effect_menu.gd")
const Attached := preload("res://scripts/strategy/cutscene_attached_effects.gd")
const Clip := preload("res://scripts/strategy/cutscene_preview_rectangular_clip.gd")
const Cuts := Board.Cuts
const EDGES := ["filter_07_01", "filter_07_02", "filter_07_03", "filter_07_04"]
const SET := Vector4(17, 3, 9, 5)
const AT := 1.0
const CENTER_OPTION := "中心の位置を変更"
const NEIGHBOR := "rect_off_other_band"

var passed := 0
var failed := 0
var setup_failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok


func _need_setup(ok: bool, label: String) -> bool:
	if not _check(ok, "SETUP " + label):
		setup_failed = true
		return false
	return true


func _settle() -> void:
	await process_frame
	await process_frame


func _choose(menu: PopupMenu, title: String) -> bool:
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		if child is PopupMenu and _choose(child, title):
			return true
		if child == null and menu.get_item_text(i) == title and not menu.is_item_disabled(i):
			menu.index_pressed.emit(i)
			return true
	return false


func _add(b: Control, title: String) -> bool:
	var popup := Menu.build(b, b._current())
	var added := _choose(popup, title)
	popup.free()
	return added


func _figure(id: String, layer: int, rounded: bool, x: float) -> Dictionary:
	return {"id": id, "kind": Cuts.FRAME_CLIP, "layer": layer, "start": 0.0, "end": 2.0,
		"figure": {"type": "四角形", "rounded": rounded},
		"properties": {"x": x, "y": 480.0, "scale": 1.0, "figure_size": 112.0,
			"figure_line": 4000.0, "opacity": 0.5, "color": "#af458b80"}}


func _pose(b: Control, id: String) -> Dictionary:
	for item: Dictionary in b._canvas._pose.portraits:
		if item.id == id:
			return item.pose
	return {}


func _mark(b: Control, id: String) -> Vector4:
	return _pose(b, id).get(Clip.MARK, Vector4.ZERO)


func _stable_pose(b: Control, id: String) -> Dictionary:
	var p := _pose(b, id)
	if p.is_empty():
		return {}
	return {"x": p.get("x"), "y": p.get("y"), "scale": p.get("scale"),
		"opacity": p.get("opacity"), "color": p.get("color"), "angle": p.get("angle")}


func _clip_fields(b: Control) -> bool:
	for i: int in range(EDGES.size()):
		var name: String = "StoryPropertyValue_attached_0_" + EDGES[i]
		var spin := b._fields.find_child(name, true, false) as SpinBox
		if not _need_setup(spin != null, "四辺の既存欄: " + EDGES[i]):
			return false
		if not _need_setup(spin.min_value == 0.0 and spin.max_value == 4000.0 and spin.step == 1.0
				and spin.value == 0.0, "四辺の範囲・既定値: " + EDGES[i]):
			return false
		spin.value = SET[i]
		await _settle()
	return true


func _display_draft(b: Control, shot: Dictionary) -> void:
	b._canvas.present(shot)
	b._canvas.seek(AT)


func _stable(b: Control, id: String, original: Dictionary, neighbor: Dictionary) -> bool:
	return (not original.is_empty() and not neighbor.is_empty() and _stable_pose(b, id) == original
		and _stable_pose(b, NEIGHBOR) == neighbor and _mark(b, NEIGHBOR) == Vector4.ZERO
		and b.time == AT and b._canvas.seconds == AT and not b._playing and b._canvas._composition_count == 0)


func _fixture(b: Control, material: String) -> Dictionary:
	var shot := {"duration": 3.0, "layer_order": "free", "tracks": []}
	var id := "rect_off_focus"
	var source := ""
	var source_hash := ""
	if material == "PNG":
		# Future runner must set a fresh private user:// profile. The image is a synthetic asset.
		var image := Image.create_empty(40, 30, false, Image.FORMAT_RGBA8)
		image.fill(Color8(175, 69, 139, 128))
		image.fill_rect(Rect2i(18, 20, 3, 3), Color(0, 0, 0, 0))
		source = "user://rect-off-6d-fixture-%d.png" % OS.get_process_id()
		if not _need_setup(not FileAccess.file_exists(source) and image.save_png(source) == OK, "私有PNG"):
			return {}
		source_hash = FileAccess.get_sha256(source)
		b.edit_shot(shot)
		b._import_dropped_media(PackedStringArray([ProjectSettings.globalize_path(source)]))
		await _settle()
		var imported: Dictionary = b._current()
		if not _need_setup(imported.get("kind") == "portrait", "通常PNGの既存ドロップ"):
			return {}
		id = imported.id
		shot = b.shot.duplicate(true)
	else:
		shot.tracks.append(_figure(id, 1, material == "角丸", 640.0))
	var other := _figure(NEIGHBOR, 2, false, 1110.0)
	other.properties.opacity = 0.8
	shot.tracks.append(other)
	b.edit_shot(shot)
	var index := -1
	for i: int in range(b.shot.tracks.size()):
		if b.shot.tracks[i].id == id:
			index = i
			break
	if not _need_setup(index >= 0, material + ": 対象IDの選択"):
		return {}
	b.select_track(index)
	b.seek(AT)
	await _settle()
	return {"id": id, "index": index, "source": source, "source_hash": source_hash}


func _case(b: Control, material: String) -> void:
	var f: Dictionary = await _fixture(b, material)
	if f.is_empty():
		return
	var id: String = f.id
	var ix: int = f.index
	var original := _stable_pose(b, id)
	var neighbor := _stable_pose(b, NEIGHBOR)
	if not _need_setup(_stable(b, id, original, neighbor) and _mark(b, id) == Vector4.ZERO, material + ": 基準の2帯"):
		return
	if not _need_setup(_add(b, "クリッピング"), material + ": 既存メニューからクリッピング"):
		return
	await _settle()
	if not (await _clip_fields(b)):
		return
	if not _need_setup(_mark(b, id) == SET and _stable(b, id, original, neighbor), material + ": 既存クリッピング単独"):
		return
	if not _need_setup(_add(b, "反転"), material + ": 既存メニューから反転"):
		return
	await _settle()
	var attached: Array = b._current().get("attached_effects", [])
	if not _need_setup(attached.size() == 2 and Attached.valid(attached) and attached[0].enabled
			and attached[1].enabled and attached[1].filter_name == "反転", material + ": 正規の有効2件"):
		return
	_check(_mark(b, id) == Vector4.ZERO and _stable(b, id, original, neighbor), material + ": 両ONは既存経路")
	var active_history: int = b.get_edit_history().position
	var header: Node = b._fields.find_child("StoryEffectHeading_attached_1", true, false)
	var toggle := header.find_child("StoryHeadingVisible", true, false) as BaseButton if header != null else null
	if not _need_setup(toggle != null and not toggle.disabled, material + ": 実見出しの有効切替"):
		return
	toggle.pressed.emit()
	await _settle()
	attached = b._current().get("attached_effects", [])
	if not _need_setup(attached.size() == 2 and Attached.valid(attached) and attached[0].enabled
			and attached[1].enabled == false, material + ": OFFの値・他効果を残した"):
		return
	var off_shot: Dictionary = b.shot.duplicate(true)
	_check(b.get_edit_history().position == active_history + 1 and _stable(b, id, original, neighbor),
		material + ": 変更一手・他帯と元姿勢不変")
	_check(_mark(b, id) == SET, "RECT_OFF_MARK " + material)
	var kept: Vector4 = _mark(b, id)
	b.seek(AT)
	_check(b.shot == off_shot and _mark(b, id) == kept and b.get_edit_history().position == active_history + 1,
		material + ": 停止の再評価は作品・値・履歴を壊さない")
	var undo_ok: bool = b.undo_edit()
	await _settle()
	_check(undo_ok and b.shot.tracks[ix].attached_effects[1].enabled and _mark(b, id) == Vector4.ZERO
		and b.get_edit_history().position == active_history and _stable(b, id, original, neighbor),
		material + ": Undoは二件ONに戻る")
	var redo_ok: bool = b.redo_edit()
	await _settle()
	_check(redo_ok and b.shot == off_shot and b.get_edit_history().position == active_history + 1
		and _stable(b, id, original, neighbor), material + ": Redoは作品と履歴を復帰")
	var redo_edges := _mark(b, id)
	_check(redo_edges == SET, "RECT_OFF_REDO " + material)
	var reversed := off_shot.duplicate(true)
	reversed.tracks[ix].attached_effects.reverse()
	_display_draft(b, reversed)
	_check(_stable(b, id, original, neighbor) and reversed.tracks[ix].attached_effects[0].enabled == false,
		material + ": OFFを前へ置く対照も同じ姿勢")
	var reversed_edges := _mark(b, id)
	_check(reversed_edges == SET, "RECT_OFF_REVERSED " + material)
	print("RECT_OFF_STATES ", material, " off=", kept, " redo=", redo_edges, " reversed=", reversed_edges)
	var both_off := off_shot.duplicate(true)
	both_off.tracks[ix].attached_effects[0].enabled = false
	_display_draft(b, both_off)
	_check(_mark(b, id) == Vector4.ZERO and _stable(b, id, original, neighbor), material + ": 全OFF")
	var flip_only := off_shot.duplicate(true)
	flip_only.tracks[ix].attached_effects[0].enabled = false
	flip_only.tracks[ix].attached_effects[1].enabled = true
	_display_draft(b, flip_only)
	_check(not _pose(b, id).is_empty() and _mark(b, id) == Vector4.ZERO, material + ": 他効果のみ有効")
	var same_name: Array = off_shot.tracks[ix].attached_effects.duplicate(true)
	same_name[1] = same_name[0].duplicate(true)
	_check(Clip.enabled_edges(same_name) == Vector4.ZERO, material + ": 同種の有効2件は合成しない")
	var center_moved := off_shot.duplicate(true)
	center_moved.tracks[ix].attached_effects[0].filter_options[CENTER_OPTION] = true
	_display_draft(b, center_moved)
	_check(_mark(b, id) == Vector4.ZERO and _stable(b, id, original, neighbor), material + ": 中心変更ON")
	var zero_edges := off_shot.duplicate(true)
	for key: String in EDGES:
		zero_edges.tracks[ix].attached_effects[0].properties[key] = 0.0
	_display_draft(b, zero_edges)
	_check(_mark(b, id) == Vector4.ZERO and _stable(b, id, original, neighbor), material + ": 4辺0")
	var bad: Array = off_shot.tracks[ix].attached_effects.duplicate(true)
	bad[1].enabled = "false"
	_check(Clip.enabled_edges(bad) == Vector4.ZERO, material + ": 不正OFFを helper が拒否（保存しない）")
	if material == "非角丸":
		var background := off_shot.duplicate(true)
		background.tracks[ix].figure.type = "背景"
		_display_draft(b, background)
		_check(not _pose(b, id).is_empty() and _mark(b, id) == Vector4.ZERO, "全画面の背景型は対象外")
	_display_draft(b, off_shot)
	_check(b.shot == off_shot and b.get_edit_history().position == active_history + 1, material + ": 加工対照を作品に保存しない")
	if material == "PNG":
		_check(FileAccess.get_sha256(f.source) == f.source_hash and not f.source_hash.is_empty(), "PNG元ファイル不変")


func _run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(1366, 768)
	for material: String in ["PNG", "角丸", "非角丸"]:
		var b := Board.new()
		root.add_child(b)
		b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _case(b, material)
		b.free()
		await _settle()
		if setup_failed:
			print("RECT_OFF_FIXTURE_NOT_REACHED")
			quit(3)
			return
	print("矩形クリッピングの明示OFF 成功 %d 件、失敗 %d 件" % [passed, failed])
	quit(1 if failed > 0 else 0)
