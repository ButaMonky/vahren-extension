extends RefCounted
const Surfaces := preload("layer_surfaces.gd")

const TAGS:=["なし","青","緑","黄","橙","茶","赤","紫","灰"]
const COLORS:=["transparent","#6295c3","#67a576","#d7be63","#c9935b","#987151","#cd6e72","#a78ac4","#9c9c9c"]
const MASKS:=["白（全部効く）","黒（全部隠す）","選択範囲から","影響度から"]
var editing: Dictionary={}
var showing:=false
var foreground:=255
var background:=0

func group_id(l: Dictionary) -> String:
	return str(l.get("group_id",""))

func family(layers: Array,l: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[l]
	var i:=0
	while i<result.size():
		var id:=group_id(result[i])
		if id!="":
			for child: Dictionary in layers:
				if child.get("parent","")==id and not result.has(child): result.append(child)
		i+=1
	return result

func effective(s,rect: Rect2i,sea: int,parent: String="",subset: Array=[]) -> Array[Dictionary]:
	var output: Array[Dictionary]=[]
	for l: Dictionary in (s.layers if subset.is_empty() else subset):
		if not l.visible or l.get("parent","")!=parent: continue
		var masked:=l.has("mask") and not bool(l.get("mask_disabled",false))
		var id:=group_id(l)
		if not masked and id.is_empty():
			output.append(l)
			continue
		var area: Rect2i=s.area(l).intersection(rect)
		if not area.has_area(): continue
		var layer: Dictionary=s.sheet(l.name,area.size)
		layer.offset=area.position
		layer.mode=l.mode
		layer.opacity=l.opacity
		var children: Array[Dictionary]=[]
		if not id.is_empty(): children=effective(s,area,sea,id)
		for key in Surfaces.KEYS:
			if id.is_empty(): Surfaces.overlay(layer[key],area,l[key],s.area(l),area)
			else: Surfaces.compose(layer[key],area,children,area,key)
		for y in area.size.y:
			for x in area.size.x:
				var pos:=area.position+Vector2i(x,y)
				var j:int=s.local_index(l,pos)
				var i:=y*area.size.x+x
				var mask_value:float = l.mask[j] if masked else 1.0
				var influence:float=1.0 if l.influence.is_empty() else l.influence[j]
				if id.is_empty():
					layer.heights[i]=l.heights[j]
					layer.terrain[i]=l.terrain[j]
				else:
					var height:=float(sea)
					influence=0
					for child in children:
						var k:int=s.local_index(child,pos)
						if k<0: continue
						var a:float=child.opacity*(1.0 if child.influence.is_empty() else child.influence[k])
						if child.opacity >= 0.5 and child.terrain[k]!="": layer.terrain[i]=child.terrain[k]
						if a<=0: continue
						var combined:=a+influence*(1-a)
						var upper:=blend(child.mode,height,child.heights[k],sea) if influence>0 else float(child.heights[k])
						height=lerpf(height,upper,a/combined)
						influence=combined
					layer.heights[i]=height
				if l.has("coverage"): mask_value*=l.coverage[j]
				layer.influence[i]=influence*mask_value
				if mask_value*l.opacity < 0.5:
					layer.terrain[i]=""
					layer.cover.erase(i)
					layer.side.erase(i)
		output.append(layer)
	return output

# 旧グループは、子の高さの合成影響度でも地形を隠していた。
func migrate_group_terrain(stack,sea:int) -> void:
	for group:Dictionary in stack.layers:
		if group_id(group).is_empty(): continue
		var members:=family(stack.layers,group)
		var leaves:Array[Dictionary]=[]
		var visible_parents:Dictionary={}
		visible_parents[group_id(group)]=true
		for member:Dictionary in members:
			if not member.visible or not visible_parents.has(member.get("parent","")): continue
			if group_id(member)!="": visible_parents[group_id(member)]=true
			elif member.has_terrain: leaves.append(member)
		if leaves.is_empty(): continue
		var visible_group:=group.duplicate()
		visible_group.visible=true
		var area:Rect2i=stack.area(group)
		var prepared:=effective(stack,area,sea,group.get("parent",""),[visible_group])
		if prepared.is_empty(): continue
		var weights:PackedFloat32Array=prepared[0].influence
		for l:Dictionary in leaves:
			var overlap:=area.intersection(stack.area(l))
			for y in range(overlap.position.y,overlap.end.y):
				for x in range(overlap.position.x,overlap.end.x):
					var pos:=Vector2i(x,y)
					var j:int=stack.local_index(group,pos)
					var gate:float=group.opacity
					if group.has("coverage"): gate*=group.coverage[j]
					if group.has("mask") and not group.get("mask_disabled",false): gate*=group.mask[j]
					if gate >= 0.5 and weights[j]*group.opacity < 0.5:
						l.terrain[stack.local_index(l,pos)]=""
			l.has_terrain=l.terrain.count("")<l.terrain.size()

func blend(mode: String,base: float,upper: float,sea: float) -> float:
	match mode:
		"lighten":return maxf(base,upper)
		"darken":return minf(base,upper)
		"add":return clampf(base+upper-sea,0,255)
		"subtract":return clampf(base-upper+sea,0,255)
		"multiply":return clampf(sea+(base-sea)*(1.0+(upper-sea)/32.0),0,255)
	return upper

func add_group(ed) -> void:
	var s=ed.layer_stack
	var layer: Dictionary=s.sheet("グループ",Vector2i(ed.map.width,ed.map.height))
	layer.group_id=str(ResourceUID.create_id())
	layer.open=true
	layer.parent=s.layers[s.selected].get("parent","")
	s.insert(ed,layer,s.selected+1,"新しいグループ")

func enter(ed,index: int,group: int) -> void:
	var s=ed.layer_stack
	if index<=0 or index==group or group<0: return
	var l: Dictionary=s.layers[index]
	var target: Dictionary=s.layers[group]
	if group_id(target).is_empty() or target in family(s.layers,l): return
	change(ed,l,"parent",group_id(target),"グループに入れる")

func change(ed,l: Dictionary,k: String,v: Variant,label: String) -> void:
	var old=l.get(k)
	if old==v: return
	restore(ed,l,k,v)
	ed.push_custom(label,restore.bind(ed,l,k,old),restore.bind(ed,l,k,v))

func restore(ed,l: Dictionary,k: String,v: Variant) -> void:
	if v==null: l.erase(k)
	else: l[k]=v
	if not l.has("mask") and is_same(editing,l): editing={}; showing=false
	if k not in ["tag","open"]: ed.layer_stack.compose(ed,ed.layer_stack.area(ed.layer_stack.layers[0]))
	ed.layer_stack.changed.emit()

func duplicate_group(ed,l: Dictionary) -> void:
	var s=ed.layer_stack
	var items: Array[Dictionary]=s.layers.duplicate()
	var copies: Array[Dictionary]=[]
	var ids: Dictionary={}
	var members:=family(items,l)
	for src: Dictionary in members:
		if group_id(src)!="": ids[group_id(src)]=str(ResourceUID.create_id())
	for src: Dictionary in items:
		if src not in members: continue
		var c:=src.duplicate(true)
		if group_id(src)!="": c.group_id=ids[group_id(src)]
		if ids.has(c.get("parent","")): c.parent=ids[c.parent]
		if is_same(src,l): c.name+=" のコピー"
		copies.append(c)
	items.append_array(copies)
	var index:=items.find_custom(func(item):return item.get("group_id","")==ids[group_id(l)])
	s.structure_edit(ed,items,index,s.area(s.layers[0]),"グループを複製")

func mask(ed,action: String,kind:=0) -> void:
	var s=ed.layer_stack
	var l: Dictionary=s.layers[s.selected]
	if s.selected==0: return
	if action=="追加":
		var values:=PackedFloat32Array()
		values.resize(l.heights.size())
		match kind:
			0: values.fill(1)
			2:
				for i in values.size(): values[i]=ed.selection_mask.value(l.offset+Vector2i(i%l.size.x,i/l.size.x))
			3: values=l.influence.duplicate()
		change(ed,l,"mask",values,"レイヤーマスクを追加")
	elif l.has("mask"):
		match action:
			"削除": change(ed,l,"mask",null,"レイヤーマスクを削除")
			"無効化": change(ed,l,"mask_disabled",not l.get("mask_disabled",false),"マスクの有効/無効")
			"表示":
				editing=l
				showing=not showing
				ed._overlay.queue_redraw()
			"適用":
				if not group_id(l).is_empty():
					# グループの元の不透明度分布を保持する。
					var weights: PackedFloat32Array=l.get("coverage",PackedFloat32Array())
					if weights.is_empty(): weights.resize(l.heights.size()); weights.fill(1)
					var next:=weights.duplicate()
					for i in next.size(): next[i]*=l.mask[i]
					apply_mask(ed,l,"coverage",l.get("coverage"),next)
				else:
					var next: PackedFloat32Array=l.influence.duplicate()
					for i in next.size(): next[i]*=l.mask[i]
					var ids:Array=l.terrain.duplicate()
					for i in ids.size():
						if l.opacity*l.mask[i]<0.5: ids[i]=""
					apply_mask(ed,l,"influence",l.influence,next,ids)
			"選択範囲に":
				var selected:=EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
				for i in l.mask.size(): selected.set_value(l.offset+Vector2i(i%l.size.x,i/l.size.x),l.mask[i])
				ed.apply_selection(selected,"マスクを選択範囲に")

func apply_mask(ed,l: Dictionary,key: String,old: Variant,next: Variant,terrain_after:Array=[]) -> void:
	var terrain_before:Array=l.terrain
	var before: PackedFloat32Array=l.mask
	var original := {}
	var kept := {}
	if not terrain_after.is_empty():
		for field in Surfaces.KEYS:
			original[field] = l[field]
			kept[field] = l[field].duplicate()
			for i: int in l[field]:
				if l.opacity*before[i] < 0.5: kept[field].erase(i)
	var apply:=func(v,m,ids,materials):
		if not terrain_after.is_empty():
			l.terrain=ids
			for field in materials: l[field]=materials[field]
		if v==null: l.erase(key)
		else: l[key]=v
		restore(ed,l,"mask",m)
	apply.call(next,null,terrain_after,kept)
	ed.push_custom("レイヤーマスクを適用",apply.bind(old,before,terrain_before,original),apply.bind(next,null,terrain_after,kept))

func dialog(ed,title: String) -> void:
	var s=ed.layer_stack
	var l: Dictionary=s.layers[s.selected]
	var popup:=PopupMenu.new()
	var labels: Array=TAGS if title=="カラータグ" else ["新しいグループ","グループの外へ","開く/閉じる"]
	if title=="レイヤーマスク":
		labels=["適用","削除","表示","無効化","選択範囲に"] if l.has("mask") else MASKS
	for label in labels: popup.add_item(label)
	popup.index_pressed.connect(_choose.bind(ed,l,title,labels))
	ed._ui.add_child(popup)
	popup.popup_hide.connect(popup.queue_free)
	popup.position=DisplayServer.mouse_get_position()
	popup.popup()

func draw(ed,node: Node2D) -> void:
	if not showing or not editing.has("mask"): return
	var bounds: Rect2i=ed.display._bounds(ed).intersection(ed.layer_stack.area(editing))
	for y in range(bounds.position.y,bounds.end.y):
		for x in range(bounds.position.x,bounds.end.x):
			var value:float=editing.mask[ed.layer_stack.local_index(editing,Vector2i(x,y))]
			node.draw_colored_polygon(PackedVector2Array([ed._g(x,y),ed._g(x+1,y),ed._g(x+1,y+1),ed._g(x,y+1)]),Color(value,value,value))

func _choose(i: int,ed,l: Dictionary,title: String,labels: Array) -> void:
	match title:
		"カラータグ": change(ed,l,"tag",i,title)
		"レイヤーマスク": mask(ed,labels[i] if l.has("mask") else "追加",i)
		"レイヤーグループ":
			if i==0: add_group(ed)
			elif i==1: change(ed,l,"parent","","グループの外へ")
			elif group_id(l)!="": change(ed,l,"open",not l.get("open",true),"グループの開閉")
