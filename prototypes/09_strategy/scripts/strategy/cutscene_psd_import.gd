# PSD/PSB読取結果を、編集できるレイヤー木と透過PNGへ変換する。
# 合成済みプレビューは使わず、対応しない効果は帯を作る前に知らせる。
extends RefCounted

const Reader := preload("cutscene_psd_reader.gd")
const Cuts := preload("cutscene_sample.gd")
const EXTENSIONS := ["psd", "psb"]
const CACHE := "user://cutscene-psd-import"
const DIRECTORY_PREFIX := "layers-"
const MARKER := ".cutscene-psd-import"
const METADATA := ["luni", "lsct", "lsdk", "lyid", "lclr", "lyvr", "lnsr", "lspf", "fxrp", "shmd"]


# 生成したフォルダーの所有権は成功時だけ呼び出し元に渡す。
static func read(path: String, cancelled := Callable()) -> Dictionary:
	if _stopped(cancelled):
		return _failure(path, "読み込みを中止しました。")
	var document := Reader.read(path)
	if not String(document.problem).is_empty():
		return _failure(path, document.problem)
	var layers: Array[Dictionary] = document.layers
	var tree: Array[Dictionary] = []
	var parents: Array = [tree]
	var picture_ids := {}
	var count := 0
	var bytes := 0
	for layer: Dictionary in layers:
		if _stopped(cancelled):
			return _failure(path, "読み込みを中止しました。")
		var section: int = layer.section
		if section == 3:
			if parents.size() > Cuts.COMPOSITION_MAX_DEPTH:
				return _failure(path, "グループの入れ子は%d段までです。" % Cuts.COMPOSITION_MAX_DEPTH)
			parents.append([])
			continue
		var problem := _layer_problem(layer, picture_ids)
		if not problem.is_empty():
			return _failure(path, "レイヤー「%s」 %s" % [layer.name, problem])
		if section == 0:
			picture_ids[layer.index] = true
			var image: Image = layer.image
			if image != null:
				bytes += image.get_width() * image.get_height() * 4
		else:
			layer.children = parents.pop_back()
		parents[-1].append(layer)
		count += 1
	if tree.is_empty():
		return _failure(path, "編集できるレイヤーがありません。")
	var folder := "" if picture_ids.is_empty() else _make_folder()
	if not picture_ids.is_empty() and folder.is_empty():
		return _failure(path, "展開した画像を保存するフォルダーを作れません。")
	for layer: Dictionary in layers:
		if layer.section != 0:
			continue
		if _stopped(cancelled):
			discard(folder)
			return _failure(path, "読み込みを中止しました。")
		var image: Image = layer.image
		# 空の通常レイヤーも編集できるように、透明な1画素でその位置を保つ。
		if image == null:
			image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
			bytes += 4
		var target := folder.path_join("layer-%04d.png" % int(layer.index))
		if image.save_png(target) != OK:
			discard(folder)
			return _failure(path, "レイヤー「%s」の画像を保存できません。" % layer.name)
		layer.source = target
		layer.erase("image")
	return {"problem": "", "folder": folder, "size": document.size, "layers": tree,
		"rgba_bytes": bytes, "track_count": count}


# 既存の帯で再現できる通常画像・グループ・クリッピングだけを受け付ける。
static func _layer_problem(layer: Dictionary, picture_ids: Dictionary) -> String:
	if layer.has_pixel_mask:
		return "ピクセルマスクには対応していません。"
	for tag: String in layer.tags:
		if tag not in METADATA:
			return "効果または設定「%s」には対応していません。" % tag
	if layer.section == 0:
		if layer.blend != "norm":
			return "通常以外の合成モードには対応していません。"
		if layer.clipped and not picture_ids.has(layer.clip_base):
			return "クリッピングの土台には同じグループの通常画像が必要です。"
	else:
		var mode: String = layer.group_blend if not String(layer.group_blend).is_empty() else layer.blend
		if layer.clipped or mode not in ["norm", "pass"] or (mode == "pass" and int(layer.opacity) != 255):
			return "このグループの合成やクリッピングには対応していません。"
	return ""


# 他の取り込みや履歴から参照しているPNGを上書きしない。
static func _make_folder() -> String:
	var root := ProjectSettings.globalize_path(CACHE).simplify_path()
	if DirAccess.make_dir_recursive_absolute(root) != OK:
		return ""
	var cache_parent := DirAccess.open(root.get_base_dir())
	if cache_parent == null or cache_parent.is_link(root.get_file()):
		return ""
	var nonce := Crypto.new().generate_random_bytes(16)
	if nonce.size() != 16:
		return ""
	var folder := root.path_join(DIRECTORY_PREFIX + nonce.hex_encode())
	if DirAccess.make_dir_absolute(folder) != OK:
		return ""
	var marker := FileAccess.open(folder.path_join(MARKER), FileAccess.WRITE)
	if marker == null:
		DirAccess.remove_absolute(folder)
		return ""
	marker.close()
	return folder


# この取り込みが作った画像だけを削除する。
static func discard(folder: String) -> void:
	var root := ProjectSettings.globalize_path(CACHE).simplify_path()
	var path := folder.simplify_path()
	var leaf := path.get_file()
	if path.get_base_dir() != root or not leaf.begins_with(DIRECTORY_PREFIX):
		return
	var suffix := leaf.trim_prefix(DIRECTORY_PREFIX)
	if suffix.length() != 32 or not suffix.is_valid_hex_number(false):
		return
	var cache_parent := DirAccess.open(root.get_base_dir())
	var root_dir := DirAccess.open(root)
	if cache_parent == null or cache_parent.is_link(root.get_file()) or root_dir == null or root_dir.is_link(leaf):
		return
	var directory := DirAccess.open(path)
	if directory == null or directory.is_link(MARKER) or not directory.file_exists(MARKER):
		return
	for file: String in directory.get_files():
		if file.begins_with("layer-") and file.get_extension() == "png" \
				and file.get_basename().trim_prefix("layer-").is_valid_int():
			if directory.remove(file) != OK:
				return
	directory.remove(MARKER)
	root_dir.remove(leaf)


# 編集面を閉じた場合に残りの生成を取りやめる。
static func _stopped(cancelled: Callable) -> bool:
	return cancelled.is_valid() and cancelled.call()


# ドロップされたファイルを見分けられるように原因へ名前を添える。
static func _failure(path: String, problem: String) -> Dictionary:
	return {"problem": "「%s」 %s" % [path.get_file(), problem]}
