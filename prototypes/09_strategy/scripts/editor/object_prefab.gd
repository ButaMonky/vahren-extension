# 組み物（プレハブ）：選んだ物（と、必要なら地面の高さ）をひとまとめに保存し、名前で呼び出して何度でも置く。
#   保存先：素材ライブラリの <世界>/prefabs.json（世界ごと。エディターの terrain_library_root の下）
#   置くとき：[R] 右に回す　[F] 左右を裏返す　[V] 上下を裏返す。クリックした所が組み物の左上になる
#   形式：{"format": "vahren-prefabs", "version": 1, "prefabs": {ID: {"name", "size": [幅, 奥行き],
#          "objects": [{id, x, y, h, dir, dx, dy, scale, angle, footprint: [[x, y], ...], footprint_offset: [x, y]}],
#          "tiles": [[x, y, 地形, 高さ（いちばん低い所からの差）, 岸], ...]（地面を含めたときだけ）,
#          "category": 分類（露店・見張り台など。無ければ「分類なし」）}}}
#   一覧では、物の絵を並べた小さな絵（thumbnail）・分類・名前の絞り込みで選ぶ。
extends RefCounted

const Clipboard := preload("clipboard.gd")
const Groups := preload("res://scripts/object_groups.gd")
const FILE := "prefabs.json"
const FORMAT := "vahren-prefabs"

var prefabs := {}          # ID → 中身（ファイルの形のまま）
var world := ""
var root := ""
var current := ""          # 置く組み物のID
var with_ground := false   # 置くときに地面の高さも写す
var clip = null            # 置く形（回転・裏返し済み）
var _object_defs: Dictionary = {}
var _thumbs := {}          # ID → 小さな絵（中身が変わったら作り直す）

const NO_CATEGORY := "分類なし"
const THUMB := Vector2i(64, 48)


# 地図の世界のファイルを読む（世界か素材ライブラリが変わったときだけ読み直す）
func sync(ed) -> void:
	_object_defs = ed.map.object_defs if ed.map != null else {}
	var w: String = ed.map.world if ed.map != null and String(ed.map.world) != "" else "共通"
	if w == world and root == ed.terrain_library_root:
		return
	world = w
	root = ed.terrain_library_root
	reload()


func path() -> String:
	return root.path_join(world).path_join(FILE)


func reload() -> void:
	prefabs = {}
	if FileAccess.file_exists(path()):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path()))
		if data is Dictionary and data.get("format", "") == FORMAT:
			prefabs = data.get("prefabs", {})
	if not prefabs.has(current):
		current = ""
		clip = null


func save() -> bool:
	DirAccess.make_dir_recursive_absolute(root.path_join(world))
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"format": FORMAT, "version": 1, "prefabs": prefabs}, "\t"))
	return true


func ids() -> Array:
	var out := prefabs.keys()
	out.sort_custom(func(a, b): return String(prefabs[a].get("name", a)) < String(prefabs[b].get("name", b)))
	return out


func category_of(id: String) -> String:
	var c := String(prefabs.get(id, {}).get("category", "")).strip_edges()
	return c if c != "" else NO_CATEGORY


# 使っている分類（名前順。「分類なし」は最後）
func categories() -> Array:
	var seen := {}
	for id in prefabs: seen[category_of(id)] = true
	var out := seen.keys()
	out.sort_custom(func(a, b): return (a != NO_CATEGORY and b == NO_CATEGORY) or (a != NO_CATEGORY and String(a) < String(b)))
	return out


# 分類と言葉で絞った ID（分類 "" はすべて。言葉は名前・分類・中の物の ID のどれかに入っていればよい）
func filtered(category: String, words: String) -> Array:
	var w := words.strip_edges().to_lower()
	return ids().filter(func(id: String) -> bool:
		if category != "" and category_of(id) != category: return false
		if w == "": return true
		var rec: Dictionary = prefabs[id]
		var text := "%s %s %s" % [String(rec.get("name", "")), category_of(id), " ".join((rec.get("objects", []) as Array).map(func(o): return String(o.get("id", ""))))]
		return text.to_lower().contains(w))


func set_category(id: String, category: String) -> bool:
	if not prefabs.has(id): return false
	var c := category.strip_edges()
	if c == "" or c == NO_CATEGORY: prefabs[id].erase("category")
	else: prefabs[id]["category"] = c
	return save()


