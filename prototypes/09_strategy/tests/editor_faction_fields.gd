# 勢力の画面（#614）：行動順の値・初期のお金・最初の勢力・中立を画面で直す、削除の確認。
extends SceneTree

const Faction := preload("res://scripts/strategy/scenario_faction_editor.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")

var passed := 0
var failed := 0


func check(label: String, ok: bool) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var doc := Author.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	var editor := Faction.new()
	editor.document = doc
	var edits := [0]
	editor.edited.connect(func(): edits[0] += 1)
	root.add_child(editor)
	editor.popup_centered()
	await process_frame
	var initiative := editor.find_child("StrategyFactionInitiative", true, false) as SpinBox
	var money := editor.find_child("StrategyFactionMoney", true, false) as SpinBox
	var neutral := editor.find_child("StrategyFactionNeutral", true, false) as CheckBox
	var list := editor.find_child("StrategyFactionList", true, false) as OptionButton
	check("行動順の値・初期のお金・中立の欄があり、最初の勢力の欄は出さない（動作を決めてから）", initiative != null and money != null
		and neutral != null and editor.find_child("StrategyFactionPlayer", true, false) == null)
	check("最初の勢力の値を表示する", initiative.value == 70 and money.value == 600 and not neutral.button_pressed)
	check("一覧に勢力の色の印が付く", list.get_item_icon(0) != null)
	_check_initial_commander(doc, editor, list, edits)
	initiative.value = 85
	money.value = 1237
	check("行動順の値と初期のお金を直せ、お金は1単位で丸めない", doc.data.factions[0].initiative == 85 and doc.data.factions[0].money == 1237)
	list.select(1)
	list.item_selected.emit(1)
	check("ほかの勢力に切り替えると、その勢力の値を出す", initiative.value == 61)
	doc.data.factions[2].money = 333
	list.select(2)
	list.item_selected.emit(2)
	check("端数のある既存のお金をそのまま出す", money.value == 333)
	doc.data.factions[2].initiative = 1250
	doc.data.factions[2].money = 10000001
	list.select(1)
	list.item_selected.emit(1)
	list.select(2)
	list.item_selected.emit(2)
	check("欄の上限を超える既存の値も隠さずに出す", initiative.value == 1250 and money.value == 10000001)
	money.value = 10000005
	check("上限を超える値も直せる", doc.data.factions[2].money == 10000005)
	list.select(1)
	list.item_selected.emit(1)
	neutral.button_pressed = true
	check("中立を付けられる", doc.data.factions[1].get("neutral", false))
	neutral.button_pressed = false
	check("中立を外すと項目ごと消す（保存の形を増やさない）", not doc.data.factions[1].has("neutral"))
	var remove: Button = null
	for button: Button in editor.find_children("*", "Button", true, false):
		if button.text == "削除…":
			remove = button
	check("「外す」ではなく「削除…」のボタン", remove != null and not remove.tooltip_text.is_empty())
	remove.pressed.emit()
	await process_frame
	var confirm: ConfirmationDialog = null
	for child in editor.get_children():
		if child is ConfirmationDialog:
			confirm = child
	check("削除の確認に、使っている所の件数を出す", confirm != null and confirm.dialog_text.contains("拠点 ")
		and confirm.dialog_text.contains("使っている所"))
	if confirm != null:
		confirm.hide()
		confirm.canceled.emit()
	check("変更は作品の未保存として知らせる", edits[0] > 0)
	var capture := OS.get_environment("VAHREN_FACTION_FIELDS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		list.select(0)
		list.item_selected.emit(0)
		await process_frame
		await RenderingServer.frame_post_draw
		check("最初の指揮役を選んだ画面を保存する", editor.get_texture().get_image().save_png(capture) == OK)
	editor.queue_free()
	await process_frame
	print("勢力の画面の項目　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 指揮役は選んだ勢力の所属者だけ。欠損した旧指定は開いただけで上書きしない。
func _check_initial_commander(doc: RefCounted, editor: Window, list: OptionButton, edits: Array) -> void:
	var choose := editor.find_child("StrategyFactionInitialCommander", true, false) as OptionButton
	check("勢力に開始時の指揮役の欄がある", choose != null)
	if choose == null:
		return
	var choices := _option_ids(choose)
	check("青の既存作品に指揮役の指定を勝手に足さず、所属の二人だけを候補にする",
		choices == ["", "pilot", "escort"] and not doc.data.factions[0].has("leader_person"))
	choose.select(choices.find("escort"))
	choose.item_selected.emit(choices.find("escort"))
	check("人材のIDを青の指揮役として設定する", doc.data.factions[0].get("leader_person") == "escort")
	var path := "user://faction-commander-%d.json" % Time.get_ticks_usec()
	var reopened := Author.new()
	var saved: bool = doc.save(path) == OK and reopened.open(path) == OK
	check("指定した指揮役を作業文書から読み戻す", saved and reopened.data.factions[0].get("leader_person") == "escort")
	if saved:
		var core = Strategy.make_core(reopened.data)
		core.new_game(766)
		check("通常ゲームの戦略画面が使う指揮役名にマレが出る", core.faction_leader_name("blue") == "マレ")
	DirAccess.remove_absolute(path)
	doc.data.factions[1]["leader_person"] = "pilot"
	var before := int(edits[0])
	list.select(1)
	list.item_selected.emit(1)
	check("赤に所属しない旧指定は要確認で表示し、文書を変えない",
		choose.text.contains("要確認") and choose.get_selected_metadata() == "pilot"
		and choose.is_item_disabled(choose.selected) and int(edits[0]) == before
		and doc.data.factions[1].get("leader_person") == "pilot")
	check("赤の候補は赤の所属者だけ", _option_ids(choose) == ["", "marshal", "scout", "pilot"])
	choose.select(0)
	choose.item_selected.emit(0)
	check("指定なしに戻すと赤だけの指揮役を外す", not doc.data.factions[1].has("leader_person")
		and doc.data.factions[0].get("leader_person") == "escort")
	list.select(0)
	list.item_selected.emit(0)


func _option_ids(choices: OptionButton) -> Array:
	var ids := []
	for i in choices.item_count:
		ids.append(choices.get_item_metadata(i))
	return ids
