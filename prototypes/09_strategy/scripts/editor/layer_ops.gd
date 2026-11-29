# 編集用レイヤーの一覧操作、コピー、貼り付けと移動。
extends RefCounted
const SizeTools := preload("layer_size.gd")
const MENU := ["新しいレイヤーの追加","レイヤーの複製","レイヤーの削除","レイヤー名の変更","上へ","下へ","一番上へ","一番下へ","下のレイヤーと統合","見えているレイヤーを重ねて新しいレイヤーに","見えているレイヤーの統合","画像の統合","影響度を選択範囲に","固定","レイヤーマスク","レイヤーグループ","カラータグ","ノイズを直す"] + SizeTools.MENU
const MODE_NAMES := ["標準","比較（明）","比較（暗）","加算","減算","乗算"]
var clip := {}
var move_mode := 0
var dragging := false
var origin := Vector2i.ZERO
var start := Vector2i.ZERO
var index := -1
var move_mask: EditorSelectionMask
var terrain_drag := false
var _previous_target := 0
var modifiers := "replace"

func command(ed,title: String) -> void:
	if title in SizeTools.MENU:
		SizeTools.command(ed,title)
		return
	var s = ed.layer_stack
	var k: int = s.selected
	match title:
		"ノイズを直す":
			if s.layers[k].has("noise_recipe"):
				var options:Dictionary=s.layers[k].noise_recipe.duplicate(true)
				options.target=1;options.rebuild=true
				options.layer_size=s.layers[k].size
				preload("height_noise.gd").show_noise(ed,options)
			else:ed._message("ノイズの部品を持つレイヤーを選んでください")
		"レイヤーマスク","レイヤーグループ","カラータグ": s.groups.dialog(ed,title)
		"新しいレイヤーの追加": creation_dialog(ed)
		"レイヤーの複製":
			if s.groups.group_id(s.layers[k])!="":
				s.groups.duplicate_group(ed,s.layers[k])
				return
			s.sync_background()
			var l: Dictionary = s.layers[k].duplicate(true)
			l.name += " のコピー"
			if k == 0:
				l.lock_position = false
				l.influence.resize(l.heights.size())
				l.influence.fill(1)
			s.insert(ed,l,k+1,title)
		"レイヤーの削除": s.remove(ed,k)
		"レイヤー名の変更": ed._height_ui.layer_panel._edit_name(k)
		"上へ": s.reorder(ed,k,k+1)
		"下へ": s.reorder(ed,k,k-1)
		"一番上へ": s.reorder(ed,k,s.layers.size()-1)
		"一番下へ": s.reorder(ed,k,1)
		"下のレイヤーと統合","固定","見えているレイヤーを重ねて新しいレイヤーに","見えているレイヤーの統合": merge_layers(ed,title)
		"画像の統合":
			if s.layers.any(func(l): return not l.visible):
				var d := ConfirmationDialog.new()
				d.title = title
				d.dialog_text = "見えないレイヤーを捨てて背景1枚にしますか？"
				d.confirmed.connect(merge_layers.bind(ed,title))
				ed.add_child(d)
				d.close_requested.connect(d.queue_free)
				d.visibility_changed.connect(func(): if not d.visible: d.queue_free())
				d.popup_centered()
			else: merge_layers(ed,title)
		"影響度を選択範囲に":
			var l: Dictionary = s.layers[k]
			var m := EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
			m.active = true
			for y in ed.map.height:
				for x in ed.map.width:
					var i: int = s.local_index(l,Vector2i(x,y))
					if i >= 0: m.set_value(Vector2i(x,y),1.0 if k == 0 else float(l.influence[i]))
			var combined = ed.selection_mask.copy()
			var how: String = ed.selection_ui.mode
			if Input.is_key_pressed(KEY_SHIFT): how = "intersect" if Input.is_key_pressed(KEY_CTRL) else "add"
			elif Input.is_key_pressed(KEY_CTRL): how = "subtract"
			combined.combine(m,how)
			ed.apply_selection(combined,title)
		_: ed._message(title+" はまだ使えません")

