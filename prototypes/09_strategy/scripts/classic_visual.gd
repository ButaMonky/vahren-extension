# 連続した装飾弾のグラデーションを同じ材質・テクスチャの範囲でまとめる。
# 順番は変えず、別の描画命令を挟む前に flush する。
extends RefCounted

const Looks := preload("res://scripts/classic_shot_looks.gd")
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
