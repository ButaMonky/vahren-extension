extends VBoxContainer

const TYPES:=["パーリン","フラクタル","リッジ","ボロノイ F1","ボロノイ F2","F2−F1","ワープノイズ","シンプレックス","値ノイズ","ビロー","ハイブリッド多重フラクタル","セルの値","白色ノイズ","直線グラデーション","円グラデーション","今の高さ","レイヤー","画像","曲線","段差","絶対値","反転","しきい値","","範囲を合わせる","島の形","台地","クレーター","ぼかし","ドメインワープ","浸食","タイル状にする","グループ"]
const MIX:=["標準","比較（明）","比較（暗）","加算","減算","乗算","最大","最小","平均"]
# 地形ごとの部品と設定。単純な段は番号、個別の設定がある段は辞書で表す。
const PRESETS := {
	"なだらかな丘":[1,28], "山脈":[2,29], "島":[1,25], "群島":[7,{"op":22,"amount":.42},25],
	"峡谷":[1,20,21], "台地（メサ）":[11,26], "砂丘":[6,28], "岩場":[5,{"op":3,"blend":8}],
	"クレーター":[1,27], "川の流れる谷":[2,29,21], "段々畑":[1,19], "平原の起伏":[0],
	"海岸段丘":[13,{"op":19,"steps":5},{"op":29,"warp":12}],
	"カルデラ":[14,{"op":18,"curve":{"points":[[0,0,true],[.38,.15,true],[.63,1,true],[.82,.23,true],[1,.18,true]]}}],
	"すり鉢盆地":[14,21,{"op":2,"blend":5,"alpha":.25}],
	"溶岩の岩棚":[11,{"op":19,"steps":4},{"op":5,"blend":4,"alpha":.22}],
	"環礁":[14,{"op":18,"curve":{"points":[[0,0,true],[.24,0,true],[.38,1,true],[.54,.06,true],[1,0,true]]}},{"op":1,"blend":5}],
	"分水嶺":[5,24,21,{"op":18,"curve":{"points":[[0,0,true],[.75,.1,true],[1,1,true]]}}],
	"風紋":[13,{"op":18,"curve":{"points":[[0,0,true],[.12,.8,true],[.25,0,true],[.37,.8,true],[.5,0,true],[.62,.8,true],[.75,0,true],[.87,.8,true],[1,0,true]]}},{"op":29,"warp":9}],
	"円形の棚田":[14,{"op":19,"steps":7}],
	"礫原":[12,{"op":28,"radius":1,"alpha":.55},{"op":1,"blend":8,"alpha":.45}],
	"傾いた台地":[13,{"op":26,"amount":.65},{"op":10,"blend":5,"alpha":.45}],
	"湿地の窪み":[8,{"op":18,"curve":{"points":[[0,.05,true],[.3,.08,true],[.55,.65,true],[1,.75,true]]}}],
	"岩の散る草原":[{"op":3,"octaves":1},{"op":18,"curve":{"points":[[0,1,true],[.16,.85,true],[.27,.13,true],[1,.1,true]]}},{"op":1,"blend":8,"alpha":.32}],
	"片裾の丘":[14,{"op":13,"blend":5},{"op":1,"blend":5,"alpha":.3}],
	"孤立峰":[14,{"op":2,"blend":5,"alpha":.65}],
	"柱状節理":[11,{"op":19,"steps":6},{"op":5,"octaves":1,"blend":5,"alpha":.55}],
	"二重火口":[14,{"op":18,"curve":{"points":[[0,.04,true],[.18,.1,true],[.3,.9,true],[.49,.22,true],[.69,.75,true],[.84,.1,true],[1,.05,true]]}}],
	"溶岩ドーム":[14,{"op":18,"curve":{"points":[[0,.02,true],[.22,.04,true],[.4,.7,true],[.75,.97,true],[1,1,true]]}},{"op":9,"blend":4,"alpha":.08}],
	"断層崖":[13,{"op":18,"curve":{"points":[[0,0,true],[.46,.13,true],[.5,.82,true],[1,1,true]]}},{"op":10,"blend":5,"alpha":.28}],
	"砂州の海岸":[13,{"op":18,"curve":{"points":[[0,.7,true],[.22,.45,true],[.4,.02,true],[.49,.56,true],[.58,.04,true],[.72,.36,true],[.84,0,true],[1,0,true]]}},{"op":29,"warp":14}],
	"湖心島":[14,{"op":18,"curve":{"points":[[0,.65,true],[.27,.6,true],[.46,.04,true],[.72,.04,true],[.84,.48,true],[1,.86,true]]}}],
	"入り江":[13,{"op":7,"blend":8,"alpha":.85},{"op":18,"curve":{"points":[[0,0,true],[.38,.03,true],[.5,.12,true],[.63,.72,true],[1,1,true]]}}],
	"蛇行河川":[13,{"op":18,"curve":{"points":[[0,.85,true],[.4,.76,true],[.48,.04,true],[.52,.04,true],[.6,.76,true],[1,.85,true]]}},{"op":29,"warp":22}],
	"網状の谷":[{"op":5,"octaves":1},{"op":18,"curve":{"points":[[0,0,true],[.04,.08,true],[.19,.8,true],[1,.92,true]]}}],
	"干潟の水路":[9,{"op":18,"curve":{"points":[[0,0,true],[.07,.09,true],[.18,.46,true],[.4,.64,true],[1,.78,true]]}},{"op":29,"warp":8}],
}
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
# 実寸と縮小下見で直前の曲線の入力を一枚ずつ持つ。
var curve_fields:Array[Dictionary]=[{},{}]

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
	items.custom_minimum_size=Vector2(0,182);items.fixed_icon_size=Vector2i(80,54)
	add_child(items)
	items.item_selected.connect(func(i):selected=i;fields())
	add_child(types);types.hide()
	for i in TYPES.size():
		if TYPES[i]!="" and i!=32:types.add_item(TYPES[i],i)
	var bar:=HFlowContainer.new();add_child(bar)
	bar.add_child(host.ed._button("＋ 部品を追加",open_gallery))
	for action in ["複製","削除","↑","↓","まとめ","展開","保存","読込"]:
		bar.add_child(host.ed._button(action,command.bind(action)))
	add_child(details)
	refresh(false)

