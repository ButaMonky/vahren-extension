# 素材ライブラリの物を全部まとめて調べる（一括検査）。画面を持たない計算の係（物を作る画面・道具・試験から呼ぶ）。
#   ・物ごとの検査（object_maker_check.gd と同じ決まり）
#   ・世界をまたいだ ID の重なり、絵のファイルが無い・アトラスの外、コマ送り素材が無い
#   ・絵の見切れ（不透明な画素が絵の上・左・右の端に触れている）、足元の点が絵の不透明な部分から外れている
#   ・地図・ステージ・作品のデータから、物を使っている所の逆引き。無い物を置いている所（参照切れ）と、どこでも使っていない物
# 結果は {"problems": [{"level", "id", "world", "text"}], "usage": {ID: [ファイル]}, "objects": 数, "files": 数}
extends RefCounted

const Library := preload("res://scripts/library.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const Check := preload("object_maker_check.gd")
const RenderCheck := preload("res://scripts/object_render_check.gd")
const DATA_DIRS := ["res://data"]
const MAX_DATA_FILES := 5000


static func run(root := Library.ROOT, data_dirs: Array = DATA_DIRS, check_images := true) -> Dictionary:
	var problems: Array[Dictionary] = []
	var defs := {}         # ID → 定義（後の世界が勝つ）
	var owner := {}        # ID → 世界
	var worlds := Library.worlds(root)
	var clips := {}
	for id: String in Library.load_anims(): clips[id] = true
	var atlases := {}
	for w in worlds:
		var lib := Library.load_world(w, root)
		var objects: Variant = lib.get("objects", {})
		if not objects is Dictionary: continue
		for id: String in objects:
			if owner.has(id):
				problems.append(_p("warn", id, w, "ID が世界「%s」と重なっています（「%s」の定義が使われます）" % [owner[id], w]))
			owner[id] = w
			defs[id] = objects[id]
		if lib.has("atlas"):
			var ap := root.path_join(w).path_join(String(lib.atlas))
			if FileAccess.file_exists(ap): atlases[w] = ap
	# 地図などからの参照（ゲームが読む景観物の定義も含める）
	var usage := {}
	var files := 0
	var placed_missing: Array[Dictionary] = []
	var game_defs := defs.duplicate()
	for extra: Dictionary in _decoration_objects(): game_defs[extra.id] = extra
	for dir: String in data_dirs:
		files += _scan_data(dir, usage, placed_missing, game_defs)
	for miss in placed_missing:
		problems.append(_p("error", String(miss.id), "", "地図「%s」が、無い物「%s」を置いています" % [miss.file, miss.id]))
	# 差し替え・地形の自動配置からの参照も「使っている」に数える
	var referenced := {}
	for id: String in defs:
		var t: Variant = (defs[id] as Dictionary).get("transitions", {})
		if t is Dictionary:
			for v: Variant in t.values(): referenced[String(v)] = true
	for id: String in _auto_object_ids(root, worlds): referenced[id] = true
	var images := {}   # 世界 → アトラスの Image（必要になったときだけ読む）
	for id: String in defs:
		var def: Dictionary = defs[id]
		var w: String = owner[id]
		var size := Vector2i.ZERO
		var img: Image = null
		if def.has("image") and not def.get("decal", false):
			var path := _image_path(String(def.image), root, w)
			if not FileAccess.file_exists(path):
				problems.append(_p("error", id, w, "絵のファイルがありません：%s" % String(def.image)))
			elif check_images:
				img = _load(path)
		elif def.has("atlas"):
			var r: Variant = def.atlas
			if not atlases.has(w):
				problems.append(_p("error", id, w, "世界のアトラスの絵がありません"))
			elif check_images and r is Array and (r as Array).size() == 4:
				if not images.has(w): images[w] = _load(atlases[w])
				var sheet: Image = images[w]
				var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
				if sheet == null or not Rect2i(Vector2i.ZERO, sheet.get_size()).encloses(rect):
					problems.append(_p("error", id, w, "アトラスの四角が絵の外です"))
				else:
					img = sheet.get_region(rect)
		if img != null:
			size = img.get_size()
			_image_checks(img, def, id, w, problems)
		# 戦闘の描き方で崩れそうな所（埋まる・はみ出す・遮蔽の余裕）。箱の物は絵を作るので、絵を使わない調べだけ
		for p: Dictionary in RenderCheck.problems(def, img):
			var text := String(p.text)
			if p.has("how"): text += "　直し方：" + String(p.how)
			problems.append(_p(p.level, id, w, text))
		for p: Dictionary in Check.problems(def, id, game_defs, clips, size):
			problems.append(_p(p.level, id, w, p.text))
		if not usage.has(id) and not referenced.has(id):
			problems.append(_p("info", id, w, "どの地図・ステージでも使っていません"))
	problems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var la := ["error", "warn", "info"].find(a.level)
		var lb := ["error", "warn", "info"].find(b.level)
		return la < lb if la != lb else (String(a.id) < String(b.id)))
	return {"problems": problems, "usage": usage, "objects": defs.size(), "files": files}


