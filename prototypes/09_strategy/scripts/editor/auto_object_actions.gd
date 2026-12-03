# 自動配置の物を通常の配置と区別して編集する。固定した物は通常の移動・保存・履歴を使う。
extends RefCounted


# 表示の切り替えは地図の内容や履歴に影響しない。
static func show_objects(ed, visible: bool) -> void:
	ed.map.show_auto_objects = visible
	if ed.view.has_method("refresh_auto_objects"): ed.view.refresh_auto_objects()
	ed.view.queue_redraw()
	ed.top_view.queue_redraw()
	ed.split_view._refresh_panes()


# 占めるマスを選択に反映する。一マスの木以外の作者素材も含む。
static func select_all(ed) -> void:
	var mask := EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
	for i in ed.map.auto_object_indices():
		for cell in ed.map.object_cells(ed.map.auto_object_at(i)): mask.set_value(cell,1.0)
	mask.active = true
	ed.apply_selection(mask,"自動の物を選ぶ")


# 単体の固定と全固定はそれぞれ一回で元に戻せる。
static func fix(ed, cell: Vector2i, all := false) -> void:
	if ed.map == null or ed.map.auto_object_count() == 0: return
	if not all and (ed.map.auto_source_at(cell) < 0): return
	ed.begin_edit()
	ed.remember_auto_marks()
	if all: ed.map.fix_all_auto_objects()
	else: ed.map.fix_auto_object(ed.map.auto_source_at(cell))
	ed._stroke_objects_changed = true
	ed.end_edit("自動の物をすべて固定" if all else "自動の物を固定")
	ed.revision += 1
	show_objects(ed,ed.map.show_auto_objects)


# 選んだ自動配置だけを、元の姿と除外印を保って一度に手置きへ移す。
static func fix_selected(ed, sources: Array[int]) -> Array[int]:
	var placed: Array[int] = []
	if not ed.map.show_auto_objects: return placed
	var order := sources.duplicate()
	order.sort()
	var objects := {}
	for source: int in order:
		var ob: Dictionary = ed.map.auto_object_at(source)
		if not ob.is_empty() and not ed.map.hidden_in_editor(ob):
			objects[source] = ob
	if objects.is_empty(): return placed
	ed.begin_edit()
	ed.remember_auto_marks()
	var changed: Array[Vector2i] = []
	for source: int in objects:
		var ob: Dictionary = objects[source]
		ed.map.auto_exclusions[source] = true
		ob.erase("auto_cell")
		ob.erase("auto_terrain")
		placed.append(ed.map.objects.size())
		ed.map.objects.append(ob)
		changed.append_array(ed.map.object_cells(ob))
	ed._after_objects(changed)
	ed.end_edit("自動の物を手で置いた物にする")
	return placed

# 印を消した直後に、元の地形に合う物が生える。
static func clear_marks(ed) -> void:
	if ed.map == null or ed.map.auto_exclusions.is_empty(): return
	ed.begin_edit()
	ed.remember_auto_marks()
	ed.map.clear_auto_exclusions()
	ed._stroke_objects_changed = true
	ed.end_edit("置かない印を消す")
	ed.revision += 1
	show_objects(ed,ed.map.show_auto_objects)


# 移動先を確認してから、通常の物として確定する。
static func move(ed, start: Vector2i, dest: Vector2i) -> bool:
	if start == dest or not ed.map.in_bounds(start) or not ed.map.in_bounds(dest): return false
	var i: int = ed.map.auto_source_at(start)
	if i < 0: return false
	var ob: Dictionary = ed.map.auto_object_at(i)
	if ob.is_empty(): return false
	for cell in ed.map.object_cells(ob):
		if ed.selection_weight(cell) < .5: return false
	var origin := Vector2i(ob.x,ob.y)
	var offset := dest-start
	var moved := ob.duplicate()
	moved.x = origin.x+offset.x
	moved.y = origin.y+offset.y
	if not ed._can_place(ed._placement_index(ob.id,ob.h),origin+offset,ed.map.object_cells(moved)): return false
	ed.remember_auto_marks()
	ed.map.fix_auto_object(i)
	return ed.move_object(ed.map.objects.size()-1,dest-start)
