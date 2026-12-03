# 書き出す寸法と足元を見ながら、秒間コマ数・余白・保存先を選ぶ窓。
extends AcceptDialog

const Atlas := preload("res://scripts/editor/motion_sprite_atlas.gd")

var document: Dictionary
var document_path: String
var clip: String
var clip_label: String
var facing: String
var expression: String
var mouth: String
var _plan := {}
var _revision := 0
var _drawing := false
var _exporting := false
var _fps: SpinBox
var _margin: SpinBox
var _frame: SpinBox
var _file_name: LineEdit
var _preview: FramePreview
var _result: Label
var _write: Button


class FramePreview extends Control:
	var texture: ImageTexture
	var foot: Vector2

	# 透明な部分を市松模様で示し、足元に小さな十字を重ねる。
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#191e26"))
		if texture == null:
			return
		var dimensions := texture.get_size()
		var zoom := minf((size.x - 24) / dimensions.x, (size.y - 24) / dimensions.y)
		var shown := dimensions * zoom
		var origin := (size - shown) * 0.5
		var bounds := Rect2(origin, shown)
		draw_rect(bounds, Color("#313844"))
		const CHECK := 12.0
		for y in ceili(shown.y / CHECK):
			for x in ceili(shown.x / CHECK):
				if (x + y) % 2 == 0:
					draw_rect(Rect2(origin + Vector2(x, y) * CHECK, Vector2.ONE * CHECK).intersection(bounds), Color("#414a58"))
		draw_texture_rect(texture, bounds, false)
		draw_rect(bounds, Color("#8998a8"), false)
		var pin := origin + foot * zoom
		draw_line(pin - Vector2(6, 0), pin + Vector2(6, 0), Color("#ffe095"), 1.0)
		draw_line(pin - Vector2(0, 6), pin + Vector2(0, 6), Color("#ffe095"), 1.0)


# 選んでいた動きと向きを固定し、初回の下見を用意する。
func _ready() -> void:
	title = "スプライトシートを書き出す"
	get_ok_button().text = "閉じる"
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = 486
	add_child(layout)
	var heading := Label.new()
	var direction := "奥向き" if facing == "far" else "手前向き"
	heading.text = "%s　%s" % [clip_label, direction]
	layout.add_child(heading)
	var settings := HBoxContainer.new()
	layout.add_child(settings)
	_fps = _field(settings, "秒間コマ数", "MotionAtlasFps", 1, 60, 12)
	_margin = _field(settings, "余白（px）", "MotionAtlasMargin", 1, 64, 4)
	_frame = _field(settings, "下見のコマ", "MotionAtlasFrame", 1, 1, 1)
	_preview = FramePreview.new()
	_preview.name = "MotionAtlasPreview"
	_preview.custom_minimum_size.y = 238
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layout.add_child(_preview)
	var save := HBoxContainer.new()
	layout.add_child(save)
	_file_name = LineEdit.new()
	_file_name.name = "MotionAtlasName"
	_file_name.text = "motion_%s_%s" % [clip, facing]
	_file_name.placeholder_text = "書き出し名"
	_file_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.add_child(_file_name)
	_write = Button.new()
	_write.name = "MotionAtlasWrite"
	_write.text = "フォルダーを選んで書き出す…"
	_write.pressed.connect(_choose_directory)
	save.add_child(_write)
	_result = Label.new()
	_result.name = "MotionAtlasResult"
	_result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	layout.add_child(_result)
	_fps.value_changed.connect(_replan)
	_margin.value_changed.connect(_replan)
	_frame.value_changed.connect(_request_preview)
	visibility_changed.connect(_retire_if_closed)
	_replan()


# 書き出しの設定欄を横に並べ、整数で変更できるようにする。
func _field(parent: Control, caption: String, node_name: String, low: int, high: int, initial: int) -> SpinBox:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	var label := Label.new()
	label.text = caption
	column.add_child(label)
	var field := SpinBox.new()
	field.name = node_name
	field.min_value = low
	field.max_value = high
	field.step = 1
	field.value = initial
	column.add_child(field)
	return field


# 設定を変えたら全コマ共通の寸法と支点を作り直す。
func _replan(_value := 0.0) -> void:
	_plan = Atlas.prepare(document, document_path, clip, facing, int(_fps.value), int(_margin.value), expression, mouth)
	var valid: bool = not _plan.has("error")
	_write.disabled = _exporting or not valid
	_frame.editable = valid
	if valid:
		_frame.max_value = _plan.times.size()
		var dimensions: Vector2i = _plan["size"]
		_show_status("%dコマ　1コマ %d×%d px　黄色の十字は足元" % [_plan.times.size(), dimensions.x, dimensions.y])
	else:
		_show_status(_plan.error)
	_request_preview()


# 長いパスは窓を広げず、文字にマウスを重ねると全文を読める。
func _show_status(message: String) -> void:
	_result.text = message
	_result.tooltip_text = message


# つまみの連続操作では、描き終わった描画から最新の指定へ追いつく。
func _request_preview(_value := 0.0) -> void:
	_revision += 1
	if not _drawing:
		_drawing = true
		_update_preview.call_deferred()


# 書き出しと同じ透過画像を、編集中のコマの範囲内で表示する。
func _update_preview() -> void:
	var revision := -1
	while revision != _revision:
		revision = _revision
		if _plan.has("error"):
			_preview.texture = null
			_preview.queue_redraw()
			break
		var plan := _plan
		var index := int(_frame.value) - 1
		var frames := await Atlas.render(self, plan, index, 1)
		if revision == _revision:
			_preview.texture = null if frames.is_empty() else ImageTexture.create_from_image(frames[0])
			_preview.foot = Vector2(plan.foot)
			_preview.queue_redraw()
	_drawing = false
	_retire_if_closed()


# 選んだ親の下へ同名の素材ライブラリを作る。
func _choose_directory() -> void:
	var picker := FileDialog.new()
	picker.title = "書き出し先の親フォルダーを選ぶ"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.current_dir = ProjectSettings.globalize_path("res://library")
	picker.dir_selected.connect(func(path: String):
		picker.queue_free()
		export_to(path))
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered_ratio(0.60)


# 選んだ保存先へ全コマを書き出し、作業中に設定が変わっても同じ一組を使う。
func export_to(path: String) -> String:
	if _exporting or _plan.has("error"):
		return "書き出しの設定を確認してください。"
	var plan := _plan
	var output_name := _file_name.text.strip_edges()
	var problem := Atlas.destination_error(path, output_name)
	if not problem.is_empty():
		_show_status(problem)
		return problem
	_exporting = true
	_write.disabled = true
	_show_status("%dコマを書き出しています…" % plan.times.size())
	var frames := await Atlas.render(self, plan, 0, plan.times.size())
	var error := Atlas.save_library(path, output_name, plan, frames)
	_show_status("書き出しました　" + path.path_join(output_name) if error.is_empty() else error)
	_exporting = false
	_write.disabled = _plan.has("error")
	_retire_if_closed()
	return error


# 閉じても、進行中の読み取りや書き出しは終えてから窓を片付ける。
func _retire_if_closed() -> void:
	if not visible and not _drawing and not _exporting:
		queue_free()
