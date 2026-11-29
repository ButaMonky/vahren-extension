# 背景一枚の全面塗りつぶし。地形をまとめて書き、確定時に表示と履歴を一度ずつ更新する。
# 取り消しでは元の配列を復元する。元が単色なら地形名だけを記録する。
extends RefCounted

var before: Variant
var after := ""


# 空白、守り、上のレイヤーなどがあれば通常の一マスずつの筆に任せる。
func begin(ed, id: String) -> bool:
	if not ed.has_method("push_custom"): return false
	var m = ed.map
	var stack = ed.layer_stack
	if stack.layers.size() != 1 or stack.selected != 0 or stack.layers[0].lock_content or stack.layers[0].has("mask"): return false
	if ed.mask_enabled and ed.mask.has(1): return false
	if not m.void_cells.is_empty() and m.void_cells.has(1): return false
	if not m.cover.is_empty() or not m.side.is_empty(): return false
	if ed.selection_mask.active and ed.selection_mask.values.count(1.0) != m.terrain.size(): return false
	if not ed._stroke.is_empty() or not ed._changed.is_empty() or ed._stroke_objects_changed or ed._stroke_meta_changed: return false
	var old_id: String = m.terrain[0]
	var uniform: bool = m.terrain.count(old_id) == m.terrain.size()
	if uniform and old_id == id: return true
	if before == null: before = old_id if uniform else m.terrain.duplicate()
	after = id
	m.terrain.fill(id)
	return true


# 表示を確定し、同じ塗りつぶしを元に戻す・やり直す関数を記録する。
func finish(ed, label: String) -> bool:
	if before == null: return false
	_refresh(ed, after)
	ed.push_custom(label, _restore.bind(ed, before), _restore.bind(ed, after))
	before = null
	return true


# 画面やタブを切り替えた後も、その時点で開いている地図の配列に書き戻す。
func _restore(ed, ground: Variant) -> void:
	if ground is String: ed.map.terrain.fill(ground)
	else: ed.map.terrain.assign(ground)
	_refresh(ed, ground)
	ed.dirty = true
	ed._update_title()


# 実際の地形から木と表示色を更新する。非表示の詳細な斜面は次に表示されるときに作る。
func _refresh(ed, ground: Variant) -> void:
	var m = ed.map
	var rect := Rect2i(0, 0, m.width, m.height)
	ed.revision += 1
	m._edges.clear()
	m.refresh_auto_objects(rect)
	ed.display.invalidate_rect(rect)
	ed.precision.grid.invalidate(rect)
	if (ed.overview.visible or ed.split_view.enabled) and ed.overview.source == m:
		ed.overview.update_ground(ground)
	else:
		ed.overview.source = null
	if ed.view_mode == "iso" and not ed.split_view.enabled and not ed.overview.visible:
		ed._queue_height_rect(rect)
	else:
		ed._deferred_height_rect = rect
	ed.top_view.queue_redraw()
	ed._section.height_patch_changed(rect)
	ed.layer_stack.preview.emit()
