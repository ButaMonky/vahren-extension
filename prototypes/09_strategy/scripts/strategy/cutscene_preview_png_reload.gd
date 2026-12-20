# 作者が停止中に同じ外部PNGを読み直す。作品データの変更や再生のし直しは行わない。
extends RefCounted

const Preview := preload("cutscene_preview_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const SOURCE_BASE := "res://data/strategy/scenario.json"
const PNG_HEADER := [137, 80, 78, 71, 13, 10, 26, 10]
const DIRECT_ONLY := "停止中の下見で、合成していない1枚の立ち絵が見える位置に合わせてください。"


static func external_png(source: String) -> bool:
	return source.is_absolute_path() and not source.contains("://") \
		and not ProjectSettings.localize_path(source).contains("://") and source.get_extension().to_lower() == "png"


static func _file_identity(reference: String) -> String:
	var path := ProjectSettings.globalize_path(Rig.image_path(SOURCE_BASE, reference)).simplify_path()
	return path.to_lower() if OS.get_name() == "Windows" else path


static func _uses_file(value: Variant, identity: String) -> bool:
	if value is String:
		return value.get_extension().to_lower() == "png" and _file_identity(value) == identity
	if value is Array:
		return value.any(func(item: Variant) -> bool: return _uses_file(item, identity))
	if value is Dictionary:
		return value.values().any(func(item: Variant) -> bool: return _uses_file(item, identity))
	return false


static func refresh(canvas: Control, track: Dictionary) -> String:
	var preview := canvas as Preview
	var source := String(track.get("source", ""))
	var id := String(track.get("id", ""))
	if preview == null or not preview.is_visible_in_tree() or track.get("kind") != "portrait" \
			or track.get("locked", false) or not external_png(source) or id.is_empty():
		return DIRECT_ONLY
	if preview._glow_scene != null or not preview._frame_buffer_draw_pose.is_empty() \
			or not track.get("attached_effects", []).is_empty():
		return DIRECT_ONLY
	var identity := _file_identity(source)
	for other: Dictionary in preview.shot.get("tracks", []):
		var kind := String(other.get("kind", ""))
		if kind not in ["portrait", "background", "camera", "audio", "text", "message_window"]:
			return DIRECT_ONLY
		if kind == "portrait" and String(other.get("source", "")).get_extension().to_lower() == "json":
			return DIRECT_ONLY
		if other.get("id") != id and _uses_file(other, identity):
			return "このPNGは別の帯にも使われています。読み直していません。"
	var frames: Array = preview._pose.get("portraits", [])
	var current := {}
	for frame: Dictionary in frames:
		if frame.get("id") == id and frame.get("source") == source and not frame.has("trail_key"):
			current = frame
			break
	if current.is_empty() or not current.get("mask", {}).is_empty() or preview._needs_portrait_surface(current) \
			or preview._upper_member(current) or not preview._textures.has(source):
		return DIRECT_ONLY
	var redraw: CanvasItem = preview
	if preview._uses_portrait_outputs:
		var entry: Dictionary = preview._portrait_outputs.get(id, {})
		if entry.is_empty() or entry.get("surface") != null or entry.get("frame", {}).get("source") != source:
			return DIRECT_ONLY
		redraw = entry.get("painter") as CanvasItem
		if not is_instance_valid(redraw) or not redraw.is_visible_in_tree():
			return DIRECT_ONLY
	elif not preview._draw_depth.is_empty():
		return DIRECT_ONLY
	# 同じファイルを一度だけ読み、成功するまでは表示中のテクスチャを置き換えない。
	var bytes := FileAccess.get_file_as_bytes(source)
	var image := Image.new()
	if bytes.slice(0, 8) != PackedByteArray(PNG_HEADER) or image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return "「%s」はPNGとして開けません。表示中の絵を保持しました。" % source.get_file()
	var texture := ImageTexture.create_from_image(image)
	if texture == null:
		return "「%s」はPNGとして開けません。表示中の絵を保持しました。" % source.get_file()
	preview._textures[source] = texture
	redraw.queue_redraw()
	return ""
