# 帯内の効果は並び順を持つ。独立した効果帯と設定定義を共用し、描画処理には渡さない。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const KEY := "attached_effects"
const LayerEffects := preload("cutscene_layer_effects.gd")


# 読込可能な効果と、いま新規に使える効果は別。新規は実際に描く対象だけ許可する。
# 新しい描画経路の対象判定は、素材を問わず共通パスに一任する。
const COMMON_CREATION := ["色調補正", "縁取り", "ドロップシャドウ"]
const ADDABLE := ["フェード", "色調補正", "クリッピング", "反転", "点滅", "点滅して登場"]
const PAUSED_STYLE_CONTROLS := ["group_control", "camera_control", "time_control_object", "image_composite"]
const TextStyle := preload("cutscene_text_style.gd")


static func can_add(board: Control, track: Dictionary, title: String, saved := {}) -> bool:
	if (title not in ADDABLE and title not in COMMON_CREATION) or not board._can_edit_target(track):
		return false
	if not saved.is_empty():
		if saved.get("filter_name") != title or saved.get("kind") != Filters.EFFECT or not valid([saved]):
			return false
		var options: Dictionary = saved.filter_options
		if title == "反転" and (options.get("輝度反転") or options.get("色相反転") or options.get("透明度反転")):
			return false
		if title == "クリッピング" and options.get("中心の位置を変更"):
			return false
	var kind: String = track.get("kind", "")
	var shape: Dictionary = track.get("figure", {})
	var figure: bool = kind == board.Cuts.FRAME_CLIP and not shape.is_empty()
	var plain_figure: bool = figure and shape.get("type") != "背景"
	var ext := String(track.get("source", "")).get_extension().to_lower()
	var still_png := kind == "portrait" and ext == "png"
	var still_image: bool = kind in ["portrait", "background"] and is_instance_valid(board._canvas) \
		and ext in board._canvas.IMAGE_EXTENSIONS
	var flags: Dictionary = board.Cuts.heading_flags(track)
	if flags.upper or flags.light or track.get("run_during_wait", false) or track.get("blend", "normal") != "normal" \
			or track.has("video") or track.has("frame_source") or track.has("mask") or track.has("clip_base") \
			or track.has("trail") or track.has("frame"):
		return false
	if (figure or (still_png and title in ["クリッピング", "反転"])) and _has_figure_outline(track):
		return false
	var effects: Array = track.get(KEY, [])
	if still_png and title in COMMON_CREATION:
		return not _has_figure_outline(track) and _ordinary_scene(board, title) \
			and _ordinary_png_stack(track, effects, title, _creation_item(title, saved))
	if not effects.is_empty():
		if title not in ["色調補正", "クリッピング"] and not (title == "フェード" and plain_figure):
			return false
		if not valid(effects) or effects.any(func(effect: Dictionary) -> bool: return effect.enabled):
			return false
	if title in COMMON_CREATION and _ordinary_scene(board, title):
		var prepared := _creation_item(title, saved)
		if LayerEffects.creation_capability(track, title, prepared).get("available", false):
			return true
	match title:
		"色調補正":
			return plain_figure
		"フェード":
			return (figure or still_image or _plain_text(board, track)) \
				and _ordinary_scene(board, title)
		"クリッピング", "反転":
			return (plain_figure or still_png) and _ordinary_scene(board, title)
		"点滅":
			return (figure or still_png) and _ordinary_scene(board, title)
		"点滅して登場":
			return (plain_figure or still_png) and not track.has("key_start") and not track.has("split_group") \
				and _ordinary_scene(board, title)
	return false



# Attached list order is also the draw order. Admission never rewrites old
# settings and counts active editing rows (even if their current value is neutral).
static func _ordinary_png_stack(track: Dictionary, effects: Array, title: String, prepared: Dictionary) -> bool:
	if not LayerEffects.creation_capability(track, title, prepared).get("available", false) or not valid(effects):
		return false
	var active: int = int(prepared.get("enabled", false))
	for row: Dictionary in effects:
		if not row.enabled:
			continue
		active += 1
		if active > LayerEffects.MAX_OPS \
				or not LayerEffects.creation_capability(track, row.filter_name, row).get("available", false):
			return false
	return active <= LayerEffects.MAX_OPS


# 通常の初期値、効果だけの別名・貼付、実追加が同じレコードを見る。
static func _creation_item(title: String, saved: Dictionary) -> Dictionary:
	if not saved.is_empty():
		return saved.duplicate(true)
	var item := {"kind": Filters.kind_for(title, true), "enabled": true}
	preload("cutscene_effect_context.gd").initialize(item, title, valid)
	return item


static func _plain_text(board: Control, track: Dictionary) -> bool:
	if track.get("kind") != "text" or board.Cuts.Message.is_dialogue(track):
		return false
	var style: Dictionary = track.get("text_style", {})
	return not style.get("individual", false) and not style.get("auto_scroll", false) \
		and TextStyle.decoration_index(track) == 0


static func _has_figure_outline(track: Dictionary) -> bool:
	var props: Dictionary = track.get("properties", {})
	var keys: Dictionary = track.get("keys", {})
	var outline: Variant = props.get("figure_outline_color", "#00000000")
	var ink: Color = outline if outline is Color else Color(String(outline))
	return keys.has("figure_outline_size") or keys.has("figure_outline_color") \
		or (float(props.get("figure_outline_size", 0.0)) > 0.0 and ink.a > 0.0)


