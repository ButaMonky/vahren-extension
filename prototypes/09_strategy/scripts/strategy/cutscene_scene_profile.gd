# シーン名やラベル、帯は含めず、作成・設定の両方から読み込む。
extends RefCounted

const DIRECTORY := "user://cutscene_scene_profiles"
const KEYS := ["width","height","rate","audio","background"]


static func read_all() -> Dictionary:
	var result := {}
	if not DirAccess.dir_exists_absolute(DIRECTORY):
		return result
	for file in DirAccess.get_files_at(DIRECTORY):
		if not file.ends_with(".json"):
			continue
		var profile: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY.path_join(file)))
		if not profile is Dictionary or not profile.get("name") is String:
			continue
		if KEYS.all(func(key): return profile.get(key) is String):
			result[profile.name] = profile
	return result


static func save(caption: String, fields: Dictionary) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(DIRECTORY)
	if error != OK:
		return error
	var profile := {"name":caption}
	for key in KEYS:
		profile[key] = fields[key].text.strip_edges()
	var path := DIRECTORY.path_join(caption.sha256_text()+".json")
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	var saved := file.store_string(JSON.stringify(profile))
	file.close()
	if not saved:
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(path+".tmp",path)


static func draw_icon(button: Button) -> void:
	var ink := Color("222222")
	var outline := PackedVector2Array([Vector2(7,5),Vector2(13,5),Vector2(18,10),
		Vector2(18,20),Vector2(7,20),Vector2(7,5)])
	button.draw_polyline(outline,ink,1,true)
	button.draw_polyline(PackedVector2Array([Vector2(13,5),Vector2(13,10),Vector2(18,10)]),ink,1,true)