static func _p(level: String, id: String, world: String, text: String) -> Dictionary:
	return {"level": level, "id": id, "world": world, "text": text}


static func _image_path(image: String, root: String, world: String) -> String:
	if image.begins_with("res://") or image.begins_with("user://") or image.is_absolute_path(): return image
	return root.path_join(world).path_join(image)


static func _load(path: String) -> Image:
	var img: Image = TilesetRes.load_png(path) if path.begins_with("res://") else Image.load_from_file(path)
	if img == null or img.is_empty(): return null
	if img.get_format() != Image.FORMAT_RGBA8: img.convert(Image.FORMAT_RGBA8)
	return img


# 見切れと足元の点。下の端は地面に接するので見切れに数えない。
static func _image_checks(img: Image, def: Dictionary, id: String, w: String, problems: Array[Dictionary]) -> void:
	var used := img.get_used_rect()
	if not used.has_area():
		problems.append(_p("error", id, w, "絵が全部透明です"))
		return
	# 切り詰めた絵は端に触れるのが普通なので、端に沿ってまっすぐ色が続く（切れた）ときだけ数える
	var cut: Array = []
	if _edge_run(img, Vector2i(0, 0), Vector2i(1, 0), img.get_width()): cut.append("上")
	if _edge_run(img, Vector2i(0, 0), Vector2i(0, 1), img.get_height()): cut.append("左")
	if _edge_run(img, Vector2i(img.get_width() - 1, 0), Vector2i(0, 1), img.get_height()): cut.append("右")
	if not cut.is_empty() and not def.has("links") and not def.get("decal", false):
		problems.append(_p("warn", id, w, "絵の%sの端で色がまっすぐ切れています（見切れていないか確かめてください）" % "・".join(cut)))
	if def.has("foot") and def.foot is Array and (def.foot as Array).size() >= 2:
		var fx := float(def.foot[0])
		if fx < used.position.x - 2 or fx > used.end.x + 2:
			problems.append(_p("warn", id, w, "足元の点（横 %d）が絵の色のある所（%d〜%d）から外れています" % [int(fx), used.position.x, used.end.x]))


# 端に沿って、端の長さの4割以上（8画素以上）の色が並んでいるか
static func _edge_run(img: Image, start: Vector2i, step: Vector2i, length: int) -> bool:
	if length < 8: return false
	var run := 0
	var best := 0
	for i in length:
		var p := start + step * i
		if img.get_pixel(p.x, p.y).a > 0.5:
			run += 1
			best = maxi(best, run)
		else: run = 0
	return best >= maxi(8, int(length * 0.4))


