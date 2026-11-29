# 地形の各道具が共有する塗り先。覆いの可否と崖のある境目は下見・筆で同じ条件を使う。
extends RefCounted

var top := true
var side := false
var cover := false
const DIRECTIONS := [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const EDGE_CORNERS := [[1,2,0,3],[3,2,0,1],[0,3,1,2],[0,1,3,2]]

# 投影方法にかかわらず、崖を描くときの両端の高さを使う。地図の外は描画と同じ底面。
func face_corners(ed,cell: Vector2i) -> PackedFloat32Array:
	if not ed.map.in_bounds(cell): return PackedFloat32Array([-6,-6,-6,-6])
	if not ed._deferred_height_rect.has_area() or not ed._deferred_height_rect.grow(1).has_point(cell):
		return ed.view.renderer.corners_of(cell)
	var h: float = ed.map.h_at(cell)
	return PackedFloat32Array([h,h,h,h])

# 立方体の天井で選んでいる地形の種類。
func top_channel() -> String:
	return "cover" if cover else "terrain"

# 高い方のマスから見て、実際に段差になる東西南北を返す。
func face_edges(ed,cell: Vector2i) -> Array[Vector2i]:
	var faces: Array[Vector2i] = []
	var map = ed.map
	if not map.in_bounds(cell) or map.is_void(cell): return faces
	var upper := PackedFloat32Array()
	for n in DIRECTIONS.size():
		var dir: Vector2i = DIRECTIONS[n]
		var other := cell+dir
		if map.in_bounds(other) and not map.is_void(other) and not map.looks_steep(cell,other):
			# 自動の液体どうしは小さな高低差でも滝になる。明示した坂には描かない。
			var tiles = ed.tileset
			if map.borders.get_value(cell,other,map.width)!=0 or map.h_at(cell)<=map.h_at(other): continue
			if not (tiles.layer_liquid[tiles.layer_of(map.effective_terrain_at(cell))] and tiles.layer_liquid[tiles.layer_of(map.effective_terrain_at(other))]): continue
		if upper.is_empty(): upper=face_corners(ed,cell)
		var lower := face_corners(ed,other)
		var corners: Array = EDGE_CORNERS[n]
		if upper[corners[0]]-lower[corners[2]]>=0.25 or upper[corners[1]]-lower[corners[3]]>=0.25:
			faces.append(dir)
	return faces

# 下見で変える配列・辞書だけを複製し、取り消し用の元レイヤーを保つ。
func editable_layer(layer: Dictionary) -> Dictionary:
	var copy := layer.duplicate()
	if top: copy[top_channel()] = layer[top_channel()].duplicate()
	if side: copy.side = layer.side.duplicate()
	return copy

# 選んだレイヤーに一マス分を書き、実際に指定が変わったときだけ真を返す。
func write_layer(ed,layer: Dictionary,cell: Vector2i,id: String,erase := false,channel := "") -> bool:
	var i: int = ed.layer_stack.local_index(layer,cell)
	if i<0 or not ed.map.in_bounds(cell) or ed.map.is_void(cell): return false
	return _write(ed,layer,i,cell,id,erase,channel,layer.influence.is_empty())

# 背景だけの地図では、従来の一筆の履歴に直接書き込む。
func write_map(ed,cell: Vector2i,id: String,erase: bool,channel: String) -> bool:
	var materials := {"terrain":ed.map.terrain,"cover":ed.map.cover,"side":ed.map.side}
	return _write(ed,materials,ed.map.idx(cell),cell,id,erase,channel,true)

# 指定なしのチャンネルは両面を一度に扱う。スタンプは各面の写しを別々に指定する。
func _write(ed,materials: Dictionary,i: int,cell: Vector2i,id: String,erase: bool,channel: String,background: bool) -> bool:
	var changed := false
	var key := top_channel()
	var paint_face := side and (channel.is_empty() or channel=="side") and not face_edges(ed,cell).is_empty()
	if top and (channel.is_empty() or channel==key):
		if cover:
			if erase or ed.map.terrain_defs.get(id,{}).get("can_cover",false):
				changed = _set_optional(materials.cover,i,"" if erase else id)
		else:
			var ground := ("unset" if background else "") if erase else id
			if materials.terrain[i]!=ground:
				materials.terrain[i]=ground
				if ground!="": materials.has_terrain=true
				changed=true
	if paint_face:
		if _set_optional(materials.side,i,"" if erase else id): changed=true
	return changed

# 空文字は「なし」なので、保存する辞書からそのマスを取り除く。
static func _set_optional(values: Dictionary,i: int,id: String) -> bool:
	if values.get(i,"")==id: return false
	if id.is_empty(): values.erase(i)
	else: values[i]=id
	return true

# サンプルの対象を塗り先にそろえる。両面を選んだスポイトは天井を優先する。
func sample(ed,cell: Vector2i,merged: bool,channel := "",displayed := false) -> String:
	if not ed.map.in_bounds(cell) or ed.map.is_void(cell): return ""
	var key := channel if not channel.is_empty() else (top_channel() if top else "side")
	if displayed and key=="side" and face_edges(ed,cell).is_empty(): return ""
	if merged or ed.layer_stack.layers.size()<2:
		var i: int = ed.map.idx(cell)
		if key=="terrain": return ed.map.terrain[i]
		if displayed and key=="side": return ed.map.side_terrain_at(cell)
		return ed.map.get(key).get(i,"")
	var layer: Dictionary = ed.layer_stack.layers[ed.layer_stack.selected]
	var i: int = ed.layer_stack.local_index(layer,cell)
	if i<0: return ""
	return layer.terrain[i] if key=="terrain" else layer[key].get(i,"")
