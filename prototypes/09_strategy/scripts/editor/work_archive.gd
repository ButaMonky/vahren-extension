extends RefCounted
const Map:=preload("../battle_map.gd")
const Layers:=preload("layer_stack.gd")
const CODEC:="layers-zstd-1"

static func pack(data: Dictionary) -> Dictionary:
	if data.is_empty():return data
	var raw:=var_to_bytes(data)
	return {"codec":CODEC,"raw":raw.size(),"bytes":Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_ZSTD))}

static func unpack(data: Dictionary) -> Dictionary:
	if not data.has("codec"):return data
	if data.codec!=CODEC:return {}
	var length:=int(data.get("raw",0))
	if length<1 or length>1073741824:return {}
	var compressed:=Marshalls.base64_to_raw(data.get("bytes",""))
	var bytes:=compressed.decompress(length,FileAccess.COMPRESSION_ZSTD)
	if bytes.size()!=length:return {}
	var result=bytes_to_var(bytes)
	return result if result is Dictionary else {}

# メイン側では参照型の一覧だけをコピーし、大きな連続配列は書き込み時コピーを利用する。
static func map_snapshot(source) -> RefCounted:
	var map:=Map.new()
	for key in ["name","world","weather","bgm","width","height","sea","visual_threshold","variation_seed","visual_seed","heights","edge","void_cells"]:
		map.set(key,source.get(key))
	for key in ["terrain","cover","side","auto_exclusions","variant_pins","objects","points","areas","zones","deploy","gimmicks","terrain_overrides","gimmick_scripts"]:
		map.set(key,source.get(key).duplicate(true))
	var object_assets: Variant = source._object_loop_bundle
	map._object_loop_bundle = object_assets.duplicate(true) if object_assets is Dictionary else object_assets
	map._object_loop_origin = source._object_loop_origin
	map._terrain_asset_model = source.terrain_asset_model().duplicate(true)
	map.borders.horizontal=source.borders.horizontal.duplicate()
	map.borders.vertical=source.borders.vertical.duplicate()
	return map

static func stack_snapshot(stack,map=null) -> RefCounted:
	var copy:=Layers.new()
	copy.selected=stack.selected
	for row in stack.layers:
		var l:Dictionary=row.duplicate()
		l.terrain=row.terrain.duplicate() if row.has_terrain else []
		for key in Layers.Surfaces.KEYS: l[key]=row[key].duplicate()
		copy.layers.append(l)
	if map!=null and copy.layers.size()==1:
		copy.layers[0].heights=PackedFloat32Array(Array(map.heights))
		copy.layers[0].terrain=map.terrain
		for key in Layers.Surfaces.KEYS: copy.layers[0][key]=map.get(key).duplicate()
	return copy
