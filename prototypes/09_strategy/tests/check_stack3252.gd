# 戦闘で物を積み直した時の通行・土台・地面の絵を従来の計算と照合する。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")


func _initialize() -> void:
	var m := Map.new()
	m.width = 96
	m.height = 96
	m._auto_frozen = true
	var defs := [
		{"passable":false, "cells":[[0,0],[0,1]]},
		{"passable":true, "move_cost":305.0},
		{"walkable":true, "height":8, "cells":[[0,0],[1,0],[2,0]], "move_cost":22},
		{"footing":{"0,0":2,"1,0":"block","0,1":"pass"}, "cells":[[0,0],[1,0],[0,1]]},
		{"gate":"own", "move_cost":17}, {"closed_in_battle":true},
		{"ghost":true}, {"lift":1, "passable":false},
		{"decal":true, "cells":[[0,0],[0,1]]},
		{"connect":"wall","passable":false},
		{"dirs":{"1":{"cells":[[0,0],[-1,0]]}},"passable":false},
		{"states":{"damaged":{"walkable":true,"height":4,"cells":[[0,0],[1,1]]}}},
		{"broken":{"move_cost":35},"passable":false}, {"move_cost":-3}
	]
	for i in 3072:
		var ob := {"x":(i / 3 * 17) % 99 - 1, "y":(i / 3 * 31 + i / 97) % 98 - 1,
				"h":-1,"team":i%3,"dir":i%4,"base":0,"def":defs[i%defs.size() if i<420 else i%2]}
		if i%14==10: ob.dir = 1
		if i%31==0: ob.prefab_pose = {"turns":1,"mirror_x":true}
		if i%37==0: ob.lift = 4
		m.objects.append(ob)
	var native_time := 0
	var script_time := 0
	for cycle in 12:
		m.gates_closed = cycle%2==0
		m.editor_hidden = {"decal":true} if cycle%3==0 else {}
		for i in 128:
			var ob: Dictionary = m.objects[(cycle*128+i)%m.objects.size()]
			ob.state = "damaged" if i%4==0 else "broken"
			if i%13==0: ob._shape_pending = true
		m.objects[10].erase("state")
		m.objects[11].state = "damaged"
		m.objects[11].erase("_shape_pending")
		if m.object_cells(m.objects[10]).size()!=2 or m.object_cells(m.objects[11]).size()!=2:
			quit(3)
			return
		var start := Time.get_ticks_usec()
		m._stack_script()
		script_time += Time.get_ticks_usec()-start
		var expected := snapshot(m)
		for ob in m.objects:
			ob.base = -999
			if ob.def.has("connect"): ob.link = -999
		if not m._stack_battle() or expected != snapshot(m):
			push_error("物の積み上げが一致しない " + str(cycle))
			quit(1)
			return
		for ob in m.objects:
			if ob.def.has("connect"): ob.link = -999
		start = Time.get_ticks_usec()
		m.rebuild_objects()
		native_time += Time.get_ticks_usec()-start
		if expected != snapshot(m):
			quit(2)
			return
	# 親の定義から子が外れた後、旧参照と一覧を残さない。
	var parent: Dictionary = m.objects[1]
	parent.id = "house"
	parent.def = {"children":[{"id":"leaf"},{"effect":"smoke","when":"burning"}]}
	m.object_defs["leaf"] = {}
	m.rebuild_objects()
	if m.child_objects.size()!=1 or m.child_effects.size()!=1 or not is_same(m.child_objects[0]._parent,parent) or not is_same(m.child_effects[0]._parent,parent):
		quit(4)
		return
	parent.def = {}
	m.rebuild_objects()
	if not m.child_objects.is_empty() or not m.child_effects.is_empty() or parent.has("_children"):
		quit(5)
		return
	print("一致 3072件 96×96 12回 旧方式 ",script_time,"μs 新方式 ",native_time,"μs")
	quit()


# 更新後に同じ配列を変更しても比較元が変わらないよう写しを取る。
func snapshot(m) -> Array:
	var rows := PackedInt32Array()
	for ob in m.objects:
		rows.append(ob.base)
		rows.append(ob.get("link",-1))
	return [m.obj_add.duplicate(), m.obj_walk.duplicate(), m.blocked.duplicate(), m.obj_cost.duplicate(), rows, m.decal_at.duplicate(true)]
