# 配布した戦場が、作者の地形定義とタイルを同じ地図から読み直せるようにする。
extends RefCounted

const World := preload("terrain_world.gd")
const Library := preload("library.gd")
const Effects := preload("effect_data.gd")
const Cutscene := preload("battle_cutscene.gd")
const FIELD := "terrain_world_assets"
const ORIGIN := "_terrain_world_origin"
const TILESET := "res://data/tileset.json"
const TERRAINS := "res://data/terrains.json"


# JSON の非公開キーは信用せず、実際に読み込んだ地図の場所を使う。
static func attach_origin(map: Dictionary, path: String) -> void:
	map.erase(ORIGIN)
	if map.has(FIELD):
		map[ORIGIN] = path


# 同梱していない地図では従来どおり受取側の世界ライブラリを使う。
static func definitions(map: Dictionary, common: Dictionary, root: String, aliases: Dictionary) -> Dictionary:
	if not map.has(FIELD):
		return World.resolve(common, String(map.get("world", "")), root, aliases)
	var bundle := _bundle(map)
	aliases.clear()
	aliases.merge(bundle.get("aliases", {}))
	var normalized := Effects.terrains_v2({"format": "vahren-terrains", "terrains": bundle.get("definitions", {})})
	var ordered := {}
	for id: String in bundle.get("terrain_order", []):
		ordered[id] = normalized[id]
	return ordered if not ordered.is_empty() else common.duplicate(true)


# ギミックの地形IDも戦場と同じ改名対応に従う。
static func aliases_for(map: Dictionary) -> Dictionary:
	if not map.has(FIELD):
		return World.rename_aliases(String(map.get("world", "")))
	return _bundle(map).get("aliases", {})


# 戦場と下見で同じタイルの順番と対応を使い、同梱画像は地図の隣から読む。
static func tileset(map: Dictionary, stock: Dictionary, root := Library.ROOT) -> Dictionary:
	if not map.has(FIELD):
		return Library.tileset_with_tiles(stock, Library.load_tiles(root, String(map.get("world", ""))))
	var bundle := _bundle(map)
	var result := stock.duplicate(true)
	if bundle.is_empty():
		return result
	var layers := _layers(stock)
	var origin := String(map.get(ORIGIN, ""))
	for layer: Dictionary in bundle.tiles:
		var source := Cutscene.adjacent_asset_path(origin, layer.image, true)
		if not source.is_empty() and FileAccess.file_exists(source):
			var row := layer.duplicate()
			row.image = source
			layers[row.id] = row
	var ordered: Array = []
	for id: String in bundle.layer_order:
		if layers.has(id):
			ordered.append(layers[id])
	result.layers = ordered
	result.terrain_layer = bundle.terrain_layer.duplicate()
	return result


# 作品書き出し前に台帳と画像のバイトをそろえる。元の世界には書き込まない。
static func plan_map(map: Dictionary, path: String, capture := true, allow_missing := false) -> Dictionary:
	var result := {"changed": false, "problem": "", "sheets": {}}
	if not map.has(FIELD) and not capture:
		return result
	var stock := _read_json(TILESET)
	var bundle := _bundle(map)
	var origin := path if not path.is_empty() else String(map.get(ORIGIN, ""))
	var included := map.has(FIELD)
	if included:
		result.problem = _bundle_problem(map, bundle, stock)
		if not String(result.problem).is_empty():
			return result
	if not included:
		var snapshot := _snapshot(map, stock, Library.ROOT)
		bundle = snapshot.bundle
		if not String(snapshot.problem).is_empty():
			result.problem = "%s（%s）" % [snapshot.problem, path]
			return result
		if bundle.is_empty():
			return result
	var packed := bundle.duplicate(true)
	for layer: Dictionary in packed.tiles:
		var source := Cutscene.adjacent_asset_path(origin, layer.image, true) if included else String(layer.image)
		var bytes := png_bytes(source, stock)
		if bytes.is_empty():
			if included and allow_missing and not source.is_empty():
				continue
			result.problem = "戦場「%s」の地形タイル「%s」のPNGを開けません：%s" % [map.get("name", path.get_file()), layer.id, layer.image]
			return result
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(bytes)
		var filename := "terrain-tile-%s.png" % hash.finish().hex_encode()
		result.sheets[filename] = bytes
		layer.image = "./" + filename
	result.problem = _bundle_problem(map, packed, stock)
	if not String(result.problem).is_empty():
		return result
	result.changed = not included or packed != bundle
	map[FIELD] = packed
	map.erase(ORIGIN)
	return result


