# 中央エリアの情報表示。見えている間だけ実画面と実行環境を読み取る。
# ログはカットシーンの編集操作と通知だけを保持する。
# ログの行は AviUtl2 のログ表示に合わせ「[月/日 時:分:秒] [レベル] [出どころ] 本文」の形で、種類ごとに色を変える。
extends VBoxContainer

const LogSettings := preload("cutscene_log_settings.gd")
const PopupStyle := preload("cutscene_popup_style.gd")

# 集計側では選択肢の動きを再生せず、編集側が描こうとしている値だけを使う。
class HistogramSurface extends "res://scripts/strategy/cutscene_canvas.gd":
	var _sample_choice_track := ""
	var _sample_choice_looks: Array[Dictionary] = []

	func copy_choice_frame(source: Variant) -> void:
		var id := String(source._choice_state.get("track", ""))
		if id.is_empty() and _sample_choice_track.is_empty():
			return
		var looks: Array[Dictionary] = []
		if not id.is_empty():
			var frame: Dictionary = source.choice_frame(id)
			if frame.is_empty():
				id = ""
			else:
				var track: Dictionary = frame.track
				for index in track.get("items", []).size():
					var appearance: Dictionary = source.choice_look(track, index)
					looks.append(appearance.duplicate(true))
		if id == _sample_choice_track and looks == _sample_choice_looks:
			return
		_sample_choice_track = id
		_sample_choice_looks = looks
		_redraw_choice()

	func choice_look(track: Dictionary, index: int) -> Dictionary:
		if not _sample_choice_track.is_empty() and track.get("id") == _sample_choice_track \
				and index >= 0 and index < _sample_choice_looks.size():
			return _sample_choice_looks[index]
		return super.choice_look(track, index)


# 行の種類 → 行の色。AviUtl2 の既定の6色に合わせる。
const LOG_COLORS := {
	"verbose": Color("cccccc"), "info": Color("ffffff"), "script": Color("7fff7f"),
	"plugin": Color("7fff7f"), "warn": Color("ffff7f"), "error": Color("ff7f7f"),
}
# 行の種類 → 行に書くレベル名。
const LOG_TAGS := {
	"verbose": "VERBOSE", "info": "INFO", "script": "SCRIPT",
	"plugin": "PLUGIN", "warn": "WARN", "error": "ERROR",
}
# 出どころを指定しないときの名前。
const DEFAULT_SOURCE := "エディタ"
const LOG_FONT_SIZE := 12

var board: Variant
var panel_id: String
# ログでは色付きの行を出すため RichTextLabel、システム情報では Label を使う。
var output: Control
var scroll: ScrollContainer
var plot: Control
var _header_title: Label
var _header_placement: PopupMenu
var _log_context: PopupMenu
var lines: Array[String] = []
# lines と同じ並びで、各行の種類（verbose / info / script / plugin / warn / error）。
var line_kinds: Array[String] = []
# ログの設定（LogSettings.DEFAULTS と同じ項目）。初めて使うときに読み込む。
var log_settings := {}
# 再生中に届いた行は末尾に保留し、停止後に表示する。
var _pending_log_lines := 0
var _log_dirty := false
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
	# ログの窓の題名は短く「ログ」（表示メニューでは「ログ表示」のまま）。
	title.text = " ▦  " + ("ログ" if id == "log" else board._panel_layout.TITLES[id])
	title.add_theme_font_size_override("font_size", 11)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	header.add_child(title)
	if id in ["log", "system"]:
		_header_title = title
		tree_exiting.connect(_hide_header_placement)
	if id == "log":
		tree_exiting.connect(_close_log_context)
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
		if id == "log":
			# 長い行は折り返さず横にスクロールする。文字は等幅。
			var view := RichTextLabel.new()
			view.bbcode_enabled = true
			view.fit_content = true
			view.scroll_active = false
			view.autowrap_mode = TextServer.AUTOWRAP_OFF
			view.selection_enabled = true
			view.context_menu_enabled = false
			view.add_theme_font_override("normal_font", log_font())
			view.add_theme_font_size_override("normal_font_size", LOG_FONT_SIZE)
			view.add_theme_color_override("default_color", LOG_COLORS.info)
			output = view
		else:
			var label := Label.new()
			label.add_theme_font_size_override("font_size", 12)
			label.add_theme_color_override("font_color", Color.WHITE)
			output = label
		scroll.add_child(output)
	set_process(false)
	visibility_changed.connect(_sync_visibility)


