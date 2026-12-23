# フィルタオブジェクトと効果帯の選択・チェック・色・画像指定・文字入力を設定欄に並べる。
# 選択肢は AviUtl2 2.1.21a のプロジェクト再保存で受理された候補。
extends RefCounted

const Caption := preload("cutscene_number_caption.gd")
const Toggle := preload("cutscene_text_style.gd").TextOption
const ColorRow := preload("cutscene_color_row.gd")
const ScriptSettings := preload("cutscene_script_settings_rows.gd")
const COLORS := ["色", "光色", "開始色", "終了色", "暗部色", "明部色", "変換前の色", "変換後の色", "縁色", "枠色", "影色", "基準色"]
const CHOICES := {
	"マウスに合わせて動く/動き方": ["マウスの場所へ寄る", "元の場所からずれる"],
	"マウスに合わせて動く/追う時": ["いつも", "左ボタンを押している間", "右ボタンを押している間"],
	"色調補正/色空間": ["YUV", "OKLAB"],
	"グラデーション/色補間": ["RGB", "OKLAB", "OKLCH", "OKLCH(+)", "OKLCH(-)"],
	"グラデーション/形状": ["線形", "円形", "矩形", "凸形", "円錐形"],
	"グラデーション/合成モード": ["通常", "加算", "減算", "乗算", "スクリーン", "オーバーレイ", "比較(明)", "比較(暗)", "輝度", "色差", "陰影", "明暗", "差分"],
	"グロー/形状": ["クロス(4本)", "クロス(6本)", "クロス(8本)", "クロス(10本)", "クロス(12本)", "ライン"],
	"レンズブラー/形状": ["円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート", "背景"],
	"閃光/合成モード": ["前方に合成", "後方に合成"],
	"色ずれ/色ずれの種類": ["赤緑A", "赤青A", "緑青A", "赤緑B", "赤青B", "緑青B", "スペクトル"],
	"ディスプレイスメントマップ/変形方法": ["移動変形", "拡大変形", "回転変形"],
	"画像合成/配置": ["左寄せ[上]", "中央揃え[上]", "右寄せ[上]", "左寄せ[中]", "中央揃え[中]", "右寄せ[中]", "左寄せ[下]", "中央揃え[下]", "右寄せ[下]"],
	"画像合成/合成モード": ["色情報を上書き", "輝度をアルファ値として乗算", "輝度をアルファ値として上書き", "後方から合成", "前方から合成"],
	"ノイズ/合成モード": ["アルファ値と乗算", "明るさと乗算", "RGB毎に乗算"],
	"ノイズ/ノイズの種類": ["Type1", "Type2", "Type3", "Type4", "Type5", "Type6", "Type7", "Type8"],
	"インターレース解除/解除方法": ["奇数", "偶数", "二重化"],
	"シーンチェンジ/種類": ["クロスフェード", "暗転", "縮小回転", "回転", "押し出し", "スワップ", "ランダムライン", "スライド", "ホワイトアウト", "スライス", "放射ブラー", "キューブ回転", "ぼかし"],
	"ルミナンスキー/モード": ["暗い部分を透過", "明るい部分を透過", "明暗部分を透過", "明暗部分を透過(補間無し)", "基準部分を透過", "基準部分を透過(補間無し)"],
	"ミラー/ミラーの方向": ["上側", "下側", "左側", "右側"],
	"ワイプ/ワイプの種類": ["ワイプ(円)", "ワイプ(四角)", "ワイプ(星型)", "ワイプ(ハート)", "ワイプ(縦)", "ワイプ(横)", "ワイプ(時計)"],
	"ノイズ(仮想バッファ)/合成モード": ["RGB毎に乗算", "アルファ値と乗算", "明るさと乗算"],
	"ノイズ(仮想バッファ)/ノイズの種類": ["Type1", "Type2", "Type3", "Type4", "Type5", "Type6", "Type7", "Type8"],
	"カメラ制御オプション/オブジェクトの向き": ["標準", "カメラの方を向く", "カメラの方を向く(横方向のみ)", "カメラの方を向く(縦横方向のみ)"],
}


