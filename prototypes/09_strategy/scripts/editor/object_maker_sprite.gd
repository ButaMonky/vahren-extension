extends RefCounted
# 「物を作る」の絵の道具：下見の拡大・背景の色・兵の大きさの目安・状態を並べて見る・余白を切る・向きごとの絵。
#   向きごとの絵は定義の dirs（"1"〜"3" に image・foot・cells）。向き 0 は定義そのもの。決まりは res://scripts/object_states.gd。

const ObjectStates := preload("res://scripts/object_states.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const BACKGROUNDS := [["暗い", "dark"], ["草地", "grass"], ["明るい", "light"], ["市松", "checker"]]
const DIR_NAMES := ["向き 0（元の絵）", "向き 1", "向き 2", "向き 3"]

var maker
var zoom := 3.0
var background := "dark"
var show_soldier := false
var show_strip := false
var show_render := false         # 表示の検査を重ねる（絵の色のある範囲・占めるマスの手前の角・遮蔽の余裕・前後の基準）
var dir := 0                     # 下見の向き
var look := ""                   # 下見の見た目（季節・時間・天気。空ならふだん）
var _import_look := ""
var _import_look_broken := false
var look_dialog := FileDialog.new()
var _textures := {}
var dialog := FileDialog.new()
var _import_dir := 1


func _init(p_maker) -> void:
	maker = p_maker
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.png ; PNG 画像"])
	dialog.title = "この向きの絵を選ぶ"
	dialog.file_selected.connect(func(path: String): import_dir_image(_import_dir, path))
	maker.add_child(dialog)
	look_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	look_dialog.access = FileDialog.ACCESS_FILESYSTEM
	look_dialog.filters = PackedStringArray(["*.png ; PNG 画像"])
	look_dialog.title = "この見た目の絵を選ぶ"
	look_dialog.file_selected.connect(func(path: String): import_look_image(_import_look, path, _import_look_broken))
	maker.add_child(look_dialog)


# 下見の上の帯（拡大・背景・兵の目安・状態を並べる・向き）
func toolbar() -> HFlowContainer:
	var bar := HFlowContainer.new()
	bar.name = "ObjectMakerViewBar"
	for spec in [["ObjectMakerZoomOut", "－", -1.0], ["ObjectMakerZoomIn", "＋", 1.0]]:
		var b := Button.new()
		b.name = spec[0]
		b.text = spec[1]
		b.tooltip_text = "下見を縮める" if spec[2] < 0 else "下見を広げる（画素の点まで見える）"
		var step: float = spec[2]
		b.pressed.connect(func(): set_zoom(zoom + step))
		bar.add_child(b)
	var bg := OptionButton.new()
	bg.name = "ObjectMakerBackground"
	for item in BACKGROUNDS:
		bg.add_item("背景：" + item[0])
		bg.set_item_metadata(bg.item_count - 1, item[1])
		if item[1] == background: bg.select(bg.item_count - 1)
	bg.item_selected.connect(func(i: int):
		background = String(bg.get_item_metadata(i))
		maker._preview.queue_redraw())
	bar.add_child(bg)
	for spec in [["ObjectMakerSoldier", "兵の大きさ", "show_soldier"], ["ObjectMakerStrip", "状態を並べる", "show_strip"], ["ObjectMakerRenderCheck", "表示の検査", "show_render"]]:
		var c := CheckBox.new()
		c.name = spec[0]
		c.text = spec[1]
		var key: String = spec[2]
		c.button_pressed = bool(get(key))
		c.toggled.connect(func(on: bool):
			set(key, on)
			maker._preview.queue_redraw())
		bar.add_child(c)
	var d := OptionButton.new()
	d.name = "ObjectMakerViewDir"
	for k in 4: d.add_item(DIR_NAMES[k])
	d.select(dir)
	d.tooltip_text = "向きごとの絵を下見する（「向きがある」物）"
	d.item_selected.connect(func(i: int):
		dir = i
		maker._state_textures.clear()
		maker._preview.queue_redraw())
	bar.add_child(d)
	var lk := OptionButton.new()
	lk.name = "ObjectMakerViewLook"
	lk.add_item("見え方：ふだん")
	lk.set_item_metadata(0, "")
	for k: String in ObjectStates.LOOKS:
		lk.add_item("見え方：" + ObjectStates.LOOK_NAMES[k])
		lk.set_item_metadata(lk.item_count - 1, k)
	lk.tooltip_text = "季節・時間・天気ごとの見た目を下見する（書いていなければふだんの絵）"
	lk.item_selected.connect(func(i: int):
		look = String(lk.get_item_metadata(i))
		maker._preview.queue_redraw())
	bar.add_child(lk)
	return bar


# 下見の見た目の絵 [ImageTexture, 足元]。戦闘と同じ決まりで選ぶ（嵐が無ければ雨）
func look_texture(broken := false) -> Array:
	if look == "": return []
	var night := look == "night"
	var weather := look if look in ["rain", "snow", "storm"] else ""
	var season := look if look in ["spring", "summer", "autumn", "winter"] else ""
	var chosen := ObjectStates.look_of(maker.draft, weather, night, season, look == "evening")
	if chosen == "": return []
	var e: Dictionary = maker.draft.looks[chosen]
	if broken:
		if not e.get("broken") is Dictionary: return []
		var b: Dictionary = e.broken
		return _texture_of(String(b.get("image", "")), b.get("foot", e.get("foot", maker.draft.get("foot", [0, 0]))))
	return _texture_of(String(e.get("image", "")), e.get("foot", maker.draft.get("foot", [0, 0])))


func _texture_of(image: String, foot: Array) -> Array:
	if image == "": return []
	var path := image
	if not path.begins_with("res://") and not path.is_absolute_path(): path = maker.root.path_join(maker.world).path_join(path)
	if not _textures.has(path):
		if not FileAccess.file_exists(path): return []
		var img := TilesetRes.load_png(path) if path.begins_with("res://") else Image.load_from_file(path)
		if img == null: return []
		_textures[path] = ImageTexture.create_from_image(img)
	return [_textures[path], Vector2(float(foot[0]), float(foot[1]))]


# 季節・時間・天気ごとの絵の欄
func build_looks(form: VBoxContainer) -> void:
	form.add_child(maker._heading("季節・時間・天気ごとの絵"))
	form.add_child(maker.editor.make_note("雪の積もった屋根・夜の窓の明かり・秋の紅葉など。戦闘では 天気（嵐が無ければ雨）→ 夜（夕方）→ 季節 の順に、書いてある絵を使います。書かなければふだんの絵です。「壊れた絵」は、その見た目のときに壊れた姿（冬の倒木など）。無ければ状態の壊れた絵です。"))
	var looks: Dictionary = maker.draft.get("looks", {}) if maker.draft.get("looks") is Dictionary else {}
	var grid := GridContainer.new()
	grid.name = "ObjectMakerLooks"
	grid.columns = 4
	for k: String in ObjectStates.LOOKS:
		var has_broken: bool = looks.get(k) is Dictionary and (looks[k] as Dictionary).has("broken")
		grid.add_child(maker.editor.make_label(ObjectStates.LOOK_NAMES[k] + ("（絵あり）" if looks.has(k) else "") + ("（壊れた絵あり）" if has_broken else "")))
		var pick := Button.new()
		pick.name = "LookImport_" + k
		pick.text = "絵を取り込む…"
		pick.pressed.connect(func():
			_import_look = k
			_import_look_broken = false
			look_dialog.popup_centered_ratio(0.6))
		grid.add_child(pick)
		var pick_broken := Button.new()
		pick_broken.name = "LookImportBroken_" + k
		pick_broken.text = "壊れた絵…"
		pick_broken.pressed.connect(func():
			_import_look = k
			_import_look_broken = true
			look_dialog.popup_centered_ratio(0.6))
		grid.add_child(pick_broken)
		var clear := Button.new()
		clear.name = "LookClear_" + k
		clear.text = "外す"
		clear.disabled = not looks.has(k)
		clear.pressed.connect(func():
			set_look(k, null)
			maker._show_record())
		grid.add_child(clear)
	form.add_child(grid)


func set_look(k: String, value: Variant) -> void:
	var all: Dictionary = (maker.draft.get("looks", {}) as Dictionary).duplicate(true) if maker.draft.get("looks") is Dictionary else {}
	if value == null: all.erase(k)
	else: all[k] = value
	if all.is_empty(): maker.draft.erase("looks")
	else: maker.draft["looks"] = all
	maker._changed("looks.%s" % k)


func import_look_image(k: String, source: String, broken := false) -> bool:
	if not k in ObjectStates.LOOKS or maker.selected_id == "": return false
	var img := TilesetRes.load_png(source) if source.begins_with("res://") else Image.load_from_file(source)
	if img == null or img.is_empty():
		maker._message.text = "画像を読めません：" + source
		return false
	var folder: String = maker.root.path_join(maker.world).path_join("objects")
	DirAccess.make_dir_recursive_absolute(folder)
	var file := "%s_%s%s.png" % [maker.selected_id, k, "_broken" if broken else ""]
	if img.save_png(folder.path_join(file)) != OK:
		maker._message.text = "画像を保存できません"
		return false
	_textures.erase(folder.path_join(file))
	var entry := {"image": "objects/" + file, "foot": [img.get_width() / 2, img.get_height() - 2]}
	if broken:
		var current: Dictionary = (maker.draft.get("looks", {}) as Dictionary).get(k, {}) if maker.draft.get("looks") is Dictionary else {}
		current = current.duplicate(true)
		current["broken"] = entry
		set_look(k, current)
	else:
		var keep: Variant = (maker.draft.get("looks", {}) as Dictionary).get(k, {}).get("broken") if maker.draft.get("looks") is Dictionary and maker.draft.looks.get(k) is Dictionary else null
		if keep is Dictionary: entry["broken"] = keep
		set_look(k, entry)
	maker._message.text = "「%s」の%s絵を取り込みました" % [ObjectStates.LOOK_NAMES[k], "壊れた" if broken else ""]
	maker._show_record()
	return true


func set_zoom(value: float) -> void:
	zoom = clampf(value, 1.0, 8.0)
	maker._preview.Z = zoom
	maker._preview.queue_redraw()


func background_color(at: Vector2i) -> Color:
	match background:
		"grass": return Color("#4f7a3e")
		"light": return Color("#d8dee4")
		"checker": return Color("#9aa0a6") if (at.x / 12 + at.y / 12) % 2 == 0 else Color("#c9d1d9")
	return Color("#1f2428")


# 下見の向きの絵 [ImageTexture, 足元]（無ければ空）
func dir_texture() -> Array:
	if dir == 0: return []
	var e := ObjectStates.dir_extra(maker.draft, dir)
	if not e.has("image"): return []
	var path := String(e.image)
	if not path.begins_with("res://") and not path.is_absolute_path(): path = maker.root.path_join(maker.world).path_join(path)
	if not _textures.has(path):
		if not FileAccess.file_exists(path): return []
		var img := TilesetRes.load_png(path) if path.begins_with("res://") else Image.load_from_file(path)
		if img == null: return []
		_textures[path] = ImageTexture.create_from_image(img)
	var f: Array = e.get("foot", maker.draft.get("foot", [0, 0]))
	return [_textures[path], Vector2(float(f[0]), float(f[1]))]


# 今の物の絵（取り込んだ PNG）の透明な余白を切り、足元の点をずらす。切った画素の数（切れなければ 0）
func trim_margins() -> int:
	if maker.draft.has("look"):
		maker._message.text = "見た目の場面で作った絵は、光の絵と位置を合わせているので切りません（場面の枠の大きさで変えてください）"
		return 0
	var path := String(maker.draft.get("image", ""))
	if path == "" or path.begins_with("lib:") or not FileAccess.file_exists(path):
		maker._message.text = "余白を切れるのは、取り込んだ絵（PNG）の物だけです"
		return 0
	var img := TilesetRes.load_png(path) if path.begins_with("res://") else Image.load_from_file(path)
	if img == null: return 0
	img.convert(Image.FORMAT_RGBA8)
	var used := img.get_used_rect()
	if used.size == Vector2i.ZERO or used.size == img.get_size():
		maker._message.text = "切れる余白はありません"
		return 0
	var cut := img.get_size().x * img.get_size().y - used.size.x * used.size.y
	var out := img.get_region(used)
	if out.save_png(path) != OK:
		maker._message.text = "画像を保存できません"
		return 0
	var foot: Array = maker.draft.get("foot", [img.get_width() / 2, img.get_height() - 1])
	maker.draft["foot"] = [int(foot[0]) - used.position.x, int(foot[1]) - used.position.y]
	maker._loaded_image = ImageTexture.create_from_image(out)
	maker._loaded_path = path
	maker._state_textures.clear()
	maker._changed("trim")
	maker._show_record()
	maker._message.text = "余白を切りました（%d×%d → %d×%d）" % [img.get_width(), img.get_height(), used.size.x, used.size.y]
	return cut


# 向きごとの絵の欄（「向きがある」物だけ）
func build_dirs(form: VBoxContainer) -> void:
	if not bool(maker.draft.get("directional", false)): return
	form.add_child(maker._heading("向きごとの絵と占めるマス"))
	form.add_child(maker.editor.make_note("向き 1〜3 の絵を描き分けます。書かない向きは元の絵のままです。横長の物は「占めるマスを縦横入れ替える」で、向きに合わせて足元の形も回せます。"))
	for k in range(1, 4):
		var e := ObjectStates.dir_extra(maker.draft, k)
		var row := HBoxContainer.new()
		row.name = "ObjectMakerDir_%d" % k
		row.add_child(maker.editor.make_label(DIR_NAMES[k]))
		var pick := Button.new()
		pick.name = "Import"
		pick.text = "絵を取り込む…"
		pick.pressed.connect(func():
			_import_dir = k
			dialog.popup_centered_ratio(0.6))
		row.add_child(pick)
		if e.has("image"):
			var clear := Button.new()
			clear.name = "Clear"
			clear.text = "外す"
			clear.pressed.connect(func():
				set_dir_value(k, "image", null)
				set_dir_value(k, "foot", null)
				maker._show_record())
			row.add_child(clear)
		var turn := CheckBox.new()
		turn.name = "Transpose"
		turn.text = "占めるマスを縦横入れ替える"
		turn.button_pressed = e.has("cells")
		turn.toggled.connect(func(on: bool): set_dir_value(k, "cells", transposed(maker.draft.get("cells", [[0, 0]])) if on else null))
		row.add_child(turn)
		form.add_child(row)


static func transposed(cells: Array) -> Array:
	var out: Array = []
	for c in cells: out.append([int(c[1]), int(c[0])])
	out.sort_custom(func(a, b): return a[1] < b[1] or (a[1] == b[1] and a[0] < b[0]))
	return out


func set_dir_value(k: int, key: String, value: Variant) -> void:
	var all: Dictionary = (maker.draft.get("dirs", {}) as Dictionary).duplicate(true) if maker.draft.get("dirs") is Dictionary else {}
	var e: Dictionary = all.get(str(k), {}) if all.get(str(k)) is Dictionary else {}
	if value == null:
		if not e.has(key): return
		e.erase(key)
	else: e[key] = value
	if e.is_empty(): all.erase(str(k))
	else: all[str(k)] = e
	if all.is_empty(): maker.draft.erase("dirs")
	else: maker.draft["dirs"] = all
	maker._state_textures.clear()
	maker._changed("dirs.%d.%s" % [k, key])


func import_dir_image(k: int, source: String) -> bool:
	if k < 1 or k > 3 or maker.selected_id == "": return false
	var img := TilesetRes.load_png(source) if source.begins_with("res://") else Image.load_from_file(source)
	if img == null or img.is_empty():
		maker._message.text = "画像を読めません：" + source
		return false
	var folder: String = maker.root.path_join(maker.world).path_join("objects")
	DirAccess.make_dir_recursive_absolute(folder)
	var file := "%s_D%d.png" % [maker.selected_id, k]
	if img.save_png(folder.path_join(file)) != OK:
		maker._message.text = "画像を保存できません"
		return false
	_textures.erase(folder.path_join(file))
	set_dir_value(k, "image", "objects/" + file)
	set_dir_value(k, "foot", [img.get_width() / 2, img.get_height() - 2])
	maker._message.text = "%sの絵を取り込みました" % DIR_NAMES[k]
	maker._show_record()
	return true
