# 地形の上の泡などを、画面にかかる区画ごとにまとめる。
# 地図や戦闘の乱数を変更せず、同じマスはどの表示でも同じコマを再生する。
extends Node2D

const Clip := preload("map_anim_clip.gd")
const Film := preload("res://shaders/terrain_ambient.gdshader")
const Variation := preload("terrain_variants.gd")
const BLOCK := 16

# 各表示面が共用する、地形の種類と区画内の演出マスの索引。
class Cells:
	var map
	var types := {}
	var blocks := {}
	var present := false
	var serial := 0

	# 地形の定義だけで対象を調べ、連番画像は画面に登場したときに読む。
	func setup(source) -> void:
		map = source
		types.clear()
		blocks.clear()
		present = false
		serial += 1
		for id in map.terrain_defs:
			var clip: String = map.terrain_defs[id].get("ambient_anim","")
			if clip.is_empty(): continue
			types[id] = clip
			if not present: present = map.terrain.has(id) or map.cover.values().has(id)

	# 表面を変更した場所と、斜面の角を共用する隣接区画の絵を更新する。
	func changed(cells: Array) -> void:
		if cells.is_empty() or types.is_empty(): return
		if not present:
			for cell: Vector2i in cells:
				if map.in_bounds(cell) and types.has(map.effective_terrain_at(cell)):
					present = true
					break
			if not present: return
		var box := Rect2i(cells[0],Vector2i.ONE)
		for cell: Vector2i in cells: box=box.expand(cell)
		invalidate(box.grow(1))

	# 高さだけの矩形変更は、全マスを展開せずに通知する。
	func invalidate(rect: Rect2i) -> void:
		if not present or blocks.is_empty() or not rect.has_area(): return
		for key: Vector2i in blocks.keys():
			if rect.intersects(Rect2i(key*16,Vector2i(16,16))): blocks.erase(key)
		serial += 1

	# 画面が初めてその区画を必要としたときだけ、覆い込みの地表を調べる。
	func contents(key: Vector2i) -> Dictionary:
		if blocks.has(key): return blocks[key]
		var result := {}
		var start := key*16
		var end := (start+Vector2i(16,16)).min(Vector2i(map.width,map.height))
		for y in range(start.y,end.y):
			for x in range(start.x,end.x):
				var cell := Vector2i(x,y)
				var id: String = types.get(map.effective_terrain_at(cell),"")
				if id.is_empty() or map.is_void(cell): continue
				if not result.has(id): result[id]=[]
				result[id].append(cell)
		blocks[key] = result
		return result

var _stamp: Array = []
var _surface_key: Array = []
var _groups := {}
var _materials := {}
var _depth_origin := Vector2.ZERO


func set_depth_origin(origin: Vector2) -> void:
	_depth_origin = origin
	for mat: ShaderMaterial in _materials.values():
		mat.set_shader_parameter("depth_origin", origin)

# カメラが映す四隅を、可能な高さの幅を含めて区画番号に戻す。
func _visible_blocks(view, top_cell: int, screen: Rect2) -> Rect2i:
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var world := (inverse * screen).grow(32)
	var first := Vector2.INF
	var last := -Vector2.INF
	for corner: Vector2 in [world.position,Vector2(world.end.x,world.position.y),world.end,Vector2(world.position.x,world.end.y)]:
		var base := corner / float(top_cell) if top_cell else Vector2(
			corner.y/view.ts.tile_h + corner.x/view.ts.tile_w,
			corner.y/view.ts.tile_h - corner.x/view.ts.tile_w)
		var rise: float = 0.0 if top_cell else 255.0*view.step/view.ts.tile_h
		first = first.min(base)
		last = last.max(base+Vector2.ONE*rise)
	var size := Vector2i(view.sim.map.width,view.sim.map.height)
	var cells := Rect2i(Vector2i(first.floor()),Vector2i(last.ceil()-first.floor())+Vector2i.ONE).intersection(Rect2i(Vector2i.ZERO,size))
	if not cells.has_area(): return Rect2i()
	var a := cells.position/BLOCK
	return Rect2i(a,(cells.end-Vector2i.ONE)/BLOCK-a+Vector2i.ONE)

