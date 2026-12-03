# 台本の物の差し替えを、見本地図の橋と家で確かめる。
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const Loader := preload("res://scripts/data_loader.gd")
const Maps := preload("res://scripts/battle_map.gd")
const Tracks := preload("res://scripts/gimmick_object_tracks.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")

var ok := 0
var ng := 0


func check(label: String, condition: bool) -> void:
	if condition:
		ok += 1
	else:
		ng += 1
		print("NG ", label)


func _initialize() -> void:
	var data := Loader.load_all({"map": "maps/town_workshop.json", "squads": []})
	OldWater.block_in_catalog(data.terrains)
	var defs: Dictionary = data.objects
	defs["bridge_track_test"] = {"passable": true, "cells": [[0, 0]]}
	var map := Maps.new()
	map.setup(data.map, data.terrains, data.rules, defs)
	var bridge := map.object_by_event_name("水路の木橋")
	var home := map.object_by_event_name("広場の修繕中の家")
	var area: Rect2i = map.areas["木橋"]
	var track := Schema.make("object_change", 1.0, map)
	track.merge({"area": "木橋", "from": "bridge_wood", "to": "bridge_track_test"}, true)
	check("差し替え前に通れる", map.can_step(Vector2i(21,14), Vector2i(22,14), "foot"))
	check("時刻マーカーで差し替えの時刻を編集", Schema.marks(track)[0][2] == 1.0)
	Schema.set_mark_time(track, "object_change_at", 0, 1.5)
	check("編集した時刻を台本に反映", track.at == 1.5)
	var changed := Tracks.apply(map, track)
	check("橋の6マスを差し替える", changed.size() == 6 and changed.all(func(c): return area.has_point(c)))
	check("橋の足場がなくなり渡れない", not map.can_step(Vector2i(21,14), Vector2i(22,14), "foot"))
	check("名前から同じ設置物を引ける", is_same(bridge,map.object_by_event_name("水路の木橋")) and bridge.id == "bridge_track_test")
	check("区域外の家を変えない", home.id == "workshop_house")
	check("同じ差し替えを再度適用しても何も変えない", Tracks.apply(map,track).is_empty())
	var one := {"object": "広場の修繕中の家", "to": "workshop_house_damaged"}
	check("名前で指定した物を差し替える", not Tracks.apply(map,one).is_empty() and home.id == "workshop_house_damaged")
	check("戦闘用の体力枠が異なる変更は適用しない", Tracks.apply(map,{"object":"広場の修繕中の家","to":"workshop_house_rubble"}).is_empty() and home.id == "workshop_house_damaged")
	check("見つからない名前は変更なし", Tracks.apply(map,{"object":"未設定", "to":"workshop_house_rubble"}).is_empty())
	print("ギミックの物の差し替え：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
