# 選んだ物への操作（消す・動かす・回す・性質を変える・種類の入れ替え・写す・貼る）。
# どれも一回の「元に戻す」で戻せる。動かせない・置けないときは何も変えずに理由を返す。
extends RefCounted

const Groups := preload("res://scripts/object_groups.gd")


# 置いた物の写し（地図の番号や内部の値を除く）
static func copy_of(ob: Dictionary) -> Dictionary:
	var c := ob.duplicate()
	c.erase("base")
	c.erase("event_name")
	for key in c.keys():
		# 自動で置いた印と、子の物など地図が作り直す内部の欄（親を指すので写さない）
		if String(key).begins_with("auto_") or String(key).begins_with("_"): c.erase(key)
	return c


# 番号の組を、大きい順にそろえた配列にする
static func _sorted(indices: Array) -> Array[int]:
	var out: Array[int] = []
	for k in indices: if not out.has(int(k)): out.append(int(k))
	out.sort()
	return out


# 選んだ物を除いた地図に、items が順に置けるかを調べる。置けないときはその理由。
static func fits(ed, items: Array, skip: Array) -> String:
	var map = ed.map
	var saved: Array = map.objects.duplicate()
	var rest: Array = []
	for k in saved.size():
		if not skip.has(k): rest.append(saved[k])
	map.objects.assign(rest)
	var reason := ""
	for ob in items:
		var cells: Array[Vector2i] = map.object_cells(ob)
		reason = ed._placement_reason(ed._placement_index_for(ob), Vector2i(ob.x, ob.y), cells)
		if reason != "":
			reason = "%s：%s" % [ob.def.get("name", ob.id), reason]
			break
		map.objects.append(ob)
	map.objects.assign(saved)
	return reason


# 選んだ物を消す
static func delete(ed, indices: Array) -> int:
	var list := _sorted(indices)
	if list.is_empty(): return 0
	ed.begin_edit()
	var changed: Array[Vector2i] = []
	for i in range(list.size() - 1, -1, -1):
		var k: int = list[i]
		if k < 0 or k >= ed.map.objects.size(): continue
		changed.append_array(ed.map.object_cells(ed.map.objects[k]))
		ed.map.objects.remove_at(k)
	ed._after_objects(changed)
	ed.end_edit("物を消す")
	return list.size()


# 選んだ物を作り変える。fn は写しを受け取って変える。番号は変わらない。
# check が false のときは、置き場所の判定をしない（見た目だけの変更）。
static func transform(ed, indices: Array, fn: Callable, label: String, check := true) -> String:
	var list := _sorted(indices)
	if list.is_empty(): return "物を選んでいません"
	var news: Array = []
	for k in list:
		var ob: Dictionary = ed.map.objects[k].duplicate()
		fn.call(ob)
		news.append(ob)
	if check:
		var reason := fits(ed, news, list)
		if reason != "": return reason
	ed.begin_edit()
	var changed: Array[Vector2i] = []
	for i in list.size():
		var k: int = list[i]
		changed.append_array(ed.map.object_cells(ed.map.objects[k]))
		ed.map.objects[k] = news[i]
		changed.append_array(ed.map.object_cells(news[i]))
	ed._after_objects(changed)
	ed.end_edit(label)
	return ""


# マス単位で動かす
static func move(ed, indices: Array, delta: Vector2i) -> String:
	return transform(ed, indices, func(ob: Dictionary) -> void:
		ob.x = int(ob.x) + delta.x
		ob.y = int(ob.y) + delta.y, "物を動かす")


# マスの中で少しずらす（1 マスの 1/8 ずつ。半マスまで）
static func nudge(ed, indices: Array, delta: Vector2) -> String:
	return transform(ed, indices, func(ob: Dictionary) -> void:
		ob.dx = clampf(snappedf(float(ob.get("dx", 0.0)) + delta.x, 0.125), -0.5, 0.5)
		ob.dy = clampf(snappedf(float(ob.get("dy", 0.0)) + delta.y, 0.125), -0.5, 0.5), "物を少しずらす", false)


# 向きを回す（step は +1 か -1）
static func rotate(ed, indices: Array, step: int) -> String:
	return transform(ed, indices, func(ob: Dictionary) -> void:
		ob.dir = posmod(int(ob.get("dir", 0)) + step, 4), "物を回す")


# 性質をひとつ変える（h・lift・scale・team など）。value が null なら消す（定義のままに戻す）
static func set_value(ed, indices: Array, key: String, value, label := "物の性質") -> String:
	var footprint := key in ["h", "lift", "dir", "x", "y"]
	return transform(ed, indices, func(ob: Dictionary) -> void:
		if value == null: ob.erase(key)
		else: ob[key] = value
		if key == "lift" and value != null and int(value) == 0: ob.erase("lift"), label, footprint)