# 別の帯に移動した後にダイアログを閉じても以前の帯を書き換えない。
static func _change(value: Variant, board: Control, track: Dictionary, key: String) -> void:
	var parent: Dictionary = board._current()
	# 同じ設定の効果が複数あっても、取り外した効果への遅延入力は受け付けない。
	if not is_same(parent, track):
		var effects: Array = parent.get("attached_effects", [])
		if not effects.any(func(effect: Dictionary): return is_same(effect, track)):
			return
	if not board._can_edit_target(parent):
		return
	if track.filter_options[key] == value:
		return
	var before: Dictionary = board._edit_view()
	track.filter_options[key] = value
	board._changed(key + "を変更", before)


# 同名の「形状」や「合成モード」はフィルタごとに候補が異なる。
static func _choices(board: Control, track: Dictionary, key: String) -> Array:
	match key:
		"色空間": return CHOICES["色調補正/色空間"]
		"色補間": return CHOICES["グラデーション/色補間"]
		"マップの種類", "図形名", "マスクの種類": return board.Cuts.FIGURE_TYPES
	return CHOICES.get(track.filter_name + "/" + key, [])


# 画像選択と解除を同じボタンにまとめる。
static func _file(board: Control, track: Dictionary, key: String, button: Button, use_field_title: bool, attached: bool) -> void:
	board.pause()
	var chooser := FileDialog.new()
	if not use_field_title:
		chooser.title = key
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	if use_field_title:
		chooser.title = key
	chooser.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.bmp,*.webp ; 画像ファイル", "*.* ; すべてのファイル"])
	chooser.file_selected.connect(func(path: String):
		_change(path, board, track, key)
		if is_instance_valid(button):
			var displayed := String(track.filter_options[key]) if attached else path
			button.text = displayed.get_file()
			button.tooltip_text = displayed
		chooser.queue_free())
	if not button.text.is_empty():
		chooser.add_button("解除", true, "clear")
		chooser.custom_action.connect(func(_action: StringName): chooser.file_selected.emit(""))
	chooser.canceled.connect(chooser.queue_free)
	board.add_child(chooser)
	chooser.popup_centered_ratio(0.7)


# 色設定パネルは標準の色入力と同じ接続先を使用する。
static func _open_color(board: Control, source: ColorPickerButton, key: String, sample: bool) -> void:
	board._color_panel.bind_source(source, key)
	if sample:
		board._color_panel.start_sampling()
		return
	var group: Dictionary = board._panel_layout._group_of("color")
	if not group.is_empty():
		group.active = "color"
	if not board._color_panel.is_visible_in_tree():
		board._panel_layout._set_open("color", true)


# 色が未指定の場合は空欄を保持し、無条件に黒へ変換しない。
static func _color(board: Control, track: Dictionary, key: String, attached: bool) -> ColorRow:
	var input := ColorRow.new()
	var source := ColorPickerButton.new()
	source.visible = false
	input.add_child(source)
	var value: String = track.filter_options[key]
	if not value.is_empty():
		source.color = Color(value)
		input.show_value(value)
	# 選択パネルは通知前にボタンの色を変えるため、最後に受理した入力元の色を保持する。
	var last_source_color: Array[Color] = [source.color]
	var apply := func(color: Color):
		var code := color.to_html(false)
		# 付加効果は同じ組が施錠されると、色入力中でも変更を拒否する。
		if attached:
			_change(code, board, track, key)
			if not is_instance_valid(input) or not is_instance_valid(source):
				return
			if track.filter_options.get(key) != code:
				source.color = last_source_color[0]
				return
			last_source_color[0] = color
		source.color = color
		input.show_value(code)
		if not attached:
			_change(code, board, track, key)
	source.color_changed.connect(apply)
	input.pressed.connect(_open_color.bind(board, source, key, false))
	input.dropper.pressed.connect(_open_color.bind(board, source, key, true))
	input.code_button.pressed.connect(input.edit_code.bind(apply))
	var menu := input.presets.get_popup()
	input.presets.about_to_popup.connect(func():
		board._color_panel.palettes.fill_presets(menu))
	menu.id_pressed.connect(func(id: int):
		var color: Variant = board._color_panel.palettes.preset_color(menu, id)
		if color is Color:
			apply.call(color))
	return input


