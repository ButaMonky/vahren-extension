# 地図ごとの編集用レイヤー。ゲーム用地図には重ねた結果だけを渡す。
extends RefCounted
const Surfaces := preload("layer_surfaces.gd")
const SurfaceFile := preload("../map_surface.gd")

signal changed
signal preview
signal layer_preview(layer: Dictionary)
var preview_rect := Rect2i()

var layers: Array[Dictionary] = []
var selected := 0
var sample_merged := true
var _record_layers := {}
var groups:=preload("layer_groups.gd").new()
var editor
var native
# changed 通知中、その操作で見本の画素が変わったかを一覧に伝える。
var keep_thumbnails:=false
var modes := ["normal","lighten","darken","add","subtract","multiply"]

func sheet(title: String, size: Vector2i, background := false) -> Dictionary:
	var h := PackedFloat32Array()
	h.resize(size.x * size.y)
	h.fill(64)
	var w := PackedFloat32Array()
	if not background: w.resize(h.size())
	var terrain: Array[String] = []
	terrain.resize(h.size())
	terrain.fill("")
	return {"name":title,"visible":true,"lock_content":false,"lock_position":background,"mode":"normal","opacity":1.0,
		"offset":Vector2i.ZERO,"size":size,"heights":h,"terrain":terrain,"influence":w,"has_terrain":background,"cover":{},"side":{}}

func reset(ed) -> void:
	groups.editing={}
	groups.showing=false
	editor = ed
	layers = [sheet("背景",Vector2i(ed.map.width,ed.map.height),true)]
	selected = 0
	sync_background()
	changed.emit()

func begin_terrain_record() -> void:
	var working: Array[Dictionary] = []
	var editing_index := -1
	for i in layers.size():
		var original := layers[i]
		if is_same(groups.editing, original):
			editing_index = i
		var copy := original.duplicate()
		for key in original:
			var value = original[key]
			if value is PackedFloat32Array or value is PackedInt32Array or value is PackedByteArray:
				copy[key] = value.duplicate()
			elif key == "terrain":
				copy[key] = value.duplicate() # Strings need no per-cell deep copy.
			elif value is Array or value is Dictionary:
				copy[key] = value.duplicate(true)
		working.append(copy)
	_record_layers = {"layers": layers, "selected": selected, "sample_merged": sample_merged,
		"editing": groups.editing, "showing": groups.showing,
		"touched": touched, "rect": pending_rect, "terrain": pending_terrain}
	touched = {}
	pending_rect = Rect2i()
	pending_terrain = false
	layers = working
	groups.editing = working[editing_index] if editing_index >= 0 else {}
	groups.showing = groups.showing and editing_index >= 0
	changed.emit()


func end_terrain_record(ed, rect: Rect2i) -> void:
	if _record_layers.is_empty():
		return
	layers = _record_layers.layers
	selected = _record_layers.selected
	sample_merged = _record_layers.sample_merged
	groups.editing = _record_layers.editing
	groups.showing = _record_layers.showing
	touched = _record_layers.touched
	pending_rect = _record_layers.rect
	pending_terrain = _record_layers.terrain
	_record_layers = {}
	if layers.size() > 1 and rect.has_area():
		compose(ed, rect)
	changed.emit()

func sync_background() -> void:
	if layers.size() != 1 or editor == null or editor.map == null: return
	var h: PackedInt32Array = editor.map.heights
	var t: Array = editor.map.terrain
	if not editor.tools.is_empty():
		var tool = editor.tools[editor.tool_i]
		if tool.has_method("seek") and tool._preview:
			h = tool._snap_heights
			t = tool._snap_terrain
		elif editor._recording != null:
			h = editor._recording._record_heights
			t = editor._recording._record_terrain
	layers[0].heights = PackedFloat32Array(Array(h))
	layers[0].terrain = t.duplicate()
	for key in Surfaces.KEYS: layers[0][key] = editor.map.get(key).duplicate()

func select(_ed, index: int) -> void:
	if index >= 0 and index < layers.size() and selected != index:
		groups.editing={}
		groups.showing=false
		selected = index
		changed.emit()

func area(layer: Dictionary) -> Rect2i:
	return Rect2i(layer.offset,layer.size)

func local_index(layer: Dictionary, cell: Vector2i) -> int:
	var p: Vector2i = cell - layer.offset
	return p.y * layer.size.x + p.x if Rect2i(Vector2i.ZERO,layer.size).has_point(p) else -1

