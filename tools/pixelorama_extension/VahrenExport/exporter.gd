# 描いたアニメを vahren-extension の素材ライブラリへ書き出す係（画面を持たない。試験からも呼べる）
#   書き出す先：<素材ライブラリ>/<世界>/anims/<ID>/001.png, 002.png, …
#   library.json の "anims" に {name, sequence, fps, foot, durations_ms（コマごとの表示時間が違うとき）, tags} を書く。
#   ほかの中身（objects・sounds など）はそのまま残す。
# 設定（書き出す先・世界・ID・足元の点）は、Pixelorama の作品の「user_data」に JSON で残す（.pxo に保存される）
extends RefCounted

const KEY := "vahren"


# 作品の設定を読む。無い所は既定値（足元＝絵の下の真ん中）
static func settings(project) -> Dictionary:
	var s := {}
	var data = JSON.parse_string(String(project.user_data)) if String(project.user_data).begins_with("{") else null
	if data is Dictionary and data.get(KEY) is Dictionary:
		s = data[KEY].duplicate()
	var w := int(project.size.x)
	var h := int(project.size.y)
	if not s.has("foot"): s["foot"] = [w / 2, h - 1]
	if not s.has("world"): s["world"] = "共通"
	if not s.has("id"): s["id"] = make_id(String(project.name))
	if not s.has("name"): s["name"] = String(project.name)
	if not s.has("root"): s["root"] = ""
	if not s.has("tags"): s["tags"] = true
	return s


# 作品の設定を書く（user_data がほかの JSON なら、その中に "vahren" として足す。文字だけなら残して JSON にする）
static func save_settings(project, s: Dictionary) -> void:
	var data = JSON.parse_string(String(project.user_data)) if String(project.user_data).begins_with("{") else null
	if not data is Dictionary:
		data = {}
		if String(project.user_data) != "":
			data["text"] = String(project.user_data)
	data[KEY] = s
	project.user_data = JSON.stringify(data)


# ファイル名に使える ID（英数字と _）。作品の名前から作る
static func make_id(name: String) -> String:
	var out := ""
	for ch in name.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			out += ch
		elif ch in [" ", "-", "."]:
			out += "_"
	return out if out != "" else "anim"


static func valid_id(id: String) -> bool:
	if id == "": return false
	for ch in id:
		if not ((ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_"):
			return false
	return true


# 1 コマを、見えているレイヤーを重ねた 1 枚の絵にする
static func frame_image(project, frame) -> Image:
	var img := Image.create_empty(int(project.size.x), int(project.size.y), false, Image.FORMAT_RGBA8)
	DrawingAlgos.blend_layers(img, frame, Vector2i.ZERO, project)
	return img


# 書き出す。戻り値：{"ok": bool, "message": 文字, "files": 書いた絵の数}
static func export_project(project, s: Dictionary) -> Dictionary:
	var root := String(s.get("root", "")).strip_edges()
	var world := String(s.get("world", "共通")).strip_edges()
	var id := String(s.get("id", ""))
	if root == "" or not DirAccess.dir_exists_absolute(root):
		return {"ok": false, "message": "素材ライブラリのフォルダが見つかりません：%s" % root, "files": 0}
	if world == "" or world.contains("/") or world.contains("\\") or world.contains(".."):
		return {"ok": false, "message": "世界の名前が正しくありません：%s" % world, "files": 0}
	if not valid_id(id):
		return {"ok": false, "message": "ID は英小文字・数字・_ だけにしてください：%s" % id, "files": 0}
	var frames: Array = project.frames
	if frames.is_empty():
		return {"ok": false, "message": "コマがありません", "files": 0}
	var dir := root.path_join(world).path_join("anims").path_join(id)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return {"ok": false, "message": "フォルダを作れません：%s" % dir, "files": 0}
	# 前に書いた、今より多いコマの絵は消す（コマを減らしたとき）
	var old := DirAccess.open(dir)
	if old != null:
		for f in old.get_files():
			if f.ends_with(".png") and f.get_basename().is_valid_int() and int(f.get_basename()) > frames.size():
				old.remove(f)
	var sequence: Array = []
	var durations: Array = []
	var uneven := false
	var fps := maxf(0.01, float(project.fps))
	for i in frames.size():
		var file := "%03d.png" % (i + 1)
		var img := frame_image(project, frames[i])
		if img.save_png(dir.path_join(file)) != OK:
			return {"ok": false, "message": "絵を保存できません：%s" % dir.path_join(file), "files": i}
		sequence.append("anims/%s/%s" % [id, file])
		var d := float(frames[i].duration)
		if absf(d - 1.0) > 0.0001: uneven = true
		durations.append(roundi(d / fps * 1000.0))
	var entry := {"name": String(s.get("name", id)), "sequence": sequence, "fps": fps, "foot": s.get("foot", [0, 0])}
	if uneven:
		entry["durations_ms"] = durations
	if bool(s.get("tags", true)) and not project.animation_tags.is_empty():
		var tags := {}
		for t in project.animation_tags:
			tags[String(t.name)] = [int(t.from) - 1, int(t.to) - 1]   # 0 から数えたコマの番号（両端を含む）
		entry["tags"] = tags
	var lib_path := root.path_join(world).path_join("library.json")
	var lib := {}
	if FileAccess.file_exists(lib_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(lib_path))
		if not parsed is Dictionary:
			return {"ok": false, "message": "library.json を読めません（書き換えずにやめました）：%s" % lib_path, "files": frames.size()}
		lib = parsed
	var anims: Dictionary = lib.get("anims", {})
	anims[id] = entry
	lib["anims"] = anims
	var f := FileAccess.open(lib_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "message": "library.json に書けません：%s" % lib_path, "files": frames.size()}
	f.store_string(JSON.stringify(lib, "\t", false) + "\n")
	f.close()
	return {"ok": true, "message": "「%s」（%s）を %d コマ書き出しました：%s" % [entry.name, id, frames.size(), dir], "files": frames.size()}
