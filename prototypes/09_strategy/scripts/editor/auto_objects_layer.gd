# 真上・縮小・二画面用の物の絵。四角の並びは地図の描画係で共有し、
# パン・ズームではまとめて動かして、物ごとの描画命令を作り直さない。
extends MultiMeshInstance2D

var _fixed := Node2D.new()
var _ambient := preload("../terrain_ambient.gd").new()
var _view
var _top_cell := 0
var _fixed_key := []

# 兵の深度判定を使わない編集画面では、素材集の四角だけを切り出す。
func _init() -> void:
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; varying vec2 art_uv; void vertex(){art_uv=INSTANCE_CUSTOM.xy+UV*INSTANCE_CUSTOM.zw;} void fragment(){COLOR=texture(TEXTURE,art_uv);}"
	material = ShaderMaterial.new()
	material.shader = shader
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ambient.show_behind_parent = true
	add_child(_ambient)
	add_child(_fixed)
	_fixed.draw.connect(_draw_fixed)

# 同じ投影の表示面には同じメッシュを渡す。位置と拡大率は各カメラの座標系に合わせる。
func sync(view, top: bool, top_cell: int, revision: int, origin: Vector2, factor: float, flat := true) -> void:
	show()
	_view = view
	_top_cell = top_cell if top else 0
	texture = view._atlas
	if view.sim.map.show_auto_objects and view.sim.map.auto_object_count() > 0:
		multimesh = view.projected_scenery(top, top_cell, revision)
	else: multimesh = null
	position = origin
	scale = Vector2.ONE * factor
	var screen: Rect2 = get_parent().get_global_rect() if get_parent() is Control else get_viewport_rect()
	_ambient.sync(view,_top_cell,screen,flat)
	var key := [view, revision, top, view.sim.map.objects.size(), texture]
	if key != _fixed_key:
		_fixed_key = key
		_fixed.queue_redraw()


# 固定した木は通常の物として残し、自動の物を非表示にしても同じ足元に描く。
func _draw_fixed() -> void:
	if not is_instance_valid(_view): return
	var objects: Array = []
	for ob in _view.sim.map.objects:
		if ob["def"].get("scenery", false): objects.append(ob)
	objects.sort_custom(func(a, b): return a.x + a.y + a.dx + a.dy < b.x + b.y + b.dx + b.dy)
	for ob in objects:
		var anchor: Array = ob["def"].get("anchor", [0.5, 0.5])
		var p := Vector2(ob.x + ob.dx + anchor[0], ob.y + ob.dy + anchor[1])
		var point := p * _top_cell
		if _top_cell == 0:
			point = _view.renderer.proj(p.x, p.y, _view.renderer.ground_at(p.x, p.y) + float(ob.base))
		_view.draw_projected_object(_fixed, ob, point, 1.0, _top_cell)
