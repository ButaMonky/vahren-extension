# 地形モードの変形・移動・貼り付けで高さや岸が失われないことを調べる。
# 全変形に共通の最近傍処理を実際のレイヤーと履歴で確かめる。
extends RefCounted


# 新しい試験地図に隣り合う二つの地形と異なる標高を置く。
static func run(ed, check: Callable) -> void:
	ed.replace_map(ed.BattleMap.blank_dict(12, 9), false)
	ed.set_mode("terrain")
	var a := Vector2i(3,3)
	var b := a + Vector2i.RIGHT
	var c := b + Vector2i.RIGHT
	var m = ed.map
	m.terrain.fill("grass")
	m.terrain[m.idx(a)]="sand"
	m.terrain[m.idx(b)]="sand"
	m.heights[m.idx(a)]=83
	m.heights[m.idx(b)]=72
	var heights:PackedInt32Array=m.heights.duplicate()
	var edge:PackedByteArray=m.edge.duplicate()
	var mask:=EditorSelectionMask.new(Vector2i(m.width,m.height))
	mask.set_value(a,0.49)
	mask.set_value(b,0.5)
	ed._restore_selection(mask,mask.bounds())
	var xform=ed.transform_tools
	xform.target=1
	var before:Array=m.terrain.duplicate()
	for id:String in xform.IDS:
		ed._height_ui.select_tool(id)
		var ok:bool=xform.begin(ed)
		if ok:
			for i in 4: xform.quad[i]=xform.base[i]+Vector2.RIGHT
			xform.preview(ed)
			ok=xform.valid and m.terrain[m.idx(a)]=="sand" and m.terrain[m.idx(b)]==ed._height_ui.background_terrain and m.terrain[m.idx(c)]=="sand"
			ok=ok and m.heights==heights and m.edge==edge
			xform.cancel(ed)
		check.call("地形の%sは半分以上のIDだけを変形し、高さを保つ"%ed._height_ui.Catalog.NAMES[id],ok and m.terrain==before)
	ed._height_ui.select_tool("move")
	var move=ed.layer_ops
	move.move_mode=2
	var key:=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_RIGHT
	move.key(ed,key)
	check.call("選択した地形だけを矢印で移動",m.terrain[m.idx(c)]=="sand" and m.heights==heights)
	ed.undo()
	check.call("地形の移動を一手で元に戻す",m.terrain==before and m.heights==heights)
	var ok:bool=move.copy_cells(ed,false,true)
	check.call("地形の切り取りは高さと岸を保つ",ok and m.heights==heights and m.edge==edge and m.terrain[m.idx(a)]=="sand" and m.terrain[m.idx(b)]==ed._height_ui.background_terrain)
	move.paste(ed,true)
	check.call("貼り付けた地形には高さの影響がない",ed.mode=="terrain" and m.heights==heights and m.terrain==before and ed.layer_stack.layers.back().influence.count(0.0)==ed.layer_stack.layers.back().influence.size())
	var stack=ed.layer_stack
	var small:Dictionary=stack.sheet("二マスだけのレイヤー",Vector2i(2,1))
	small.offset=Vector2i(1,1)
	small.terrain.assign(["grass","sand"])
	small.has_terrain=true
	small.heights[0]=128
	small.influence[0]=1
	small.mask=PackedFloat32Array([1.0,1.0])
	stack.insert(ed,small,stack.layers.size(),"小さな試験レイヤー")
	var upper_heights:PackedInt32Array=m.heights.duplicate()
	move.move_mode=1
	move.key(ed,key)
	check.call("レイヤー枠外へ地形を動かしても高さとマスクが同じ位置に残る",
		m.heights==upper_heights and m.terrain[m.idx(Vector2i(3,1))]=="sand" and stack.layers.back().size==Vector2i(3,1)
		and stack.layers.back().mask.size()==3)
	check.call("地形のパスは選択と地形をなぞる操作を表示",ed.path_tool.available_uses()==["選択範囲にする","なぞって描く"])
