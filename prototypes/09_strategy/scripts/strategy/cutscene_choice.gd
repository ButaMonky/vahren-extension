# 演出の中の選択画面（帯 choice）の決まり：保存形の既定値と検査。
# 帯1つ＝選択画面1つ。段階A（形・検査・描画・右パネル）まで。止まって選ぶ動きは段階B。
# 目印＝演出の時間軸の名前付きの点（markers の label）。
extends RefCounted

const KIND := "choice"
const ITEM_MAX := 24
const MIN_LENGTH := 1.0 / 60.0
const EASINGS := ["linear", "in", "out", "inout", "step"]
const LOOK_NAMES := ["normal", "hover", "selected"]
const LOOK_TITLES := {"normal": "ふつう", "hover": "カーソル", "selected": "選んだ"}
const PRESETS := ["vertical_list", "horizontal_row", "grid", "character_select", "window_list", "yes_no", "cards", "ring"]
const DURATION_MAX := 5.0
const SCALE_RANGE := Vector2(0.1, 8.0)
const SIZE_MAX := 400.0
const PLATE_MAX := 1920.0
# 帯の設定の既定（properties）。キーを打てるのは x・y・opacity だけ。
const PROPERTY_DEFAULTS := {
	"x": 0.0, "y": 0.0, "opacity": 1.0, "title": "", "title_x": 960.0, "title_y": 300.0,
	"title_size": 40.0, "font_size": 32.0, "text_color": "#ffffffff", "preset": "vertical_list",
	"default_index": 0, "result_name": "", "preview_pick": 0, "preview_wait": 1.0,
}
const DETAIL_DEFAULT := {"x": 0.0, "y": 0.0, "width": 0.0, "height": 0.0, "color": "#101828e8"}
const PLATE_DEFAULT := {"width": 560.0, "height": 56.0, "radius": 8.0, "color": "#203048e0"}
const LOOK_DEFAULTS := {
	"normal": {"x": 960.0, "y": 540.0, "scale": 1.0, "rotation": 0.0, "opacity": 0.85, "color": "#ffffffff", "easing": "out", "duration": 0.1},
	"hover": {"x": 960.0, "y": 540.0, "scale": 1.05, "rotation": 0.0, "opacity": 1.0, "color": "#fff2c0ff", "easing": "out", "duration": 0.1},
	"selected": {"x": 960.0, "y": 540.0, "scale": 1.12, "rotation": 0.0, "opacity": 1.0, "color": "#ffd285ff", "easing": "out", "duration": 0.25},
}


static func default_properties() -> Dictionary:
	var result := PROPERTY_DEFAULTS.duplicate()
	result.detail = DETAIL_DEFAULT.duplicate()
	return result


# 新しい項目。index 番目として縦のリストの見本の位置に置く（段階Dのプリセットまでの仮の置き方）。
static func default_item(index: int, count: int, id: String, label: String) -> Dictionary:
	var item := {"id": id, "label": label, "value": id, "goto": "", "image": "",
		"plate": PLATE_DEFAULT.duplicate(), "text_dx": 0.0, "text_dy": 0.0, "description": "", "looks": {}}
	var offset := (float(index) - (float(count) - 1.0) * 0.5) * 72.0
	for name: String in LOOK_NAMES:
		var look: Dictionary = LOOK_DEFAULTS[name].duplicate()
		look.y = 540.0 + offset
		item.looks[name] = look
	return item


# 項目に欠けた欄を既定で補った写しを返す（描画用。保存する物は変えない）。
static func filled_item(item: Dictionary) -> Dictionary:
	var result := item.duplicate(true)
	result.plate = PLATE_DEFAULT.merged(item.get("plate", {}), true)
	result.looks = {}
	for name: String in LOOK_NAMES:
		result.looks[name] = LOOK_DEFAULTS[name].merged(item.get("looks", {}).get(name, {}), true)
	return result


static func filled_properties(properties: Dictionary) -> Dictionary:
	var result := default_properties()
	result.merge(properties, true)
	result.detail = DETAIL_DEFAULT.merged(properties.get("detail", {}), true)
	return result