func locked(ed) -> bool:
	if layers.is_empty() or not layers[selected].lock_content: return false
	ed._message("鍵がかかっています")
	return true

func sampled_height(ed, c: Vector2i) -> int:
	if sample_merged or layers.size() < 2: return ed.map.h_at(c)
	var layer := layers[selected]
	var i := local_index(layer,c)
	if i < 0 or (selected > 0 and layer.influence[i] <= 0): return ed._height_ui.sea_level()
	return roundi(layer.heights[i])

func compositor():
	if native == null: native = ClassDB.instantiate("LayerNative")
	return native

func compose(ed, dirty: Rect2i, terrain := true) -> void:
	var size := Vector2i(ed.map.width,ed.map.height)
	var r := dirty.intersection(Rect2i(Vector2i.ZERO,size))
	if not r.has_area(): return
	var prepared:=groups.effective(self,r,ed._height_ui.sea_level())
	var result: Dictionary = compositor().compose_into(prepared,r,ed._height_ui.sea_level(),size,ed.map.heights,ed.map.terrain,terrain)
	ed.map.heights = result.heights
	if terrain:
		for key in Surfaces.KEYS:
			Surfaces.compose(ed.map.get(key),Rect2i(Vector2i.ZERO,size),prepared,r,key)
		ed.map._edges.clear()
		ed.map.refresh_auto_objects(r)
	ed.refresh_height_patch(r,result.bytes,r.get_area())
	if terrain and ed.overview.source == ed.map:
		for y in range(r.position.y,r.end.y):
			for x in range(r.position.x,r.end.x): ed.overview._write_terrain(Vector2i(x,y))
		ed.overview.terrain_texture.update(ed.overview.terrain_image)

# 入れ子の通知でも、それぞれの変更に合った一覧を更新する。
func _notify_changed(reuse_thumbnails:bool) -> void:
	var previous:=keep_thumbnails
	keep_thumbnails=reuse_thumbnails
	changed.emit()
	keep_thumbnails=previous

func _structure(ed, items: Array[Dictionary], index: int, rect: Rect2i,terrain:=true,reuse_thumbnails:=false) -> void:
	groups.editing={}
	groups.showing=false
	layers = items.duplicate()
	selected = index
	compose(ed,rect,terrain)
	_notify_changed(reuse_thumbnails)

func structure_edit(ed,items: Array[Dictionary],index: int,rect: Rect2i,label: String) -> void:
	var undo_edit := _structure.bind(ed,layers.duplicate(),selected,rect)
	var redo_edit := _structure.bind(ed,items.duplicate(),index,rect)
	redo_edit.call()
	ed.push_custom(label,undo_edit,redo_edit)

# 下見としてすでに重ねた結果を、再合成せず履歴に登録する。
func record_preview(ed,before:Array[Dictionary],before_index:int,rect:Rect2i,terrain:bool,label:String) -> void:
	var undo_edit:=_structure.bind(ed,before.duplicate(),before_index,rect,terrain)
	var redo_edit:=_structure.bind(ed,layers.duplicate(),selected,rect,terrain)
	ed.push_custom(label,undo_edit,redo_edit)

func add(ed) -> void:
	sync_background()
	var layer := sheet("レイヤー %d" % layers.size(),Vector2i(ed.map.width,ed.map.height))
	insert(ed,layer,selected+1,"新しいレイヤー")

func insert(ed,layer: Dictionary,index: int,label: String) -> void:
	sync_background()
	var items := layers.duplicate()
	items.insert(index,layer)
	structure_edit(ed,items,index,area(layer),label)

func remove(ed,index: int) -> void:
	if index <= 0 or index >= layers.size(): return
	var items := layers.duplicate()
	for member in groups.family(layers,layers[index]): items.erase(member)
	structure_edit(ed,items,mini(index,items.size()-1),area(layers[index]),"レイヤーを削除")

func reorder(ed,from: int,to: int) -> void:
	if from <= 0 or to <= 0 or from >= layers.size() or to >= layers.size() or from == to: return
	var items := layers.duplicate()
	var chosen := layers[selected]
	items.remove_at(from)
	items.insert(to,layers[from])
	structure_edit(ed,items,items.find(chosen),area(layers[from]),"レイヤーの順番")

