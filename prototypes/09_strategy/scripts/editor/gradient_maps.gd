# 高さグラデーションの帯を0～256の257標本で持つ。
# 各見本は地図へ適用するものと同じ表から作る。
extends OptionButton

# 高さは等間隔の地点に置く。第3要素がある地形では次の地点まで段を保つ。
const MAPS := [
	["黒から白",[0,256]], ["白から黒",[256,0]],
	["緩やかに登る坂",[0,12,48,116,256]], ["頂上で緩む坂",[0,139,207,243,256]],
	["中腹が急な坂",[0,20,128,235,256]], ["中腹が平らな坂",[0,104,128,152,256]],
	["低い丘",[16,44,92,44,16]], ["丸い丘",[0,36,145,230,256,230,145,36,0]],
	["三角の山",[0,256,0]], ["尖った峰",[0,12,64,256,64,12,0]],
	["手前に山頂",[0,256,160,74,0]], ["奥に山頂",[0,74,160,256,0]],
	["双耳峰",[0,90,245,170,256,100,0]], ["三連峰",[0,190,56,256,48,206,0]],
	["平頂の山",[0,140,256,256,256,140,0]], ["片側が崖の山",[0,75,150,225,256,12,0]],
	["深い谷",[256,0,256]], ["広い谷底",[256,96,12,12,12,96,256]],
	["狭い渓谷",[240,225,190,0,190,225,240]], ["二つの谷",[236,32,166,12,236]],
	["河岸と川床",[196,184,105,28,28,105,184,196]], ["浅いくぼ地",[148,130,92,130,148]],
	["火口壁",[8,100,256,68,52,68,256,100,8]], ["高原の盆地",[224,224,136,108,136,224,224]],
	["二段の崖",[0,128,256],true], ["四段の階段",[0,85,170,256],true],
	["八段の階段",[0,36,73,109,146,182,219,256],true],
	["下りの段丘",[240,176,112,48,8],true], ["切り立つ台地",[32,32,224,224,224,32,32],true],
	["掘割",[210,210,36,36,210,210],true], ["階段ピラミッド",[0,80,165,256,165,80,0],true],
	["積み重なる浜堤",[0,92,44,148,76,204,112,256]], ["砂紋",[28,118,28,118,28,118,28]],
	["連なる三角波",[0,256,0,256,0,256,0]], ["山と小丘の反復",[0,256,0,108,0,256,0,108,0]],
	["のこぎりの尾根",[0,110,236,0,110,236,0,110,236,0]],
	["交互の高台",[32,215,32,215,32,215],true], ["細い堤防",[32,32,32,212,32,32,32]],
	["溶岩の流れ跡",[42,172,68,205,184,60,114,32]], ["低地から高原へ",[0,22,52,52,188,220,220]],
]
static var _tables:Dictionary={}
var workbench
var ends:=Vector2i(-1,-1)

# 高さと地形の勾配で同じ座標・形・反復・曲線を使う。
static func fraction(point:Vector2, start:Vector2, end:Vector2, options:Dictionary) -> float:
	var direction := end - start
	var relative := point - start
	var length_sq := direction.length_squared()
	if length_sq <= 0.0: return 0.0
	var t := relative.dot(direction) / length_sq
	match options.get("gradient_shape", "linear"):
		"bilinear": t = absf(t)
		"radial": t = sqrt(relative.length_squared() / length_sq)
		"square": t = maxf(absf(t), absf(relative.cross(direction) / length_sq))
	match options.get("repeat_mode", "none"):
		"saw":
			var part := fposmod(t, 1.0)
			t = 1.0 if t > 0.0 and is_zero_approx(part) else part
		"triangle": t = 1.0 - absf(fposmod(t, 2.0) - 1.0)
		_: t = clampf(t, 0.0, 1.0)
	if options.get("reverse", false): t = 1.0 - t
	if options.get("gradient_curve") != null and options.get("gradient_curved", true):
		t = options.gradient_curve.sample(t)
	return t

# 下見も選択結果も同じ番号で読み出す。先頭はこれまでの描画高さから背景高さ。
func setup(ui,selected_map:int) -> void:
	workbench=ui
	name="GradientMap"
	fit_to_longest_item=false
	text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	add_item("描画の高さ → 背景の高さ")
	for i in MAPS.size():add_icon_item(strip(height_bytes(table(i+1))),MAPS[i][0])
	select(clampi(selected_map,0,item_count-1))
	get_popup().max_size.y=520
	_update_ends()

# 二つの描画色を交換したときも先頭の帯に現在の高さを表示する。
func _process(_delta:float) -> void:
	if is_visible_in_tree():_update_ends()

func _update_ends() -> void:
	var current:=Vector2i(workbench.foreground_height,workbench.background_height)
	if ends==current:return
	ends=current
	var values:=PackedByteArray();values.resize(256)
	for i in 256:values[i]=roundi(lerpf(ends.x,ends.y,i/255.0))
	set_item_icon(0,strip(values))

# 通常の帯は標本の間を補間し、段状の帯は各段の幅を等しくする。
static func table(id:int) -> PackedInt32Array:
	if id<=0 or id>MAPS.size():return PackedInt32Array()
	if _tables.has(id):return _tables[id]
	var spec:Array=MAPS[id-1]
	var heights:Array=spec[1]
	var values:=PackedInt32Array();values.resize(257)
	for i in 257:
		if spec.size()>2:
			values[i]=heights[mini(heights.size()-1,i*heights.size()/257)]
		else:
			var along:=i*(heights.size()-1)/256.0
			var left:=floori(along)
			values[i]=roundi(lerpf(heights[left],heights[mini(left+1,heights.size()-1)],along-left))
	_tables[id]=values
	return values

# 地図と白黒画像の保存範囲は0～255。帯の白端256だけを255として表示・確定する。
static func height_bytes(values:PackedInt32Array) -> PackedByteArray:
	var pixels:=PackedByteArray()
	pixels.resize(256)
	for i in 256:pixels[i]=mini(255,values[roundi(i*256./255.)])
	return pixels

# 幅の狭い道具欄でも名前と白黒の変化を一緒に読める幅にする。
static func strip(values:PackedByteArray) -> ImageTexture:
	var image:=Image.create_from_data(256,1,false,Image.FORMAT_L8,values)
	image.resize(82,16,Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