# かんたんと詳細の両方で、同じ地形の部品を独立した配列に展開する。
static func preset_stages(title:String) -> Array:
	var stages:Array=[]
	for stage in PRESETS[title]:
		stages.append(stage.duplicate(true) if stage is Dictionary else {"op":stage})
	return stages

func apply_preset(title:String) -> void:
	parts=preset_stages(title)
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
			var shape=preload("repeat_curve.gd").new()
			if p.has("curve"):shape.from_dict(p.curve)
			var lut:=PackedFloat32Array();lut.resize(1025)
			for i in lut.size():lut[i]=shape.sample(i/1024.0)
			p.lut=lut
		if op==32:p.children=prepared(p.get("children",[]))
		if op==28 and not is_equal_approx(float(p.get("radius",2)),roundf(p.get("radius",2))):
			# ひとつ前の段を同じ入力にし、隣り合う半径の結果を補間する。
			var radius:=float(p.radius)
			var low:=result.duplicate();low.append({"op":28,"radius":floori(radius)})
			var high:=result.duplicate();high.append({"op":28,"radius":ceili(radius)})
			low.append({"op":32,"children":high,"alpha":radius-floorf(radius)})
			p.op=32;p.children=low
		result.append(p)
	return result

func render(pixels:Vector2i,world:Vector2i) -> Array:
	return host.ed.layer_stack.compositor().noise_stages(pixels,world,prepared(parts),int(host.opts.get("seed",1)))