# データのフォルダの JSON から、置いた物（"objects" の配列の {"id","x","y"}）と、物の差し替え（object_change の from・to）を集める。
static func _scan_data(dir: String, usage: Dictionary, missing: Array[Dictionary], defs: Dictionary) -> int:
	var files: Array[String] = []
	_json_files(dir, files)
	for path in files:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed == null: continue
		var local := {}
		if parsed is Dictionary and (parsed as Dictionary).get("object_defs") is Dictionary:
			local = parsed.object_defs
		_collect(parsed, path, usage, missing, defs, local, 0)
	return files.size()


static func _json_files(dir: String, out: Array[String]) -> void:
	if out.size() >= MAX_DATA_FILES: return
	var d := DirAccess.open(dir)
	if d == null: return
	for f in d.get_files():
		if f.ends_with(".json"): out.append(dir.path_join(f))
	for sd in d.get_directories():
		if not sd.begins_with("."): _json_files(dir.path_join(sd), out)


static func _collect(v: Variant, file: String, usage: Dictionary, missing: Array[Dictionary], defs: Dictionary, local: Dictionary, depth: int) -> void:
	if depth > 24: return
	if v is Dictionary:
		var d: Dictionary = v
		for k: Variant in d:
			var child: Variant = d[k]
			if k == "objects" and child is Array:
				for ob: Variant in child:
					if ob is Dictionary and ob.has("id") and ob.has("x") and ob.has("y"):
						_use(String(ob.id), file, usage, missing, defs, local)
			elif String(d.get("type", "")) == "object_change" and k in ["from", "to"] and child is String and not String(child).is_empty():
				_use(String(child), file, usage, missing, defs, local)
			_collect(child, file, usage, missing, defs, local, depth + 1)
	elif v is Array:
		for child: Variant in v: _collect(child, file, usage, missing, defs, local, depth + 1)


static func _use(id: String, file: String, usage: Dictionary, missing: Array[Dictionary], defs: Dictionary, local: Dictionary) -> void:
	var list: Array = usage.get(id, [])
	var short := file.trim_prefix("res://")
	if not list.has(short): list.append(short)
	usage[id] = list
	if not defs.has(id) and not local.has(id):
		for m in missing:
			if m.id == id and m.file == short: return
		missing.append({"id": id, "file": short})


# 地形の自動配置（terrains.json・世界の地形）で使う物の ID。
static func _auto_object_ids(root: String, worlds: Array) -> Array:
	var out: Array = []
	var sources: Array = []
	var t: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/terrains.json"))
	if t is Dictionary: sources.append(t)
	for w in worlds:
		var lib := Library.load_world(w, root)
		if lib.get("tiles") is Dictionary: sources.append(lib.tiles)
	for src: Dictionary in sources:
		for def: Variant in src.values():
			if def is Dictionary and def.get("auto_objects") is Dictionary:
				for ty: Variant in def.auto_objects.get("types", []):
					if ty is Dictionary and ty.has("id"): out.append(String(ty.id))
	return out


static func _decoration_objects() -> Array:
	var out: Array = []
	var tiles: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/tileset.json"))
	if not tiles is Dictionary: return out
	for art: Variant in (tiles as Dictionary).get("decorations", {}).values():
		if art is Dictionary and art.get("object") is Dictionary: out.append(art.object)
	return out


# 報告を Markdown にする（道具や作者が読む・Issue に貼る）。
static func markdown(result: Dictionary) -> String:
	var counts := {"error": 0, "warn": 0, "info": 0}
	for p: Dictionary in result.problems: counts[p.level] = int(counts.get(p.level, 0)) + 1
	var lines: Array[String] = ["# 物の一括検査", "",
		"物 %d 個・データ %d ファイル。直す所 %d・注意 %d・案内 %d。" % [result.objects, result.files, counts.error, counts.warn, counts.info], "",
		"| 種類 | 物 | 世界 | 内容 |", "|---|---|---|---|"]
	var names := {"error": "直す", "warn": "注意", "info": "案内"}
	for p: Dictionary in result.problems:
		lines.append("| %s | %s | %s | %s |" % [names.get(p.level, p.level), p.id, p.world, String(p.text).replace("|", "／")])
	return "\n".join(lines) + "\n"
