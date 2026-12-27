extends RefCounted
# 「物を作る」の素材の管理：お気に入り・最近開いた物・タグでの検索・台帳の控え（書く前に写す）・下書きの自動保存。
#   お気に入りと最近開いた物は、このパソコンのエディターの設定（user://object_maker.cfg）に覚える。台帳には書かない。
#   控えは user://object_maker_backups/<世界>/ に、世界ごとに新しい 10 個まで残す。
#   下書きは user://object_maker_recovery.json に 1 つだけ。保存・破棄・削除で消す。

# 置き場所（試験では一時フォルダへ向け替える。ふだんは変えない）
static var CFG := "user://object_maker.cfg"
static var BACKUPS := "user://object_maker_backups"
static var RECOVERY := "user://object_maker_recovery.json"
const RECENT_MAX := 8
const BACKUP_MAX := 10


static func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(CFG)
	return c


static func favorites(world: String) -> Array:
	return _cfg().get_value("favorites", world, [])


static func is_favorite(world: String, id: String) -> bool:
	return favorites(world).has(id)


static func toggle_favorite(world: String, id: String) -> bool:
	var c := _cfg()
	var list: Array = c.get_value("favorites", world, [])
	var on := not list.has(id)
	if on: list.append(id)
	else: list.erase(id)
	c.set_value("favorites", world, list)
	c.save(CFG)
	return on


static func recent(world: String) -> Array:
	return _cfg().get_value("recent", world, [])


static func touch_recent(world: String, id: String) -> void:
	var c := _cfg()
	var list: Array = c.get_value("recent", world, [])
	list.erase(id)
	list.push_front(id)
	while list.size() > RECENT_MAX: list.pop_back()
	c.set_value("recent", world, list)
	c.save(CFG)


static func tags_of(rec: Dictionary) -> Array:
	var v: Variant = rec.get("tags", [])
	if v is String: return Array((v as String).split(",", false)).map(func(t): return String(t).strip_edges())
	return (v as Array).map(func(t): return String(t)) if v is Array else []


# 検索の言葉に当たるか。「#木」でタグ、「★」でお気に入り、それ以外は名前・分類・ID・タグ・出どころの一部
static func matches(rec: Dictionary, id: String, query: String, favs: Array) -> bool:
	for word: String in query.split(" ", false):
		if word == "★":
			if not favs.has(id): return false
		elif word.begins_with("#") and word.length() > 1:
			if not tags_of(rec).has(word.substr(1)): return false
		else:
			var text := "%s %s %s %s %s" % [rec.get("name", ""), rec.get("category", ""), id, " ".join(tags_of(rec)), rec.get("source", "")]
			if not text.containsn(word): return false
	return true


# 控えのフォルダ（素材ライブラリの場所ごと・世界ごとに分ける）
static func _backup_dir(root: String, world: String) -> String:
	return BACKUPS.path_join("%s-%08x" % [world.validate_filename(), hash(root) & 0xffffffff])


# 台帳（root/world/library.json）を書く前に今の中身を控えに写す。写した先（無ければ空）
static func backup(path: String, world: String) -> String:
	if not FileAccess.file_exists(path): return ""
	# 一時フォルダの台帳（試験など）は、控えの置き場所を向け替えていなければ写さない（控えのフォルダが増え続けないように）
	if BACKUPS.begins_with("user://") and ProjectSettings.globalize_path(path).begins_with(OS.get_temp_dir()): return ""
	var dir := _backup_dir(path.get_base_dir().get_base_dir(), world)
	DirAccess.make_dir_recursive_absolute(dir)
	var dest := dir.path_join("library-%d-%015d.json" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()])
	var text := FileAccess.get_file_as_string(path)
	var f := FileAccess.open(dest, FileAccess.WRITE)
	if f == null: return ""
	f.store_string(text)
	f.close()
	var files := Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool: return n.begins_with("library-"))
	files.sort()
	while files.size() > BACKUP_MAX:
		DirAccess.remove_absolute(dir.path_join(files.pop_front()))
	return dest


static func backups(root: String, world: String) -> Array:
	var dir := _backup_dir(root, world)
	var files := Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool: return n.begins_with("library-"))
	files.sort()
	files.reverse()
	return files.map(func(n: String) -> String: return dir.path_join(n))


static func save_recovery(root: String, world: String, id: String, draft: Dictionary, is_new: bool) -> void:
	var f := FileAccess.open(RECOVERY, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify({"root": root, "world": world, "id": id, "draft": draft, "new": is_new, "time": int(Time.get_unix_time_from_system())}))
	f.close()


# root の素材ライブラリの下書きだけを返す（別の場所の台帳の下書きは触らない）
static func load_recovery(root: String) -> Dictionary:
	if not FileAccess.file_exists(RECOVERY): return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(RECOVERY))
	if not v is Dictionary or not v.get("draft") is Dictionary or String(v.get("id", "")) == "": return {}
	if String(v.get("root", "")) != root: return {}
	return v


static func clear_recovery() -> void:
	if FileAccess.file_exists(RECOVERY): DirAccess.remove_absolute(RECOVERY)