# 選択欄と画像・座標の入力欄を数値行と同じ幅に揃える。
static func _input(board: Control, track: Dictionary, key: String, label: Button, use_field_title: bool, attached: bool) -> Control:
	var value: String = track.filter_options[key]
	if key in COLORS:
		var color := _color(board, track, key, attached)
		label.pressed.connect(color.pressed.emit)
		return color
	if key in ["パターン画像", "画像"]:
		var button := Button.new()
		button.clip_text = true
		button.text = value.get_file()
		button.tooltip_text = value
		button.pressed.connect(_file.bind(board, track, key, button, use_field_title, attached))
		label.pressed.connect(button.pressed.emit)
		return button
	var names := _choices(board, track, key)
	if names.is_empty():
		var edit := LineEdit.new()
		edit.text = value
		edit.text_submitted.connect(func(_text: String): edit.release_focus())
		edit.focus_exited.connect(func(): _change(edit.text, board, track, key))
		label.pressed.connect(edit.grab_focus)
		return edit
	var picker := OptionButton.new()
	for name: String in names:
		picker.add_item(name)
	picker.select(names.find(value))
	picker.fit_to_longest_item = false
	picker.clip_text = true
	label.pressed.connect(picker.show_popup)
	picker.item_selected.connect(func(index: int): _change(names[index], board, track, key))
	return picker


# 文を書き換えたら、頭書きの読み結果に合わせて下の欄を作り直す（文の入力欄はそのまま）。
static func _change_script(body: TextEdit, settings: VBoxContainer, board: Control, track: Dictionary, key: String, group: String) -> void:
	_change(body.text, board, track, key)
	ScriptSettings.update(settings, board, track, group)


# 見出しの開閉とスクロールに追従するよう、行ごとに登録する。
static func add_option(board: Control, rows: Control, track: Dictionary, key: String, group := "object") -> void:
	var value: Variant = track.filter_options[key]
	var id := "StoryFilter_" + ("" if group == "object" else group + "_") + key
	if key == "スクリプト":
		# 複数行を文字列としてだけ保存する。読み込み・編集中とも実行しない。
		var body := TextEdit.new()
		body.name = id
		body.accessibility_name = key
		body.custom_minimum_size.y = 94
		body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		body.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
		body.add_theme_font_size_override("font_size", 13)
		body.text = value
		# 効果の印（attached_effect）と折りたたみが欄の下まで届くよう、入力欄と欄を1つの入れ物にする。
		var block := VBoxContainer.new()
		block.name = "StoryScriptBlock_" + group
		block.add_theme_constant_override("separation", 2)
		block.add_child(body)
		var settings := ScriptSettings.build(board, track, group)
		block.add_child(settings)
		body.text_changed.connect(_change_script.bind(body, settings, board, track, key, group))
		rows.add_child(block)
		board._inspector.register_item(group, block)
		return
	if value is bool:
		var toggle := Toggle.new()
		toggle.name = id
		toggle.text = key
		toggle.button_pressed = value
		toggle.toggled.connect(_change.bind(board, track, key))
		rows.add_child(toggle)
		board._inspector.register_item(group, toggle)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Control.new())
	var label := Caption.new()
	label.text = key
	label.key.hide()
	label.tooltip_text = key
	row.add_child(label)
	# 既存の独立フィルタに加え、付加効果の窓も既存の項目名を示す。
	var attached := group.begins_with("attached_")
	var use_field_title: bool = attached or (group == "object" and track.kind == board.Cuts.FilterObjects.IMAGE)
	var input := _input(board, track, key, label, use_field_title, attached)
	input.name = id
	input.add_theme_font_size_override("font_size", 13)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)
	row.add_child(Control.new())
	rows.add_child(row)
	board._inspector.register_item(group, row)

# 色調補正では「飽和する」の右に色空間が並び、独立した色空間のラベルはない。
static func add_saturation(board: Control, rows: Control, item: Dictionary, group: String) -> void:
	var row := HBoxContainer.new()
	rows.add_child(row)
	var toggle := Toggle.new()
	toggle.name = "StoryFilter_" + group + "_飽和する"
	toggle.text = "飽和する"
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.button_pressed = item.filter_options["飽和する"]
	toggle.toggled.connect(_change.bind(board, item, "飽和する"))
	row.add_child(toggle)
	var picker := OptionButton.new()
	picker.name = "StoryFilter_" + group + "_色空間"
	picker.tooltip_text = "色空間"
	var names := _choices(board, item, "色空間")
	for label: String in names:
		picker.add_item(label)
	picker.select(names.find(item.filter_options["色空間"]))
	picker.item_selected.connect(func(index: int): _change(names[index], board, item, "色空間"))
	row.add_child(picker)
	board._inspector.register_item(group, row)
