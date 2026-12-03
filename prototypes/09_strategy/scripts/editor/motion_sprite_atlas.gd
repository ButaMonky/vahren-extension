# 選んだ動きを既存のパーツ描画で撮り、素材ライブラリで読める透過シートにする。
# コマ全体で同じ範囲を使い、リグの原点を足元の支点として保存する。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const Art := preload("res://scripts/motion_rig_art.gd")
const Library := preload("res://scripts/library.gd")
const MAX_FRAMES := 128
const MAX_WIDTH := 16384
const MAX_PIXELS := 16_777_216


class FrameDrawing extends Node2D:
	var pose: Dictionary
	var textures: Dictionary
	var offset: Vector2

	# 背景・骨・編集ハンドルを描かずに、評価したパーツだけを描く。
	func _draw() -> void:
		var placement := Transform2D(0.0, offset)
		for part: Dictionary in pose.parts:
			Art.draw_part(self, part, textures[part.image], placement)


# 各コマの姿勢・長さ・共通範囲を用意する。下見と書き出しは同じ結果を使う。
static func prepare(data: Dictionary, path: String, clip: String, facing: String, fps: int,
		margin: int, expression := "", mouth := "") -> Dictionary:
	var animation: Dictionary = data.get("clips", {}).get(clip, {})
	var duration := float(animation.get("duration", 0.0))
	if duration <= 0.0 or not is_finite(duration) or fps < 1 or fps > 60 or margin < 1 or margin > 64:
		return {"error": "動き・秒間コマ数・余白を確認してください。"}
	if duration * fps > MAX_FRAMES + 0.000001:
		return {"error": "128コマ以内になるように秒間コマ数を下げてください。"}
	var count := maxi(1, ceili(duration * fps - 0.000001))
	var poses: Array[Dictionary] = []
	var times: Array[int] = []
	var textures := {}
	var minimum := Vector2.ZERO
	var maximum := Vector2.ZERO
	for frame in count:
		var time := float(frame) / fps
		var pose := Rig.sample(data, clip, time, facing, null, expression, mouth)
		pose.parts = pose.parts.filter(func(part: Dictionary) -> bool: return not String(part.image).is_empty())
		poses.append(pose)
		times.append(maxi(1, roundi(minf(duration, float(frame + 1) / fps) * 1000.0) - roundi(time * 1000.0)))
		for part: Dictionary in pose.parts:
			var source: String = part.image
			if not textures.has(source):
				textures[source] = Rig.read_image(path, source)
			var texture: Texture2D = textures[source]
			if texture == null:
				return {"error": "画像を読めません。 " + source}
			for point: Vector2 in Art.part_geometry(part, texture.get_size()).points:
				if not point.is_finite():
					return {"error": "パーツの位置や拡大率を確認してください。"}
				minimum = minimum.min(point)
				maximum = maximum.max(point)
	if textures.is_empty():
		return {"error": "書き出す画像パーツがありません。"}
	var padding := Vector2(margin, margin)
	var corner := minimum.floor() - padding
	var size := maximum.ceil() + padding - corner
	if size.x * count > MAX_WIDTH or size.y > MAX_WIDTH or size.x * size.y * count > MAX_PIXELS:
		return {"error": "シートが大きすぎます。秒間コマ数・余白・動きの範囲を小さくしてください。"}
	return {"poses": poses, "times": times, "textures": textures, "size": Vector2i(size),
		"foot": Vector2i(-corner), "fps": fps, "clip": clip, "loop": bool(animation.get("loop", false))}


