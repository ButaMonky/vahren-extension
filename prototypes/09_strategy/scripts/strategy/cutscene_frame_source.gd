# 標準描画の下に描画元の設定だけを並べる。直前オブジェクトは固有の設定なし。
extends RefCounted

const OPTIONS := {
	"keep_alpha": ["StoryFrameKeepAlpha", "アルファチャンネルを維持"],
	"clear_buffer": ["StoryFrameClearBuffer", "フレームバッファをクリア"],
}


static func build(board: Control, track: Dictionary) -> void:
	if track.frame_source.type != "frame_buffer":
		return
	for field: String in OPTIONS:
		var option := preload("cutscene_text_style.gd").TextOption.new()
		option.name = OPTIONS[field][0]
		option.text = OPTIONS[field][1]
		option.button_pressed = track.frame_source[field]
		option.disabled = track.get("locked", false)
		option.toggled.connect(_toggle.bind(board, track, field))
		board._fields.add_child(option)


static func _toggle(enabled: bool, board: Control, track: Dictionary, field: String) -> void:
	if not is_same(board._current(), track) or track.get("locked", false) or track.frame_source[field] == enabled:
		return
	var before: Dictionary = board._edit_view()
	track.frame_source[field] = enabled
	board._changed(OPTIONS[field][1] + "を変更", before)
