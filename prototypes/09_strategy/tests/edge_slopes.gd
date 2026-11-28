extends SceneTree

const Map:=preload("res://scripts/battle_map.gd")
var ok:=0
var ng:=0

func expect(label: String,truth: bool) -> void:
	if truth: ok+=1
	else:
		ng+=1
		print("NG ",label)

func _initialize() -> void:
	var m:=Map.new()
	var source:=Map.blank_dict(4,1)
	source.height=["000a0c02"]
	source.edge=["1000"]
	source.edges={"h":[[0,1],[1,2]]}
	source.version=2
	m.setup(source,{"grass":{"passable":true,"move_cost":10}},{"max_step":6,"uphill_cost":1},{})
	var b: Object=ClassDB.instantiate("BattleNative")
	b.set_map(4,1,m.heights,PackedByteArray([1,1,1,1]),PackedInt32Array([10,10,10,10]),PackedInt32Array([0,0,0,0]))
	b.set_rules({"max_step":6})
	b.set_traversal(m.borders.packed(4),PackedInt32Array([6,-1]),PackedInt32Array([12,-1]))
	b.begin(1)
	b.finish_setup()
	m.moves={"foot":{"max_drop":12}}
	for row in [[0,1,false,true],[1,2,false,false],[1,2,true,true],[2,3,false,true],[3,2,false,false],[3,2,true,true]]:
		var a:=Vector2i(row[0],0)
		var z:=Vector2i(row[1],0)
		var fly:=bool(row[2])
		expect("動き方別の境目 %s→%s"%[a,z],m.can_step(a,z,"fly" if fly else "foot")==row[3] and (not b.find_path(a,z,fly).is_empty())==row[3])
	b.set_traversal(m.borders.packed(4),PackedInt32Array([6,4]),PackedInt32Array([12,11]))
	expect("飛行に高さ上限を付ける",b.find_path(Vector2i.ZERO,Vector2i(1,0),true).is_empty() and not b.find_path(Vector2i(1,0),Vector2i.ZERO,true).is_empty())
	m.borders.horizontal.clear()
	m.visual_threshold=1
	m.heights[1]=2
	expect("旧岸・しきい値は見た目専用",m.looks_steep(Vector2i.ZERO,Vector2i.RIGHT) and m.can_step(Vector2i.ZERO,Vector2i.RIGHT,"foot"))
	m.visual_threshold=255
	expect("旧岸はしきい値より優先",m.looks_steep(Vector2i.ZERO,Vector2i.RIGHT))
	m.moves={"fly":{"max_step":5}}
	expect("下り省略時は上りと同じ",m.movement_limits("fly")==Vector2i(5,5))
	print("坂と崖の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
