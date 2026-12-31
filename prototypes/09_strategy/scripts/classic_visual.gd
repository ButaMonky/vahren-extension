# 連続した装飾弾のグラデーションを同じ材質・テクスチャの範囲でまとめる。
# 順番は変えず、別の描画命令を挟む前に flush する。
extends RefCounted

const Looks := preload("res://scripts/classic_shot_looks.gd")
var image_server: Object
var _images := []
var _texture: Texture2D
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()


func flush(canvas: CanvasItem) -> void:
	if _points.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices, _points,
		_colors, _uvs, PackedInt32Array(), PackedFloat32Array(), _texture.get_rid())
	_points.clear()
	_colors.clear()
	_uvs.clear()
	_indices.clear()


func append(canvas: CanvasItem, tex: Texture2D, region: Rect2, center: Vector2, size: Vector2,
		rot: float, color: Color, look: Dictionary, mirror_x: bool) -> void:
	var scale := maxf(absf(size.x) / maxf(region.size.x, 1.0), absf(size.y) / maxf(region.size.y, 1.0))
	var frame := Looks.linear_frame_texture(tex, region, scale)
	if frame != null:
		tex = frame
		region = Rect2(Vector2.ZERO, region.size)
	var draw_tex := tex if frame != null else Looks.scaled_texture(tex, scale)
	if _texture != draw_tex or _points.size() >= 4096:
		flush(canvas)
	_texture = draw_tex
	var base := _points.size()
	var half := size * 0.5
	for corner: Vector2 in [Vector2(-half.x,-half.y), Vector2(half.x,-half.y), half, Vector2(-half.x,half.y)]:
		_points.append(center + corner.rotated(rot))
	_uvs.append_array(Looks.image_uvs(region, tex.get_size(), mirror_x))
	_colors.append_array(Looks.gradient_colors(color, look))
	for j: int in [3,0,1,1,2,3]:
		_indices.append(base + j)


# 通常画像。補間・コマの切り出し・透明度は Looks.draw_image に合わせる。
# RID とともに画像自体も送信まで保持する。
func image(canvas: CanvasItem, tex: Texture2D, region: Rect2, center: Vector2, size: Vector2,
		rot: float, color: Color, look: Dictionary, mirror_x: bool) -> void:
	var scale := maxf(absf(size.x) / maxf(region.size.x, 1.0), absf(size.y) / maxf(region.size.y, 1.0))
	var frame := Looks.linear_frame_texture(tex, region, scale)
	var drawn: Texture2D = frame if frame != null else Looks.scaled_texture(tex, scale)
	if frame != null:
		region = Rect2(Vector2.ZERO, region.size)
	if float(look.alpha_butt) >= 0.0:
		color.a = Looks._edge_alpha(roundi(color.a * 255.0), look.alpha_butt)
	_images.append_array([drawn.get_rid(), region, center, size, rot, color, mirror_x, drawn])
	if _images.size() >= 64 * 8:
		flush_images(canvas)


func flush_images(canvas: CanvasItem) -> void:
	if _images.is_empty():
		return
	if image_server.draw_image_run(canvas.get_canvas_item(), _images) < 0:
		for i in range(0, _images.size(), 8):
			var center: Vector2 = _images[i + 2]
			var size: Vector2 = _images[i + 3]
			var rid: RID = _images[i]
			if not rid.is_valid() or not center.is_finite() or not size.is_finite() or not is_finite(_images[i + 4]):
				continue
			var rotate: bool = _images[i + 4] != 0.0 or _images[i + 6]
			if rotate:
				canvas.draw_set_transform(center, _images[i + 4], Looks.image_scale(_images[i + 6]))
				center = Vector2.ZERO
			canvas.draw_texture_rect_region(_images[i + 7], Rect2(center - size * 0.5, size), _images[i + 1], _images[i + 5], false, false)
			if rotate:
				canvas.draw_set_transform(Vector2.ZERO)
	_images.clear()
