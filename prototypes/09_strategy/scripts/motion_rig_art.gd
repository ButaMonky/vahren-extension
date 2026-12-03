# 四隅や九点で動く PNG と普通の PNG を同じ順・同じ座標で描く。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
static var _quad_uvs := PackedVector2Array(Rig.CORNER_UVS)
static var _quad_indices := PackedInt32Array([0, 1, 2, 0, 2, 3])
static var _mesh_uvs := PackedVector2Array(Rig.MESH_UVS)
static var _mesh_indices := Rig.topology_indices(Rig.MESH_TRIANGLES)


# それぞれの四角を左上から右下へ切る。演出の枠で切るときも同じ三角形を使う。
static func part_geometry(part: Dictionary, texture_size: Vector2) -> Dictionary:
	if part.has("topology_transforms"):
		return {"points": Rig.topology_positions(part, texture_size), "uvs": part.topology_uvs, "indices": part.topology_indices}
	if part.has("mesh_transforms"):
		return {"points": Rig.mesh_positions(part, texture_size), "uvs": _mesh_uvs, "indices": _mesh_indices}
	return {"points": Rig.corner_positions(part, texture_size), "uvs": _quad_uvs, "indices": _quad_indices}


# 変形する絵だけを三角形で描き、普通の絵は従来の画像描画を使う。
static func draw_part(node: CanvasItem, part: Dictionary, texture: Texture2D,
		parent_transform: Transform2D = Transform2D.IDENTITY, tint: Color = Color.WHITE) -> void:
	if part.has("topology_transforms") or part.has("mesh_transforms") or part.has("corner_transforms"):
		node.draw_set_transform_matrix(parent_transform)
		var geometry := part_geometry(part, texture.get_size())
		var colors := PackedColorArray()
		colors.resize(geometry.points.size())
		colors.fill(tint)
		RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(), geometry.indices, geometry.points, colors,
			geometry.uvs, PackedInt32Array(), PackedFloat32Array(), texture.get_rid())
	else:
		node.draw_set_transform_matrix(parent_transform * part.transform)
		node.draw_texture(texture, -Vector2(part.pivot), tint)
	node.draw_set_transform_matrix(Transform2D.IDENTITY)
