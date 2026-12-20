# 標準描画の下に描画元の設定だけを並べる。直前オブジェクトは固有の設定なし。
extends RefCounted

const OPTIONS := {
	"keep_alpha": ["StoryFrameKeepAlpha", "アルファチャンネルを維持"],
	"clear_buffer": ["StoryFrameClearBuffer", "フレームバッファをクリア"],
}


# 色だけ変え、テキスト・チェックと共通チェックボックスの寸法はそのままにする。
static func _set_editable(option: BaseButton, editable: bool) -> void:
	option.disabled = not editable
	option.self_modulate = Color.WHITE if editable else Color("777777")


static func build(board: Control, track: Dictionary) -> void:
	if track.frame_source.type != "frame_buffer":
		return
	var editable: bool = board._can_edit_target(track)
	for field: String in OPTIONS:
		var option := preload("cutscene_text_style.gd").TextOption.new()
		option.name = OPTIONS[field][0]
		option.text = OPTIONS[field][1]
		option.button_pressed = track.frame_source[field]
		_set_editable(option, editable)
		option.toggled.connect(_toggle.bind(board, track, field, option))
		board._fields.add_child(option)


static func _toggle(enabled: bool, board: Control, track: Dictionary, field: String, option: BaseButton) -> void:
	if not is_same(board._current(), track):
		return
	if not board._can_edit_target(track):
		option.set_pressed_no_signal(track.frame_source[field])
		_set_editable(option, false)
		var rows := option.get_parent()
		if rows != null:
			for other_field: String in OPTIONS:
				if other_field == field:
					continue
				var other := rows.get_node_or_null(OPTIONS[other_field][0]) as BaseButton
				if other != null:
					_set_editable(other, false)
		return
	if track.frame_source[field] == enabled:
		return
	var before: Dictionary = board._edit_view()
	track.frame_source[field] = enabled
	board._changed(OPTIONS[field][1] + "を変更", before)
