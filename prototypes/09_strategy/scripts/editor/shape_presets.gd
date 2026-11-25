# 「形を作る」道具の設定とカーブを、名前を付けた形として読み書きする。
# 配布する組み込みの形は読み取り専用。同名の自分の形があれば、そちらを表示する。
extends RefCounted

const BUILTIN_PATH := "res://data/editor/shape_presets.json"
const FORMAT := "vahren-shape-presets"
const VERSION := 1

static var user_path := "user://shape_presets.json"


# 未作成のファイルは空、既存ファイルが読めない場合は null にして区別する。
static func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return null
	var doc: Variant = json.data
	if not doc is Dictionary or doc.get("format") != FORMAT or doc.get("version") != VERSION:
		return null
	var presets: Variant = doc.get("presets")
	if not presets is Dictionary:
		return null
	for item in presets.values():
		if not _is_preset(item):
			return null
		# JSON の数値はすべて小数として読み込まれる。道具の整数設定と同じ型に戻す。
		for key in ["radius", "height", "snap_step"]:
			item[key] = int(item[key])
	return presets


# JSON の整数と小数を受け取り、道具に入力できる整数かを調べる。
static func _integer_in(value: Variant, low: int, high: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low and value <= high and value == floor(value)


# 保存した設定と点列を、道具に安全に渡せるか確かめる。
static func _is_preset(item: Variant) -> bool:
	if not item is Dictionary or not item.has_all(["kind", "radius", "height", "mode", "snap_step", "curve"]):
		return false
	if not item.kind in ["revolve", "sweep", "edge"] or not item.mode in ["replace", "add", "max", "min"]:
		return false
	if not _integer_in(item.radius, 1, 256) or not _integer_in(item.height, -255, 255) or not _integer_in(item.snap_step, 1, 32):
		return false
	if not item.curve is Array or item.curve.size() < 2:
		return false
	for point in item.curve:
		if not point is Array or point.size() != 5 or not point[4] in ["smooth", "corner"]:
			return false
		for i in 4:
			if not typeof(point[i]) in [TYPE_INT, TYPE_FLOAT] or not is_finite(point[i]):
				return false
	return true


# 自分の形を優先して組み込みと合わせ、名前の順で返す。
static func load_all() -> Dictionary:
	var all := {}
	for path in [BUILTIN_PATH, user_path]:
		var presets: Variant = _read(path)
		if presets is Dictionary:
			all.merge(presets, true)
	all.sort()
	return all


# 組み込みに同じ名前があるかを、自分の上書きとは独立に調べる。
static func is_builtin(name: String) -> bool:
	var presets: Variant = _read(BUILTIN_PATH)
	return presets is Dictionary and presets.has(name.strip_edges())


# 組み込みへの上書きを含めて、自分のファイルから消せる形かを調べる。
static func has_user(name: String) -> bool:
	var presets: Variant = _read(user_path)
	return presets is Dictionary and presets.has(name.strip_edges())


# 一時ファイルへの書き込みが完了してから、本来の保存先と入れ替える。
static func _write(presets: Dictionary) -> String:
	var doc := {"format": FORMAT, "version": VERSION, "presets": presets}
	var temp := "%s.%d.%d.tmp" % [user_path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return "自分の形を書き込めません：%s" % user_path
	# 接線と点の座標を丸めず、編集したカーブを読み直せる精度で保存する。
	var written := file.store_string(JSON.stringify(doc, "\t", true, true) + "\n")
	file.flush()
	var error := file.get_error()
	file.close()
	if not written or error != OK or DirAccess.rename_absolute(temp, user_path) != OK:
		DirAccess.remove_absolute(temp)
		return "自分の形を保存できません：%s" % user_path
	return ""


# 同名の場合も自分のファイルだけを更新する。成功は空文字、失敗は理由を返す。
static func save_user(name: String, preset: Dictionary) -> String:
	var key := name.strip_edges()
	if key.replace("　", "").strip_edges().is_empty():
		return "形の名前を入力してください"
	if not _is_preset(preset):
		return "形の設定かカーブの点を読み取れません"
	var presets: Variant = _read(user_path)
	if presets == null:
		return "自分の形を読み取れないため、上書きできません：%s" % user_path
	presets[key] = preset
	return _write(presets)


# 自分の形だけを消す。同名の組み込みがあれば次の読み込みで再び見える。
static func remove_user(name: String) -> String:
	var key := name.strip_edges()
	var presets: Variant = _read(user_path)
	if presets == null:
		return "自分の形を読み取れないため、削除できません：%s" % user_path
	if not presets.has(key):
		return "組み込みの形は消せません" if is_builtin(key) else "自分の形にその名前がありません"
	presets.erase(key)
	return _write(presets)


# 道具の現在値を取り出す。高さの刻みは「高さ」の道具と共有している。
static func from_tool(tool) -> Dictionary:
	return {
		"kind": tool.kind, "radius": tool.radius, "height": tool.height, "mode": tool.mode,
		"snap_step": tool.editor.tools[1].snap_step, "curve": tool.shape.to_points(),
	}


# 保存した各設定を道具へ戻し、カーブの窓にも新しい点列を渡す。
static func apply(tool, preset: Dictionary) -> void:
	if not _is_preset(preset):
		return
	tool.kind = preset.kind
	tool.radius = int(preset.radius)
	tool.height = int(preset.height)
	tool.mode = preset.mode
	tool.editor.tools[1].snap_step = int(preset.snap_step)
	tool.shape = ShapeCurve.from_points(preset.curve)