# 種類を入れ替える。位置・向き・浮かせる高さ・勢力は引き継ぐ
static func replace(ed, indices: Array, id: String) -> String:
	if not ed.map.object_defs.has(id): return "その物の定義がありません"
	var def: Dictionary = ed.map.object_defs[id]
	return transform(ed, indices, func(ob: Dictionary) -> void:
		ob.id = id
		ob.def = def
		if not def.get("adjustable", false): ob.h = -1
		if not def.get("directional", false) and def.get("cells", [[0, 0]]).size() <= 1: ob.dir = 0, "種類を入れ替える")


# 写しを、anchor のマスが at に来るように置く。置けた物の番号を返す（置けない物は見送る）
static func paste(ed, clip: Array, anchor: Vector2i, at: Vector2i) -> Array[int]:
	var placed: Array[int] = []
	if clip.is_empty(): return placed
	ed.begin_edit()
	var changed: Array[Vector2i] = []
	for src in clip:
		var id: String = src.id
		if not ed.map.object_defs.has(id): continue
		var ob: Dictionary = src.duplicate()
		ob.erase("event_name")
		ob.def = ed.map.object_defs[id]
		ob.base = 0
		ob.x = int(src.x) - anchor.x + at.x
		ob.y = int(src.y) - anchor.y + at.y
		var cells: Array[Vector2i] = ed.map.object_cells(ob)
		if not ed._can_place(ed._placement_index_for(ob), Vector2i(ob.x, ob.y), cells): continue
		ed.map.objects.append(ob)
		placed.append(ed.map.objects.size() - 1)
		changed.append_array(cells)
	# 写した一組は、新しい一組にする（元の組と混ざらない）
	Groups.renew(ed.map.objects, placed.map(func(k: int) -> Dictionary: return ed.map.objects[k]))
	ed._after_objects(changed)
	ed.end_edit("物を貼る")
	return placed


# 写しの基準のマス（いちばん左上）
static func anchor_of(clip: Array) -> Vector2i:
	var a := Vector2i(1 << 30, 1 << 30)
	for ob in clip:
		a.x = mini(a.x, int(ob.x))
		a.y = mini(a.y, int(ob.y))
	return a


# 選んだ物の並びごと、まとめて直角に回す（step 1 = 右回り、-1 = 左回り）。
# 足元のマスの外接四角の左上を基準に回し、物の向きもそろえて回す。
static func rotate_group(ed, indices: Array, step: int) -> String:
	var list := _sorted(indices)
	if list.is_empty(): return "物を選んでいません"
	var map = ed.map
	var lo := Vector2i(1 << 30, 1 << 30)
	var hi := Vector2i(-(1 << 30), -(1 << 30))
	for k in list:
		for c in map.object_cells(map.objects[k]):
			lo = lo.min(c)
			hi = hi.max(c)
	var size: Vector2i = hi - lo + Vector2i.ONE
	var turns := posmod(step, 4)
	var turn := func(p: Vector2i) -> Vector2i:
		var q := p - lo
		for i in turns:
			var h: int = size.y if i % 2 == 0 else size.x   # 回すたびに縦横が入れかわる
			q = Vector2i(h - 1 - q.y, q.x)
		return q + lo
	var news: Array = []
	for k in list:
		var ob: Dictionary = map.objects[k].duplicate()
		var first := Vector2i(1 << 30, 1 << 30)
		for c in map.object_cells(ob): first = first.min(turn.call(c))
		var turnable: bool = bool(ob.def.get("directional", false)) or ob.def.get("cells", [[0, 0]]).size() > 1
		if turnable: ob.dir = posmod(int(ob.get("dir", 0)) + turns, 4)
		# 回した向きでの足元の左上が first に来るように、置く位置を決める
		ob.x = 0
		ob.y = 0
		var m := Vector2i(1 << 30, 1 << 30)
		for c in map.object_cells(ob): m = m.min(c)
		ob.x = first.x - m.x
		ob.y = first.y - m.y
		news.append(ob)
	var reason := fits(ed, news, list)
	if reason != "": return reason
	ed.begin_edit()
	var changed: Array[Vector2i] = []
	for i in list.size():
		var k: int = list[i]
		changed.append_array(map.object_cells(map.objects[k]))
		map.objects[k] = news[i]
		changed.append_array(map.object_cells(news[i]))
	ed._after_objects(changed)
	ed.end_edit("物をまとめて回す")
	return ""


# 左右に裏返す（向きのない物の見た目の変化。向きのある物・つながる物には効かない）
static func flip(ed, indices: Array) -> String:
	var list: Array = []
	for k in _sorted(indices):
		if ed.view.flipped(_with_flip(ed.map.objects[k])): list.append(k)
	if list.is_empty(): return "裏返せる物（向きのない物）を選んでいません"
	return transform(ed, list, func(ob: Dictionary) -> void:
		if bool(ob.get("flip", false)): ob.erase("flip")
		else: ob["flip"] = true, "物を裏返す", false)


static func _with_flip(ob: Dictionary) -> Dictionary:
	var c := ob.duplicate()
	c["flip"] = true
	return c
