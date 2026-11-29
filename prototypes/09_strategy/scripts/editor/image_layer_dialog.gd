extends ConfirmationDialog
const Convert := preload("image_height_convert.gd")
const PNG := preload("height_png.gd")
const PRESET := "user://image-terrain-palette.json"
var ed
var img: Image
var opts := {}
var original: Array[Dictionary]
var selected: int
var terrain_only := false
var height_too := false
var active := false
var source_view: TextureRect
var result_view: TextureRect
var fields: VBoxContainer
var palette_box: VBoxContainer
var last: Dictionary
var highlighted := -1
var pick_stop := -1
var pending := false

static func choose(editor,terrain := false) -> void:
	if editor.map==null: return
	var file := FileDialog.new()
	file.access=FileDialog.ACCESS_FILESYSTEM
	file.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	file.filters=PackedStringArray(["*.png,*.jpeg,*.jpg,*.webp,*.bmp ; 画像"])
	file.file_selected.connect(open_image.bind(editor,terrain))
	editor.add_child(file)
	file.visibility_changed.connect(func(): if not file.visible: file.queue_free())
	file.popup_centered_ratio(0.7)

# ドロップした画像はファイル順に、選択行の上へ新規レイヤーとして積む。
static func drop_images(paths: PackedStringArray, editor) -> void:
	var added := 0
	var skipped := PackedStringArray()
	for path in paths:
		if path.get_extension().to_lower() not in ["png","jpg","jpeg","webp","bmp"]:
			skipped.append(path.get_file())
			continue
		var img := PNG.load_image(path)
		if img == null or img.is_empty() or maxi(img.get_width(),img.get_height()) > 4096:
			skipped.append(path.get_file())
			continue
		if editor.map == null:
			editor.new_tab(img.get_width(),img.get_height())
		var layer := Convert.convert(editor,img,{"name":path.get_file().get_basename()})
		editor.layer_stack.insert(editor,layer,editor.layer_stack.selected+1,"画像をレイヤーに取り込む")
		added += 1
	var message := "画像を%d枚、レイヤーに追加しました" % added
	if not skipped.is_empty(): message += "（取り込めなかったファイル：" + "、".join(skipped) + "）"
	editor._message(message)

static func open_image(path: String,editor,terrain := false) -> void:
	if editor.map==null or (terrain and editor.layer_stack.locked(editor)): return
	var image := PNG.load_image(path)
	if image==null or image.is_empty():
		editor._message("画像を開けませんでした")
		return
	var d=load("res://scripts/editor/image_layer_dialog.gd").new()
	editor.add_child(d)
	d.setup(editor,image,path.get_file().get_basename(),terrain)

