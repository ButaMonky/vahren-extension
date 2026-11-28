extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
var ok := 0
var ng := 0

func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else:
		ng += 1
		print("NG ",label)

func _initialize() -> void:
	var m := Map.new()
	var data := Map.blank_dict(5,1)
	var terrain := {"grass":{"passable":true,"move_cost":10}}
	var rules := {"max_step":6,"uphill_cost":1}
	m.setup(data,terrain,rules,{})
	var old := Map.dict_to_text(m.to_dict())
	m.setup(JSON.parse_string(old),terrain,rules,{})
	check("版1の保存は同じ",Map.dict_to_text(m.to_dict())==old and m.to_dict().version==1)
	data.version=2
	data.sea=80
	data["void"]=[[1,3]]
	m.setup(data,terrain,rules,{})
	var saved := m.to_dict()
	m.setup(JSON.parse_string(Map.dict_to_text(saved)),terrain,rules,{})
	check("区間と海面の往復",saved==m.to_dict() and m.sea==80 and m.is_void(Vector2i(2,0)))
	check("歩兵は穴を渡れない",m.find_path(Vector2i.ZERO,Vector2i(4,0),"foot").is_empty())
	check("飛行は渡り、穴の目的地は地面に移る",m.find_path(Vector2i.ZERO,Vector2i(4,0),"fly").size()==4 and m.nearest_land(Vector2i(3,0),"fly")==Vector2i(4,0))
	var b: Object=ClassDB.instantiate("BattleNative")
	b.set_map(5,1,PackedInt32Array([0,0,0,0,0]),PackedByteArray([1,2,2,2,1]),PackedInt32Array([10,10,10,10,10]),PackedInt32Array([0,0,0,0,0]))
	b.set_rules(rules)
	b.add_unit_type({"move":"fly","hp":10,"speed":3})
	var squad:int=b.add_squad(0,0,Vector2(3.5,0.5),Vector2.RIGHT)
	b.finish_setup()
	check("飛行部隊の初期配置",int(b.get_positions()[0].x)==4)
	b.order_move(squad,Vector2(1.5,0.5))
	for i in 180: b.step()
	check("飛行部隊の停止位置",not m.is_void(Vector2i(b.get_positions()[0])))
	print("版2の地図の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