func creation_dialog(ed) -> void:
	var dialog=preload("layer_create.gd").new()
	ed.add_child(dialog)
	dialog.setup(ed,MENU[0],{},false)

func create(ed,title: String,size: Vector2i,fill: int,mode: int,opacity: float) -> void:
	var s = ed.layer_stack
	var layer: Dictionary = s.sheet(title,size)
	layer.mode = s.modes[mode]
	layer.opacity = opacity
	if fill != 0:
		layer.heights.fill([0,ed._height_ui.sea_level(),ed._height_ui.foreground_height,ed._height_ui.background_height][fill])
		layer.influence.fill(1.0)
	s.insert(ed,layer,s.selected+1,MENU[0])

# 合成結果を通常モードの1枚に焼き付ける。下に残るレイヤーも含めて現在の見た目を採る。
func merge_layers(ed,action: String) -> void:
	var s = ed.layer_stack
	s.sync_background()
	var items: Array[Dictionary] = s.layers.duplicate()
	var down := action in ["下のレイヤーと統合","固定"]
	var k: int = s.selected if down else items.size()-1
	if down and k == 0: return
	var r: Rect2i = s.area(items[k-1]).merge(s.area(items[k])) if down else s.area(items[0])
	if not down:
		for l in items:
			if l.visible: r = r.merge(s.area(l))
	var bg := (down and k == 1) or action in ["画像の統合","見えているレイヤーの統合"]
	if bg: r = s.area(items[0])
	var prepared: Array = s.groups.effective(s,r,ed._height_ui.sea_level(),"",items.slice(0,k+1))
	var pixels: Dictionary = s.compositor().compose_rect(prepared,r,ed._height_ui.sea_level())
	var merged: Dictionary = s.sheet("背景" if bg else "統合したレイヤー",r.size,bg)
	merged.offset = r.position
	merged.heights = PackedFloat32Array(Array(pixels.heights))
	merged.terrain.assign(pixels.terrain)
	merged.has_terrain = merged.terrain.count("") < merged.terrain.size()
	for key in s.Surfaces.KEYS: s.Surfaces.compose(merged[key],r,prepared,r,key)
	if not bg: merged.influence.fill(1)
	var at := 0
	if down:
		at = k-1
		items.remove_at(k)
		items[at] = merged
	elif action == MENU[9]:
		at = items.size()
		items.append(merged)
	else:
		var kept: Array[Dictionary] = [merged]
		if action != "画像の統合":
			for l in items:
				if not l.visible: kept.append(l)
		items = kept
	s.structure_edit(ed,items,at,r,action)

func copy_cells(ed,visible := false,cut := false) -> bool:
	var s = ed.layer_stack
	s.sync_background()
	var r: Rect2i = ed.edit_selection().bounds() if ed.selection_mask.active else ed.selection_tool().rect
	r = r.intersection(Rect2i(0,0,ed.map.width,ed.map.height))
	if not r.has_area() or (cut and s.locked(ed)): return false
	var source: Dictionary = s.layers[s.selected]
	var l: Dictionary = s.sheet("貼り付け",r.size)
	l.offset = r.position
	var local: Rect2i = Rect2i(r.position-source.offset,r.size).intersection(Rect2i(Vector2i.ZERO,source.size))
	var before: Dictionary = s.snapshot_rect(source,local) if cut and local.has_area() else {}
	for y in r.size.y:
		for x in r.size.x:
			var c := r.position + Vector2i(x,y)
			var i: int = s.local_index(source,c)
			var p := y*r.size.x+x
			var w: float = ed.selection_weight(c)
			if w <= 0 or (not visible and i < 0): continue
			if ed.mode!="terrain":
				l.heights[p] = ed.map.h_at(c) if visible else source.heights[i]
			if w >= 0.5:
				l.terrain[p] = ed.map.terrain[ed.map.idx(c)] if visible else source.terrain[i]
				for key in s.Surfaces.KEYS:
					var values: Dictionary = ed.map.get(key) if visible else source[key]
					var src: int = ed.map.idx(c) if visible else i
					if values.has(src): l[key][p] = values[src]
			if ed.mode!="terrain":
				l.influence[p] = w if visible or s.selected == 0 else w*source.influence[i]
			if cut and i>=0 and not (ed.mask_enabled and ed.is_masked(c)):
				if w >= 0.5:
					for key in s.Surfaces.KEYS: source[key].erase(i)
				if s.selected != 0:
					if ed.mode!="terrain": source.influence[i] *= 1-w
					if w >= 0.5: source.terrain[i] = ""
				else:
					if ed.mode!="terrain": source.heights[i] *= 1-w
					if w >= 0.5: source.terrain[i] = "unset"
	l.has_terrain = l.terrain.count("") < l.terrain.size()
	clip = l
	if not before.is_empty():
		s.compose(ed,r)
		s.record_patch(ed,source,local,before,s.snapshot_rect(source,local),"切り取り")
	return true

