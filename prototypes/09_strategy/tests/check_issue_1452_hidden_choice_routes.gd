# 本編が表示しない選択肢を、作品検査が結末への道と数えないことを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const View := preload("res://scripts/strategy/scenario_event_view.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.name = "空欄の先の結末"
	var chapter := {"id": "chapter", "name": "門", "start": "ask", "nodes": [
		{"id": "ask", "kind": "choice", "title": "門の問い", "text": "どう進む？", "options": [
			{"label": "聞き直す", "value": "again", "next": "ask"},
			{"label": "　", "value": "end", "next": "done"}]},
		{"id": "done", "kind": "end", "text": "無事に到着した。"},
	]}
	data.events = [chapter]
	data.intro_events = {"blue": "chapter"}
	var view := View.new()
	view.project = data
	root.add_child(view)
	_check(view.begin(chapter, {}), "通常のイベントビューで選択肢を開く")
	var visible := _visible_choices(view)
	_check("聞き直す" in visible and "門を出る" not in visible and not "　" in visible,
		"本編では結末へつながる空欄のボタンを表示しない")
	var findings := Inspector.inspect(data)
	_check(findings.any(func(item: Dictionary) -> bool:
		return item.get("id") == "chapter" and item.get("node") == "ask" and "結末へ進む道がありません" in item.message),
		"選べる行で結末へ進めない場面を指摘する")
	_check(not Inspector.export_problem(data).is_empty(), "誤りとして配布を止める")
	view.free()

	var author := Editor.new()
	author.initial_data = data
	root.add_child(author)
	await process_frame
	var parent := ProjectSettings.globalize_path("user://blank-choice-routes-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(parent)
	author._export_portable_folder(parent)
	_check(DirAccess.get_directories_at(parent).is_empty() and "結末へ進む道がありません" in author._status.text,
		"作者画面の書き出しに理由を表示し、作品フォルダーを作らない")
	var options: Array = author.doc.data.events[0].nodes[0].options
	_check(options[1].label == "　" and options[1].next == "done", "検査は空欄の行と参照を保持する")
	options.append({"label": "門を出る", "value": "leave", "next": "done"})
	_check(Inspector.export_problem(author.doc.data).is_empty() and Inspector.inspect(author.doc.data).any(
		func(item: Dictionary) -> bool: return item.get("severity") == "warning" and "文字が空" in item.message),
		"選べる結末があれば空欄は注意にとどめる")
	author._export_portable_folder(parent)
	_check(FileAccess.file_exists(parent.path_join("作品-空欄の先の結末/シナリオ.json")),
		"正しい行き先を選べる作品は作者画面から書き出せる")
	author.free()
	_check_hidden_battle()
	print("空欄の選択肢と作品検査　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 本編の選択肢に実際に使われたボタンの文言を集める。
func _visible_choices(view: Control) -> Array[String]:
	var captions: Array[String] = []
	for button: Button in view._footer.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			captions.append(button.text)
	return captions


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)

# 空欄に隠れた公開処理は、プレイヤーが選べる出撃を助けない。
func _check_hidden_battle() -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var target: Dictionary = data.bases[0]
	target.chapter_hidden = true
	var id: String = target.id
	var options := [{"label": "出撃する", "value": "attack", "next": "battle"},
		{"label": "", "value": "reveal", "next": "reveal"}]
	data.events = [{"id": "fort", "name": "非公開の砦", "start": "ask", "nodes": [
		{"id": "ask", "kind": "choice", "text": "どう進む？", "options": options},
		{"id": "reveal", "kind": "lua_effect", "lua": "set_base_visible('%s', true)" % id, "next": "battle"},
		{"id": "battle", "kind": "battle", "base": id, "win": "done", "lose": "done"},
		{"id": "done", "kind": "end", "text": "終了"},
	]}]
	data.intro_events = {"blue": "fort"}
	_check(_hidden_destination_found(data), "空欄からしか公開できない拠点への出撃を指摘する")
	data.intro_events = {}
	_check(_hidden_destination_found(data), "開始イベントに指定されない章でも、選べない行からの公開は数えない")
	options[1].label = "砦を公開する"
	_check(not _hidden_destination_found(data), "公開の操作を選べる場合は一律に拒否しない")


func _hidden_destination_found(data: Dictionary) -> bool:
	return Inspector.inspect(data).any(func(item: Dictionary) -> bool:
		return (item.get("id") == "fort" and item.get("node") == "battle"
			and item.get("field") == "base" and "公開されていない" in item.message))
