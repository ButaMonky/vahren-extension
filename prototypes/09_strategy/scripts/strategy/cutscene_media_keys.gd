# プレビューのメディア操作。各時点を同量ずらし、動きと中間点は維持する。
extends RefCounted

const Ops := preload("cutscene_common_ops.gd")
const Cuts := preload("cutscene_sample.gd")
const ACTIONS := {
	KEY_KP_4: ["x", -1, "メディアを左に移動"],
	KEY_KP_6: ["x", 1, "メディアを右に移動"],
	KEY_KP_8: ["y", -1, "メディアを上に移動"],
	KEY_KP_2: ["y", 1, "メディアを下に移動"],
	KEY_KP_DIVIDE: ["rotation", -1, "メディアを左回転"],
	KEY_KP_MULTIPLY: ["rotation", 1, "メディアを右回転"],
	KEY_KP_SUBTRACT: ["scale", -1, "メディアを縮小"],
	KEY_KP_ADD: ["scale", 1, "メディアを拡大"],
}


static func apply(board: Control, event: InputEventKey) -> bool:
	if event.get_modifiers_mask() or not ACTIONS.has(event.keycode):
		return false
	var line: Control = board._timeline
	if not line._band_id.is_empty() or line.dragging or line.marker_drag >= 0 or line._order_drag \
			or line._key_range_start >= 0.0 or not board._object_guide._drag.is_empty():
		return true
	return run(board, ACTIONS[event.keycode])


# メニューの項目名から、キーと同じ操作を引く。無ければ空。
static func action_for(label: String) -> Array:
	for action: Array in ACTIONS.values():
		if action[2] == label:
			return action
	return []


# いまの物にこの操作ができるか（キーとメニューで同じ条件）。
static func available(board: Control, action: Array) -> bool:
	var track: Dictionary = board._current()
	if track.is_empty() or track.get("locked", false) or track.kind == "camera" or board._playing:
		return false
	if not board._group_view.is_empty() or board._layer_is_locked(board.Layers.layer_of(track)):
		return false
	return Cuts.settings_for(track).has(action[0])


# キー（テンキー）と上のメニュー「編集＞メディア操作」の共通の本体。
static func run(board: Control, action: Array) -> bool:
	if not available(board, action):
		return false
	var track: Dictionary = board._current()
	var prop: String = action[0]
	var schema := Cuts.settings_for(track)
	var amount := Ops.media_step(prop) * float(action[1])
	if prop == "scale":
		amount /= 100.0
	var keys: Array = track.get("keys", {}).get(prop, [])
	var values: Array = keys.map(func(key: Array): return key[1])
	if values.is_empty():
		values.append(board._base_value(track, prop, schema[prop]))
	# 端で一部の値だけを切り詰めると、動きの幅が変わってしまう。
	for value: float in values:
		var bounds: Array = board._property_row_range(track, prop, value)
		var low := maxf(0.0, bounds[0]) if prop == "scale" else float(bounds[0])
		amount = clampf(amount, low - value, float(bounds[1]) - value)
	if prop == "scale":
		# % から倍に直した微小な拡大量も積み重ねる。丸めで動かない点があれば全点を保つ。
		for value: float in values:
			if value + amount == value:
				return true
	elif is_zero_approx(amount):
		return true
	var before: Dictionary = board._edit_view()
	if keys.is_empty():
		track.get_or_add("properties", {})[prop] = float(values[0]) + amount
	else:
		for key: Array in keys:
			key[1] = float(key[1]) + amount
	board._changed(action[2], before)
	board._sync_property_rows()
	return true