# 組み物の小さな絵：中の物の絵を、地図と同じ斜めの並びで奥から重ね、THUMB に収める。
# image_of(id) → Image、foot_of(id) → 絵の中の足元の点（エディターの object_image・object_foot）
func thumbnail(id: String, image_of: Callable, foot_of: Callable) -> Texture2D:
	var rec: Dictionary = prefabs.get(id, {})
	var key := "%s|%d" % [id, hash(rec)]
	if _thumbs.has(key): return _thumbs[key]
	var parts: Array = []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var objects: Array = (rec.get("objects", []) as Array).duplicate()
	objects.sort_custom(func(a, b): return int(a.get("x", 0)) + int(a.get("y", 0)) < int(b.get("x", 0)) + int(b.get("y", 0)))
	for o: Dictionary in objects:
		var oid := String(o.get("id", ""))
		if not _object_defs.has(oid): continue   # 世界に無い物は描かない
		var img: Image = image_of.call(oid)
		if img == null or img.is_empty(): continue
		var def: Dictionary = _object_defs.get(oid, {})
		var an: Array = def.get("anchor", [0.5, 0.5]) if def.get("anchor") is Array else [0.5, 0.5]
		var cx := float(o.get("x", 0)) + float(an[0]) + float(o.get("dx", 0.0))
		var cy := float(o.get("y", 0)) + float(an[1]) + float(o.get("dy", 0.0))
		var at := Vector2((cx - cy) * 16.0, (cx + cy) * 8.0 - float(o.get("lift", 0)))
		var top_left: Vector2 = at - (foot_of.call(oid) as Vector2)
		parts.append([img, top_left])
		lo = Vector2(minf(lo.x, top_left.x), minf(lo.y, top_left.y))
		hi = Vector2(maxf(hi.x, top_left.x + img.get_width()), maxf(hi.y, top_left.y + img.get_height()))
	if parts.is_empty(): return null
	var size := Vector2i(maxi(1, int(ceil(hi.x - lo.x))), maxi(1, int(ceil(hi.y - lo.y))))
	if size.x * size.y > 4096 * 4096: return null   # 大きすぎる組み物は絵を作らない（重くしない）
	var canvas := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for p in parts:
		var img: Image = p[0]
		if img.get_format() != Image.FORMAT_RGBA8:
			img = img.duplicate()
			img.convert(Image.FORMAT_RGBA8)
		canvas.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i((p[1] as Vector2) - lo))
	var s := minf(float(THUMB.x) / size.x, float(THUMB.y) / size.y)
	canvas.resize(maxi(1, int(size.x * s)), maxi(1, int(size.y * s)), Image.INTERPOLATE_BILINEAR if s < 1.0 else Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(canvas)
	_thumbs[key] = tex
	return tex


# 地図の物（番号の一覧）から組み物を作って保存する。戻り値は新しいID（失敗は ""）
func make_from(ed, indices: Array, name: String, ground: bool, category := "") -> String:
	var map = ed.map
	if indices.is_empty() or name.strip_edges() == "":
		return ""
	var rect := Rect2i()
	var first := true
	var sorted := indices.duplicate()
	sorted.sort()
	var selected: Array = []
	for k in sorted:
		var ob: Dictionary = map.objects[k]
		selected.append(ob)
		for c in map.object_cells(ob):
			var r := Rect2i(c, Vector2i.ONE)
			rect = r if first else rect.merge(r)
			first = false
	var cb = Clipboard.new()
	# 選んだ実物を置いた順に写す。同じマス・種類でも位置の微調整や浮かせる高さは別々。
	cb.copy(map, rect, null, selected)
	if cb.objects.is_empty():
		return ""
	var rec := {"name": name.strip_edges(), "size": [rect.size.x, rect.size.y], "objects": []}
	for item in cb.objects:
		var o := {}
		for key in item:
			if key in ["pos", "x", "y", "footprint", "footprint_offset", "link", "state", "base", "decal"]:
				continue
			o[key] = item[key]
		o.x = int(item.pos.x)
		o.y = int(item.pos.y)
		var fp: Array = []
		for c in item.footprint: fp.append([c.x, c.y])
		o.footprint = fp
		o.footprint_offset = [item.footprint_offset.x, item.footprint_offset.y]
		rec.objects.append(o)
	if ground:
		var tiles: Array = []
		for p in cb.tiles:
			var t: Array = cb.tiles[p]
			tiles.append([p.x, p.y, t[0], int(t[1]) - cb.min_height, t[2]])
		rec.tiles = tiles
	if category.strip_edges() != "" and category.strip_edges() != NO_CATEGORY: rec["category"] = category.strip_edges()
	var id := _new_id(name)
	prefabs[id] = rec
	if not save():
		prefabs.erase(id)
		return ""
	return id


func _new_id(name: String) -> String:
	var base := "prefab"
	var n := prefabs.size() + 1
	while prefabs.has("%s_%d" % [base, n]):
		n += 1
	return "%s_%d" % [base, n]


func remove(id: String) -> bool:
	if not prefabs.has(id):
		return false
	prefabs.erase(id)
	if current == id:
		current = ""
		clip = null
	return save()


func rename(id: String, name: String) -> bool:
	if not prefabs.has(id) or name.strip_edges() == "":
		return false
	prefabs[id].name = name.strip_edges()
	return save()


# 置く組み物を選ぶ（向きは元に戻る）
func choose(id: String) -> void:
	current = id if prefabs.has(id) else ""
	clip = _to_clip(prefabs[current]) if current != "" else null


func _to_clip(rec: Dictionary):
	var cb = Clipboard.new()
	cb.size = Vector2i(int(rec.size[0]), int(rec.size[1]))
	for o in rec.get("objects", []):
		var item: Dictionary = o.duplicate(true)
		item.pos = Vector2i(int(o.x), int(o.y))
		var fp: Array[Vector2i] = []
		for c in o.get("footprint", [[o.x, o.y]]): fp.append(Vector2i(int(c[0]), int(c[1])))
		item.footprint = fp
		var off: Array = o.get("footprint_offset", [0, 0])
		item.footprint_offset = Vector2i(int(off[0]), int(off[1]))
		item.directional = bool(o.get("directional", false))
		item.decal = bool(_object_defs.get(o.id, {}).get("decal", false))
		var pose := Clipboard.BattleMap.read_prefab_pose(o.get("prefab_pose"))
		if pose.is_empty() or item.decal:
			item.erase("prefab_pose")
		else:
			item.prefab_pose = pose
		cb.objects.append(item)
	for t in rec.get("tiles", []):
		cb.tiles[Vector2i(int(t[0]), int(t[1]))] = [String(t[2]), int(t[3]), int(t[4])]
	return cb


func has_ground() -> bool:
	return clip != null and not clip.tiles.is_empty()


func rotate() -> void:
	if clip != null: clip = clip.rotated(1, true)


func flip(h: bool, v: bool) -> void:
	if clip != null: clip = clip.flipped(h, v, true)


# 置いたときの物（地図の物の形）の一覧。def は地図の定義から付ける。地図に無い物は除く
func placed_objects(ed, at: Vector2i) -> Array:
	var out: Array = []
	if clip == null:
		return out
	for item in clip.objects:
		if not ed.map.object_defs.has(item.id):
			continue
		var ob: Dictionary = item.duplicate(true)
		for key in ["pos", "directional", "decal", "footprint", "footprint_offset"]:
			ob.erase(key)
		ob.x = at.x + int(item.pos.x)
		ob.y = at.y + int(item.pos.y)
		ob.def = ed.map.object_defs[item.id]
		ob.base = 0
		if not ob.has("dir"): ob.dir = 0
		if not ob.has("dx"): ob.dx = 0.0
		if not ob.has("dy"): ob.dy = 0.0
		if not ob.has("h"): ob.h = -1
		if not ob.has("prefab_pose") and not ed.map.is_decal(ob):
			ob.prefab_pose = Clipboard.BattleMap.PREFAB_IDENTITY.duplicate()
		out.append(ob)
	return out


# 支持する下の物と置けない候補を、地図を変えずに下見と配置で同じ順に調べる。
func placement_plan(ed, at: Vector2i) -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	var pending: Array[Dictionary] = []
	var floor_top := {}
	var map = ed.map
	for ob: Dictionary in placed_objects(ed, at):
		var cells: Array[Vector2i] = map.object_cells(ob)
		var index: Dictionary = ed._placement_index_for(ob, -1, pending)
		var reason: String = ed._placement_reason(index, Vector2i(ob.x, ob.y), cells)
		var needs_ground: bool = not map.is_decal(ob) and map.object_lift(ob) <= 0
		if needs_ground:
			for cell in cells:
				if map.in_bounds(cell):
					var top := int(floor_top.get(cell, map.obj_add[map.idx(cell)]))
					ob.base = maxi(ob.base, top)
		plan.append({"object": ob, "cells": cells, "reason": reason})
		if not reason.is_empty():
			continue
		pending.append(ob)
		if needs_ground and bool(map.obj_props(ob).get("walkable", false)):
			for cell in cells:
				floor_top[cell] = ob.base + map.object_height(ob)
	return plan


# 置く。重なる物・地図の外の物は飛ばす。地面を含める設定なら、地面の高さ（クリックしたマスの高さ＋差）と地形も写す。
# 戻り値：[置いた数, 飛ばした数]
func place(ed, at: Vector2i) -> Array:
	if clip == null:
		return [0, 0]
	ed.begin_edit()
	if with_ground and has_ground():
		var base_h: int = ed.map.heights[ed.map.idx(at)] if ed.map.in_bounds(at) else 0
		for p in clip.tiles:
			var c: Vector2i = at + p
			if not ed.map.in_bounds(c):
				continue
			var t: Array = clip.tiles[p]
			var tid: String = ed.map.terrain_aliases.get(t[0], t[0])
			ed.set_cell(c, tid if ed.map.terrain_defs.has(tid) else "", clampi(base_h + int(t[1]), 0, 255), -1)
	var placed := 0
	var plan := placement_plan(ed, at)
	var skipped: int = clip.objects.size() - plan.size()
	var changed: Array[Vector2i] = []
	# 置いた組み物は一組にする（まとめて選ぶ・動かす・写す。当たりや壊れ方は物ごとのまま）
	var group := Groups.new_id(ed.map.objects, current if current != "" else "g")
	for site in plan:
		if not site.reason.is_empty():
			skipped += 1
			continue
		if plan.size() > 1: site.object["group"] = group
		ed.map.objects.append(site.object)
		changed.append_array(site.cells)
		placed += 1
	if not changed.is_empty():
		ed._after_objects(changed)
	ed.end_edit("組み物を置く")
	return [placed, skipped]
