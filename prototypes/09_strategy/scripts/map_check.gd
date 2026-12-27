# 地図の検査（TASK-013）。保存の前や「検査する」ボタンで、遊べない作りになっていないかを調べる。
#   歩きのユニットで考える（飛ぶユニットはどこへでも行ける）。歩けるマス＝通れる地形か足場の物の上で、通れない物が無い所。
#   となりへ進めるかは BattleMap.can_step（段差が max_step 以下）と同じ決まり。斜めは上下左右がどちらも進めるときだけなので、上下左右だけ調べれば十分。
#   結果は {"level": "error"（遊べない）/ "warn"（たぶん間違い）, "kind", "message", "cells": [Vector2i…]} の配列。
extends RefCounted
const PlaceRules := preload("res://scripts/object_place_rules.gd")

const MIN_ISLAND := 4      # これより小さい「つながらない場所」は知らせない（柱の上などのため）
const DIRS4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const GimmickSprites := preload("res://scripts/gimmick_sprite_assets.gd")


# 歩いてつながっている所ごとの番号（歩けないマスは -1）。番号は左上から見つけた順に 0, 1, 2 …
static func regions(map) -> PackedInt32Array:
	var n: int = map.width * map.height
	var out := PackedInt32Array()
	out.resize(n)
	out.fill(-1)
	var next := 0
	for i in n:
		var c := Vector2i(i % map.width, i / map.width)
		if out[i] != -1 or not map._open(c):
			continue
		out[i] = next
		var queue: Array[Vector2i] = [c]
		var head := 0
		while head < queue.size():
			var a: Vector2i = queue[head]
			head += 1
			for d in DIRS4:
				var b: Vector2i = a + d
				if not map.in_bounds(b):
					continue
				var j: int = map.idx(b)
				if out[j] != -1:
					continue
				# 行き来できるときだけつなぐ（段差は向きによらないが、念のため両方見る）
				if map.can_step(a, b, "foot") and map.can_step(b, a, "foot"):
					out[j] = next
					queue.append(b)
		next += 1
	return out


