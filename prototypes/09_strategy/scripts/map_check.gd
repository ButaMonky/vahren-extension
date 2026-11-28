# 地図の検査（TASK-013）。保存の前や「検査する」ボタンで、遊べない作りになっていないかを調べる。
#   歩きのユニットで考える（飛ぶユニットはどこへでも行ける）。歩けるマス＝通れる地形か足場の物の上で、通れない物が無い所。
#   となりへ進めるかは BattleMap.can_step（段差が max_step 以下）と同じ決まり。斜めは上下左右がどちらも進めるときだけなので、上下左右だけ調べれば十分。
#   結果は {"level": "error"（遊べない）/ "warn"（たぶん間違い）, "kind", "message", "cells": [Vector2i…]} の配列。
extends RefCounted

const MIN_ISLAND := 4      # これより小さい「つながらない場所」は知らせない（柱の上などのため）
const DIRS4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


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
	return out
