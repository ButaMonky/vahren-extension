# TASK-061。実際のC++の筆へ入力し、仕様の数値・一筆の再現性・記録の範囲を照合する。
extends SceneTree

const SIZE := Vector2i(72,24)
const START := Vector2(8.5,10.5)
const STOP := Vector2(58.5,10.5)
var ok := 0
var ng := 0

func check(label: String, pass_value: bool) -> void:
	if pass_value: ok += 1
	else: ng += 1
	print("OK " if pass_value else "NG ",label)

func uniform(level: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(SIZE.x*SIZE.y)
	result.fill(level)
	return result

func index_of(x: int,y: int) -> int:
	return y*SIZE.x+x

func stroke(base: PackedInt32Array, options: Dictionary, selection := PackedFloat32Array()):
	var engine = ClassDB.instantiate("PaintNative")
	check("筆の開始：%s" % options.get("mode","標準"),engine.begin(SIZE,base,64,selection,options))
	return engine

func _initialize() -> void:
	if not ClassDB.class_exists("PaintNative"):
		check("C++のPaintNativeを読み込める",false)
	else:
		test_modes()
		test_edges()
		test_strokes()
	print("高さの筆のC++計算の試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

func center_result(base: int, options: Dictionary, weight := 1.0) -> int:
	var selection := PackedFloat32Array()
	selection.resize(SIZE.x*SIZE.y)
	selection.fill(weight)
	var engine = stroke(uniform(base),options,selection)
	engine.dab(START)
	var result: int = engine.get_heights()[index_of(8,10)]
	engine.end()
	return result

# 期待値は仕様の6式に元70/目標90/海面64/濃さ0.5を代入して求める。
func test_modes() -> void:
	for spec in [["normal",80],["lighten",80],["darken",70],["add",83],["subtract",57],["multiply",69]]:
		var opts := {"tool":"brush","mode":spec[0],"target":90,"diameter":3,"opacity":0.5,"hardness":1.0,"factor":0.5}
		check(spec[0]+"の結果＝%d" % spec[1],center_result(70,opts) == spec[1])
	check("比較（明）は下げず、比較（暗）は下げられる",center_result(70,{"mode":"lighten","target":50,"diameter":3,"opacity":0.5}) == 70 and center_result(70,{"mode":"darken","target":50,"diameter":3,"opacity":0.5}) == 60)
	for factor in [0.0,0.5,1.0,2.0,4.0]:
		var expected := roundi(64 + (50 - 64)*(1.0+(factor-1.0)*0.5))
		check("谷の乗算の倍率%.1f" % factor,center_result(50,{"mode":"multiply","diameter":3,"factor":factor,"opacity":0.5,"target":90}) == expected)
	check("加算は255に収まる",center_result(250,{"mode":"add","target":120,"diameter":3}) == 255)
	check("減算は0に収まる",center_result(5,{"mode":"subtract","target":120,"diameter":3}) == 0)
	check("不透明度と選択率は掛け合わせる",center_result(70,{"mode":"normal","target":110,"diameter":3,"opacity":0.5},0.5) == 80)
	check("選択量0は元の高さのまま",center_result(70,{"mode":"normal","target":110,"diameter":3},0.0) == 70)
	check("消しゴムはモードと描画高さを無視し0へ半分",center_result(70,{"tool":"eraser","mode":"add","target":110,"diameter":3,"opacity":0.5}) == 35)

func test_edges() -> void:
	var base := uniform(20)
	var opts := {"tool":"brush","diameter":11,"target":180,"mode":"normal","hardness":0.0,"opacity":1.0}
	var edge := index_of(12,10)
	var engine = stroke(base,opts)
	engine.dab(START)
	var first: PackedInt32Array = engine.get_heights().duplicate()
	check("硬さ0は中心180、縁は元より高く中心より低い",first[index_of(8,10)] == 180 and first[edge] > 20 and first[edge] < 180 and first[index_of(15,10)] == 20)
	for i in 9: engine.dab(START)
	check("初期の重ね塗りなしは1回と10回で全マス一致",first == engine.get_heights())
	engine.end()
	opts.incremental = true
	engine = stroke(base,opts)
	for i in 10: engine.dab(START)
	check("重ね塗りありは同じ縁のマスで10回の方が濃くなる",engine.get_heights()[edge] > first[edge] and engine.get_heights()[edge] <= 180)
	engine.end()
	opts.incremental = false
	for tool in ["pencil","ink","brush"]:
		opts.tool = tool
		opts.hardness = 1.0 if tool == "brush" else 0.0
		engine = stroke(base,opts)
		engine.dab(START)
		var points: PackedInt32Array = engine.get_heights()
		var crisp := true
		for y in SIZE.y:
			for x in SIZE.x:
				var covered := Vector2(x+0.5,y+0.5).distance_to(START) <= 5.5
				if points[index_of(x,y)] != (180 if covered else 20): crisp = false
		check(tool+"は硬い円の内外が0/1の重みで中間値なし",crisp)
		engine.end()

func test_strokes() -> void:
	var base := uniform(18)
	var opts := {"tool":"brush","mode":"normal","target":130,"diameter":8,"hardness":1.0,"spacing":10.0}
	var engine = stroke(base,opts)
	var dab_rect: Rect2i = engine.dab(START)
	var line_rect: Rect2i = engine.line(START,STOP)
	var count: int = engine.get_dab_count()
	var after: PackedInt32Array = engine.get_heights().duplicate()
	check("1押し・直線は変更した範囲を返す",dab_rect.has_point(Vector2i(8,10)) and line_rect.has_point(Vector2i(53,10)))
	var continuous := true
	for x in range(8,59):
		if after[index_of(x,10)] != 130: continuous = false
	check("50マス離れた2点の間がすべて途切れず塗られる",continuous)
	# 50 / (8マス × 10%) は62.5。始点と62回の間隔分、末端の補完は任意。
	check("直径の10%ごとに押す回数",count in [63,64])
	var patch: Dictionary = engine.end()
	var rect: Rect2i = patch.rect
	var old_values: PackedInt32Array = patch.before
	var new_values: PackedInt32Array = patch.after
	var changed_bounds := Rect2i()
	for i in after.size():
		if after[i] == base[i]: continue
		var c := Vector2i(i%SIZE.x,floori(float(i)/SIZE.x))
		changed_bounds = Rect2i(c,Vector2i.ONE) if not changed_bounds.has_area() else changed_bounds.merge(Rect2i(c,Vector2i.ONE))
	check("変更した四角とその中の2つのPackedArrayだけを記録",rect == changed_bounds and old_values.size() == rect.get_area() and new_values.size() == rect.get_area())
	check("元の記録を戻せば全マス一致し後の記録で塗り直せる",engine.apply_patch(after,SIZE,rect,old_values) == base and engine.apply_patch(base,SIZE,rect,new_values) == after)
	engine = stroke(base,opts)
	engine.dab(START)
	engine.line(START,STOP)
	check("同じ入力は全マスと押した回数が同一",after == engine.get_heights() and count == engine.get_dab_count())
	engine.end()
	# 任意の小数位置で入力が分割されても間隔の余りを次の区間へ持ち越す。
	engine = stroke(base,opts)
	engine.dab(START)
	var midway := START+Vector2(17.125,0)
	engine.line(START,midway)
	engine.line(midway,STOP)
	check("小数の中継点を加えても同じ線・同じ押下数",after == engine.get_heights() and count == engine.get_dab_count())
	engine.end()
	opts.spacing = 50.0
	engine = stroke(base,opts)
	engine.dab(START)
	engine.line(START,STOP)
	check("間隔50%は4マスごとで10%より押す数が減る",engine.get_dab_count() in [13,14] and engine.get_dab_count() < count)
	engine.end()
