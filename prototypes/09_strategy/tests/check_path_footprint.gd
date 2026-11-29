# 幅付きパスの最寄り測点を、全測点を順番に試す基準計算と照合する。
# はみ出し、交差、同距離、単精度で円周上になる点を含める。
extends SceneTree
const Footprint:=preload("res://scripts/editor/path_footprint.gd")
var passed:=0
var failed:=0

# 全マスの有無・測点・距離と、書き換え範囲の四角を一緒に照合する。
func compare(points:PackedVector2Array,extent:float,bounds:Rect2i,clip:=-1) -> void:
	var fp:=Footprint.new()
	fp.stations=points
	if clip<0:fp.raster(extent,bounds)
	else:fp.raster_clipped(extent,bounds,clip)
	var actual:Dictionary={}
	for i in fp.cells.size():actual[fp.cells[i]]=Vector2(fp.indices[i],fp.distances[i])
	var expected:Dictionary={}
	var expected_area:=Rect2i()
	for y in range(bounds.position.y,bounds.end.y):
		for x in range(bounds.position.x,bounds.end.x):
			var c:=Vector2i(x,y)
			var best:=INF
			for i in points.size():
				var delta:=(c-Vector2i(points[i].floor())).abs()
				if clip>=0 and maxi(delta.x,delta.y)>clip:continue
				var d:=points[i].distance_to(Vector2(c)+Vector2.ONE*.5)
				if d<=extent and d<best:
					best=d
					expected[c]=Vector2(i,d)
			if expected.has(c):
				var one:=Rect2i(c,Vector2i.ONE)
				expected_area=expected_area.merge(one) if expected_area.has_area() else one
	if expected==actual and actual.size()==fp.cells.size() and fp.area==expected_area:
		passed+=1
	else:
		failed+=1
		print("照合失敗 幅=",extent," 範囲=",bounds)
		for c in expected:
			if actual.get(c)!=expected[c]:
				print(c," 期待 ",expected[c]," 実測 ",actual.get(c));break

func _initialize() -> void:
	var bounds:=Rect2i(2,-3,17,25)
	compare([],6.,bounds)
	compare([Vector2(.5,.500001),Vector2(.5,.5)],12.,Rect2i(0,0,12,5))
	compare([Vector2(7.5,23.5000019)],7.,Rect2i(0,0,64,48))
	compare([Vector2(5.5,5.5),Vector2(5.5,5.5),Vector2(9.5,5.5),Vector2(5.5,9.5)],8.,bounds)
	var rng:=RandomNumberGenerator.new()
	rng.seed=107
	for n in 12:
		var points:=PackedVector2Array()
		for j in 40:points.append(Vector2(rng.randf_range(-8,27),rng.randf_range(-8,27)))
		compare(points,1.+n*.75,bounds)
		compare(points,1.+n*.75,bounds,2)
	print("パスの範囲：成功 %d、失敗 %d"%[passed,failed])
	quit(int(failed!=0))