func option(parent: Container,label: String,items: Array,choice: int,changed: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	row.add_child(ed.make_label(label))
	var picker := OptionButton.new()
	for item in items: picker.add_item(str(item))
	picker.select(choice)
	row.add_child(picker)
	picker.item_selected.connect(changed)
	return picker

func number(parent: Container,label: String,v: float,lo: int,hi: int,changed: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	row.add_child(ed.make_label(label))
	var spin: SpinBox=ed._spin(lo,hi,v)
	if label.contains("半径"): spin.step=0.1; spin.value=v
	row.add_child(spin)
	spin.value_changed.connect(changed)
	return spin

func toggle(parent: Container,label: String,on: bool,changed: Callable) -> void:
	var check:=CheckButton.new()
	check.text=label
	check.button_pressed=on
	parent.add_child(check)
	check.toggled.connect(changed)

func picture(parent: Container) -> TextureRect:
	var rect:=TextureRect.new()
	rect.custom_minimum_size=Vector2(220,180)
	rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(rect)
	return rect

func setup(editor,image: Image,title_text: String,terrain: bool) -> void:
	ed=editor
	img=image
	terrain_only=terrain
	ed.layer_stack.sync_background()
	original=ed.layer_stack.layers.duplicate()
	selected=ed.layer_stack.selected
	opts={"method":8 if terrain else 0,"name":title_text,"legend":Convert.LEGENDS[0].duplicate(),"palette":Convert.palette(img,8),"radius":0 if img.get_meta("gray16",false) else 1}
	title="画像から地形を作る" if terrain else "レイヤーとして開く"
	var layout:=HBoxContainer.new()
	add_child(layout)
	var previews:=VBoxContainer.new()
	layout.add_child(previews)
	var pair:=HBoxContainer.new()
	previews.add_child(pair)
	source_view=picture(pair)
	result_view=picture(pair)
	source_view.texture=ImageTexture.create_from_image(img)
	source_view.gui_input.connect(source_input)
	var scroll:=ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(365,490)
	layout.add_child(scroll)
	fields=VBoxContainer.new()
	scroll.add_child(fields)
	if not terrain:
		option(fields,"変え方",Convert.METHODS,0,func(i): opts.method=i; rebuild_palette(); schedule())
	else:
		toggle(fields,"高さも変える",false,func(on): height_too=on; rebuild_palette(); schedule())
	palette_box=VBoxContainer.new()
	fields.add_child(palette_box)
	rebuild_palette()
	if not terrain:
		number(fields,"最低の高さ（基準との差）",0,-255,255,func(v): opts.low=v; schedule())
		number(fields,"最高の高さ（基準との差）",64,-255,255,func(v): opts.high=v; schedule())
		toggle(fields,"高さを反転",false,func(v): opts.invert=v; schedule())
	number(fields,"なめらかにする半径",opts.radius,0,8,func(v): opts.radius=v; schedule())
	toggle(fields,"透明さを影響度にする",true,func(v): opts.alpha=v; schedule())
	toggle(fields,"この色を透明に",false,func(v): opts.key=v; schedule())
	var key:=ColorPickerButton.new()
	key.color=Color.WHITE
	fields.add_child(key)
	key.color_changed.connect(func(v): opts.key_color=v; schedule())
	number(fields,"透明にする色との近さ",0,0,200,func(v): opts.key_threshold=v; schedule())
	var dims:=img.get_size()
	var custom:=VBoxContainer.new()
	option(fields,"大きさ",["1ピクセル＝1マス","地図に合わせる","数字で"],0,func(i):
		opts.fit=i==1
		opts.size=opts.get("custom",dims) if i==2 else dims
		custom.visible=i==2
		schedule())
	fields.add_child(custom)
	custom.hide()
	for axis in 2:
		number(custom,["幅","高さ"][axis],dims[axis],1,4096,func(v):
			var extent: Vector2i=opts.get("custom",dims)
			extent[axis]=int(v)
			opts.custom=extent
			opts.size=extent
			schedule())
	option(fields,"補間",["最近傍","線形","3次"],1,func(i): opts.interpolation=i; schedule())
	option(fields,"位置",["地図の真ん中","左上"],0,func(i): opts.center=i==0; schedule())
	active=true
	exclusive=true
	confirmed.connect(finish.bind(true))
	canceled.connect(finish.bind(false))
	close_requested.connect(finish.bind(false))
	refresh()
	popup_centered()

func button(parent: Container,caption: String,action: Callable) -> void:
	var b:=Button.new()
	b.text=caption
	b.pressed.connect(action)
	parent.add_child(b)

func rebuild_palette() -> void:
	for node in palette_box.get_children():
		palette_box.remove_child(node)
		node.queue_free()
	if opts.method==7:
		option(palette_box,"凡例",["地形図風","白黒","虹"],opts.get("ramp_id",0),func(i): opts.ramp_id=i; opts.legend=Convert.LEGENDS[i].duplicate(); rebuild_palette(); schedule())
		for i in opts.legend.size():
			var row:=HBoxContainer.new()
			palette_box.add_child(row)
			var color:=ColorPickerButton.new()
			color.color=Color.from_string(opts.legend[i],Color.BLACK)
			row.add_child(color)
			color.color_changed.connect(func(c): opts.legend[i]=c.to_html(false); schedule())
			button(row,"画像から拾う",func(): pick_stop=i)
			if opts.legend.size()>2: button(row,"消す",func(): opts.legend.remove_at(i); rebuild_palette(); schedule())
		button(palette_box,"色を足す",func(): opts.legend.append("ffffff"); rebuild_palette(); schedule())
		number(palette_box,"色の差（Lab）",opts.get("threshold",20),0,200,func(v): opts.threshold=v; schedule())
		toggle(palette_box,"遠い色の影響度を0にする",opts.get("reject",true),func(v): opts.reject=v; schedule())
	elif opts.method==8:
		var count:=number(palette_box,"まとめる色の数",opts.get("count",8),2,32,func(v): opts.count=int(v))
		button(palette_box,"まとめ直す",func(): opts.palette=Convert.palette(img,int(count.value)); highlighted=-1; rebuild_palette(); schedule())
		var ids: Array=[""]
		ids.append_array(ed.terrain_ids())
		var labels:=ids.duplicate()
		labels[0]="なし"
		for i in opts.palette.size():
			var entry: Dictionary=opts.palette[i]
			var row:=HBoxContainer.new()
			palette_box.add_child(row)
			var swatch:=Button.new()
			swatch.text="■"
			swatch.modulate=Color.from_string(entry.color,Color.WHITE)
			row.add_child(swatch)
			swatch.pressed.connect(func(): highlighted=i if highlighted!=i else -1; schedule())
			var edit:=ColorPickerButton.new()
			edit.color=swatch.modulate
			row.add_child(edit)
			edit.color_changed.connect(func(c): entry.color=c.to_html(false); swatch.modulate=c; schedule())
			if not terrain_only or height_too: number(row,"高さ",entry.height,-255,255,func(v): entry.height=v; schedule())
			option(row,"地形",labels,maxi(0,ids.find(entry.terrain)),func(j): entry.terrain=ids[j]; schedule())
		button(palette_box,"色を足す",func(): opts.palette.append({"color":"ffffff","height":0,"terrain":""}); rebuild_palette(); schedule())
		button(palette_box,"割り当てを保存",func(): save_palette(opts.palette))
		button(palette_box,"割り当てを読み込む",func():
			var arr:=load_palette()
			if not arr.is_empty():
				opts.palette=arr
				highlighted=-1
				rebuild_palette()
				schedule())

static func save_palette(entries: Array,path:=PRESET) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(entries))

static func load_palette(path:=PRESET) -> Array:
	if not FileAccess.file_exists(path): return []
	var value=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not value is Array: return []
	for e in value:
		if not e is Dictionary or not e.get("color") is String or not e.get("terrain") is String or not (typeof(e.get("height")) in [TYPE_FLOAT,TYPE_INT]): return []
		e.height=int(e.height)
	return value

func source_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or pick_stop<0 or pick_stop>=opts.legend.size(): return
	var dims:=Vector2(img.get_size())
	var scale_factor:=minf(source_view.size.x/dims.x,source_view.size.y/dims.y)
	var point:=Vector2i((event.position-(source_view.size-dims*scale_factor)/2)/scale_factor)
	if Rect2i(Vector2i.ZERO,img.get_size()).has_point(point):
		opts.legend[pick_stop]=img.get_pixelv(point).to_html(false)
		pick_stop=-1
		rebuild_palette()
		schedule()

func schedule() -> void:
	if pending: return
	pending=true
	refresh.call_deferred()

func terrain_result(sheet: Dictionary) -> Dictionary:
	var base: Dictionary=original[selected].duplicate(true)
	for i in sheet.influence.size():
		var w: float=sheet.influence[i]
		if w<=0 or sheet.terrain[i]=="": continue
		var cell: Vector2i=sheet.offset+Vector2i(i%sheet.size.x,i/sheet.size.x)
		var j: int=ed.layer_stack.local_index(base,cell)
		if j<0: continue
		if w>=0.5: base.terrain[j]=sheet.terrain[i]
		if height_too: base.heights[j]=lerpf(base.heights[j],sheet.heights[i],w)
		if selected>0: base.influence[j]=maxf(base.influence[j],w)
	base.has_terrain=base.terrain.count("")<base.terrain.size()
	return base

func refresh() -> void:
	pending=false
	if not active: return
	var l:=Convert.convert(ed,img,opts)
	var preview:=Image.create_empty(l.size.x,l.size.y,false,Image.FORMAT_RGBA8)
	for i in l.heights.size():
		var v: float=l.heights[i]/255
		preview.set_pixel(i%l.size.x,i/l.size.x,Color(v,v,v,l.influence[i]))
	result_view.texture=ImageTexture.create_from_image(preview)
	if opts.method==8 and highlighted>=0 and highlighted<opts.palette.size():
		var image:=img.duplicate() as Image
		var points:=PackedVector3Array()
		for e in opts.palette:
			var c:=Color.from_string(e.color,Color.BLACK)
			points.append(Vector3(c.r,c.g,c.b))
		for y in image.get_height():
			for x in image.get_width():
				var c:=img.get_pixel(x,y)
				if Convert.nearest(Vector3(c.r,c.g,c.b),points)==highlighted: image.set_pixel(x,y,c.lerp(Color.YELLOW,0.6))
		source_view.texture=ImageTexture.create_from_image(image)
	else: source_view.texture=ImageTexture.create_from_image(img)
	last=terrain_result(l) if terrain_only else l
	var items:=original.duplicate()
	if terrain_only: items[selected]=last
	else: items.insert(selected+1,last)
	ed.layer_stack._structure(ed,items,selected if terrain_only else selected+1,Rect2i(0,0,ed.map.width,ed.map.height))

func finish(apply: bool) -> void:
	if not active: return
	if pending and apply: refresh()
	active=false
	var s=ed.layer_stack
	var area:=Rect2i(0,0,ed.map.width,ed.map.height)
	s._structure(ed,original,selected,area)
	if apply:
		if terrain_only:
			var items:=original.duplicate()
			items[selected]=last
			s.structure_edit(ed,items,selected,area,title)
		else: s.insert(ed,last,selected+1,title)
	queue_free()