# 作品の移設と戦闘への複製で、同じ項目の画像参照を書き換える。
static func image_items(track: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if track.get("items") is Array:
		for item: Variant in track.items:
			if item is Dictionary and item.get("image") is String and not item.image.is_empty():
				result.append(item)
	return result


static func label_names(markers: Variant) -> Array[String]:
	var names: Array[String] = []
	if markers is Array:
		for marker: Variant in markers:
			if marker is Dictionary and marker.get("kind", "label") == "label" and marker.get("name") is String:
				names.append(marker.name)
	return names


static func _num(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _color(value: Variant) -> bool:
	if not value is String or value.length() != 9 or not value.begins_with("#"):
		return false
	return Color.html_is_valid(value)


static func _in(value: Variant, low: float, high: float) -> bool:
	return _num(value) and float(value) >= low and float(value) <= high


static func _index(value: Variant, count: int) -> bool:
	return _num(value) and float(value) == floorf(float(value)) and int(value) >= 0 and int(value) < count


# 帯ひとつの中身を確かめる。問題が無ければ空の文字列。
static func problem(track: Dictionary, markers: Variant) -> String:
	var id := String(track.get("id", ""))
	var head := "帯「%s」：" % id
	var length := float(track.get("end", 0.0)) - float(track.get("start", 0.0))
	if length < MIN_LENGTH - 0.0000001:
		return head + "長さは1/60秒以上にしてください。"
	var items: Variant = track.get("items")
	if not items is Array or items.is_empty() or items.size() > ITEM_MAX:
		return head + "項目は1〜%d個で指定してください。" % ITEM_MAX
	var properties: Variant = track.get("properties", {})
	if not properties is Dictionary:
		return head + "設定を確認してください。"
	var bad := _properties_problem(properties, items.size())
	if not bad.is_empty():
		return head + bad
	var labels := label_names(markers)
	var ids := {}
	var values := {}
	for entry: Variant in items:
		if not entry is Dictionary or not entry.get("id") is String or entry.id.is_empty():
			return head + "項目のIDを指定してください。"
		var item: Dictionary = entry
		var item_head := "帯「%s」の項目「%s」：" % [id, item.id]
		if ids.has(item.id):
			return item_head + "IDが重複しています。"
		ids[item.id] = true
		var value: Variant = item.get("value", "")
		if not value is String or value.is_empty():
			return item_head + "値は空でない文字で指定してください。"
		if values.has(value):
			return item_head + "値「%s」が重複しています。" % value
		values[value] = true
		bad = _item_problem(item, labels)
		if not bad.is_empty():
			return item_head + bad
	return ""


static func _properties_problem(properties: Dictionary, count: int) -> String:
	for key: Variant in properties:
		if not PROPERTY_DEFAULTS.has(key) and key != "detail":
			return "設定「%s」は使えません。" % str(key)
	for key: String in ["x", "y", "title_x", "title_y"]:
		if properties.has(key) and not _in(properties[key], -10000.0, 10000.0):
			return "設定「%s」は数で指定してください。" % key
	if properties.has("opacity") and not _in(properties.opacity, 0.0, 1.0):
		return "不透明度は0〜1で指定してください。"
	for key: String in ["title_size", "font_size"]:
		if properties.has(key) and not _in(properties[key], 1.0, SIZE_MAX):
			return "「%s」は1〜%d で指定してください。" % [key, int(SIZE_MAX)]
	for key: String in ["title", "result_name"]:
		if properties.has(key) and not properties[key] is String:
			return "「%s」は文字で指定してください。" % key
	if properties.has("text_color") and not _color(properties.text_color):
		return "文字色は #rrggbbaa で指定してください。"
	if properties.has("preset") and properties.preset != "" and properties.preset not in PRESETS:
		return "プリセット名を確認してください。"
	for key: String in ["default_index", "preview_pick"]:
		if properties.has(key) and not _index(properties[key], count):
			return "「%s」は項目の範囲内の番号で指定してください。" % key
	if properties.has("preview_wait") and not _in(properties.preview_wait, 0.0, 60.0):
		return "下見の待ち時間は0〜60秒で指定してください。"
	if properties.has("detail"):
		var detail: Variant = properties.detail
		if not detail is Dictionary:
			return "説明の窓の設定を確認してください。"
		for key: Variant in detail:
			if key not in DETAIL_DEFAULT:
				return "説明の窓の設定「%s」は使えません。" % str(key)
		for key: String in ["x", "y", "width", "height"]:
			if detail.has(key) and not _in(detail[key], 0.0 if key in ["width", "height"] else -10000.0, 10000.0):
				return "説明の窓の「%s」を確認してください。" % key
		if detail.has("color") and not _color(detail.color):
			return "説明の窓の色は #rrggbbaa で指定してください。"
	return ""


static func _item_problem(item: Dictionary, labels: Array[String]) -> String:
	for key: String in ["label", "goto", "image", "description"]:
		if item.has(key) and not item[key] is String:
			return "「%s」は文字で指定してください。" % key
	if String(item.get("goto", "")) != "" and item.goto not in labels:
		return "行き先「%s」に当たる目印がこの演出にありません。" % item.goto
	if String(item.get("image", "")) != "" and not String(item.image).to_lower().ends_with(".png"):
		return "絵はPNGで指定してください。"
	for key: String in ["text_dx", "text_dy"]:
		if item.has(key) and not _in(item[key], -10000.0, 10000.0):
			return "「%s」は数で指定してください。" % key
	if item.has("plate"):
		var plate: Variant = item.plate
		if not plate is Dictionary:
			return "板の設定を確認してください。"
		for key: Variant in plate:
			if not PLATE_DEFAULT.has(key):
				return "板の設定「%s」は使えません。" % str(key)
		for key: String in ["width", "height"]:
			if plate.has(key) and not _in(plate[key], 0.0, PLATE_MAX):
				return "板の「%s」は0〜%d で指定してください。" % [key, int(PLATE_MAX)]
		if plate.has("radius") and not _in(plate.radius, 0.0, 256.0):
			return "板の角の丸みは0〜256で指定してください。"
		if plate.has("color") and not _color(plate.color):
			return "板の色は #rrggbbaa で指定してください。"
	if not item.has("looks"):
		return ""
	var looks: Variant = item.looks
	if not looks is Dictionary:
		return "見た目の設定を確認してください。"
	for name: Variant in looks:
		if name not in LOOK_NAMES:
			return "見た目「%s」は使えません。" % str(name)
		var look: Variant = looks[name]
		if not look is Dictionary:
			return "見た目「%s」の設定を確認してください。" % name
		var bad := _look_problem(look)
		if not bad.is_empty():
			return "見た目「%s」：%s" % [name, bad]
	return ""


static func _look_problem(look: Dictionary) -> String:
	for key: Variant in look:
		if not LOOK_DEFAULTS.normal.has(key):
			return "「%s」は使えません。" % str(key)
	for key: String in ["x", "y", "rotation"]:
		if look.has(key) and not _in(look[key], -10000.0, 10000.0):
			return "「%s」は数で指定してください。" % key
	if look.has("scale") and not _in(look.scale, SCALE_RANGE.x, SCALE_RANGE.y):
		return "大きさは%s〜%sで指定してください。" % [SCALE_RANGE.x, SCALE_RANGE.y]
	if look.has("opacity") and not _in(look.opacity, 0.0, 1.0):
		return "透明度は0〜1で指定してください。"
	if look.has("color") and not _color(look.color):
		return "色は #rrggbbaa で指定してください。"
	if look.has("easing") and look.easing not in EASINGS:
		return "補間「%s」は使えません。" % str(look.easing)
	if look.has("duration") and not _in(look.duration, 0.0, DURATION_MAX):
		return "時間は0〜%d秒で指定してください。" % int(DURATION_MAX)
	return ""


# 選択画面の帯どうしは時間が重ならない。
static func overlap_problem(tracks: Array) -> String:
	var spans: Array = []
	for track: Variant in tracks:
		if track is Dictionary and track.get("kind") == KIND:
			spans.append([float(track.get("start", 0.0)), float(track.get("end", 0.0)), String(track.get("id", ""))])
	spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for index in range(1, spans.size()):
		if float(spans[index - 1][1]) > float(spans[index][0]) + 0.000001:
			return "選択画面の帯「%s」と「%s」の時間が重なっています。" % [spans[index - 1][2], spans[index][2]]
	return ""
