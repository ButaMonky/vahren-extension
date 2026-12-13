# 中央エリアの情報表示。見えている間だけ実画面と実行環境を読み取る。
# ログはカットシーンの編集操作と通知だけを保持する。
extends VBoxContainer

var board: Variant
var panel_id: String
var output: Label
var scroll: ScrollContainer
var plot: Control
var lines: Array[String] = []
var channels: Array[PackedInt32Array] = []
var _elapsed := 0.0
var _pending := false
var _target: SubViewport
var _surface: Variant
var timing := {}
var _source := {}


# 実機の各表示に共通する見出しを置く。
func setup(editor: Control, id: String) -> void:
	board = editor
	panel_id = id
	add_theme_constant_override("separation", 1)
	var header := HBoxContainer.new()
	add_child(header)
	var title := Label.new()
	title.text = " ▦  " + board._panel_layout.TITLES[id]
	title.add_theme_font_size_override("font_size", 11)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	header.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.add_theme_font_size_override("font_size", 12)
	close.pressed.connect(func(): board._panel_layout._set_open.call_deferred(id, false))
	header.add_child(close)
	if id == "histogram":
		_target = SubViewport.new()
		_target.size = Vector2i(640, 360)
		_target.disable_3d = true
		_target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_target)
		plot = Control.new()
		plot.custom_minimum_size = Vector2(100, 56)
		plot.size_flags_vertical = SIZE_EXPAND_FILL
		plot.draw.connect(_draw_distribution)
		add_child(plot)
	else:
		scroll = ScrollContainer.new()
		scroll.size_flags_vertical = SIZE_EXPAND_FILL
		scroll.custom_minimum_size = Vector2(120, 54)
		add_child(scroll)
		output = Label.new()
		output.add_theme_font_size_override("font_size", 12)
		output.add_theme_color_override("font_color", Color.WHITE)
		scroll.add_child(output)
	set_process(false)
	visibility_changed.connect(_sync_visibility)


# 表示中だけ更新し、別窓に移したときにも読み直す。
func _sync_visibility() -> void:
	set_process(is_visible_in_tree() and panel_id != "log")
	if not is_visible_in_tree() and plot:
		release_frame()
	if is_visible_in_tree():
		if panel_id == "log":
			_show_messages()
		else:
			_elapsed = 1.0


# 見出しと本文の地色を分ける。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	draw_rect(Rect2(0, 0, size.x, 23), Color("404040"))


# 高頻度の画面転送を避けて間引く。
func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < (0.25 if plot else 1.0):
		return
	_elapsed = 0
	if plot:
		if not _pending:
			var canvas: Variant = board._canvas
			if not canvas.is_visible_in_tree() or board.shot.is_empty():
				release_frame()
				return
			if _surface == null:
				_surface = preload("res://scripts/strategy/cutscene_canvas.gd").new()
				_surface.editor_backdrop = canvas.editor_backdrop
				_target.add_child(_surface)
				_surface.size = Vector2(_target.size)
			if not is_same(_source, board.shot):
				_source = board.shot
				_surface.present(canvas.shot)
			else:
				_surface.shot = canvas.shot
			_surface.set_preview_tracks(canvas._preview_hidden, canvas._preview_muted, canvas._preview_solo)
			var clock := timing.duplicate()
			clock["play_loops"] = false
			_surface.seek(board.time, false, clock)
			_target.render_target_update_mode = SubViewport.UPDATE_ONCE
			_pending = true
			RenderingServer.frame_post_draw.connect(_sample, CONNECT_ONE_SHOT)
	else:
		var memory := OS.get_memory_info()
		output.text = "[CPU] %s\nGodot: %s   RAM: %s\n\n[GPU] %s\nMemory: %s\n\n[Cache]\nTexture: %s" % [
			OS.get_processor_name(), String.humanize_size(OS.get_static_memory_usage()),
			String.humanize_size(maxi(0, memory.get("physical", 0))), RenderingServer.get_video_adapter_name(),
			String.humanize_size(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)),
			String.humanize_size(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))]


# 閉じたときは素材を解放する。
func release_frame() -> void:
	_source = {}
	if _surface != null:
		_surface.queue_free()
		_surface = null
	channels.clear()
	plot.queue_redraw()


# 操作ガイドが混入しない専用の映像面を集計する。
func _sample() -> void:
	_pending = false
	if not is_visible_in_tree() or _surface == null:
		return
	channels.clear()
	plot.queue_redraw()
	var pixels := _target.get_texture().get_image()
	if pixels == null or pixels.is_empty():
		return
	pixels.resize(160, 90, Image.INTERPOLATE_NEAREST)
	pixels.convert(Image.FORMAT_RGBA8)
	var data := pixels.get_data()
	for c in 4:
		var bins := PackedInt32Array()
		bins.resize(256)
		channels.append(bins)
	for i in range(0, data.size(), 4):
		var light := (54 * data[i] + 183 * data[i + 1] + 19 * data[i + 2]) >> 8
		channels[0][light] += 1
		for c in 3:
			channels[c + 1][data[i + c]] += 1


# 明るさとRGBの4段を画面幅に合わせる。
func _draw_distribution() -> void:
	var colors := [Color.WHITE, Color("e96969"), Color("63bf7e"), Color("77a8ff")]
	var height := plot.size.y / 4.0
	for c in 4:
		var y := c * height
		plot.draw_rect(Rect2(0, y, plot.size.x, height), Color("303030"))
		for i in 5:
			var x := (plot.size.x - 1) * i / 4.0
			plot.draw_line(Vector2(x, y), Vector2(x, y + height), Color("484848"))
		plot.draw_rect(Rect2(0, y, plot.size.x, height), Color("888888"), false)
		if channels.is_empty():
			continue
		var peak := 1
		for frequency in channels[c]:
			peak = maxi(peak, frequency)
		for bin in 256:
			var amount := (height - 2) * channels[c][bin] / peak
			if amount > 0:
				plot.draw_rect(Rect2(bin * plot.size.x / 256.0, y + height - 1 - amount, maxf(1, plot.size.x / 256.0), amount), colors[c])


# 隠しているときは行の記録だけを行う。
func append_message(message: String) -> void:
	lines.append(Time.get_time_string_from_system() + "  " + message)
	if lines.size() > 500:
		lines.pop_front()
	if is_visible_in_tree():
		_show_messages()


# 末尾に追従していたときだけ最新の行まで送る。
func _show_messages() -> void:
	var bar := scroll.get_v_scroll_bar()
	var follow := bar.value >= bar.max_value - bar.page - 1
	output.text = "\n".join(lines)
	if follow:
		scroll.set_deferred("scroll_vertical", 1000000)


# ログだけにコピーとクリアを表示する。
func open_context() -> void:
	var menu := PopupMenu.new()
	if panel_id == "log":
		menu.add_item("ログをコピー", 0)
		menu.add_item("ログをクリア", 1)
		menu.id_pressed.connect(_action)
		var options := PopupMenu.new()
		options.add_item("ログの設定")
		options.set_item_disabled(0, true)
		menu.add_submenu_node_item("オプション", options)
	board._panel_layout.append_menu(menu, panel_id)
	board._panel_layout._show_popup(menu, panel_id)


# コピーは明示操作のときのみ。クリアしても作品と編集履歴は変えない。
func _action(id: int) -> void:
	if id == 0:
		DisplayServer.clipboard_set("\n".join(lines))
	elif id == 1:
		lines.clear()
		_show_messages()
