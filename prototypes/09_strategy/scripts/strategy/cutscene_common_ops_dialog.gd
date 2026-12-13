# #1563 「設定」→「共通操作の設定」の画面。マウス操作とカスタムフレーム移動量を選び、「決定」で保存する。
extends ConfirmationDialog

const CommonOps := preload("cutscene_common_ops.gd")

var wheel := CheckBox.new()
var alt := CheckBox.new()
var amounts := {}
var fields := {}
var warning := Label.new()


func _init() -> void:
	title = "共通操作の設定"
	ok_button_text = "決定"
	cancel_button_text = "キャンセル"
	dialog_hide_on_ok = false
	confirmed.connect(_save)
	var box := VBoxContainer.new()
	add_child(box)
	wheel.text = "ホイールクリックで右クリック操作"
	wheel.tooltip_text = "ホイール（中ボタン）のクリックやドラッグを、右クリック・右ドラッグとして扱います。\nレイヤー編集など、もともとホイールドラッグを使う場所では元の動作のままです。"
	box.add_child(wheel)
	alt.text = "Altキー+左クリックで右クリック操作"
	alt.tooltip_text = "Alt キーを押しながらの左クリックやドラッグを、右クリック・右ドラッグとして扱います。\n有効にすると、Alt+左クリックの元の操作（吸着を外す移動など）は使えなくなります。"
	box.add_child(alt)
	box.add_child(HSeparator.new())
	var media := GridContainer.new()
	media.columns = 2
	box.add_child(media)
	for key: String in CommonOps.MEDIA:
		var caption := Label.new()
		caption.text = CommonOps.MEDIA[key] + "(ショートカットキー)"
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		media.add_child(caption)
		var field := LineEdit.new()
		field.name = "Media" + key.capitalize()
		field.custom_minimum_size.x = 120
		field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		amounts[key] = field
		media.add_child(field)
	box.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for slot: String in CommonOps.MOVES:
		var caption := Label.new()
		caption.text = "カスタムフレーム移動" + slot
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(caption)
		var field := LineEdit.new()
		field.name = "CustomMoveFrame" + slot
		field.custom_minimum_size.x = 120
		field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		fields[slot] = field
		grid.add_child(field)
	var hint := Label.new()
	hint.text = '移動量は秒数もしくはフレーム数("5f")で指定出来ます'
	box.add_child(hint)
	warning.add_theme_color_override("font_color", Color("ffad91"))
	box.add_child(warning)


func edit(current: Dictionary, moves: Dictionary, media: Dictionary) -> void:
	for key: String in amounts:
		amounts[key].text = media.get(key, "1")
	wheel.button_pressed = bool(current.get(CommonOps.WHEEL, false))
	alt.button_pressed = bool(current.get(CommonOps.ALT, false))
	for slot: String in fields:
		fields[slot].text = moves[slot]
	warning.text = ""
	popup_centered(Vector2i(500, 440))


func _save() -> void:
	var media := {}
	for key: String in amounts:
		var amount: String = amounts[key].text.strip_edges()
		if not CommonOps.valid_step(amount):
			warning.text = CommonOps.MEDIA[key] + "に正の数を入力してください。"
			amounts[key].grab_focus()
			amounts[key].select_all()
			return
		media[key] = amount
	var moves := {}
	for slot: String in fields:
		var text: String = fields[slot].text.strip_edges()
		if not CommonOps.valid_move(text):
			warning.text = "移動量" + slot + "に正の秒数かコマ数（5fなど）を入力してください。"
			fields[slot].grab_focus()
			return
		moves[slot] = text
	if not CommonOps.save({CommonOps.WHEEL: wheel.button_pressed, CommonOps.ALT: alt.button_pressed}, moves, media):
		warning.text = "共通操作の設定を保存できませんでした。"
		return
	hide()
