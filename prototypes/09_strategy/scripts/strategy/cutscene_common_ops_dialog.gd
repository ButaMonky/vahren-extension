# #1563 「設定」→「共通操作の設定」の画面。2つの切り替えを選び、「決定」で保存する。
extends ConfirmationDialog

const CommonOps := preload("cutscene_common_ops.gd")

var wheel := CheckBox.new()
var alt := CheckBox.new()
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
	warning.add_theme_color_override("font_color", Color("ffad91"))
	box.add_child(warning)


func edit(current: Dictionary) -> void:
	wheel.button_pressed = bool(current.get(CommonOps.WHEEL, false))
	alt.button_pressed = bool(current.get(CommonOps.ALT, false))
	warning.text = ""
	popup_centered(Vector2i(420, 150))


func _save() -> void:
	if not CommonOps.save({CommonOps.WHEEL: wheel.button_pressed, CommonOps.ALT: alt.button_pressed}):
		warning.text = "共通操作の設定を保存できませんでした。"
		return
	hide()