func _property(ed,layer: Dictionary,key: String,value: Variant) -> void:
	var rect := area(layer)
	if key=="offset" and groups.group_id(layer)!="":
		shift_children(layer,Vector2i(value)-Vector2i(layer.offset))
		rect=area(layers[0])
	layer[key] = value
	if key in ["offset","mode","visible","opacity"]: compose(ed,rect.merge(area(layer)),has_material(layer))
	_notify_changed(true)

# 高さの更新だけで済むレイヤーかどうかを判定する。
func has_material(layer: Dictionary) -> bool:
	return layer.has_terrain or not layer.cover.is_empty() or not layer.side.is_empty() or groups.group_id(layer)!=""

func shift_children(layer: Dictionary,delta: Vector2i) -> void:
	for l in groups.family(layers,layer):
		if not is_same(l,layer): l.offset+=delta

func set_property(ed,index: int,key: String,value: Variant) -> void:
	if index < 0 or index >= layers.size() or key not in ["name","visible","lock_content","lock_position","mode","opacity","offset"]: return
	if index == 0 and key in ["visible","lock_position","mode","opacity","offset"]: return
	var layer := layers[index]
	if (key == "offset" and layer.lock_position) or layer[key] == value: return
	var before := _property.bind(ed,layer,key,layer[key])
	var after := _property.bind(ed,layer,key,value)
	after.call()
	ed.push_custom("レイヤーの設定",before,after)

# 元に戻す記録には筆が変えた四角と、その範囲の値だけを残す。
func restore_patch(ed,layer: Dictionary,r: Rect2i,patch: Dictionary) -> void:
	compositor().apply_layer_patch(layer,r,patch)
	for key in Surfaces.KEYS:
		if patch.has(key):
			var saved := {"offset":r.position,"size":r.size,"opacity":1.0,key:patch[key]}
			Surfaces.compose(layer[key],Rect2i(Vector2i.ZERO,layer.size),[saved],r,key)
	compose(ed,Rect2i(r.position+layer.offset,r.size),has_material(layer) or patch.has("terrain") or patch.has("cover") or patch.has("side"))
	_notify_patch(layer,r)

func record_patch(ed,layer: Dictionary,r: Rect2i,before: Dictionary,after: Dictionary,label: String) -> void:
	if not r.has_area(): return
	ed.push_custom(label,restore_patch.bind(ed,layer,r,before),restore_patch.bind(ed,layer,r,after))
	_notify_patch(layer,r)

func _notify_patch(layer: Dictionary, rect: Rect2i) -> void:
	var previous := preview_rect
	preview_rect = rect
	layer_preview.emit(layer)
	preview_rect = previous

func snapshot_rect(layer: Dictionary,rect: Rect2i) -> Dictionary:
	var patch := {}
	for key in ["heights","influence","terrain"]:
		if layer[key].is_empty(): continue
		var values = layer[key].slice(0,0)
		for y in range(rect.position.y,rect.end.y):
			var i: int = y * layer.size.x + rect.position.x
			values.append_array(layer[key].slice(i,i+rect.size.x))
		patch[key] = values
	for key in Surfaces.KEYS:
		patch[key] = {}
		Surfaces.overlay(patch[key],rect,layer[key],Rect2i(Vector2i.ZERO,layer.size),rect)
	return patch

func export_layers(compact:=false) -> Dictionary:
	sync_background()
	var encoded := []
	for l in layers:
		var row := l.duplicate()
		row.erase("has_terrain")
		for key in Surfaces.KEYS:
			if l[key].is_empty(): row.erase(key)
			else: row[key] = SurfaceFile.encode(l[key])
		for key in ["offset","size"]: row[key] = [l[key].x,l[key].y]
		if compact:
			if not l.has_terrain:
				row.terrain={"fill":""}
			elif not l.terrain.is_empty() and l.terrain.count(l.terrain[0])==l.terrain.size():
				row.terrain={"fill":l.terrain[0]}
			encoded.append(row)
			continue
		for key in ["mask","coverage"]:
			if l.has(key): row[key]=Marshalls.raw_to_base64(l[key].to_byte_array())
		for key in ["heights","influence"]: row[key] = "" if l[key].is_empty() else Marshalls.raw_to_base64(l[key].to_byte_array())
		encoded.append(row)
	return {"terrain_version":2,"selected":selected,"layers":encoded}