func paste(ed,same := false) -> void:
	if clip.is_empty(): return
	var l := clip.duplicate(true)
	if ed.mode=="terrain": l.influence.fill(0.0)
	if not same:
		var area: Rect2 = ed.split_view.area(ed.split_view.active) if ed.split_view.enabled else ed._map_space.get_global_rect()
		var c: Vector2i = ed.ground_cell_at(ed.get_canvas_transform().affine_inverse()*area.get_center())
		if not ed.map.in_bounds(c): c = Vector2i(ed.map.width/2,ed.map.height/2)
		l.offset = c - Vector2i(l.size.x/2,l.size.y/2)
	ed.layer_stack.insert(ed,l,ed.layer_stack.selected+1,"貼り付け")
	if ed.mode!="terrain": ed.set_mode("height")
	ed._height_ui.select_tool("move")

func hit(ed,cell: Vector2i) -> int:
	var s = ed.layer_stack
	for k in range(s.layers.size()-1,0,-1):
		var l: Dictionary = s.layers[k]
		var i: int = s.local_index(l,cell)
		if not l.visible or i<0: continue
		if ed.mode=="terrain":
			var alpha:float=l.opacity
			if l.has("mask") and not l.get("mask_disabled",false): alpha*=l.mask[i]
			if alpha>=0.5 and (l.terrain[i]!="" or l.cover.has(i) or l.side.has(i)): return k
		elif l.influence[i] >= 0.5 or l.terrain[i] != "" or l.cover.has(i) or l.side.has(i): return k
	return 0

func movable(ed,k: int) -> bool:
	if k <= 0 or ed.layer_stack.layers[k].lock_position:
		ed._message("背景は動かせません" if k == 0 else "位置に鍵がかかっています")
		return false
	return true

func pointer(ed,event,cell: Vector2i) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if dragging: finish_drag(ed)
			return true
		origin = cell
		if event.alt_pressed and not event.ctrl_pressed:
			move_mask = ed.selection_mask.copy()
			dragging = true
			return true
		var mode := move_mode
		if event.ctrl_pressed and event.alt_pressed: mode = 2
		elif event.shift_pressed: mode = 0 if mode == 1 else 1
		if ed.mode=="terrain":
			var k:int=hit(ed,cell) if mode==0 else ed.layer_stack.selected
			_start_terrain_move(ed,k,mode==2)
			return true
		if mode == 2:
			var previous := clip
			if not copy_cells(ed,false,true): return true
			paste(ed,true)
			clip = previous
		index = hit(ed,cell) if mode == 0 else int(ed.layer_stack.selected)
		if not movable(ed,index): return true
		ed.layer_stack.select(ed,index)
		start = ed.layer_stack.layers[index].offset
		dragging = true
		return true
	if event is InputEventMouseMotion and dragging:
		if terrain_drag:
			_translate_terrain(ed,cell-origin)
		elif move_mask != null:
			var source=move_mask.binary_view() if ed.mode=="terrain" else move_mask
			var next = preload("selection_shape.gd").shifted(source,cell-origin)
			ed._restore_selection(next,next.bounds())
		else:
			var l: Dictionary = ed.layer_stack.layers[index]
			var old: Rect2i = ed.layer_stack.area(l)
			if ed.layer_stack.groups.group_id(l)!="": ed.layer_stack.shift_children(l,start+cell-origin-Vector2i(l.offset))
			l.offset = start+cell-origin
			ed.layer_stack.compose(ed,old.merge(ed.layer_stack.area(l)),ed.layer_stack.has_material(l))
		return true
	return false

