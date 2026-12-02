# 見本の街を読み込み、道路・物・渡河と戦闘の初期配置まで確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const MapCheck := preload("res://scripts/map_check.gd")
const Tiles := preload("res://scripts/tileset.gd")
const Blend := preload("res://scripts/terrain_blend.gd")
var count := 0
var errors := 0

func check(label: String, passed: bool) -> void:
	count += 1
	if not passed: errors += 1
	print("OK " if passed else "NG ",label)

func _initialize() -> void:
	var stage := {"map":"maps/town_workshop.json","sides":{"0":{"role":"attack","dir":"west"},"1":{"role":"defend"}},
		"squads":[{"team":0,"leader":"soldier","troops":[{"type":"soldier","count":3}]},
			{"team":1,"leader":"soldier","troops":[{"type":"soldier","count":3}]}]}
	var data := Loader.load_all(stage)
	var map := BattleMap.new()
	map.setup(data.map,data.terrains,data.rules,data.objects)
	check("40×30 の見本地図の物がすべて開く", map.width == 40 and map.height == 30 and map.objects.size() == 218)
	var links := {}
	for obj in map.objects:
		if obj.id == "road":
			links[Vector2i(obj.x,obj.y)] = int(obj.link)
	check("十字・T字・角の道路", links[Vector2i(11,14)] == 15 and links[Vector2i(31,14)] == 7 and links[Vector2i(31,25)] == 12)
	check("時計塔の広場に石畳がある", map.decal_at[map.idx(Vector2i(16,10))].any(func(obj): return obj.id=="road_plaza"))
	var snowy := Vector2i(11,19)
	check("止まれの路面標示の上に雪がある", map.cover.get(map.idx(snowy))=="snow" and map.decal_at[map.idx(snowy)].any(func(obj): return obj.id=="stop_ja"))
	var tiles := Tiles.new()
	tiles.setup(data.tileset)
	tiles.apply_terrain_definitions(map.terrain_defs)
	var blend := Blend.new()
	blend.setup(map,tiles)
	var underneath: Image = blend.tile_for(snowy)
	var alternate := Vector2i(12,19)
	check("覆った路面の見た目が雪地と一致", underneath != null and underneath.get_data()==blend.tile_for(alternate).get_data())
	check("役所と同じ座標に浮く物を置ける", map.objects.any(func(obj): return obj.id=="ad_balloon" and map.object_lift(obj)==42 and Vector2i(obj.x,obj.y)==Vector2i(34,18)) and map.blocked[map.idx(Vector2i(34,18))]==1)
	var bridge: Rect2i = map.areas["木橋"]
	var walkable := true
	for x in range(21,25): walkable = walkable and map.can_step(Vector2i(x,14),Vector2i(x+1,14),"foot")
	check("橋を歩いて渡れる", walkable and bridge == Rect2i(22,14,3,2))
	check("木橋の設置物を名前で引ける", map.object_by_event_name("水路の木橋").get("id") == "bridge_wood")
	check("通常の家・壊れかけ・瓦礫を別々に置ける", map.object_by_event_name("広場の修繕中の家").get("id") == "workshop_house"
		and map.objects.any(func(ob): return ob.id == "workshop_house_damaged")
		and map.objects.any(func(ob): return ob.id == "workshop_house_rubble" and ob.def.passable))
	var regions := MapCheck.regions(map)
	var left: Rect2i = map.deploy[0].rect
	var right: Rect2i = map.deploy[1].rect
	check("攻め側と守り側が橋でつながる", regions[map.idx(left.get_center())]>=0 and regions[map.idx(left.get_center())]==regions[map.idx(right.get_center())])
	var sim := BattleSim.new()
	sim.setup(map,data.stage,data.units,data.rules,283001,data.gimmicks,data.effects,data.move_types)
	var placed := [0,0]
	for i in sim.pos.size():
		var team: int = sim.team[i]
		var cell := Vector2i(sim.pos[i].floor())
		if team==0 and left.has_point(cell) or team==1 and right.has_point(cell): placed[team] += 1
	check("試験戦闘で攻守4人ずつ出る", placed==[4,4])
	var reached := false
	for i in 680:
		sim.step()
		for j in sim.pos.size():
			if bridge.has_point(Vector2i(sim.pos[j].floor())): reached=true
		if reached: break
	check("通常の敵探索で兵が橋へ進む", reached)
	var restored := BattleMap.new()
	restored.setup(map.to_dict(),data.terrains,data.rules,data.objects)
	check("再読込で物・橋の名前・配置を保つ", restored.objects.size()==map.objects.size() and restored.areas==map.areas and restored.deploy==map.deploy)
	print("街の試験：成功 %d、失敗 %d" % [count-errors,errors])
	quit(int(errors>0))