# 統合した対象パネルの、実際に描いている字形への左押下だけを受ける。
func _input(event: InputEvent) -> void:
	if _header_title == null or not is_visible_in_tree() or not event is InputEventMouseButton:
		return
	if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return
	var layout: Variant = board._panel_layout
	var host := get_window()
	if layout._panels.get(panel_id) != self or layout._windows.has(panel_id) or host != layout.get_window():
		return
	var hit := _header_title.get_character_bounds(1).intersection(Rect2(Vector2.ZERO, _header_title.size))
	var local: Vector2 = _header_title.get_global_transform_with_canvas().affine_inverse() * event.position
	var hovered := host.gui_get_hovered_control()
	if not hit.has_point(local) or hovered not in [self, _header_title, _header_title.get_parent()]:
		return
	_open_header_placement(layout, host, event.position)


# 右クリックの位置履歴を使わず、既存の分離とタブグループだけを同じ窓へ出す。
func _open_header_placement(layout: Control, host: Window, point: Vector2) -> void:
	for child in layout.get_children():
		if child is PopupMenu and child.visible:
			return
	var menu := PopupMenu.new()
	menu.name = &"StoryMonitorHeaderPlacement"
	menu.add_item("ウィンドウを分離", layout.DETACH)
	layout._group_menu(menu, panel_id)
	menu.id_pressed.connect(layout._placement_action.bind(panel_id), CONNECT_DEFERRED)
	menu.popup_hide.connect(menu.queue_free)
	PopupStyle.apply(menu)
	layout.add_child(menu)
	var embedded := host.gui_embed_subwindows
	var at := point if embedded else host.get_screen_transform() * point
	var area := host.get_visible_rect() if embedded else Rect2(DisplayServer.screen_get_usable_rect(host.current_screen))
	var scale := (host.get_final_transform() if embedded else host.get_screen_transform()).get_scale().abs()
	var origin := _header_popup_origin(at, area, menu.get_contents_minimum_size() * maxf(scale.x, scale.y))
	if not origin.is_finite():
		menu.queue_free()
		return
	menu.position = Vector2i(origin)
	_header_placement = menu
	menu.popup()
	if Rect2i(menu.position, menu.size).has_point(Vector2i(at)):
		_hide_header_placement() # 実寸の補正後も起動したクリックから項目を守る。
	host.set_input_as_handled()


# 開いた押下を離しただけでは項目に当たらない。表示端では反対側も試す。
func _header_popup_origin(at: Vector2, area: Rect2, minimum: Vector2) -> Vector2:
	const GAP := 6.0
	var extent := minimum.ceil() + Vector2(2.0, 2.0)
	var last := area.end - extent
	if last.x < area.position.x or last.y < area.position.y:
		return Vector2.INF
	for hint: Vector2 in [at + Vector2(0, GAP), at - Vector2(0, extent.y + GAP),
			at + Vector2(GAP, 0), at - Vector2(extent.x + GAP, 0)]:
		var origin := hint.clamp(area.position, last)
		if not Rect2(origin, extent).grow(1.0).has_point(at):
			return origin
	return Vector2.INF


# 再配置で古いウィンドウ宛てのメニューを残さない。
func _hide_header_placement() -> void:
	if is_instance_valid(_header_placement):
		_header_placement.hide()
	_header_placement = null


# 表示中だけ更新し、別窓に移したときにも読み直す。
func _sync_visibility() -> void:
	var shown := is_visible_in_tree()
	if not shown:
		_hide_header_placement()
	if panel_id == "log":
		if not shown:
			_close_log_context()
		if not _board_playing():
			_finish_log_update()
		else:
			if shown:
				_show_messages(lines.size() - _pending_log_lines)
			set_process(_pending_log_lines > 0 or (shown and _log_dirty))
		return
	set_process(shown)
	if not shown and plot:
		release_frame()
	if shown:
		_elapsed = 1.0


# 見出しと本文の地色を分ける。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	draw_rect(Rect2(0, 0, size.x, 23), Color("404040"))


