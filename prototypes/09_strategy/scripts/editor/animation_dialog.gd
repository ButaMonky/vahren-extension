# コマの絵を見ながら順序・速さ・経路を編集する。適用するまで台本に書き込まない。
extends ConfirmationDialog
signal applied(values: Dictionary)
const Library := preload("../library.gd")
const GimmickSprites := preload("../gimmick_sprite_assets.gd")
const Playback := preload("../gimmick_view.gd")
const MODES := ["loop", "once", "pingpong"]
var draft := {}
var textures: Array[AtlasTexture] = []
var sequence := ItemList.new()
var sources := OptionButton.new()
var picture := TextureRect.new()
var readout := Label.new()
var paths := ItemList.new()
var points := ItemList.new()
var seconds := preload("number_slider.gd").new()
var coord_x := preload("number_slider.gd").new()
var coord_y := preload("number_slider.gd").new()
var path_index := -1
var point_index := -1
var easing := OptionButton.new()
var running := false
var clock := 0.0
var syncing := false


# 取り消し可能な作業用コピーと絵の一覧を初期化する。
func open_track(track: Dictionary, map) -> void:
	title = "アニメーションのコマと道筋"
	ok_button_text = "適用"
	cancel_button_text = "取り消す"
	draft = {"frames": track.get("frames", []).duplicate(), "fps": track.get("fps", 12),
		"playback": track.get("playback", "loop"), "paths": track.get("paths", []).duplicate(true)}
	var carried := GimmickSprites.has_reference(track)
	var art: Dictionary = GimmickSprites.read_sheet(track, {}) if carried else Library.load_anims().get(track.get("anim", "boulder"), {})
	var img: Image = art.get("image" if carried else "_img")
	var count := maxi(1, int(art.get("frames", 8)))
	if img == null:
		var generator := Playback.new()
		img = generator._boulder_sheet()
		generator.free()
		count = 8
	var atlas := ImageTexture.create_from_image(img)
	var width := maxi(1, img.get_width() / count)
	for i in count:
		var tile := AtlasTexture.new()
		tile.atlas = atlas
		tile.region = Rect2(i * width, 0, width, img.get_height())
		textures.append(tile)
		sources.add_icon_item(tile, "コマ %d" % (i + 1))
	if draft.frames.is_empty():
		draft.frames = range(count)
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(600, 380)
	add_child(tabs)
	_build_frames(tabs)
	_build_paths(tabs, map)
	_build_appearance(tabs, track)
	_refresh_sequence(0)
	_refresh_paths(0, 0)
	confirmed.connect(func(): applied.emit(draft.duplicate(true)))
	visibility_changed.connect(func():
		if not visible: queue_free())
	popup_centered()


