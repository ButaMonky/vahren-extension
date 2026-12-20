# カスタムオブジェクトを1つずつ、既定の値と数値・選択肢を1つずつ変えた値で描き、絵が変わるかを調べる。
# 動かしても絵が変わらない項目を一覧にする（効いていない所の洗い出し用）。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Custom := preload("res://scripts/strategy/cutscene_custom_objects.gd")
const Fields := preload("res://scripts/strategy/cutscene_custom_fields.gd")

const TIMES := [0.15, 0.5, 1.2, 1.9]

var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	canvas = (PreviewCanvas if OS.get_environment("SWEEP_CANVAS") == "preview" else Canvas).new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var only: String = OS.get_environment("SWEEP_ONLY")
	var count := 0
	for type: String in Fields.NAMES:
		if not only.is_empty() and not type in only.split(","):
			continue
		var base := await _render(_track(type, {}, {}))
		var notes := []
		var blank := await _render({})
		if _same(base, blank):
			notes.append("既定で何も出ない")
		for key: String in Fields.NUMBERS:
			if not key.begins_with(type + "_"):
				continue
			var row: Array = Fields.NUMBERS[key]
			var low: float = maxf(row[1], -100000.0)
			var high: float = minf(row[2], 100000.0)
			var start: float = row[4]
			var span := minf(high - low, 400.0)
			var moved := start + span * 0.3 + 7.0 if start + span * 0.3 + 7.0 <= high else start - span * 0.3 - 7.0
			moved = clampf(moved, low, high)
			if row[3] is int or float(row[3]) >= 1.0:
				moved = roundf(moved)
			if moved == start:
				continue
			if _same(await _render(_track(type, {key: moved}, {})), base):
				notes.append("%s(%s→%s)" % [row[0], start, moved])
		var options: Dictionary = Fields.OPTIONS.get(type, {})
		for key: String in options:
			var now: Variant = options[key]
			var tries := []
			if now is bool:
				tries = [not now]
			else:
				for value: Variant in Fields.CHOICES.get(type + "/" + key, []):
					if value != now:
						tries.append(value)
			for value: Variant in tries:
				if _same(await _render(_track(type, {}, {key: value})), base):
					notes.append("%s=%s" % [key, value])
		if not notes.is_empty():
			count += 1
			print("△ %s: %s" % [Fields.NAMES[type], ", ".join(notes)])
	print("--- 変化しない所 %d 件 ---" % count)
	quit(0)


func _track(type: String, properties: Dictionary, options: Dictionary) -> Dictionary:
	var track := {"id": type, "kind": Cuts.FRAME_CLIP, "layer": 1, "start": 0.0, "end": 2.0, "frame_source": {"type": type}}
	Custom.initialize(track)
	track.properties.merge(properties, true)
	track.frame_source.options.merge(options, true)
	return track


func _render(track: Dictionary) -> Array:
	var shot := {"duration": 2.0, "tracks": [track] if not track.is_empty() else []}
	canvas.present(shot)
	var images := []
	for time: float in TIMES:
		canvas.seek(time)
		for i in 3:
			await process_frame
			await RenderingServer.frame_post_draw
		images.append(root.get_texture().get_image())
	return images


func _same(a: Array, b: Array) -> bool:
	for i in a.size():
		var da: PackedByteArray = a[i].get_data()
		var db: PackedByteArray = b[i].get_data()
		if da.size() != db.size():
			return false
		var differ := 0
		for j in range(0, da.size(), 4 * 7):
			if absi(int(da[j]) - int(db[j])) + absi(int(da[j + 1]) - int(db[j + 1])) + absi(int(da[j + 2]) - int(db[j + 2])) > 6:
				differ += 1
				if differ > 3:
					return false
	return true