# 一枚だけなら下見、全コマならシート用として、同じ透過ビューポートから読む。
static func render(host: Node, plan: Dictionary, first: int, count: int) -> Array[Image]:
	var surface := SubViewport.new()
	surface.size = plan["size"]
	surface.transparent_bg = true
	surface.world_2d = World2D.new()
	surface.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(surface)
	var drawing := FrameDrawing.new()
	drawing.textures = plan.textures
	drawing.offset = Vector2(plan.foot)
	surface.add_child(drawing)
	var frames: Array[Image] = []
	for index in range(first, first + count):
		drawing.pose = plan.poses[index]
		drawing.queue_redraw()
		surface.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var frame := surface.get_texture().get_image()
		if frame == null or frame.is_empty():
			surface.queue_free()
			return []
		frame.convert(Image.FORMAT_RGBA8)
		_straight_alpha(frame)
		frames.append(frame)
	surface.queue_free()
	return frames


# 透明面へ合成した色はアルファが掛かっているため、PNG と下見に渡す前に戻す。
static func _straight_alpha(image: Image) -> void:
	var samples := image.get_data()
	var changed := false
	for alpha_index in range(3, samples.size(), 4):
		var alpha := int(samples[alpha_index])
		if alpha == 0 or alpha == 255:
			continue
		changed = true
		for channel in range(alpha_index - 3, alpha_index):
			samples[channel] = mini(255, roundi(float(samples[channel]) * 255.0 / alpha))
	if changed:
		image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, samples)


# 保存済みのフォルダーやコマ送りの名前と重ならないかを描画前に確かめる。
static func destination_error(parent: String, id: String) -> String:
	if id.is_empty() or id in [".", ".."] or id != id.validate_filename() or id.ends_with(".") or id.ends_with(" "):
		return "書き出し名に使える文字を入力してください。"
	if not DirAccess.dir_exists_absolute(parent):
		return "書き出し先の親フォルダーを開けません。"
	if DirAccess.dir_exists_absolute(parent.path_join(id)) or FileAccess.file_exists(parent.path_join(id)):
		return "同じ名前の書き出し先があります。別の名前を入力してください。"
	for world: String in Library.worlds(parent):
		if Library.load_world(world, parent).get("anims", {}).has(id):
			return "素材ライブラリに同じ名前のアニメーションがあります。"
	return ""


# 新しいフォルダーだけに PNG と既存ライブラリ形式の目録を保存する。
static func save_library(parent: String, id: String, plan: Dictionary, frames: Array[Image]) -> String:
	var problem := destination_error(parent, id)
	if not problem.is_empty():
		return problem
	if frames.is_empty() or frames.size() != plan.times.size():
		return "すべてのコマを描けませんでした。"
	var sheet := Library.join_frames(frames)
	if sheet == null:
		return "コマをシートにまとめられませんでした。"
	var folder := ProjectSettings.globalize_path(parent.path_join(id))
	if DirAccess.make_dir_absolute(folder) != OK:
		return "書き出し先を作れません。同じ名前があれば、別の名前を入力してください。"
	var image_name := id + ".png"
	var image_path := folder.path_join(image_name)
	var manifest := folder.path_join("library.json")
	var error := sheet.save_png(image_path)
	if error == OK:
		error = _write_manifest(manifest, id, image_name, plan)
	if error != OK:
		DirAccess.remove_absolute(image_path)
		DirAccess.remove_absolute(manifest)
		DirAccess.remove_absolute(folder)
		return "書き出せませんでした。 " + error_string(error)
	return ""


# コマの矩形と足元・表示時間を、既存のコマ送りが読む項目とともに保存する。
static func _write_manifest(path: String, id: String, image_name: String, plan: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var size: Vector2i = plan["size"]
	var boxes: Array[Array] = []
	for i in plan.times.size():
		boxes.append([size.x * i, 0, size.x, size.y])
	var data := {"format": "vahren-library", "version": 1, "world": id, "objects": {}, "sounds": {},
		"anims": {id: {"name": id, "image": image_name, "frames": boxes.size(), "fps": plan.fps,
		"foot": [plan.foot.x, plan.foot.y], "durations_ms": plan.times, "frame_rects": boxes,
		"loop": plan.loop, "tags": {plan.clip: [0, boxes.size() - 1]}}}}
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.flush()
	var error := file.get_error()
	file.close()
	return error