# 高頻度の画面転送を避けて間引く。
func _process(delta: float) -> void:
	if panel_id == "log":
		# 閉じたまま停止しても、次の再生に保留を持ち越さない。
		if not _board_playing():
			_finish_log_update()
		return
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
				_surface = HistogramSurface.new()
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
			_surface.copy_choice_frame(canvas)
			_target.render_target_update_mode = SubViewport.UPDATE_ONCE
			_pending = true
			RenderingServer.frame_post_draw.connect(_sample, CONNECT_ONE_SHOT)
	else:
		var memory := OS.get_memory_info()
		(output as Label).text = "[CPU] %s\nGodot: %s   RAM: %s\n\n[GPU] %s\nMemory: %s\n\n[Cache]\nTexture: %s" % [
			OS.get_processor_name(), String.humanize_size(OS.get_static_memory_usage()),
			String.humanize_size(maxi(0, memory.get("physical", 0))), RenderingServer.get_video_adapter_name(),
			String.humanize_size(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)),
			String.humanize_size(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))]


func accept_reloaded_portrait_png(track: Dictionary, texture: Texture2D) -> void:
	if (panel_id != "histogram" or not is_visible_in_tree() or not is_instance_valid(_surface)
			or not is_same(_source, board.shot) or texture == null):
		return
	var source := String(track.source)
	if not _surface._textures.has(source):
		return
	# Reuse the PNG already validated by the stopped author preview. Do not reread the file or reset the monitor.
	_surface._textures[source] = texture
	if _surface._uses_portrait_outputs:
		var entry: Dictionary = _surface._portrait_outputs.get(track.id, {})
		var painter: CanvasItem = entry.get("painter")
		if is_instance_valid(painter):
			painter.queue_redraw()
	else:
		_surface.queue_redraw()
	_elapsed = 1.0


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
	# 内側の3本だけ実測色に合わせ、両端の線は従来色を保つ。
	var guides := [Color("484848"), Color("404040"), Color("505050"), Color("404040"), Color("484848")]
	var height := plot.size.y / 4.0
	for c in 4:
		var y := c * height
		plot.draw_rect(Rect2(0, y, plot.size.x, height), Color("303030"))
		for i in 5:
			var x := (plot.size.x - 1) * i / 4.0
			plot.draw_line(Vector2(x, y), Vector2(x, y + height), guides[i])
		plot.draw_rect(Rect2(0, y, plot.size.x, height), Color("909090"), false)
		if channels.is_empty():
			continue
		var peak := 1
		for frequency in channels[c]:
			peak = maxi(peak, frequency)
		for bin in 256:
			var amount := (height - 2) * channels[c][bin] / peak
			if amount > 0:
				plot.draw_rect(Rect2(bin * plot.size.x / 256.0, y + height - 1 - amount, maxf(1, plot.size.x / 256.0), amount), colors[c])


# 等幅の書体。AviUtl2 の既定（Consolas 12）に近いものを順に探す。日本語は系統の代替書体で補う。
static func log_font() -> Font:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "MS Gothic", "Noto Sans Mono CJK JP", "DejaVu Sans Mono", "monospace"])
	return font


# 行を1つ加える。kind は行の種類（色とレベル名を決める）、source は出どころ。
# 既存の呼び出し（本文だけ）はエディタの情報として記録する。
# 隠しているときや再生中は行の記録だけを行う。
func append_message(message: String, kind := "info", source := DEFAULT_SOURCE) -> void:
	if not LOG_COLORS.has(kind):
		kind = "info"
	var settings := get_log_settings()
	var line := format_line(Time.get_datetime_dict_from_system(), kind, source, message)
	if LogSettings.passes(kind, settings.DebuggerLogLevel):
		print(line)
	if not LogSettings.passes(kind, settings.ViewLogLevel):
		return
	lines.append(line)
	line_kinds.append(kind)
	if _board_playing():
		_pending_log_lines += 1
		# 非表示でも保留中だけ停止を見届け、画面は描き直さない。
		set_process(true)
	_trim_lines()
	_refresh_messages()


# 1行の文字。stamp は Time の日時の辞書（month, day, hour, minute, second）。
static func format_line(stamp: Dictionary, kind: String, source: String, message: String) -> String:
	return "[%02d/%02d %02d:%02d:%02d] [%s] [%s] %s" % [
		int(stamp.get("month", 0)), int(stamp.get("day", 0)), int(stamp.get("hour", 0)),
		int(stamp.get("minute", 0)), int(stamp.get("second", 0)),
		LOG_TAGS.get(kind, "INFO"), source, message.replace("\n", " ")]


