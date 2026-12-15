# 実機2.1.21aの帯見出し。入力候補は出力側、出力候補は入力側の種類で決まる。
extends RefCounted

const Order := preload("cutscene_menu_order.gd")
const Style := preload("cutscene_popup_style.gd")
const OUTPUT := "オブジェクトの出力切替"
const INPUT := "オブジェクトの入力切替"
const AUDIO := ["音声ファイル", "オーディオバッファ"]
const BOTH := ["動画ファイル", "シーン"]
const OUTPUTS := ["標準描画", "音声再生", "映像再生", "基本出力", "仮想バッファ出力"]


static func for_track(board: Control, track: Dictionary, source: Dictionary, branch: String) -> PopupMenu:
	if track.is_empty():
		return PopupMenu.new()
	var input: String = board._object_kind_name(track)
	var output := output_name(track, input)
	if track.has("particle_output"):
		input = "図形"
	elif track.kind == "audio":
		input = "オーディオバッファ" if track.has("clear_audio_buffer") else "音声ファイル"
	elif track.kind == "composition":
		input = "シーン"
	elif track.kind in ["portrait", "background"] and not track.has("video"):
		input = "画像ファイル"
	if output.is_empty():
		return PopupMenu.new()
	return build(source, branch, input, output)


# 変換前の帯に実際に付いている出力を使う。独立した制御・効果帯に印を付けない。
static func output_name(track: Dictionary, kind: String) -> String:
	if track.has("particle_output"):
		return kind
	if track.kind == "audio":
		return "音声再生"
	if track.kind == "composition" or track.has("video"):
		return "映像再生"
	if track.kind in ["portrait", "background", "text", "frame_clip", "image_composite"] and kind != "部分フィルタ":
		return "標準描画"
	return ""


static func build(source: Dictionary, branch: String, input: String, output: String) -> PopupMenu:
	var labels := []
	var defaults := {}
	var is_input := branch == INPUT
	var sound_only := output == "音声再生" if is_input else input in AUDIO
	var combined := output == "映像再生" if is_input else input in BOTH
	var options := source.duplicate()
	if is_input and (sound_only or combined):
		options = {}
		for name: String in source:
			if name == "モデルファイル":
				options["音声ファイル"] = null
			if name == "直前オブジェクト":
				options["オーディオバッファ"] = null
			if not sound_only or name in BOTH:
				options[name] = source[name]
	elif not is_input and (sound_only or combined):
		if combined:
			options = {"標準描画": null, "音声再生": null}
			options.merge(source)
		else:
			options = {"音声再生": null, "映像再生": null}
	for name: String in options:
		if options[name] is Dictionary:
			for item: String in options[name]:
				labels.append(item)
				defaults[item] = name
		else:
			labels.append(Order.OUTPUT_PREFIX + name if not is_input and name in OUTPUTS else name)
	var tree := Order.ordered_objects(labels, defaults, "" if is_input else Order.OUTPUT_PREFIX)
	return _menu(tree, input if is_input else output)


# ラベル名と項目名が同じでも、チェックは末端だけに付ける。
static func _menu(tree: Array, current: String) -> PopupMenu:
	var menu := PopupMenu.new()
	for item: Variant in tree:
		if item is Array:
			menu.add_submenu_node_item(item[0], _menu(item[1], current))
			continue
		if item == current:
			menu.add_radio_check_item(item)
			menu.set_item_checked(menu.item_count - 1, true)
		else:
			menu.add_item(item)
		# 入出力の変換は未接続。表示設定と現在値の確認だけを行う。
		menu.set_item_disabled(menu.item_count - 1, true)
	return menu

# パネルの共通テーマ適用後に、見出しメニュー固有の余白と現在値の丸印を加える。
static func style(menu: PopupMenu) -> void:
	Style._space_column(menu, 69, true)
	var rule := menu.get_theme_stylebox("separator").duplicate() as StyleBoxLine
	rule.grow_begin = 11
	rule.grow_end = -21
	menu.add_theme_stylebox_override("separator", rule)
	var dot := Image.new()
	dot.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><circle cx="8" cy="8" r="3" fill="#222"/></svg>')
	var icon := ImageTexture.create_from_image(dot)
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		if child:
			child.visibility_changed.connect(Style._overlap_right.bind(menu, child, 6))
			if menu.get_item_text(i) in [INPUT, OUTPUT]:
				_style_options(child, icon)


static func _style_options(menu: PopupMenu, icon: Texture2D) -> void:
	Style._space_column(menu, 80, false)
	menu.add_theme_icon_override("radio_checked", icon)
	menu.add_theme_icon_override("radio_checked_disabled", icon)
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		if child:
			child.visibility_changed.connect(Style._overlap_right.bind(menu, child, 6))
			_style_options(child, icon)
