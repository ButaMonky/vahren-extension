# 地形モードのマスを右クリックし、現在の絵または選んだ絵をマス単位で記録する。
extends RefCounted


static func _restore(ed, cell: Vector2i, value: Dictionary) -> void:
	var i: int = ed.map.idx(cell)
	if value.is_empty(): ed.map.variant_pins.erase(i)
	else: ed.map.variant_pins[i] = value.duplicate(true)
	ed.refresh_tile_variants(Rect2i(cell,Vector2i.ONE))


static func _pin(ed, cell: Vector2i, choices: Dictionary) -> void:
	var i: int = ed.map.idx(cell)
	var before: Dictionary = ed.map.variant_pins.get(i,{}).duplicate(true)
	for face: String in choices:
		ed.map.pin_tile_variant(cell,face,choices[face])
	var after: Dictionary = ed.map.variant_pins.get(i,{}).duplicate(true)
	if before == after: return
	ed.refresh_tile_variants(Rect2i(cell,Vector2i.ONE))
	ed.push_custom("地形の絵の固定",_restore.bind(ed,cell,before),_restore.bind(ed,cell,after))


static func open(ed, cell: Vector2i) -> bool:
	var target = ed._height_ui.terrain_target
	var current := {}
	var variants := {}
	var pinned: Dictionary = ed.map.variant_pins.get(ed.map.idx(cell),{})
	for face: String in ["top","cliff"]:
		if face == "top" and not target.top: continue
		if face == "cliff" and (not target.side or target.face_edges(ed,cell).is_empty()): continue
		var terrain: String = ed.map.effective_terrain_at(cell) if face == "top" else ed.map.side_terrain_at(cell)
		var definition: Dictionary = ed.map.terrain_defs.get(terrain,{})
		var options: Array[String] = []
		for entry in definition.get(face + "_variants",[]):
			if entry is Dictionary and float(entry.get("weight",1)) > 0:
				var tile := String(entry.get("tile",""))
				if ed.tileset.layer_ids.has(tile) and not options.has(tile): options.append(tile)
		if options.size() < 2 and not pinned.has(face): continue
		variants[face] = options
		var id: String = ed.map.variant_tile_at(cell,face)
		if not id.is_empty(): current[face] = id
	if variants.is_empty(): return false
	var menu := PopupMenu.new()
	menu.name = "TileVariantMenu"
	var original: WeakRef = weakref(ed.map)
	var apply := func(choices: Dictionary):
		if ed.map == original.get_ref(): _pin(ed,cell,choices)
	ed._ui.add_child(menu)
	menu.add_item("この絵に固定",0)
	menu.set_item_disabled(0,current.is_empty())
	var clear := {}
	for face: String in variants:
		if pinned.has(face): clear[face] = ""
		var sub := PopupMenu.new()
		var options: Array = variants[face]
		for i in options.size():
			var slot: int = ed.tileset.layer_ids.find(options[i])
			var icon := ImageTexture.create_from_image(ed.tileset.layer_tiles[slot][15])
			var layer: Dictionary = ed.data.tileset.layers[slot]
			sub.add_icon_item(icon,String(layer.get("name",options[i])),i)
		if not options.is_empty():
			sub.id_pressed.connect(func(i: int): apply.call({face:options[i]}))
			menu.add_submenu_node_item("上の絵を選ぶ" if face == "top" else "崖の絵を選ぶ",sub)
		else: sub.free()
	if not clear.is_empty(): menu.add_item("固定を外す",10)
	menu.add_item("この地形を拾う",11)
	menu.id_pressed.connect(func(id: int):
		if ed.map != original.get_ref(): return
		if id == 0: apply.call(current)
		elif id == 10: apply.call(clear)
		elif id == 11: ed.tools[ed._tool_numbers.tool_terrain].pick(cell)
	)
	menu.popup_hide.connect(menu.queue_free)
	menu.position = DisplayServer.mouse_get_position()
	menu.popup()
	return true