# 末尾の曲線だけを変えたときは、直前の段を同じ補間表で変換する。
func final_field(pixels:Vector2i,world:Vector2i) -> PackedFloat32Array:
	if parts.is_empty():
		var empty_field:=PackedFloat32Array()
		empty_field.resize(pixels.x*pixels.y)
		return empty_field
	var last:Dictionary=parts.back()
	if parts.size()<2 or last.size()!=2 or last.get("op")!=18 or not last.has("curve"):
		return render(pixels,world).back()
	var prefix:Array=parts.slice(0,-1)
	var key:Array=[pixels,world,int(host.opts.get("seed",1)),prefix]
	var cache:Dictionary=curve_fields[0 if pixels==world else 1]
	if cache.get("key")!=key:
		var stages:=render(pixels,world)
		cache.key=key.duplicate(true)
		cache.base=stages[-2]
		cache.field=stages[-1]
	elif cache.curve!=last.curve:
		var lut:PackedFloat32Array=prepared([last])[0].lut
		var base:PackedFloat32Array=cache.base
		var field:=PackedFloat32Array()
		field.resize(base.size())
		for i in field.size():
			var t:=base[i]*(lut.size()-1)
			var j:=mini(int(t),lut.size()-2)
			field[i]=lerpf(lut[j],lut[j+1],t-j)
		cache.field=field
	else:
		return cache.field
	cache.curve=last.curve.duplicate(true)
	return cache.field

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
		var op:=int(parts[i].get("op",1))
		items.add_item(TYPES[op]+"　"+describe(op),ImageTexture.create_from_image(img))
	if not parts.is_empty():items.select(selected)
	preview_ms=(Time.get_ticks_usec()-start)/1000.0
	fields()
	if notify:
		host.opts.parts=parts
		host.schedule()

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
	details.add_child(host.ed.make_note(describe(op)))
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
		var field:SpinBox=host.ed._spin(spec[2],spec[3],row.get(key,spec[4]));field.step=.1 if key=="radius" else spec[5];field.value=row.get(key,spec[4])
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

func describe(i:int) -> String:
	return ["大きな起伏を作ります。","細かい起伏を重ねます。","とがった稜線を作ります。","近い中心からの距離を使います。","2番目の中心までの距離を使います。","領域の境を強調します。","起伏の位置をゆがめます。","なめらかに変化する模様です。","点の値を滑らかにつなぎます。","丸く膨らむ丘を作ります。","高さに応じて細部を重ねます。","区域ごとに一定の値を使います。","マスごとに独立した値を選びます。","端から端へ傾けます。","中心から外へ低くします。","今見える地図の高さを使います。","選んだレイヤーを読みます。","画像の明るさを高さにします。","曲線で高さを置き換えます。","高さを階段状にします。","中央の高さからの距離を使います。","高低を逆転します。","しきい値で二分します。","","最低と最高の間に広げます。","外周を下げて島にします。","上部を平らにします。","丸いくぼみと縁を作ります。","近くのマスをなじませます。","前の段の模様をゆがめます。","急な斜面を削ります。","繰り返しても縁がつながります。","複数の段をまとめます。"][i]

func open_gallery() -> void:
	var dialog:=AcceptDialog.new();dialog.title="追加する部品"
	dialog.unresizable=false
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	dialog.add_child(scroll)
	var grid:=HFlowContainer.new();grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(grid)
	var size:=Vector2i(88,54)
	for i in types.item_count:
		var op:=types.get_item_id(i)
		var sample_parts:Array=[{"op":1,"scale":18},{"op":op}]
		var rendered:Array=host.ed.layer_stack.compositor().noise_stages(size,Vector2i(96,80),prepared(sample_parts),1)
		var bytes:=PackedByteArray();bytes.resize(size.x*size.y)
		for j in bytes.size():bytes[j]=roundi(rendered.back()[j]*255)
		var b:=Button.new();b.text=TYPES[op];b.tooltip_text=describe(op)
		b.icon=ImageTexture.create_from_image(Image.create_from_data(size.x,size.y,false,Image.FORMAT_L8,bytes))
		b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP;grid.add_child(b)
		b.pressed.connect(func():types.select(i);command("追加");dialog.queue_free())
	dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free)
	host.add_child(dialog)
	dialog.popup_centered(Vector2i(950,620).min(host.size-Vector2i(24,48)))
