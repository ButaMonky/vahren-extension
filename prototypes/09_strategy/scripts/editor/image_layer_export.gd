extends RefCounted

static func choose(ed) -> void:
	if ed.map==null: return
	var d:=ConfirmationDialog.new()
	d.title="高さを画像に書き出す"
	var box:=VBoxContainer.new()
	d.add_child(box)
	var source:=OptionButton.new()
	for v in ["重ねた結果","選んでいるレイヤー"]: source.add_item(v)
	var format:=OptionButton.new()
	for v in ["16ビット白黒 PNG","8ビット白黒 PNG","地形の色 PNG"]: format.add_item(v)
	var stretch:=CheckButton.new()
	stretch.text="最低から最高まで伸ばす"
	var alpha:=CheckButton.new()
	alpha.text="影響度を透明さにする"
	for node in [source,format,stretch,alpha]: box.add_child(node)
	d.confirmed.connect(func(): file_picker(ed,source.selected==0,format.selected,stretch.button_pressed,alpha.button_pressed))
	ed.add_child(d)
	d.visibility_changed.connect(func(): if not d.visible: d.queue_free())
	d.popup_centered()

static func file_picker(ed,merged: bool,format: int,stretch: bool,alpha: bool) -> void:
	var f:=FileDialog.new()
	f.file_mode=FileDialog.FILE_MODE_SAVE_FILE
	f.access=FileDialog.ACCESS_FILESYSTEM
	f.filters=PackedStringArray(["*.png ; PNG"])
	f.current_file="height.png"
	f.file_selected.connect(func(path):
		if write(ed,path,merged,format,stretch,alpha)!=OK: ed._message("画像を書き出せませんでした"))
	ed.add_child(f)
	f.visibility_changed.connect(func(): if not f.visible: f.queue_free())
	f.popup_centered_ratio(0.7)

static func write(ed,path: String,merged: bool,format: int,stretch: bool,alpha: bool) -> Error:
	var s=ed.layer_stack
	s.sync_background()
	var l: Dictionary=s.layers[s.selected]
	if merged:
		l={"size":Vector2i(ed.map.width,ed.map.height),"heights":ed.map.heights,"terrain":ed.map.terrain,"influence":PackedFloat32Array()}
	if format!=2: return preload("height_png.gd").save_height(path,l,16 if format==0 else 8,alpha,stretch)
	var img:=Image.create_empty(l.size.x,l.size.y,false,Image.FORMAT_RGBA8)
	for i in l.terrain.size():
		var c:=Color.from_string(ed.data.terrains.get(l.terrain[i],{}).get("color","#808080"),Color.GRAY)
		if alpha and not l.influence.is_empty(): c.a=l.influence[i]
		img.set_pixel(i%l.size.x,i/l.size.x,c)
	return img.save_png(path)
