# 章の下見で片方向の撤退優先先を追加・解除し、後続場面から参照する。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if not _check(doc.open("res://data/strategy/bridge_repair.json") == OK, "制作の見本を開く"):
		quit(1)
		return
	var chapter: Dictionary = doc.data.events[0]
	chapter.start = "enable"
	chapter.nodes = [
		{"id": "enable", "kind": "lua_effect", "lua": 'set_retreat_route("port", "depot", true)', "next": "enabled"},
		{"id": "enabled", "kind": "dialogue", "speaker": "ミオ", "text": "港の倉を撤退先にしよう。", "next": "check"},
		{"id": "check", "kind": "branch", "lua": 'return retreat_route_exists("port", "depot") and not retreat_route_exists("depot", "port")',
			"yes": "disable", "no": "unexpected"},
		{"id": "disable", "kind": "lua_effect", "lua": 'set_retreat_route("port", "depot", false)', "next": "disabled"},
		{"id": "disabled", "kind": "dialogue", "speaker": "ミオ", "text": "この撤退先はもう使わない。", "next": "check_removed"},
		{"id": "check_removed", "kind": "branch", "lua": 'return not retreat_route_exists("port", "depot") and road_is_open("port", "depot") and road_is_open("depot", "port")',
			"yes": "end", "no": "unexpected"},
		{"id": "end", "kind": "end", "text": "完了"},
		{"id": "unexpected", "kind": "end", "text": "条件と一致しない"},
	]
	var original := doc.data.duplicate(true)
	var editor := Events.new()
	editor.scenario = doc.data
	root.add_child(editor)
	await process_frame
	_check(await _has_example(editor, "ScenarioEffectLua", "set_retreat_route", "world"), "準備するLuaの欄に追加と解除の用例がある")
	editor.select_node(2)
	await process_frame
	_check(await _has_example(editor, "ScenarioConditionLua", "retreat_route_exists", "condition"), "条件のLua欄で向きがある撤退先の用例を読める")
	editor.select_node(0)
	await process_frame
	var play := _button(editor, "選んだ場面から下見")
	if _check(play != null and not play.disabled, "制作画面の下見を開始できる"):
		play.pressed.emit()
		var preview := editor._preview
		if _check(preview != null and preview.flow.current_id == "enabled", "章の下見で撤退優先先を追加する"):
			_check(_has_text(preview, "撤退優先先の下見　渡し守の港 → 港の倉（追加）"), "追加の通知に名前と向きが出る")
			var capture := OS.get_environment("VAHREN_RETREAT_ROUTE_CAPTURE")
			if not capture.is_empty() and DisplayServer.get_name() != "headless":
				await process_frame
				await RenderingServer.frame_post_draw
				_check(root.get_texture().get_image().save_png(capture) == OK, "追加したときの下見画面を撮る")
			preview._advance()
			_check(preview.flow.current_id == "disabled", "後続の分岐では片方向だけが有効になる")
			_check(_has_text(preview, "撤退優先先の下見　渡し守の港 → 港の倉（解除）"), "解除した向きが通知に出る")
			preview._advance()
			_check(preview.flow.current_id == "end", "解除が後続の分岐に反映され、通常の道は両方向に通れる")
	_check(doc.data == original, "下見で作品のデータを変更しない")
	editor.queue_free()
	await process_frame
	print("章の撤退優先先の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _has_example(editor: Node, source_name: String, signature: String, context: String) -> bool:
	var source := editor.find_child(source_name, true, false) as CodeEdit
	var button := editor.find_child("LuaSourceReference", true, false) as Button
	if source == null or button == null:
		return false
	button.pressed.emit()
	await process_frame
	var window := source.get_node_or_null("LuaAuthorReference")
	if window == null:
		return false
	var contexts := window.find_child("LuaReferenceContext", true, false) as OptionButton
	var entries := window.find_child("LuaReferenceEntries", true, false) as ItemList
	var found := false
	if contexts.get_selected_metadata() == context:
		for index in entries.item_count:
			found = found or entries.get_item_text(index).begins_with(signature + "(")
	window.queue_free()
	await process_frame
	return found


func _button(parent: Node, caption: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text == caption:
			return button
	return null


func _has_text(parent: Node, text: String) -> bool:
	for child: Label in parent.find_children("*", "Label", true, false):
		if text in child.text:
			return true
	return false


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
