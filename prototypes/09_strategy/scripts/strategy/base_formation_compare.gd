# 戦略地図の上に固定した拠点の編成を並べる。
# 固定した拠点と折りたたみは、この画面だけが覚える。
extends PanelContainer

signal pins_changed

const LIMIT := 4
const CARD_WIDTH := 367
const WIDE_WINDOW := 1760
const DOCK_BOTTOM := 898

var _core
var _draw_person: Callable
var _cards := {}
var _grid: GridContainer
var _heading: Label
var _fold: Button
var _collapsed := false
var _targeting := false


# 枠と折りたたみの操作を作る。地図の上のこの枠内だけで入力を受ける。
func _ready() -> void:
	name = "CompareBasesDock"
	hide()
	add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.14, 0.16), Color(0.46, 0.57, 0.60), 6, 6))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	add_child(body)
	var bar := HBoxContainer.new()
	body.add_child(bar)
	_heading = Label.new()
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading.add_theme_font_size_override("font_size", 19)
	bar.add_child(_heading)
	_fold = Button.new()
	_fold.name = "CompareBasesFold"
	_fold.custom_minimum_size = Vector2(90, 32)
	_fold.pressed.connect(_toggle_fold)
	bar.add_child(_fold)
	_grid = GridContainer.new()
	_grid.name = "CompareBasesGrid"
	_grid.add_theme_constant_override("h_separation", 5)
	_grid.add_theme_constant_override("v_separation", 5)
	body.add_child(_grid)
	get_window().size_changed.connect(_reflow)
	resized.connect(_place)


# 右欄の「比較に追加」と、各カードの「外す」で使う。
func has_base(bid: String) -> bool:
	return _cards.has(bid)


# 枠を使い切ったときに追加するボタンを止める。
func is_full() -> bool:
	return _cards.size() >= LIMIT


# 拠点の現在の編成を読み、1枚だけ比較に追加する。
func add_base(bid: String) -> void:
	if _core == null or not _core.is_base_visible(bid) or has_base(bid) or is_full():
		return
	_cards[bid] = _make_card(bid)
	_update_card(bid)
	_collapsed = false
	_reflow()
	pins_changed.emit()


# この拠点の枠を外し、残りの枠を詰める。
func remove_base(bid: String) -> void:
	var card: Dictionary = _cards.get(bid, {})
	if card.is_empty():
		return
	_grid.remove_child(card.panel)
	card.panel.queue_free()
	_cards.erase(bid)
	_reflow()
	pins_changed.emit()


# 新しく始めたとき、読み込んだとき、タイトルに戻るときに使う。
func reset() -> void:
	for card: Dictionary in _cards.values():
		_grid.remove_child(card.panel)
		card.panel.queue_free()
	_cards.clear()
	_collapsed = false
	_reflow()
	pins_changed.emit()


# 行き先を選ぶ間だけ、地図の操作に比較の枠が重ならないようにする。
func set_targeting(selecting_destination: bool) -> void:
	_targeting = selecting_destination
	visible = not _cards.is_empty() and not _targeting


# 現在の拠点と人材を読み直す。変わらない枠は描き直さない。
func refresh(core, draw_person: Callable) -> void:
	if core != _core:
		_core = core
		reset()
	_draw_person = draw_person
	if _core == null:
		return
	for bid: String in _cards.keys():
		if not _core.is_base_visible(bid):
			remove_base(bid)
		else:
			_update_card(bid)


# 各拠点は見出し、外す操作、独立したスクロール欄を持つ。
func _make_card(bid: String) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "CompareBase_" + bid
	panel.custom_minimum_size.x = CARD_WIDTH
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.17, 0.19, 0.21), Color(0.32, 0.39, 0.42), 3, 4))
	_grid.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	panel.add_child(body)
	var bar := HBoxContainer.new()
	body.add_child(bar)
	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", 20)
	bar.add_child(title)
	var remove := Button.new()
	remove.name = "CompareBaseRemove"
	remove.text = "外す"
	remove.pressed.connect(remove_base.bind(bid))
	bar.add_child(remove)
	var summary := Label.new()
	summary.name = "CompareBaseSummary"
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_theme_font_size_override("font_size", 15)
	body.add_child(summary)
	body.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.name = "CompareBaseUnits"
	scroll.custom_minimum_size.y = 196
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	return {"panel": panel, "title": title, "summary": summary, "rows": rows, "scroll": scroll, "stamp": []}


# 地図で変化した兵数・人材・勢力を、固定した表示にも反映する。
func _update_card(bid: String) -> void:
	var card: Dictionary = _cards[bid]
	var base: Dictionary = _core.bases[bid]
	var owner := String(base.get("owner", ""))
	var faction: String = _core.faction_name(owner) if not owner.is_empty() else "無所属"
	var people: Array = _core.persons_in(bid)
	var stamp: Array = [base["name"], faction]
	for person: Dictionary in people:
		stamp.append([person["id"], person["name"], person["faction"], person["leader"], person["troop"], person["troops"], person["level"]])
	if card.stamp == stamp:
		return
	card.stamp = stamp
	card.title.text = String(base["name"])
	card.title.tooltip_text = card.title.text
	card.summary.text = "%d部隊　｜　%s" % [people.size(), faction]
	card.summary.tooltip_text = card.summary.text
	var rows: VBoxContainer = card.rows
	var old_offset: int = card.scroll.scroll_vertical
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	for person: Dictionary in people:
		_draw_person.call(rows, person)
	if people.is_empty():
		var empty := Label.new()
		empty.text = "駐留部隊なし"
		empty.add_theme_font_size_override("font_size", 16)
		rows.add_child(empty)
	card.scroll.set_deferred("scroll_vertical", old_offset)


# 見出しだけを残して地図を広く見る。
func _toggle_fold() -> void:
	_collapsed = not _collapsed
	_reflow()


# 地図を広く見られるよう、窓の横幅に応じて比較を2列か4列にする。
func _reflow() -> void:
	var columns := LIMIT if get_window().size.x >= WIDE_WINDOW else 2
	_grid.columns = mini(columns, maxi(1, _cards.size()))
	_grid.visible = not _collapsed
	_fold.text = "開く" if _collapsed else "たたむ"
	_heading.text = "拠点の編成比較　%d / %d" % [_cards.size(), LIMIT]
	set_targeting(_targeting)
	reset_size()
	_place()


# 地図の左下に寄せ、もともとの経過欄を覆わない。
func _place() -> void:
	position = Vector2(4, DOCK_BOTTOM - size.y)


# 地図と見分けられる暗い背景と細枠を使う。
func _panel_style(background: Color, border: Color, margin_x: int, margin_y: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = margin_x
	style.content_margin_right = margin_x
	style.content_margin_top = margin_y
	style.content_margin_bottom = margin_y
	return style