func get_log_settings() -> Dictionary:
	if log_settings.is_empty():
		log_settings = LogSettings.load_values()
	return log_settings


# 設定を変えたら行数の上限をすぐ反映する。
func apply_log_settings(values: Dictionary) -> void:
	log_settings = values.duplicate()
	_trim_lines()
	_refresh_messages()


# 上限を超えた分は古い行から消す（実機の消し方は未確認）。
func _trim_lines() -> void:
	var limit: int = get_log_settings().MaxViewLine
	if lines.size() > limit:
		var extra := lines.size() - limit
		lines = lines.slice(extra)
		line_kinds = line_kinds.slice(extra)
		_pending_log_lines = mini(_pending_log_lines, lines.size())


func _board_playing() -> bool:
	return board != null and is_instance_valid(board) and board.get("_playing") == true


# 見えていて再生中でないときだけ表示を作り直す。再生中は止まってから出す。
func _refresh_messages() -> void:
	if not _board_playing():
		_finish_log_update()
	elif is_visible_in_tree() and scroll != null:
		_log_dirty = true
		set_process(true)


# 保留を確定する。非表示なら次回表示まで画面を描き直さない。
func _finish_log_update() -> void:
	_pending_log_lines = 0
	_log_dirty = false
	set_process(false)
	if is_visible_in_tree():
		_show_messages()


# 末尾に追従していたときだけ表示済みの最終行へ送る。
func _show_messages(count: int = -1) -> void:
	if scroll == null:
		return
	var bar := scroll.get_v_scroll_bar()
	var follow := bar.value >= bar.max_value - bar.page - 1
	var parts := PackedStringArray()
	for i in range(lines.size() if count < 0 else count):
		var text := lines[i].replace("[", "[lb]")
		parts.append("[color=#%s]%s[/color]" % [LOG_COLORS[line_kinds[i]].to_html(false), text])
	(output as RichTextLabel).text = "\n".join(parts)
	if follow:
		scroll.set_deferred("scroll_vertical", 1000000)


# 表示中の全行を文字だけで返す（コピー用）。
func log_text() -> String:
	return "\n".join(lines)


# ログはコピー・クリア・区切り線・オプション▶ログの設定の順に出す。
func open_context() -> void:
	var menu := PopupMenu.new()
	if panel_id == "log":
		_close_log_context()
		_log_context = menu
		var host := get_window()
		menu.add_item("ログをコピー", 0)
		menu.add_item("ログをクリア", 1)
		menu.set_item_disabled(0, lines.is_empty())
		menu.set_item_disabled(1, lines.is_empty())
		menu.id_pressed.connect(_log_context_action.bind(menu, host))
		menu.add_separator()
		var options := PopupMenu.new()
		options.add_item("ログの設定", 2)
		options.id_pressed.connect(_log_context_action.bind(menu, host))
		menu.add_submenu_node_item("オプション", options)
	board._panel_layout.append_menu(menu, panel_id)
	board._panel_layout._show_popup(menu, panel_id)


# 元枠が閉じる／並べ直されると、古いメニューからの操作は先に無効にする。
func _close_log_context() -> void:
	var previous := _log_context
	_log_context = null
	if is_instance_valid(previous) and previous.visible:
		previous.hide()


# 生きているログ枠の同じ窓・同じメニューからだけ、ログ操作を実行する。
func _log_context_action(id: int, menu: PopupMenu, host: Window) -> void:
	if is_instance_valid(menu) and menu == _log_context and is_instance_valid(host) 			and is_visible_in_tree() and get_window() == host:
		_action(id)


# コピーは明示操作のときのみ。クリアしても作品と編集履歴は変えない。
func _action(id: int) -> void:
	if id == 0:
		DisplayServer.clipboard_set(log_text())
	elif id == 1:
		lines.clear()
		line_kinds.clear()
		_pending_log_lines = 0
		_log_dirty = false
		set_process(false)
		_show_messages()
	elif id == 2:
		open_settings()


# ログの設定画面を開く。メインメニューの「設定 ▶ ログの設定」からも同じ画面を開く。
func open_settings() -> ConfirmationDialog:
	var dialog := board.get_node_or_null(^"StoryLogSettings") as ConfirmationDialog
	if dialog == null:
		dialog = LogSettings.new()
		board.add_child(dialog)
	if not dialog.saved.is_connected(apply_log_settings):
		dialog.saved.connect(apply_log_settings)
	dialog.edit()
	return dialog
