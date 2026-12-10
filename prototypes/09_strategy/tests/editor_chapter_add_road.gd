# 作者画面で章の道の新設を下見し、分岐から開通状態を読む。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var document := Authoring.new()
	if not _check(document.open("res://data/strategy/bridge_repair.json") == OK, "道の制作の見本を開く"):
		quit(1)
		return
	var chapter: Dictionary = document.data.events[0]
	chapter.start = "create"
	chapter.nodes = [
		{"id": "create", "kind": "lua_effect",
			"lua": 'add_road("tower", "depot")\nset_road_open("port", "tower", false)\nadd_road("tower", "port")',
			"next": "notice"},
		{"id": "notice", "kind": "dialogue", "speaker": "ミオ",
			"text": "北岬の灯台から港の倉へ行ける道を造った。", "next": "verify"},
		{"id": "verify", "kind": "branch",
			"lua": 'return road_is_open("tower", "depot") and road_is_open("depot", "tower") and road_is_open("tower", "port") == false',
			"yes": "end", "no": "unexpected"},
		{"id": "end", "kind": "end", "text": "新しい道を使える"},
		{"id": "unexpected", "kind": "end", "text": "道の条件と一致しない"},
	]
	var original := document.data.duplicate(true)
	var editor := Events.new()
	editor.scenario = document.data
	root.add_child(editor)
	await process_frame
	_check(await _has_add_road_example(editor), "変更を書くLua欄から新設の用例を読める")
	var play := _button(editor, "選んだ場面から下見")
	if _check(play != null and not play.disabled, "制作画面の下見を開始できる"):
		play.pressed.emit()
		var preview := editor._preview
		if _check(preview != null and preview.flow.current_id == "notice", "下見で道を新設して台詞へ進む"):
			_check(_has_text(preview, "道路の下見　北岬の灯台・港の倉（新設）"), "新設した道の両端と新設を表示する")
			_check(_has_text(preview, "道路の下見　渡し守の港・北岬の灯台（封鎖）")
				and _has_text(preview, "道路の下見　北岬の灯台・渡し守の港（登録済み）"),
				"既存の道を再指定したときは、封鎖と区別して登録済みと表示する")
			var capture := OS.get_environment("VAHREN_ADD_ROAD_CAPTURE")
			if not capture.is_empty() and DisplayServer.get_name() != "headless":
				await process_frame
				await RenderingServer.frame_post_draw
				_check(root.get_texture().get_image().save_png(capture) == OK, "道の新設の下見を撮る")
			preview._advance()
			_check(preview.flow.current_id == "end", "後続場面から新設した道の両方向と既存道の封鎖を照合する")
	_check(document.data == original, "制作中の作品に道の変更を書き込まない")
	editor.queue_free()
	await process_frame
	print("章の道の新設の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _has_add_road_example(editor: Node) -> bool:
	var source := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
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
	if contexts.get_selected_metadata() == "world":
		for index in entries.item_count:
			found = found or entries.get_item_text(index).begins_with("add_road(")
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
