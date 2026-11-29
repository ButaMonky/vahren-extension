# 一時ライブラリで世界・地図の優先順と戦闘への反映を確かめる。
# 同梱地図は、従来の定義・地形・高さ・岸を変更していないか全マス比較する。
extends RefCounted

const Store := preload("res://scripts/terrain_world.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")


# 試験用ルート以外の定義や素材台帳には書き込まない。
static func run(_ed,check:Callable) -> void:
	var root:=OS.get_temp_dir().path_join("vahren-world-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	var data:=Loader.load_all()
	var common:Dictionary=data.terrains
	var original:Dictionary=common.magma.duplicate(true)
	var safe:=original.duplicate(true)
	safe.effects=[]
	safe.cost=10
	safe.tile="magma"
	var hot:=safe.duplicate(true)
	hot.effects=[{"id":"burn","stacks":1}]
	check.call("同じタイルの地形を世界に保存",Store.save("東","magma",safe,root)=="" and Store.save("東","hot_magma",hot,root)=="")
	check.call("別世界の同じIDを独立して保存",Store.save("西","magma",{"name":"西の溶岩","cost":40},root)=="")
	check.call("地形のある世界を列挙",Store.worlds(root).has("東") and Store.worlds(root).has("西"))
	check.call("共通の定義を保ち、各世界の値を優先",Store.resolve(common,"西",root).magma.name=="西の溶岩" and Store.resolve(common,"東",root).magma.effects.is_empty() and common.magma==original)
	check.call("並び順を保存して再読込",Store.reorder("東",["hot_magma","magma"],root)=="" and Store.resolve(common,"東",root).keys()[0]=="hot_magma")
	check.call("不正な世界名・地形IDを書き込まない",not Store.save("../outside","grass",safe,root).is_empty() and not Store.save("東","../invalid",safe,root).is_empty())
	var raw:=Map.blank_dict(12,6)
	raw.world="東"
	raw.terrain_palette={"a":"magma","b":"hot_magma"}
	raw.terrain.fill("aaaaaabbbbbb")
	raw.terrain_overrides={"magma":{"cost":17,"tags":["地図"]}}
	var battle_map:=Map.new()
	battle_map.setup(raw,common,data.rules,data.objects,root)
	check.call("共通・世界・地図の順に重ねる",battle_map.terrain_defs.magma.cost==17 and battle_map.terrain_defs.magma.tags==["地図"] and battle_map.terrain_defs.magma.effects.is_empty())
	var troops:=[]
	for row in [[0,1.5],[1,10.5]]:
		troops.append({"team":row[0],"leader":"soldier","x":row[1],"y":2.5,"facing":[1,0],"troops":[],"hold":true})
	var sim:=Sim.new()
	sim.setup(battle_map,{"squads":troops},data.units,data.rules,7,[],data.effects,data.move_types)
	sim.set_auto(0,false)
	sim.set_auto(1,false)
	for i in 60:sim.step()
	var burning:PackedInt32Array=sim.native.get_unit_effects(1)
	check.call("実戦の同じ絵の溶岩で複製側の兵だけが燃えて体力を失う",sim.native.get_unit_effects(0).is_empty() and sim.hp[0]==sim.max_hp[0] and not burning.is_empty() and sim.effect_ids[burning[0]]=="burn" and sim.hp[1]<sim.max_hp[1])
	check.call("世界の上書き削除で共通定義が戻る",Store.remove("東","magma",root)=="" and Store.resolve(common,"東",root).magma==original)
	var path:=root.path_join("東").path_join(Store.FILE)
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string("broken")
	f.close()
	check.call("読み込めない地形定義を保存で上書きしない",Store.save("東","magma",safe,root)!="" and FileAccess.get_file_as_string(path)=="broken")
	_old_maps(data,root,check)
	for world in ["東","西"]:
		DirAccess.remove_absolute(root.path_join(world).path_join(Store.FILE))
		DirAccess.remove_absolute(root.path_join(world))
	DirAccess.remove_absolute(root)


# 新しい読み込み結果と、ファイルから直接復元した従来の定義・三つの格子を照合する。
static func _old_maps(data:Dictionary,root:String,check:Callable) -> void:
	var total:=0
	var unchanged:=true
	var baseline:=Loader.EffectData.terrains_v2(data.terrains)
	for file in DirAccess.get_files_at("res://data/maps"):
		if not file.ends_with(".json"):continue
		var raw:Dictionary=Loader.load_json("res://data/maps/"+file)
		var map:=Map.new()
		map.setup(raw,data.terrains,data.rules,data.objects,root)
		total+=1
		unchanged=unchanged and map.terrain_defs==baseline and map.width==raw.size[0] and map.height==raw.size[1]
		for y in map.height:
			var edges:String=raw.edge[y] if y<raw.get("edge",[]).size() else ""
			for x in map.width:
				var i:=y*map.width+x
				unchanged=unchanged and map.terrain[i]==raw.terrain_palette[raw.terrain[y][x]] and map.heights[i]==raw.height[y].substr(x*2,2).hex_to_int() and map.edge[i]==(int(edges[x]) if x<edges.length() else 0)
	check.call("同梱地図%d件の地形定義・全マスの地形・高さ・岸は従来と一致"%total,total==12 and unchanged)
