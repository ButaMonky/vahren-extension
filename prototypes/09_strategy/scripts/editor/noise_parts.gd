extends VBoxContainer

const TYPES:=["パーリン","フラクタル","リッジ","ボロノイ F1","ボロノイ F2","F2−F1","ワープノイズ","シンプレックス","値ノイズ","ビロー","ハイブリッド多重フラクタル","セルの値","白色ノイズ","直線グラデーション","円グラデーション","今の高さ","レイヤー","画像","曲線","段差","絶対値","反転","しきい値","","範囲を合わせる","島の形","台地","クレーター","ぼかし","ドメインワープ","浸食","タイル状にする","グループ"]
const MIX:=["標準","比較（明）","比較（暗）","加算","減算","乗算","最大","最小","平均"]
const PRESETS:={"なだらかな丘":[1,28],"山脈":[2,29],"島":[1,25],"群島":[7,22,25],"峡谷":[1,20,21],"台地（メサ）":[11,26],"砂丘":[6,28],"岩場":[5,3],"クレーター":[1,27],"川の流れる谷":[2,29,21],"段々畑":[1,19]}
var host
var items:=ItemList.new()
var details:=VBoxContainer.new()
var types:=OptionButton.new()
var selected:=0
var pending:=false
var preview_ms:=0.0
var store_path:="user://noise-parts.json"
var parts:Array=[]
var root_ground:=PackedInt32Array()

func setup(dialog) -> void:
	host=dialog
	root_ground=host.ed.map.heights
	parts=host.opts.get("parts",[]).duplicate(true)
	var presets:=OptionButton.new()
	presets.add_item("部品のプリセット")
	for title in PRESETS:presets.add_item(title)
	add_child(presets)
	presets.item_selected.connect(func(i):
		if i>0:apply_preset(presets.get_item_text(i)))
	items.custom_minimum_size=Vector2(0,110);items.fixed_icon_size=Vector2i(44,32)
	add_child(items)
	items.item_selected.connect(func(i):selected=i;fields())
	add_child(types)
	for i in TYPES.size():
		if TYPES[i]!="" and i!=32:types.add_item(TYPES[i],i)
	var bar:=HFlowContainer.new();add_child(bar)
	for action in ["追加","複製","削除","↑","↓","まとめ","展開","保存","読込"]:
		bar.add_child(host.ed._button(action,command.bind(action)))
	add_child(details)
	refresh(false)

func apply_preset(title:String) -> void:
	parts=[]
	for op in PRESETS[title]:parts.append({"op":op})
	if title=="群島":parts[1].amount=.42
	if title=="岩場":parts[1].blend=8
	selected=0
	refresh()

func command(action:String) -> void:
	match action:
		"保存":
			var f:=FileAccess.open(store_path,FileAccess.WRITE)
			if f:f.store_string(JSON.stringify({"parts":parts,"seed":host.opts.get("seed",1)}))
			return
		"読込":
			if not FileAccess.file_exists(store_path):return
			var data=JSON.parse_string(FileAccess.get_file_as_string(store_path))
			if not data is Dictionary or not data.get("parts") is Array:return
			parts=data.parts;host.opts.seed=int(data.get("seed",1))
		"追加":
			var row:Dictionary={"op":types.get_selected_id()}
			parts.append(row);selected=parts.size()-1
		"複製":
			if not parts.is_empty():parts.insert(selected+1,parts[selected].duplicate(true));selected+=1
		"削除":
			if not parts.is_empty():parts.remove_at(selected)
		"↑","↓":
			var dest:=clampi(selected+(-1 if action=="↑" else 1),0,parts.size()-1)
			if not parts.is_empty():parts.insert(dest,parts.pop_at(selected));selected=dest
		"まとめ":
			if selected>0:
				var children:=parts.slice(selected-1,selected+1)
				parts.remove_at(selected);selected-=1
				parts[selected]={"op":32,"children":children}
		"展開":
			if not parts.is_empty() and parts[selected].get("op")==32:
				var children:Array=parts.pop_at(selected).children
				parts=parts.slice(0,selected)+children+parts.slice(selected)
	refresh()

func capture(row:Dictionary,values:PackedFloat32Array,size:Vector2i,offset:=Vector2i.ZERO) -> void:
	row.bytes=Marshalls.raw_to_base64(values.to_byte_array())
	row.dim=[size.x,size.y];row.loc=[offset.x,offset.y]

func prepared(list:Array) -> Array:
	var result:Array=[]
	for row in list:
		var p:Dictionary=row.duplicate()
		var op:=int(p.get("op",1))
		if op==15 and not row.has("bytes"):
			var vals:=PackedFloat32Array(Array(root_ground))
			for i in vals.size():vals[i]/=255.0
			capture(row,vals,Vector2i(host.ed.map.width,host.ed.map.height))
		if op==16 and not row.has("bytes"):
			var layer:Dictionary=host.source[clampi(int(row.get("layer",host.index)),0,host.source.size()-1)]
			var vals:PackedFloat32Array=layer.heights.duplicate()
			for i in vals.size():vals[i]/=255.0
			capture(row,vals,layer.size,layer.offset)
		if row.has("bytes"):
			p.input=Marshalls.base64_to_raw(row.bytes).to_float32_array()
			p.input_size=Vector2i(row.dim[0],row.dim[1]);p.offset=Vector2i(row.loc[0],row.loc[1])
		if op==18:
			var shape=preload("../common/curve01.gd").new()
			if p.has("curve"):shape.from_dict(p.curve)
			var lut:=PackedFloat32Array();lut.resize(1025)
			for i in lut.size():lut[i]=shape.sample(i/1024.0)
			p.lut=lut
		if op==32:p.children=prepared(p.get("children",[]))
		result.append(p)
	return result