func import_layers(ed,data: Dictionary) -> bool:
	var version := int(data.get("terrain_version",1))
	if version not in [1,2]: return false
	var decoded: Array[Dictionary] = []
	if not data.get("layers") is Array: return false
	for raw in data.layers:
		if not raw is Dictionary: return false
		for key in ["name","visible","lock_content","lock_position","mode","opacity","offset","size","terrain","heights","influence"]:
			if not raw.has(key): return false
		if raw.mode not in modes or not raw.size is Array or raw.size.size() != 2 or not raw.offset is Array or raw.offset.size() != 2: return false
		var row: Dictionary = raw.duplicate()
		# JSONの数値は実数として読まれる。カラータグは一覧の整数番号に戻す。
		if row.get("tag") is float:row.tag=int(row.tag)
		row.size = Vector2i(int(raw.size[0]),int(raw.size[1]))
		row.offset = Vector2i(int(raw.offset[0]),int(raw.offset[1]))
		var n: int = row.size.x * row.size.y
		if row.size.x<1 or row.size.y<1 or row.size.x>4096 or row.size.y>4096:return false
		var aliases: Dictionary = ed.map.terrain_aliases
		for key in Surfaces.KEYS:
			row[key] = SurfaceFile.decode(raw.get(key,[]),n)
			if not aliases.is_empty():
				for i in row[key]: row[key][i]=aliases.get(row[key][i],row[key][i])
		var uniform:bool=raw.terrain is Dictionary and raw.terrain.get("fill") is String
		if not uniform and (not raw.terrain is Array or raw.terrain.size()!=n):return false
		if decoded.is_empty() and (row.size != Vector2i(ed.map.width,ed.map.height) or row.offset != Vector2i.ZERO): return false
		for key in ["heights","influence"]:
			if raw[key] is PackedFloat32Array:continue
			if not raw[key] is String: return false
			row[key] = Marshalls.base64_to_raw(raw[key]).to_float32_array() if raw[key] != "" else PackedFloat32Array()
		for key in ["mask","coverage"]:
			if not row.has(key): continue
			if row[key] is String:row[key]=Marshalls.base64_to_raw(row[key]).to_float32_array()
			elif not row[key] is PackedFloat32Array:return false
			if row[key].size()!=n: return false
		if row.heights.size() != n or row.influence.size() != (0 if decoded.is_empty() else n): return false
		var ids: Array[String] = []
		if uniform:
			ids.resize(n)
			ids.fill(aliases.get(raw.terrain["fill"],raw.terrain["fill"]))
		else:
			ids.assign(raw.terrain)
			if not aliases.is_empty():
				for i in ids.size(): ids[i]=aliases.get(ids[i],ids[i])
		row.terrain = ids
		row.has_terrain = raw.terrain["fill"]!="" if uniform else ids.count("")<n
		if version == 1 and row.has_terrain and not decoded.is_empty():
			migrate_terrain(row)
		decoded.append(row)
	if decoded.is_empty(): return false
	editor = ed
	layers = decoded
	if version == 1: groups.migrate_group_terrain(self,ed._height_ui.sea_level())
	selected = clampi(int(data.get("selected",0)),0,layers.size()-1)
	compose(ed,area(layers[0]))
	changed.emit()
	return true

# 旧版では、マスクを掛けた高さの影響度を単精度に格納してから不透明度を掛けていた。
func migrate_terrain(row:Dictionary) -> void:
	var masked:bool=row.has("mask") and not row.get("mask_disabled",false)
	var weights:PackedFloat32Array=row.influence
	if masked:
		weights=weights.duplicate()
		for i in weights.size(): weights[i]*=row.mask[i]
	var opacity:float=row.opacity
	for i in row.terrain.size():
		if row.terrain[i]=="": continue
		var mask_value:float=row.mask[i] if masked else 1.0
		if row.influence[i]*opacity < 0.5 or (mask_value*opacity >= 0.5 and weights[i]*opacity < 0.5):
			row.terrain[i]=""
	row.has_terrain=row.terrain.count("")<row.terrain.size()

# 従来のセル単位の道具では、筆の開始時の値を変更セルごとに一度だけ保持する。
var touched := {}
var pending_rect := Rect2i()
var pending_terrain := false

