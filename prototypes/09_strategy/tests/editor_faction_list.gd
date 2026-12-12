# 勢力の画面（#614）：左の一覧（色の印）から選び、行動順の値・初期のお金・中立を直し、
# 複製と削除（確認つき）をして保存し、開き直しても残り、ほかは変わらないことを確かめる。
extends SceneTree

const Faction := preload("res://scripts/strategy/scenario_faction_editor.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := "user://faction-list-check-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	# 元の勢力に、複製で写すもの（説明）と写さないもの（指揮役・関係）を付けておく。
	var source := Author.new()
	source.data = Loader.load_json("res://data/strategy/city_workshop.json")
	source.data.factions[0]["description"] = "渡し場を守る評議会。"
	source.data.factions[0]["leader_person"] = "pilot"
	source.data["faction_relations"] = [["blue", "red", "truce"]]
	var path := folder.path_join("work.json")
	var doc := Author.new()
	if not _check(source.save(path) == OK and doc.open(path) == OK, "元の作品を保存して開く " + source.problem + doc.problem):
		_finish(folder)
		return
	var before: Dictionary = doc.data.duplicate(true)

	var editor := Faction.new()
	editor.document = doc
	root.add_child(editor)
	editor.popup_centered()
	await process_frame
	await process_frame
	var list := editor.find_child("StrategyFactionList", true, false) as ItemList
	var name_field := editor.find_child("StrategyFactionName", true, false) as LineEdit
	var initiative := editor.find_child("StrategyFactionInitiative", true, false) as SpinBox
	var money := editor.find_child("StrategyFactionMoney", true, false) as SpinBox
	var neutral := editor.find_child("StrategyFactionNeutral", true, false) as CheckBox
	var playable := editor.find_child("StrategyFactionPlayable", true, false) as Label
	var duplicate := editor.find_child("StrategyFactionDuplicate", true, false) as Button
	var remove := editor.find_child("StrategyFactionRemove", true, false) as Button
	if not _check(list != null and name_field != null and initiative != null and money != null and neutral != null
			and playable != null and duplicate != null and remove != null, "左の勢力の一覧と、複製・削除…・遊べる勢力の表示がある"):
		editor.free()
		_finish(folder)
		return
	_check(remove.text == "削除…" and duplicate.text == "複製", "一覧の下に「複製」と「削除…」がある")
	var list_rect := list.get_global_rect()
	_check(list.is_visible_in_tree() and list_rect.end.x <= name_field.get_global_rect().position.x
		and duplicate.get_global_rect().position.y >= list_rect.end.y and remove.get_global_rect().position.y >= list_rect.end.y,
		"一覧が左、設定が右に並び、複製と削除…は一覧の下にある")
	_check(editor.size.x >= 1100 and editor.size.x <= 1920 and editor.size.y <= 720, "窓が広く、画面に収まる")
	var all_shown: bool = list.item_count == doc.data.factions.size()
	for i in list.item_count:
		var faction: Dictionary = doc.data.factions[i]
		var icon := list.get_item_icon(i)
		all_shown = all_shown and list.get_item_text(i) == faction.name and icon != null \
			and icon.get_image().get_pixel(7, 7).is_equal_approx(Color(String(faction.color)))
	_check(all_shown, "すべての勢力が、地図の色の印つきで一覧に出る")

	# 一覧をクリックして選ぶ。
	_check(await _click_row(editor, list, 1) and name_field.text == "街道の守備隊" and initiative.value == 61,
		"一覧をクリックすると、その勢力の設定を出す")
	_check(playable.text.contains("はい"), "拠点を持つ勢力は、遊ぶ人が選べると出す")
	initiative.value = 77
	money.value = 1234
	neutral.button_pressed = true
	_check(doc.data.factions[1].initiative == 77 and doc.data.factions[1].money == 1234 and doc.data.factions[1].neutral,
		"行動順の値・初期のお金・中立を直せる")
	_check(playable.text.contains("いいえ") and playable.text.contains("中立"), "中立にすると、選べない理由を出す")
	_check(await _click_row(editor, list, 2) and playable.text.contains("中立"), "もとから中立の勢力も、選べない理由を出す")

	# 最初の勢力を複製する。
	_check(await _click_row(editor, list, 0) and name_field.text == "渡し場の評議会", "複製する勢力を選ぶ")
	duplicate.pressed.emit()
	await process_frame
	var copy: Dictionary = doc.data.factions.back()
	_check(doc.data.factions.size() == 4 and list.item_count == 4 and list.is_selected(3)
		and list.get_item_text(3) == "渡し場の評議会（複製）" and name_field.text == "渡し場の評議会（複製）",
		"複製した勢力が一覧の最後に足され、選ばれる")
	_check(copy.id == "blue_copy" and copy.color == before.factions[0].color and copy.initiative == before.factions[0].initiative
		and copy.money == before.factions[0].money and copy.description == "渡し場を守る評議会。", "色・行動順の値・お金・説明を写す")
	_check(copy.capital == "" and not copy.has("leader_person") and not copy.has("player"),
		"本拠地・指揮役・開始時の遊ぶ勢力の印は写さない")
	_check(not doc.data.bases.any(func(base: Dictionary) -> bool: return base.owner == copy.id)
		and not doc.data.persons.any(func(person: Dictionary) -> bool: return person.get("faction") == copy.id)
		and not doc.data.intro_events.has(copy.id) and doc.data.faction_relations == before.faction_relations,
		"拠点・人材・開始イベント・関係は元の勢力のまま")
	_check(playable.text.contains("拠点がまだありません"), "拠点のない複製には、拠点を持たせる案内を出す")
	_check(await _click_row(editor, list, 0), "もう一度、元の勢力を選ぶ")
	duplicate.pressed.emit()
	await process_frame
	_check(doc.data.factions.size() == 5 and doc.data.factions[4].id == "blue_copy_2", "二つ目の複製は重ならないIDになる")

	# 二つ目の複製を、確認の窓から削除する。
	remove.pressed.emit()
	await process_frame
	var confirm: ConfirmationDialog = null
	for child in editor.get_children():
		if child is ConfirmationDialog:
			confirm = child
	if _check(confirm != null and confirm.visible and confirm.dialog_text.contains("渡し場の評議会（複製）")
			and not confirm.dialog_text.contains("使っている所"), "削除の前に確認の窓を出す"):
		_check(doc.data.factions.size() == 5, "確認するまでは消さない")
		confirm.get_ok_button().pressed.emit()
		await process_frame
	_check(doc.data.factions.size() == 4 and list.item_count == 4 and doc.data.factions[3].id == "blue_copy",
		"確認すると複製だけが消える")
	var capture := OS.get_environment("VAHREN_FACTION_LIST_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(editor.get_texture().get_image().save_png(capture) == OK, "画面を保存する")
	editor.get_ok_button().pressed.emit()
	await process_frame

	# 保存して開き直す。同じ変更を手で当てた作品と比べ、ほかが変わっていないことも確かめる。
	var expected := Author.new()
	expected.data = before.duplicate(true)
	expected.data.factions[1].initiative = 77
	expected.data.factions[1].money = 1234
	expected.data.factions[1].neutral = true
	var kept: Dictionary = before.factions[0].duplicate(true)
	kept.erase("leader_person")
	kept.erase("player")
	kept["id"] = "blue_copy"
	kept["name"] = "渡し場の評議会（複製）"
	kept["capital"] = ""
	expected.data.factions.append(kept)
	var expected_path := folder.path_join("expected.json")
	var reopened := Author.new()
	var compare := Author.new()
	if _check(doc.save(path) == OK and reopened.open(path) == OK, "勢力の変更を保存して開き直す " + doc.problem + reopened.problem) \
			and _check(expected.save(expected_path) == OK and compare.open(expected_path) == OK, "比べる作品を作る " + expected.problem):
		var faction: Dictionary = reopened.data.factions[1]
		_check(int(faction.initiative) == 77 and int(faction.money) == 1234 and faction.neutral,
			"開き直しても行動順の値・初期のお金・中立が残る")
		_check(reopened.data.factions.size() == 4 and reopened.data.factions[3].id == "blue_copy"
			and reopened.data.factions[3].name == "渡し場の評議会（複製）", "開き直しても複製が残り、削除した複製は戻らない")
		_check(reopened.data == compare.data, "直したところ以外は変わらない")
		_check(not reopened.data.factions.any(func(entry: Dictionary) -> bool: return entry.has("playable")),
			"遊べるかは読むだけで、保存の形を増やさない")
	_finish(folder)


# 窓の中の一覧の行を、マウスでクリックする。
func _click_row(window: Window, list: ItemList, row: int) -> bool:
	if row >= list.item_count:
		return false
	var point := list.get_global_transform_with_canvas() * list.get_item_rect(row).get_center()
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		click.global_position = point
		window.push_input(click, true)
	await process_frame
	return list.is_selected(row)


func _clean(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder):
		_clean(folder.path_join(name))
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish(folder: String) -> void:
	_clean(folder)
	print("勢力の一覧・複製・削除　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
