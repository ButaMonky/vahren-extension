# #1181：最近開いたファイルで、同じファイル名の別フォルダーを一覧の文字だけで見分けられる。
extends SceneTree

const Workbench := preload("res://scripts/editor/height_workbench.gd")
var ok := 0
var ng := 0

func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", label)

func _initialize() -> void:
	var labels := Workbench.recent_labels(["/home/a/北の谷/valley.work.json", "/home/a/南の谷/valley.work.json", "/home/a/maps/castle.json"])
	check("同名は親のフォルダー名を足す：%s" % str(labels), labels[0].contains("北の谷") and labels[1].contains("南の谷") and labels[0].begins_with("valley.work.json"))
	check("ひとつだけの名前はそのまま", labels[2] == "castle.json")
	labels = Workbench.recent_labels(["/x/作品A/maps/valley.json", "/x/作品B/maps/valley.json"])
	check("フォルダー名まで同じなら、さらに上まで出す：%s" % str(labels), labels[0].contains("作品A/maps") and labels[1].contains("作品B/maps") and labels[0] != labels[1])
	labels = Workbench.recent_labels(["C:\\Users\\me\\Documents\\迫真戦記\\北\\valley.json", "C:\\Users\\me\\Documents\\迫真戦記\\南\\valley.json"])
	check("Windows の区切りでも見分ける：%s" % str(labels), labels[0].contains("北") and labels[1].contains("南"))
	await process_frame
	root.size = Vector2i(1920, 1080)
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 4: await process_frame
	var keep: Array = ed.files.paths.duplicate()
	ed.files.paths.assign(["/tmp/北の谷/valley.work.json", "/tmp/南の谷/valley.work.json"])
	var popup := PopupMenu.new()
	root.add_child(popup)
	ed._height_ui._refresh_recent(popup)
	check("実際のメニューの文字で見分けられる", popup.get_item_text(0).contains("北の谷") and popup.get_item_text(1).contains("南の谷"))
	check("項目の番号は一覧の順のまま（キーで選んでも正しいファイル）", popup.get_item_id(1) == 1 and popup.get_item_tooltip(1).contains("南の谷"))
	ed.files.paths.assign(keep)
	popup.queue_free()
	ed.queue_free()
	for i in 3: await process_frame
	print("最近開いたファイルの同名の見分けの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
