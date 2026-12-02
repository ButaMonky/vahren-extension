# Pixelorama の拡張機能「迫真戦記：素材ライブラリへ書き出す」の入口
#   ファイル メニュー：迫真戦記へ書き出す…
#   表示 メニュー：ひし形の格子と足元の点（入／切）
extends Node

const ExportDialog := preload("res://src/Extensions/VahrenExport/export_dialog.gd")
const Overlay := preload("res://src/Extensions/VahrenExport/overlay.gd")

var api
var dialog
var overlay
var _export_item := -1
var _view_item := -1


func _enter_tree() -> void:
	api = get_node_or_null("/root/ExtensionsApi")
	if api == null:
		return
	dialog = ExportDialog.new()
	dialog.api = api
	api.dialog.get_dialogs_parent_node().add_child(dialog)
	overlay = Overlay.new()
	overlay.api = api
	api.general.get_canvas().add_child(overlay)
	_export_item = api.menu.add_menu_item(api.menu.FILE, "迫真戦記へ書き出す…", dialog)
	_view_item = api.menu.add_menu_item(api.menu.VIEW, "ひし形の格子と足元の点", overlay)


func _exit_tree() -> void:
	if api == null:
		return
	if _export_item >= 0: api.menu.remove_menu_item(api.menu.FILE, _export_item)
	if _view_item >= 0: api.menu.remove_menu_item(api.menu.VIEW, _view_item)
	if is_instance_valid(dialog): dialog.queue_free()
	if is_instance_valid(overlay): overlay.queue_free()
