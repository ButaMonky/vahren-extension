# 四隅が動く PNG と普通の PNG を同じ順・同じ座標で描く。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
static var _uvs := PackedVector2Array(Rig.CORNER_UVS)
static var _triangles := PackedInt32Array([0, 1, 2, 0, 2, 3])


# 左上と右下を結ぶ二つの三角形で描く。隅が重なる途中でも同じ順で描ける。
static func draw_part(node: CanvasItem, part: Dictionary, texture: Texture2D,
		parent_transform: Transform2D = Transform2D.IDENTITY, tint: Color = Color.WHITE) -> void:
	if part.has("corner_transforms"):
		node.draw_set_transform_matrix(parent_transform)
		var corners := Rig.corner_positions(part, texture.get_size())
		var colors := PackedColorArray([tint, tint, tint, tint])
		RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(), _triangles, corners, colors,
			_uvs, PackedInt32Array(), PackedFloat32Array(), texture.get_rid())
	else:
		node.draw_set_transform_matrix(parent_transform * part.transform)
		node.draw_texture(texture, -Vector2(part.pivot), tint)
	node.draw_set_transform_matrix(Transform2D.IDENTITY)