static func _deploy_cells(map, d: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r: Rect2i = d["rect"]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if map.in_bounds(c):
				out.append(c)
	return out


static func run(map) -> Array:
	var out: Array = []
	if not map.void_cells.is_empty():
		var ground:=PackedByteArray()
		ground.resize(map.width*map.height)
		var groups: Array=[]
		for i in ground.size():
			if ground[i] or map.void_cells[i]: continue
			var island: Array[Vector2i]=[Vector2i(i%map.width,i/map.width)]
			ground[i]=1
			var head:=0
			while head<island.size():
				var a:=island[head]
				head+=1
				for direction in DIRS4:
					var b:=a+direction
					if not map.in_bounds(b) or map.is_void(b): continue
					var j: int=map.idx(b)
					if not ground[j]:
						ground[j]=1
						island.append(b)
			groups.append(island)
		groups.sort_custom(func(a,b): return a.size()>b.size())
		for i in range(1,groups.size()):
			out.append({"level":"warn","kind":"void_island","cells":groups[i],"message":"空白に囲まれて行けない所があります"})
	var misleading: Array[Vector2i]=[]
	var seen: Dictionary={}
	for y in map.height:
		for x in map.width:
			var a:=Vector2i(x,y)
			for direction in [Vector2i.RIGHT,Vector2i.DOWN]:
				var b: Vector2i=a+direction
				if not map.in_bounds(b) or not map.looks_steep(a,b) or not map._open(a) or not map._open(b): continue
				if map.can_step(a,b,"foot") or map.can_step(b,a,"foot"):
					for c in [a,b]:
						if not seen.has(c):
							misleading.append(c)
							seen[c]=true
	if not misleading.is_empty(): out.append({"level":"warn","kind":"visual_step_walkable","cells":misleading,"message":"段差に見えるが通れる所があります（歩き）"})
	var reg := regions(map)
	var attack := {}
	var defend := {}
	var used := {}
	var has_side := false
	for d in map.deploy:
		var cells := _deploy_cells(map, d)
		if not map.void_cells.is_empty():
			var empty:=cells.filter(func(c): return map.is_void(c))
			if not empty.is_empty(): out.append({"level":"warn","kind":"deploy_void","cells":empty,"message":"配置区域が空白にかかっています"})
		var open_cells: Array[Vector2i] = []
		for c in cells:
			var k: int = reg[map.idx(c)]
			if k >= 0:
				open_cells.append(c)
				used[k] = true
				if d["role"] == "attack":
					attack[k] = true
				elif d["role"] == "defend":
					defend[k] = true
		if d["role"] in ["attack", "defend"]:
			has_side = true
		if open_cells.is_empty():
			out.append({"level": "error", "kind": "deploy_blocked", "cells": cells,
				"message": "配置区域「%s」に歩けるマスがありません" % String(d["name"])})
		else:
			var stuck := cells.filter(func(c: Vector2i) -> bool: return not map._open(c) and not map.is_void(c))
			if not stuck.is_empty():
				out.append({"level": "warn", "kind": "deploy_partly_blocked", "cells": stuck,
					"message": "配置区域「%s」の中に通れないマスが %d あります（木・岩・水など。部隊はそこを避けて並びます）" % [String(d["name"]), stuck.size()]})
	if not has_side:
		out.append({"level": "warn", "kind": "no_deploy", "cells": [],
			"message": "攻め側・守り側の配置区域がありません（戦闘で部隊を置けません）"})
	if not attack.is_empty() and not defend.is_empty():
		var meet := false
		for k in attack:
			if defend.has(k):
				meet = true
		if not meet:
			out.append({"level": "warn", "kind": "sides_apart", "cells": [],
				"message": "攻め側の配置区域から守り側の配置区域へ歩いて行けません（近接の部隊が戦えません）"})
	if not used.is_empty():
		var sizes := {}
		var first := {}
		for i in reg.size():
			var k: int = reg[i]
			if k < 0 or used.has(k):
				continue
			sizes[k] = int(sizes.get(k, 0)) + 1
			if not first.has(k):
				first[k] = Vector2i(i % map.width, i / map.width)
		var keys: Array = sizes.keys()
		keys.sort()
		for k in keys:
			if sizes[k] < MIN_ISLAND:
				continue
			var cells: Array[Vector2i] = []
			for i in reg.size():
				if reg[i] == k:
					cells.append(Vector2i(i % map.width, i / map.width))
			out.append({"level": "warn", "kind": "island", "cells": cells,
				"message": "どの配置区域からも歩いて行けない場所があります（%d マス。(%d, %d) のあたり）" % [sizes[k], first[k].x, first[k].y]})
	_check_objects(map, out)
	var sprite_model := {"name": map.name, "gimmicks": map.gimmicks, "gimmick_scripts": map.gimmick_scripts}
	for issue: Dictionary in GimmickSprites.issues(sprite_model):
		out.append({"level": "warn", "kind": "gimmick_sprite_asset", "cells": [], "message": issue.message})
	return out


# 手で置いた物の検査。結果の "objects" に、当てはまる物の番号を入れる（エディターで選べる）
static func _check_objects(map, out: Array) -> void:
	var outside: Array = []
	var on_void: Array = []
	var hanging: Array = []
	var no_team: Array = []
	var misplaced: Array = []
	var overlap: Array = []
	var void_set := {}
	for c in map.void_cells: void_set[c] = true
	# 物の順に積んでいく（rebuild_objects と同じ順）。マスごとの足場の高さと、そこに立つ物
	var add := {}
	var standing := {}   # マス → [[物の番号, 立つ高さ]]
	var cells_of := {}
	for k in map.objects.size():
		var ob: Dictionary = map.objects[k]
		var def: Dictionary = ob["def"]
		var cells: Array[Vector2i] = map.object_cells(ob)
		cells_of[k] = cells
		var any_out := false
		var any_void := false
		for c in cells:
			if not map.in_bounds(c): any_out = true
			elif void_set.has(c): any_void = true
		if any_out: outside.append(k)
		if any_void: on_void.append(k)
		if String(def.get("gate", "")) == "own" and not int(ob.get("team", 2)) in [0, 1]: no_team.append(k)
		if not any_out and PlaceRules.has_rules(def) and PlaceRules.reason(map, def, cells) != "": misplaced.append(k)
		if bool(def.get("decal", false)) or map.overlaps_freely(ob): continue
		var lo := 1 << 30
		var hi := 0
		for c in cells:
			if not map.in_bounds(c): continue
			var v: int = int(add.get(c, 0))
			lo = mini(lo, v)
			hi = maxi(hi, v)
		if lo != 1 << 30 and lo != hi: hanging.append(k)
		var base := hi
		for c in cells:
			if not map.in_bounds(c): continue
			var list: Array = standing.get(c, [])
			for other in list:
				if int(other[1]) == base:
					if not overlap.has(k): overlap.append(k)
					if not overlap.has(int(other[0])): overlap.append(int(other[0]))
			list.append([k, base])
			standing[c] = list
		if bool(def.get("walkable", false)):
			var top: int = base + map.object_height(ob)
			for c in cells: add[c] = top
	var report := func(level: String, kind: String, list: Array, message: String) -> void:
		if list.is_empty(): return
		var cells: Array[Vector2i] = []
		for k in list:
			for c in cells_of[k]:
				if map.in_bounds(c) and not cells.has(c): cells.append(c)
		if cells.is_empty(): cells.append(Vector2i(clampi(int(map.objects[list[0]].x), 0, map.width - 1), clampi(int(map.objects[list[0]].y), 0, map.height - 1)))
		out.append({"level": level, "kind": kind, "cells": cells, "objects": list, "message": message % list.size()})
	report.call("warn", "object_overlap", overlap, "同じマス・同じ高さに重なっている物があります（%d 個）")
	report.call("warn", "object_hanging", hanging, "足場から一部はみ出して、宙に浮いた物があります（%d 個）")
	report.call("warn", "object_outside", outside, "地図の外にはみ出した物があります（%d 個）")
	report.call("warn", "object_void", on_void, "空白の上に置いた物があります（%d 個）")
	report.call("warn", "object_place", misplaced, "置ける場所の決まり（水の上だけ・陸だけ・傾き）に合わない物があります（%d 個）")
	report.call("warn", "gate_no_team", no_team, "「味方だけ通れる門」なのに勢力が決まっていない門があります（%d 個。戦闘では閉じた門になります）")