# 画面部品を作る。
func _button(parent: Control, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	parent.add_child(button)


# コマ順と素材、単独再生の操作を並べる。
func _build_frames(tabs: Control) -> void:
	var body := HBoxContainer.new()
	body.name = "コマ"
	tabs.add_child(body)
	sequence.custom_minimum_size.x = 145
	sequence.fixed_icon_size = Vector2i(32, 32)
	body.add_child(sequence)
	sequence.item_selected.connect(func(i: int):
		running = false
		clock = float(i) / float(draft.fps)
		_show_frame())
	var controls := VBoxContainer.new()
	body.add_child(controls)
	controls.add_child(sources)
	_button(controls, "選んだ絵を追加", func():
		var i := _selected_frame() + 1
		draft.frames.insert(i, sources.selected)
		_refresh_sequence(i))
	_button(controls, "前へ", _move_frame.bind(-1))
	_button(controls, "後ろへ", _move_frame.bind(1))
	_button(controls, "コマを削除", func():
		if draft.frames.size() > 1:
			var i := _selected_frame()
			draft.frames.remove_at(i)
			_refresh_sequence(i))
	var speed := preload("number_slider.gd").new()
	speed.min_value = 1
	speed.max_value = 60
	speed.value = draft.fps
	speed.suffix = "コマ/秒"
	speed.value_changed.connect(func(v: float): draft.fps = v; _refresh_sequence(_selected_frame()))
	controls.add_child(speed)
	var modes := OptionButton.new()
	for caption in ["繰り返す", "最後のコマで止める", "往復する"]:
		modes.add_item(caption)
	modes.select(maxi(0, MODES.find(draft.playback)))
	modes.item_selected.connect(func(i: int): draft.playback = MODES[i]; _show_frame())
	controls.add_child(modes)
	_button(controls, "先頭から再生", func(): clock = 0.0; running = true; _show_frame())
	_button(controls, "一時停止", func(): running = false)
	var preview := VBoxContainer.new()
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(preview)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.custom_minimum_size = Vector2(140, 150)
	preview.add_child(picture)
	preview.add_child(readout)


# 絵の大きさ・地面からの高さ・跳ね方・消え方を一つのトラックに保存する。
func _build_appearance(tabs: Control, track: Dictionary) -> void:
	var box := VBoxContainer.new()
	box.name = "地図での見え方"
	tabs.add_child(box)
	var original: Dictionary = track.get("appearance", {})
	draft.appearance = original.duplicate()
	for item in [["scale", "絵の倍率", 1.0, 0.1, 8.0, 0.1], ["lift", "足元から浮かせる高さ（ピクセル）", 0, -100, 255, 1],
			["bounce", "跳ねる高さ（地形の高さ単位）", 3.0, 0, 60, 0.25], ["fade", "終点で消えるまで（秒）", 0.4, 0, 20, 0.05]]:
		var key: String = item[0]
		var row := HBoxContainer.new()
		box.add_child(row)
		var label := Label.new()
		label.text = item[1]
		label.custom_minimum_size.x = 280
		row.add_child(label)
		var spin := preload("number_slider.gd").new()
		spin.min_value = item[3]
		spin.max_value = item[4]
		spin.step = item[5]
		spin.value = original.get(key, item[2])
		draft.appearance[key] = spin.value
		spin.value_changed.connect(func(v: float): draft.appearance[key] = v)
		row.add_child(spin)
	var shadow := CheckBox.new()
	shadow.text = "足元に影を出す"
	shadow.button_pressed = original.get("shadow", true)
	draft.appearance.shadow = shadow.button_pressed
	shadow.toggled.connect(func(on: bool): draft.appearance.shadow = on)
	box.add_child(shadow)


func _selected_frame() -> int:
	var selected := sequence.get_selected_items()
	return selected[0] if not selected.is_empty() else 0


# コマを並べ替え、同じコマを選び続ける。
func _move_frame(delta: int) -> void:
	var src := _selected_frame()
	var dst := clampi(src + delta, 0, draft.frames.size() - 1)
	var frame: int = draft.frames.pop_at(src)
	draft.frames.insert(dst, frame)
	_refresh_sequence(dst)


func _refresh_sequence(selected: int) -> void:
	running = false
	sequence.clear()
	for i in draft.frames.size():
		var frame := clampi(int(draft.frames[i]), 0, textures.size() - 1)
		sequence.add_item("%d.　絵 %d" % [i + 1, frame + 1], textures[frame])
	selected = clampi(selected, 0, sequence.item_count - 1)
	sequence.select(selected)
	clock = float(selected) / float(draft.fps)
	_show_frame()


func _show_frame() -> void:
	var frame := Playback.frame_at(draft, clock, textures.size())
	picture.texture = textures[frame]
	readout.text = "絵 %d　%.2f 秒" % [frame + 1, clock]


func _process(delta: float) -> void:
	if visible and running:
		clock += delta
		if draft.playback == "once" and clock >= float(draft.frames.size()) / float(draft.fps):
			running = false
		_show_frame()


# 道筋ごとに点の時刻と地図座標を編集する。
func _build_paths(tabs: Control, map) -> void:
	var box := VBoxContainer.new()
	box.name = "道筋"
	tabs.add_child(box)
	var lists := HBoxContainer.new()
	lists.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(lists)
	paths.custom_minimum_size.x = 130
	lists.add_child(paths)
	points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lists.add_child(points)
	paths.item_selected.connect(func(i: int): _refresh_paths(i, 0))
	points.item_selected.connect(_select_point)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	_button(buttons, "道筋を追加", func():
		draft.paths.append([[0.0, map.width * 0.5, map.height * 0.5]])
		_refresh_paths(draft.paths.size() - 1, 0))
	_button(buttons, "道筋を削除", func():
		if path_index >= 0:
			draft.paths.remove_at(path_index)
			_refresh_paths(path_index, 0))
	_button(buttons, "点を追加", func():
		if path_index < 0: return
		var path: Array = draft.paths[path_index]
		var last: Array = path.back() if not path.is_empty() else [-0.7, map.width * 0.5, map.height * 0.5]
		path.append([snappedf(float(last[0]) + 0.7, 0.01), last[1], last[2]])
		_refresh_paths(path_index, path.size() - 1))
	_button(buttons, "点を削除", func():
		if point_index >= 0:
			draft.paths[path_index].remove_at(point_index)
			_refresh_paths(path_index, point_index))
	var row := HBoxContainer.new()
	box.add_child(row)
	for field in [[seconds, "秒", 99999.0], [coord_x, "横", map.width - 0.01], [coord_y, "縦", map.height - 0.01]]:
		var spin: SpinBox = field[0]
		spin.prefix = field[1]
		spin.max_value = field[2]
		spin.step = 0.01
		spin.custom_minimum_size.x = 135
		row.add_child(spin)
		spin.value_changed.connect(_edit_point)
	for caption in preload("gimmick_schema.gd").EASE_NAMES:
		easing.add_item(caption)
	easing.tooltip_text = "選んだ点から次の点までの進み方"
	easing.item_selected.connect(_change_ease)
	box.add_child(easing)


func _refresh_paths(index: int, point: int) -> void:
	paths.clear()
	points.clear()
	for i in draft.paths.size():
		paths.add_item("道筋 %d" % (i + 1))
	path_index = mini(maxi(0, index), paths.item_count - 1)
	if path_index >= 0:
		paths.select(path_index)
		for key in draft.paths[path_index]:
			points.add_item("%.2f 秒　(%.2f, %.2f)" % [key[0], key[1], key[2]])
	_select_point(mini(maxi(0, point), points.item_count - 1))


func _select_point(i: int) -> void:
	point_index = i
	syncing = true
	for spin in [seconds, coord_x, coord_y]:
		spin.editable = i >= 0
	easing.disabled = i < 0
	if i >= 0:
		points.select(i)
		var key: Array = draft.paths[path_index][i]
		easing.select(maxi(0, preload("gimmick_schema.gd").EASES.find(key[3] if key.size() > 3 else "linear")))
		seconds.value = key[0]
		coord_x.value = key[1]
		coord_y.value = key[2]
	syncing = false


# 道筋の各区間に個別の加速・減速を付ける。
func _change_ease(i: int) -> void:
	if point_index < 0: return
	var key: Array = draft.paths[path_index][point_index]
	if key.size() == 3: key.append("linear")
	key[3] = preload("gimmick_schema.gd").EASES[i]


# 時刻を変更するときは点の前後関係を保つ。
func _edit_point(_value: float) -> void:
	if syncing or point_index < 0: return
	var path: Array = draft.paths[path_index]
	var low := float(path[point_index - 1][0]) + 0.01 if point_index > 0 else 0.0
	var high := float(path[point_index + 1][0]) - 0.01 if point_index + 1 < path.size() else seconds.max_value
	var key: Array = path[point_index]
	key[0] = clampf(seconds.value, low, maxf(low, high))
	key[1] = coord_x.value
	key[2] = coord_y.value
	_refresh_paths(path_index, point_index)