func render(pixels:Vector2i,world:Vector2i) -> Array:
	return host.ed.layer_stack.compositor().noise_stages(pixels,world,prepared(parts),int(host.opts.get("seed",1)))

func refresh(notify:=true) -> void:
	selected=clampi(selected,0,maxi(0,parts.size()-1))
	var start:=Time.get_ticks_usec()
	items.clear()
	var world:Vector2i=host.opts.get("layer_size",Vector2i(host.ed.map.width,host.ed.map.height))
	var size:=Vector2i(64,64)
	var stages:=render(size,world)
	for i in stages.size():
		var img:=Image.create_empty(size.x,size.y,false,Image.FORMAT_L8)
		var bytes:=PackedByteArray();bytes.resize(size.x*size.y)
		var values:PackedFloat32Array=stages[i]
		for k in bytes.size():bytes[k]=roundi(values[k]*255)
		img.set_data(size.x,size.y,false,Image.FORMAT_L8,bytes)
		items.add_item(TYPES[int(parts[i].get("op",1))],ImageTexture.create_from_image(img))
	if not parts.is_empty():items.select(selected)
	preview_ms=(Time.get_ticks_usec()-start)/1000.0
	fields()
	if notify:
		host.opts.parts=parts
		host.queued=true

func schedule() -> void:
	if pending:return
	pending=true
	call_deferred("flush_preview")

func flush_preview() -> void:
	pending=false
	refresh()

func fields() -> void:
	for child in details.get_children():details.remove_child(child);child.queue_free()
	if parts.is_empty():return
	var row:Dictionary=parts[selected]
	var op:int=row.get("op",1)
	var eye:=CheckButton.new();eye.text="有効";eye.button_pressed=row.get("visible",true)
	details.add_child(eye)
	eye.toggled.connect(func(v):row.visible=v;schedule())
	var blend:=OptionButton.new()
	for s in MIX:blend.add_item(s)
	blend.select(row.get("blend",0));host.ed._height_ui._row(details,"合わせ方",blend)
	blend.item_selected.connect(func(i):row.blend=i;schedule())
	for spec in [["不透明度","alpha",0,1,1,.05],["マスクの段（−1でなし）","mask",-1,selected-1,-1,1],["種","seed",0,2147483647,0,1],["大きさ","scale",1,4096,32,1],["強さ／境界","amount",0,1,.5,.01],["段数","steps",2,256,5,1],["クレーター数","count",0,256,5,1],["半径","radius",1,256,6,1],["ワープ量","warp",0,128,2,.1],["ワープの段","source",-1,selected-1,-1,1],["浸食回数","iterations",1,256,8,1],["レイヤー番号","layer",0,host.source.size()-1,host.index,1]]:
		var key:String=spec[1]
		if (key=="layer" and op!=16) or (key=="steps" and op!=19) or (key=="count" and op!=27) or (key=="radius" and op not in [27,28]) or (key=="iterations" and op!=30) or (key in ["warp","source"] and op!=29):continue
		var field:SpinBox=host.ed._spin(spec[2],spec[3],row.get(key,spec[4]));field.step=spec[5]
		host.ed._height_ui._row(details,spec[0],field)
		field.value_changed.connect(func(v):
			row[key]=v
			if key=="layer":row.erase("bytes")
			schedule())
	if op==25:
		var square:=CheckButton.new();square.text="四角い島";square.button_pressed=row.get("square",false);details.add_child(square)
		square.toggled.connect(func(v):row.square=v;schedule())
	if op==18:
		var chart=preload("curve_editor.gd").new()
		if row.has("curve"):chart.curve.from_dict(row.curve)
		details.add_child(chart);chart.changed.connect(func():row.curve=chart.curve.to_dict();schedule())
	if op==17:details.add_child(host.ed._button("画像を選ぶ",load_image.bind(row)))

func load_image(row:Dictionary) -> void:
	var d:=FileDialog.new()
	d.access=FileDialog.ACCESS_FILESYSTEM;d.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	d.filters=PackedStringArray(["*.png,*.jpg,*.webp ; 画像"])
	host.add_child(d)
	d.file_selected.connect(func(path):
		var image:=Image.load_from_file(path)
		if image==null or image.is_empty():return
		var values:=PackedFloat32Array()
		for y in image.get_height():
			for x in image.get_width():values.append(image.get_pixel(x,y).get_luminance())
		capture(row,values,image.get_size());schedule())
	d.visibility_changed.connect(func():if not d.visible:d.queue_free())
	d.popup_centered_ratio(.6)
