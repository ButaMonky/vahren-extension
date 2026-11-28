extends SceneTree
var ok:=0
var ng:=0
func expect(label: String,good: bool) -> void:
	if good:ok+=1
	else: ng+=1; print("NG ",label)

func _initialize() -> void:
	var engine: Object=ClassDB.instantiate("LayerNative")
	var size:=Vector2i(32,32)
	var h:=PackedFloat32Array()
	h.resize(1024)
	for y in 32:
		for x in 32:h[y*32+x]=40+x*2+absi(y-16)
	var o:={"seed":423,"radius":1}
	var a:PackedFloat32Array=engine.filter_heights(6,size,h,o,0,2000)
	var b:PackedFloat32Array=engine.filter_heights(6,size,h,o,0,2000)
	expect("同じ種の結果",a==b)
	var sum:=0.0
	var center_deeper:=false
	for i in a.size():
		sum+=a[i]-h[i]
		if i/32==16 and i%32>4 and a[i]<h[i]:center_deeper=true
	expect("削った土と堆積の量",absf(sum)<0.2)
	expect("水が流れる谷が深くなる",center_deeper)
	var heat:PackedFloat32Array=engine.filter_heights(7,Vector2i(5,1),PackedFloat32Array([10,10,170,10,10]),{"threshold":6},0,100)
	var steep:=0.0
	for i in range(1,5):steep=maxf(steep,absf(heat[i]-heat[i-1]))
	expect("熱で急斜面が崩れる",steep<=6.001)
	print("浸食計算の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