# 地形道具は現在の面だけを書き換え、筆を重ねる前の指定を一度だけ覚える。
func edit_material(ed,c: Vector2i,id: String,erase: bool,channel: String) -> void:
	var l := layers[selected]
	var i := local_index(l,c)
	if i<0: return
	var first: Array = touched.get(i,[l.heights[i],l.terrain[i],1.0 if selected==0 else l.influence[i],l.cover.get(i,""),l.side.get(i,"")])
	if not ed._height_ui.terrain_target.write_layer(ed,l,c,id,erase,channel): return
	touched[i] = first
	pending_terrain = true
	var pixel := Rect2i(c,Vector2i.ONE)
	pending_rect = pending_rect.merge(pixel) if pending_rect.has_area() else pixel

func edit_cell(ed,c: Vector2i,terrain: String,height: int,weight: float,erase_terrain := false) -> void:
	var l := layers[selected]
	var i := local_index(l,c)
	if i < 0 or weight <= 0.0: return
	if locked(ed): return
	var old_h: float = l.heights[i]
	var old_t: String = l.terrain[i]
	var old_a := 1.0 if selected == 0 else float(l.influence[i])
	var first: Array = touched.get(i,[old_h,old_t,old_a])
	var h := old_h
	var t := old_t
	var a := old_a
	if height >= 0: h = lerpf(float(first[0]),height,weight)
	if terrain != "" and weight >= 0.5: t = "" if erase_terrain and selected > 0 else terrain
	if selected > 0 and height >= 0: a = first[2]+weight*(1.0-float(first[2]))
	if h == old_h and t == old_t and a == old_a: return
	touched[i] = first
	l.heights[i] = h
	l.terrain[i] = t
	if selected > 0: l.influence[i] = a
	if t != "": l.has_terrain = true
	pending_terrain = pending_terrain or t != old_t
	var pixel := Rect2i(c,Vector2i.ONE)
	pending_rect = pending_rect.merge(pixel) if pending_rect.has_area() else pixel

func flush_cells(ed) -> void:
	if pending_rect.has_area(): compose(ed,pending_rect,pending_terrain)
	pending_rect = Rect2i()
	pending_terrain = false

func finish_cells(ed,label: String) -> void:
	if touched.is_empty(): return
	var l := layers[selected]
	var rect := Rect2i()
	for i: int in touched:
		var cell := Rect2i(i % int(l.size.x),i / int(l.size.x),1,1)
		rect = rect.merge(cell) if rect.has_area() else cell
	var after := snapshot_rect(l,rect)
	var before := after.duplicate(true)
	for i: int in touched:
		var k: int = (i / int(l.size.x)-rect.position.y)*rect.size.x + i % int(l.size.x)-rect.position.x
		before.heights[k] = touched[i][0]
		before.terrain[k] = touched[i][1]
		if selected > 0: before.influence[k] = touched[i][2]
		if touched[i].size()>=5:
			for field in Surfaces.KEYS.size():
				var key: String = Surfaces.KEYS[field]
				var original: String = touched[i][field+3]
				if original.is_empty(): before[key].erase(k)
				else: before[key][k]=original
	touched.clear()
	record_patch(ed,l,rect,before,after,label)

# 面を塗る道具とぼかしの一回分を、小数のまま選択中の面へ適用する。
func field_height(c: Vector2i, sea: int) -> float:
	var l := layers[selected]
	var i := local_index(l,c)
	if i < 0 or (selected > 0 and l.influence[i] <= 0): return float(sea)
	return l.heights[i]

func paint_field(c: Vector2i,target: float,alpha: float,sea: int,config: Dictionary) -> void:
	var l := layers[selected]
	var i := local_index(l,c)
	if i < 0: return
	var b := field_height(c,sea)
	var h := target
	match config.mode:
		"lighten": h = maxf(b,target)
		"darken": h = minf(b,target)
		"add": h = b+target-sea
		"subtract": h = b-target+sea
		"multiply": h = sea+(b-sea)*float(config.factor)
	alpha = clampf(alpha * float(config.opacity),0,1)
	var value := clampf(lerpf(b,h,alpha),0,255)
	var a := 1.0 if selected == 0 else float(l.influence[i])
	var strength := a+alpha*(1-a)
	if is_equal_approx(value,l.heights[i]) and is_equal_approx(strength,a): return
	if not touched.has(i): touched[i] = [l.heights[i],l.terrain[i],a]
	l.heights[i] = value
	if selected > 0: l.influence[i] = strength

	var pixel := Rect2i(c,Vector2i.ONE)
	pending_rect = pending_rect.merge(pixel) if pending_rect.has_area() else pixel