# 絵が一画素より小さな縮尺では演出を省く。パンは区画を越えたときだけ一覧に反映する。
func sync(view, top_cell: int, screen: Rect2, flat: bool, depth: Texture2D = null) -> void:
	var index = view.ambient_cells
	visible = index.present and get_global_transform_with_canvas().get_scale().x*float(top_cell if top_cell else view.ts.tile_w) >= 1.0
	if not visible: return
	var area := _visible_blocks(view,top_cell,screen)
	var surface_key := [view.sim.map,top_cell,flat,depth]
	var stamp := [surface_key,area,index.serial]
	if _stamp == stamp: return
	_stamp = stamp
	if surface_key != _surface_key:
		_surface_key = surface_key
		_materials.clear()
		for entry: Dictionary in _groups.values(): _release(entry)
		_groups.clear()
	for key: Vector2i in _groups.keys():
		if not area.has_point(key) or not index.blocks.has(key) or not is_same(_groups[key].data,index.blocks[key]):
			_release(_groups[key])
			_groups.erase(key)
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var key := Vector2i(x,y)
			if _groups.has(key): continue
			var data: Dictionary = index.contents(key)
			var nodes := []
			for id: String in data:
				var clip := Clip.get_clip(id)
				if not clip.is_empty():
					nodes.append(_batch(view,top_cell,flat,id,clip,data[id],depth))
			_groups[key] = {"data":data,"nodes":nodes}

# 表示範囲外の描画命令を取り除く。地形の索引と共有画像は使い回す。
func _release(entry: Dictionary) -> void:
	for child in entry.nodes:
		child.hide()
		child.queue_free()

# 広い沼では各マスの休み時間を長くし、数か所だけで泡が弾ける。
# ひとマスの水たまりは短い周期で再生し、長い待ち時間で見失うのを避ける。
func _cycle(index: Cells, id: String, cell: Vector2i, count: int, noise: float) -> int:
	var adjacent := 0
	for direction: Vector2i in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
		var neighbor := cell+direction
		if index.map.in_bounds(neighbor) and not index.map.is_void(neighbor) and index.types.get(index.map.effective_terrain_at(neighbor),"")==id:
			adjacent+=1
	return roundi(count*(3.0+adjacent*adjacent+noise*2.0))

# 同じ素材のマスを区画内でひとまとめにし、コマ送りはシェーダーに任せる。
func _batch(view, top_cell: int, flat: bool, id: String, clip: Dictionary, cells: Array, depth: Texture2D) -> MultiMeshInstance2D:
	var frame: AtlasTexture = clip.frames[0]
	var count: int = clip.frames.size()
	if not _materials.has(id):
		var mat := ShaderMaterial.new()
		mat.shader = Film
		mat.set_shader_parameter("frames",float(count))
		mat.set_shader_parameter("fps",clip.fps)
		mat.set_shader_parameter("use_depth",depth!=null)
		if depth:
			mat.set_shader_parameter("depth_tex",depth)
			mat.set_shader_parameter("depth_origin",_depth_origin)
		_materials[id]=mat
	var quad := QuadMesh.new()
	var factor := minf(1.0,float(top_cell)/maxf(frame.region.size.x,frame.region.size.y)) if top_cell else 1.0
	quad.size = frame.region.size*factor
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_2D
	mm.use_custom_data=true
	mm.mesh=quad
	mm.instance_count=cells.size()
	for i in cells.size():
		var cell: Vector2i=cells[i]
		var absolute: Vector2i = cell+view.sim.map.variant_origin
		var seed_value: int = view.sim.map.visual_seed
		var jitter := Vector2(Variation._unit(absolute,seed_value,101),Variation._unit(absolute,seed_value,307))
		var p := Vector2(cell)+Vector2(.28,.28)+jitter*.44
		var cycle := _cycle(view.ambient_cells,id,cell,count,Variation._unit(absolute,seed_value,503))
		var phase := Variation._unit(absolute,seed_value,701)
		var at:=p*top_cell
		if not top_cell:
			var h: float = view.sim.map.h_at(cell) if flat else view.renderer.ground_at(p.x,p.y)
			at=view.renderer.proj(p.x,p.y,h)
		at+=(frame.region.size*0.5-Vector2(clip.foot))*factor
		mm.set_instance_transform_2d(i,Transform2D(0.,at))
		mm.set_instance_custom_data(i,Color(phase,p.x+p.y+view.renderer.DEPTH_BIAS,float(cycle),1.))
	var batch := MultiMeshInstance2D.new()
	batch.multimesh=mm
	batch.texture=frame.atlas
	batch.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	batch.material=_materials[id]
	add_child(batch)
	return batch
