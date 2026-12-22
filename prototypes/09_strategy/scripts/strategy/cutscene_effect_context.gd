# 既存帯に追加した効果だけの初期値。作品やAviUtl2の設定には書き込まない。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const PopupStyle := preload("cutscene_popup_style.gd")
const RESET := "設定を初期化"
const SAVE := "現在の設定を初期値にする"
const STANDARD := "初期値を標準に戻す"
const BREAKS := ["切り取り", "以降を切り取り", RESET, "エイリアスを作成",
	"全ての項目を折りたたみ/展開", "オプション", STANDARD,
	"スライダーの移動量の設定", "スライダーをクリックした位置に移動"]

static var path := "user://cutscene_effect_defaults.cfg"


static func initialize(item: Dictionary, title: String, validate: Callable) -> void:
	Filters.initialize(item, title)
	# スクリプト制御の欄の値は、覚えた初期値があれば入れ、無ければ鍵ごと消す。
	item.erase("script_values")
	var config := ConfigFile.new()
	if config.load(path) != OK or not config.has_section_key("effects", title):
		return
	var saved: Variant = config.get_value("effects", title)
	if not saved is Dictionary:
		return
	var candidate := item.duplicate(true)
	candidate.properties = saved.get("properties")
	candidate.filter_options = saved.get("filter_options")
	if validate.call([candidate]):
		item.properties = candidate.properties
		item.filter_options = candidate.filter_options
		if saved.get("script_values") is Dictionary:
			item["script_values"] = saved.get("script_values").duplicate(true)


static func connect_action(board: Control, menu: PopupMenu, item: Dictionary, label: String) -> void:
	var index := menu.item_count - 1
	menu.set_item_disabled(index, board.EffectMenu.Attached.index_of(board, item) < 0)
	menu.index_pressed.connect(func(i: int):
		if i == index and not menu.is_item_disabled(i):
			_apply(board, item, label))


static func _apply(board: Control, item: Dictionary, label: String) -> void:
	if board.EffectMenu.Attached.index_of(board, item) < 0:
		return
	if label == board.EffectMenu.Alias.COMMAND:
		board.EffectMenu.Alias.open.call_deferred(board, item)
	elif label == RESET:
		var next := item.duplicate(true)
		initialize(next, item.filter_name, board.EffectMenu.Attached.valid)
		if next == item:
			return
		var before: Dictionary = board._edit_view()
		item.properties = next.properties
		item.filter_options = next.filter_options
		if next.has("script_values"):
			item["script_values"] = next["script_values"]
		else:
			item.erase("script_values")
		board._rebuild()
		board._changed(item.filter_name + "の設定を初期化", before)
	elif not _store(item, label == SAVE):
		board._show_track_status("フィルタ効果の初期値を保存できませんでした。")


static func _store(item: Dictionary, save: bool) -> bool:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path) and config.load(path) != OK:
		return false
	if save:
		var saved := {"properties": item.properties, "filter_options": item.filter_options}
		if item.has("script_values"):
			saved["script_values"] = item["script_values"]
		config.set_value("effects", item.filter_name, saved)
	elif config.has_section_key("effects", item.filter_name):
		config.erase_section_key("effects", item.filter_name)
	else:
		return true
	return config.save(path) == OK


static func style(menu: PopupMenu, effects: Variant) -> void:
	# 144dpi実測に合わせて親の矢印前と保存メニュー末尾の余白を取る。
	PopupStyle._space_column(menu, 97, true)
	_separator(menu)
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		if child == null:
			continue
		child.visibility_changed.connect(PopupStyle._overlap_right.bind(menu, child, 6))
		if menu.get_item_text(i) == "フィルタ効果を追加":
			effects._space(child)
		elif menu.get_item_text(i) == "設定を保存":
			PopupStyle._space_column(child, 38, true)
			_separator(child)


# 文字用のインデントを区切り線には含めず、左右の余白を13pxにする。
static func _separator(menu: PopupMenu) -> void:
	var rule := menu.get_theme_stylebox("separator").duplicate() as StyleBoxLine
	rule.grow_begin = 11
	rule.grow_end = -21
	menu.add_theme_stylebox_override("separator", rule)