# 同梱PNGが抜けた場合は、作品検査から正確な欄へ戻れる情報も返す。
static func issues(map: Dictionary, path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not map.has(FIELD):
		return out
	var bundle := _bundle(map)
	var stock := _read_json(TILESET)
	var problem := _bundle_problem(map, bundle, stock)
	if not problem.is_empty():
		out.append({"unsafe": true, "message": problem})
		return out
	for index: int in bundle.tiles.size():
		var tile: Dictionary = bundle.tiles[index]
		var source := Cutscene.adjacent_asset_path(path, tile.image, true)
		if png_bytes(source, stock).is_empty():
			out.append({"unsafe": source.is_empty(), "sheet_path": tile.image,
				"sheet_field": [FIELD, "tiles", index, "image"], "sheet_frames": 4, "path": source,
				"message": "地形タイル「%s」のPNGを開けません：%s" % [tile.id, tile.image]})
	return out


# タイルシートの16区画を読み取れるPNGだけを同梱する。
static func png_bytes(path: String, stock := _read_json(TILESET)) -> PackedByteArray:
	if path.get_extension().to_lower() != "png" or not FileAccess.file_exists(path):
		return PackedByteArray()
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
		return PackedByteArray()
	return bytes if tile_image_size_ok(image, stock) else PackedByteArray()


# 検査した画像と実際に書き込むバイトを同じ読み取りから得る。
static func tile_image_size_ok(image: Image, stock := _read_json(TILESET)) -> bool:
	var minimum := Vector2i(int(stock.get("tile_w", 32)) * 4, int(stock.get("tile_h", 16)) * 4)
	return image.get_width() >= minimum.x and image.get_height() >= minimum.y


# 共通タイルの他に、定義や地図固有の上書きから参照する実際のタイルを確定する。
static func _snapshot(map: Dictionary, stock: Dictionary, root: String) -> Dictionary:
	var world := String(map.get("world", ""))
	var local := World._read("共通" if world.is_empty() else world, root)
	if local.has("error"):
		return {"bundle": {}, "problem": local.error}
	var aliases := {}
	var common := Effects.terrains_v2(_read_json(TERRAINS))
	var resolved := World.resolve(common, world, root, aliases)
	var rows := Library.load_tiles(root, world)
	var combined := Library.tileset_with_tiles(stock, rows)
	var stock_layers := _layers(stock)
	var combined_layers := _layers(combined)
	var overrides := map_overrides(map, aliases)
	var selected := stock_layers.duplicate()
	for id: String in resolved:
		var layer := World.tile_id(id, resolved[id], combined)
		if combined_layers.has(layer):
			selected[layer] = combined_layers[layer]
		var authored: Variant = overrides.get(id, {})
		if not authored is Dictionary:
			authored = {}
		var explicit := String(authored.get("tile", resolved[id].get("tile", "")))
		if not explicit.is_empty() and not combined_layers.has(explicit):
			return {"bundle": {}, "problem": "地形「%s」が使うタイル「%s」が見つかりません" % [id, explicit]}
		if combined_layers.has(explicit):
			selected[explicit] = combined_layers[explicit]
	var problem := _reference_problem(map, resolved, aliases)
	if not problem.is_empty():
		return {"bundle": {}, "problem": problem}
	var custom := []
	var order := []
	var sources := _layers({"layers": rows})
	for layer: Dictionary in combined.layers:
		var id: String = layer.id
		if not selected.has(id):
			continue
		order.append(id)
		if sources.has(id):
			var source: Dictionary = sources[id]
			var folder := root.path_join(source.world)
			var relative: String = source.image.trim_prefix(folder + "/")
			if not _library_image_path(root, source.world, relative):
				return {"bundle": {}, "problem": "地形タイル「%s」の画像の場所が正しくありません" % id}
			custom.append(layer.duplicate(true))
	if custom.is_empty() and resolved.keys() == common.keys() and resolved == common and aliases.is_empty() and world.is_empty():
		return {"bundle": {}, "problem": ""}
	var mapping := {}
	for id: String in combined.terrain_layer:
		if selected.has(combined.terrain_layer[id]):
			mapping[id] = combined.terrain_layer[id]
	return {"bundle": {"version": 1, "definitions": resolved, "terrain_order": resolved.keys(),
		"aliases": aliases, "tiles": custom, "layer_order": order, "terrain_layer": mapping}, "problem": ""}


# ライブラリから持ち出す画像は、選ばれた世界内の通常ファイルに限る。
static func _library_image_path(root: String, world: String, relative: String) -> bool:
	var folder := DirAccess.open(root)
	if folder == null or not World.valid_world(world) or folder.is_link(world):
		return false
	folder = DirAccess.open(root.path_join(world))
	for part: String in relative.split("/"):
		if folder == null or not part.is_valid_filename() or part in ["", ".", ".."] or folder.is_link(part):
			return false
		if folder.dir_exists(part):
			folder = DirAccess.open(folder.get_current_dir().path_join(part))
	return not relative.contains("\\") and not relative.is_absolute_path()


# 地図本体や覆い・崖で使う地形が、同じ改名対応表で解決できることを確認する。
static func _reference_problem(map: Dictionary, defs: Dictionary, aliases: Dictionary) -> String:
	var ids: Array = []
	var palette: Variant = map.get("terrain_palette")
	if palette is Dictionary:
		ids.append_array(palette.values())
	for key: String in ["cover", "side"]:
		var rows: Variant = map.get(key, [])
		if rows is Array:
			for row: Variant in rows:
				if row is Array and row.size() == 2 and row[1] is String and not row[1].is_empty():
					ids.append(row[1])
	for id: Variant in ids:
		if not defs.has(aliases.get(id, id)):
			return "戦場「%s」で使う地形「%s」の定義が見つかりません" % [map.get("name", ""), id]
	return ""


# 地図に残った旧IDの設定は、同じ新IDを明記した設定がある場合に譲る。
static func map_overrides(map: Dictionary, aliases: Dictionary) -> Dictionary:
	var overrides: Dictionary = map.terrain_overrides.duplicate() if map.get("terrain_overrides") is Dictionary else {}
	for old: String in aliases:
		var current: String = aliases[old]
		if overrides.has(old) and not overrides.has(current):
			overrides[current] = overrides[old]
		overrides.erase(old)
	return overrides


# PNGのファイル名に加え、重ね順と描画に必要なタイル参照がそろっているか検査する。
static func _bundle_problem(map: Dictionary, bundle: Dictionary, stock: Dictionary) -> String:
	if bundle.is_empty():
		return "戦場「%s」の同梱地形の形式を確認してください。" % map.get("name", "")
	var layers := _layers(stock)
	layers.merge(_layers({"layers": bundle.tiles}), true)
	for id: String in bundle.layer_order:
		if not layers.has(id):
			return "戦場「%s」の同梱地形にタイル「%s」がありません。" % [map.get("name", ""), id]
	var overrides := map_overrides(map, bundle.aliases)
	for id: String in bundle.terrain_order:
		for row: Variant in [bundle.definitions[id], overrides.get(id, {})]:
			if not row is Dictionary:
				continue
			var cost: Variant = row.get("cost")
			var tile: Variant = row.get("tile", "")
			if (cost != null and (not (cost is int or cost is float) or not is_finite(float(cost)))) or not tile is String:
				return "戦場「%s」の地形「%s」の設定が正しくありません。" % [map.get("name", ""), id]
			if not tile.is_empty() and not bundle.layer_order.has(tile):
				return "戦場「%s」の地形「%s」にタイル「%s」がありません。" % [map.get("name", ""), id, tile]
			var effects: Variant = row.get("effects", [])
			if not effects is Array:
				return "戦場「%s」の地形「%s」の効果を確認してください。" % [map.get("name", ""), id]
			for effect: Variant in effects:
				if effect is String:
					continue
				if not effect is Dictionary or not effect.get("id") is String or not typeof(effect.get("stacks", 1)) in [TYPE_INT, TYPE_FLOAT]:
					return "戦場「%s」の地形「%s」の効果を確認してください。" % [map.get("name", ""), id]
	return _reference_problem(map, bundle.definitions, bundle.aliases)


# 台帳から参照する定義と順序の形を検査する。
static func _bundle(map: Dictionary) -> Dictionary:
	var value: Variant = map.get(FIELD)
	if not value is Dictionary or value.get("version") != 1:
		return {}
	for key: String in ["definitions", "aliases", "terrain_layer"]:
		if not value.get(key) is Dictionary:
			return {}
	for key: String in ["terrain_order", "layer_order", "tiles"]:
		if not value.get(key) is Array:
			return {}
	if value.definitions.is_empty() or value.terrain_order.size() != value.definitions.size() or value.layer_order.is_empty():
		return {}
	var seen := {}
	for id: Variant in value.terrain_order:
		if not id is String or not value.definitions.get(id) is Dictionary or seen.has(id):
			return {}
		seen[id] = true
	for old: Variant in value.aliases:
		if not old is String or not value.aliases[old] is String or not seen.has(value.aliases[old]):
			return {}
	seen.clear()
	for id: Variant in value.layer_order:
		if not id is String or seen.has(id):
			return {}
		seen[id] = true
	for id: Variant in value.terrain_layer:
		if not value.terrain_layer[id] is String or not seen.has(value.terrain_layer[id]):
			return {}
	var images := {}
	for row: Variant in value.tiles:
		if not row is Dictionary or not row.get("image") is String or not row.get("id") is String or not seen.has(row.id) or images.has(row.id):
			return {}
		if not row.get("fall") is Array or row.fall.size() != 2 or not row.fall[0] is String or not row.fall[1] is String:
			return {}
		images[row.id] = true
	return value


# タイルのIDで順序表と画像を結びつける。
static func _layers(definition: Dictionary) -> Dictionary:
	var out := {}
	for row: Dictionary in definition.get("layers", []):
		out[row.id] = row
	return out


# 本体の地形とタイル台帳を読む。
static func _read_json(path: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}