# 時刻に依存しない既存描画経路の制約だけを見る。新規追加で作品をサンプル/描画しない。
static func _ordinary_scene(board: Control, title: String) -> bool:
	var entering := title == "点滅して登場"
	var blinking := entering or title == "点滅"
	for row: Dictionary in board.shot.get("tracks", []):
		if row.kind in PAUSED_STYLE_CONTROLS:
			return false
		if blinking and (row.kind in ["composition", "choice"] or row.get("run_during_wait", false) \
				or board.Cuts.Message.is_dialogue(row)):
			return false
		if entering and row.kind in ["camera", "camera_shake"]:
			return false
	if blinking:
		for marker: Dictionary in board.shot.get("markers", []):
			if marker.get("kind") == "stop":
				return false
	return true


static func valid(items: Variant) -> bool:
	if not items is Array:
		return false
	for item: Variant in items:
		if not item is Dictionary or not item.get("enabled") is bool or not item.get("properties") is Dictionary:
			return false
		if item.get("kind") not in Filters.EFFECT_KINDS or not Filters.valid(item):
			return false
		var defaults := Filters.defaults(item.filter_name)
		if defaults.size() != item.properties.size():
			return false
		for key: String in defaults:
			var value: Variant = item.properties.get(key)
			var spec: Array = Filters.Fields.NUMBERS[key]
			if not (value is float or value is int) or not is_finite(value) or value < spec[1] or value > spec[2]:
				return false
			if spec[3] == 1.0 and value != roundf(value):
				return false
	return true


# 右クリック対象が未選択のことがある。開いた後に作品や対象が替わったメニューは無効。
static func append(board: Control, track: Dictionary, title: String, anchor: Variant = null, saved := {}) -> void:
	var index: int = board.shot.get("tracks", []).find_custom(func(t): return is_same(t, track))
	var kind := Filters.kind_for(title, true)
	if index < 0 or kind.is_empty():
		return
	# メニューを開いた後に初期値が変わっても、通過した当の行だけを追加する。
	var shared := title in COMMON_CREATION
	var prepared: Dictionary = _creation_item(title, saved) if shared else {}
	if not can_add(board, track, title, prepared if shared else saved):
		return
	# ＋とEは末尾、効果見出しからはその直前。削除済みの見出しには追加しない。
	var at: int = track.get(KEY, []).size()
	if anchor != null:
		at = index_of(board, anchor)
		if at < 0 or not is_same(board._current(), track):
			return
	var before: Dictionary = board._edit_view()
	var item: Dictionary = prepared if shared else _creation_item(title, saved)
	if not track.has(KEY):
		track[KEY] = []
	var items: Array = track[KEY]
	var folded: Dictionary = board._inspector.folded
	for i in range(items.size() - 1, at - 1, -1):
		if folded.get(group(i), false):
			folded[group(i + 1)] = true
		else:
			folded.erase(group(i + 1))
	items.insert(at, item)
	folded.erase("all")
	folded.erase(group(at))
	board.select_track(index)
	board._changed(title + "を追加", before)
	# 再構築した直後はスクロール上限がまだ前の高さのため、配置確定後に表示する。
	board.get_tree().process_frame.connect(_reveal.bind(board, item), CONNECT_ONE_SHOT | CONNECT_DEFERRED)


static func _reveal(board: Control, item: Dictionary) -> void:
	if not is_instance_valid(board) or not board.is_inside_tree():
		return
	var id := group(index_of(board, item))
	if board._inspector.groups.has(id):
		board._inspector.contents.ensure_control_visible(board._inspector.groups[id].button)


static func group(index: int) -> String:
	return "attached_%d" % index


static func index_of(board: Control, item: Dictionary) -> int:
	var track: Dictionary = board._current()
	if not board._can_edit_target(track):
		return -1
	return track.get(KEY, []).find_custom(func(entry): return is_same(entry, item))


static func change(value: Variant, board: Control, item: Dictionary, prop: String) -> void:
	if index_of(board, item) < 0:
		return
	var target: Dictionary = item if prop == "enabled" else item.properties
	if target[prop] == value:
		return
	var before: Dictionary = board._edit_view()
	target[prop] = value
	board._changed(item.filter_name + "を変更", before)


# 削除・移動後も、それぞれの見出しの折りたたみ状態を保つ。
static func place(board: Control, item: Dictionary, destination: int) -> void:
	var index := index_of(board, item)
	if index < 0 or destination == index:
		return
	var track: Dictionary = board._current()
	var items: Array = track[KEY]
	if destination < -1 or destination >= items.size():
		return
	var before: Dictionary = board._edit_view()
	var states: Array[bool] = []
	for i in items.size():
		states.append(board._inspector.folded.get(group(i), false))
		board._inspector.folded.erase(group(i))
	var closed := states[index]
	states.remove_at(index)
	items.remove_at(index)
	if destination >= 0:
		items.insert(destination, item)
		states.insert(destination, closed)
	if items.is_empty():
		track.erase(KEY)
	for i in states.size():
		if states[i]:
			board._inspector.folded[group(i)] = true
	board._rebuild()
	board._changed(item.filter_name + ("を削除" if destination < 0 else "を移動"), before)