func finish_drag(ed) -> void:
	dragging = false
	if terrain_drag:
		if ed.transform_tools.valid: ed.transform_tools.commit(ed)
		else: ed.transform_tools.cancel(ed)
		ed.transform_tools.target=_previous_target
		terrain_drag=false
	elif move_mask != null:
		var next = ed.selection_mask.copy()
		ed._restore_selection(move_mask,move_mask.bounds())
		ed.apply_selection(next,"選択の形の移動")
		move_mask = null
	elif index >= 0:
		var l: Dictionary = ed.layer_stack.layers[index]
		var end: Vector2i = l.offset
		if ed.layer_stack.groups.group_id(l)!="": ed.layer_stack.shift_children(l,start-end)
		l.offset = start
		ed.layer_stack.set_property(ed,index,"offset",end)
	index = -1

# 地形モードの移動はレイヤー内の地形だけを運び、元の高さや守りを残す。
func _start_terrain_move(ed,k:int,selected_contents:bool) -> bool:
	var s=ed.layer_stack
	if k>0 and s.layers[k].lock_position:
		ed._message("位置に鍵がかかっています")
		return false
	s.select(ed,k)
	_previous_target=ed.transform_tools.target
	ed.transform_tools.target=1 if selected_contents else 0
	if not ed.transform_tools.begin(ed):
		ed.transform_tools.target=_previous_target
		return false
	terrain_drag=true
	dragging=true
	return true

# 開始時の四角形から絶対的な差を付け、ドラッグの途中経路に依存させない。
func _translate_terrain(ed,delta:Vector2i) -> void:
	var transform=ed.transform_tools
	for i in 4: transform.quad[i]=transform.base[i]+Vector2(delta)
	transform.preview(ed)

func key(ed,k: InputEventKey) -> bool:
	var s = ed.layer_stack
	if k.ctrl_pressed:
		if k.keycode == KEY_V:
			paste(ed,k.alt_pressed)
			return true
		if k.keycode in [KEY_C,KEY_X] and not k.alt_pressed:
			copy_cells(ed,k.shift_pressed,k.keycode == KEY_X)
			return true
		if ed.mode not in ["height","terrain"]: return false
		if k.shift_pressed and k.keycode in [KEY_N,KEY_D]: command(ed,MENU[0 if k.keycode == KEY_N else 1])
		elif k.keycode == KEY_H: command(ed,"固定")
		elif k.keycode == KEY_M: command(ed,"見えているレイヤーの統合")
		else: return false
		return true
	if ed.mode not in ["height","terrain"]: return false
	if s.layers.size() > 1 and k.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
		s.select(ed,clampi(s.selected+(1 if k.keycode == KEY_PAGEUP else -1),0,s.layers.size()-1))
		return true
	if ed._height_ui.selected_id != "move": return false
	var dirs := {KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT,KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN}
	if not dirs.has(k.keycode): return false
	if ed.mode=="terrain":
		if _start_terrain_move(ed,s.selected,move_mode==2):
			_translate_terrain(ed,dirs[k.keycode]*(10 if k.shift_pressed else 1))
			finish_drag(ed)
		return true
	if movable(ed,s.selected): s.set_property(ed,s.selected,"offset",s.layers[s.selected].offset+dirs[k.keycode]*(10 if k.shift_pressed else 1))
	return true
