# 火の粉を画面で登録して二つの場面に使い、作品とプリセットを別の環境で確認する。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const HOT := "#f36913"
const COOL := "#47b6ee"
const TITLE := "窓辺の火の粉"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_environment("VAHREN_PARTICLE_PRESET_EXCHANGE")
	if folder.is_empty():
		folder = ProjectSettings.globalize_path("user://preset-exchange-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var editor := Workbench.new()
	root.add_child(editor)
	await process_frame
	if OS.get_environment("VAHREN_PARTICLE_PRESET_RECEIVE") == "1":
		await _receive(editor, folder)
	else:
		await _author(editor, folder)
	editor.queue_free()
	await process_frame
	print("粒子プリセットの制作と持ち運び　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _author(editor: Workbench, folder: String) -> void:
	var source := _shot("embers", 0.0, 390.0, true)
	var ending := _shot("evening", 1.0, 880.0, false)
	var original := Cuts.upgrade_layer_order(source).duplicate(true)
	var destination := Cuts.upgrade_layer_order(ending).duplicate(true)
	editor.edit_shot(source)
	var panel := _open_presets(editor)
	if not _check(panel != null, "粒子帯の設定からプリセットを開く"):
		return
	_save_named(panel, TITLE)
	await process_frame
	var list := panel.find_child("ParticlePresetList", true, false) as ItemList
	_check(list.item_count == 1 and list.get_item_text(0) == TITLE and not editor.can_undo_edit(),
		"実際の入力欄から名前を付け、帯の履歴と別に保存")
	var naming := _save_named(panel, TITLE)
	var status := naming.find_child("ParticlePresetNameStatus", true, false) as Label
	_check(naming.visible and status.text.contains("同じ名前") and list.item_count == 1, "同名の保存を画面で拒む")
	naming.hide()
	naming.canceled.emit()
	await process_frame
	var portable := folder.path_join("fire.json")
	_file_menu(panel, true)
	_check(_pick_file(panel, portable) and FileAccess.file_exists(portable), "専用JSONをファイル選択欄から書き出す")
	panel.close_requested.emit()
	await process_frame

	editor.edit_shot(ending)
	panel = _open_presets(editor)
	if not _check(panel != null, "別の場面の粒子帯からも同じ一覧を開く"):
		return
	list = panel.find_child("ParticlePresetList", true, false) as ItemList
	var search := panel.find_child("ParticlePresetSearch", true, false) as LineEdit
	search.text = "濃霧"
	search.text_changed.emit(search.text)
	_check(list.item_count == 0, "名前の検索で一致しない設定を隠す")
	search.text = "火の粉"
	search.text_changed.emit(search.text)
	_check(list.item_count == 1 and list.is_selected(0), "部分名で絞り込んで選ぶ")
	_press(panel, "ParticlePresetApply")
	await process_frame

	var applied: Dictionary = ending.tracks[0]
	_check(applied.id == destination.tracks[0].id and applied.start == 1.0 and applied.end == 4.0
		and applied.properties.x == 880.0 and applied.keys.x == destination.tracks[0].keys.x,
		"適用先の帯ID、開始・終了、位置と位置キーを保持")
	_check(float(applied.emitter.rate) == 28.0 and float(applied.emitter.wind_strength) == 80.0
		and _same(applied.emitter.bursts, [[3, 9]]) and Color(applied.properties.color) == Color(HOT),
		"火の粉の見た目・発生数・風・一斉発生を同じ帯へ複製")
	_check(editor.get_edit_history().position == 1 and editor.undo_edit() and ending == destination,
		"一回の取り消しで適用前の帯と画面に戻る")
	_check(editor.redo_edit() and editor.get_edit_history().position == 1
		and _same(ending.tracks[0], applied), "一回のやり直しで同じ設定へ戻る")
	var rate := editor.find_child("ParticleEmitter_rate", true, false) as SpinBox
	rate.value = 41.0
	editor.channel = "color"
	editor._rebuild()
	var colors := editor.find_children("*", "ColorPickerButton", true, false)
	if not _check(not colors.is_empty(), "複製先の色を編集する入力がある"):
		return
	var color := colors[0] as ColorPickerButton
	color.color = Color(COOL)
	color.color_changed.emit(color.color)
	var saved := Presets.read_file(portable)
	_check(float(ending.tracks[0].emitter.rate) == 41.0
		and Color(ending.tracks[0].properties.color) == Color(COOL)
		and source == original and float(saved.preset.emitter.rate) == 28.0
		and Color(saved.preset.properties.color) == Color(HOT), "別場面の色と数を変えても元の帯と同じ名のプリセットを維持")

	var doc := Document.new()
	if not _check(doc.open("res://data/strategy/city_workshop.json") == OK, "既存の戦略作品を開く"):
		return
	doc.data.events.append({"id": "preset_fixture", "name": "火の粉を使う二場面", "start": "window",
		"nodes": [{"id": "window", "kind": "shot", "shot": source, "next": "evening"},
			{"id": "evening", "kind": "shot", "shot": ending, "next": "end"},
			{"id": "end", "kind": "end", "text": ""}]})
	var exported := folder.path_join("exported")
	var moved := folder.path_join("moved")
	_check(doc.export_portable(exported) == OK
		and DirAccess.rename_absolute(exported, moved) == OK
		and DirAccess.rename_absolute(portable, folder.path_join("received-fire.json")) == OK,
		"二つの場面を作品として書き出し、作品とプリセットをそれぞれ移動")


func _receive(editor: Workbench, folder: String) -> void:
	_check(Presets.library().presets.is_empty(), "別のユーザーデータからは元の一覧を参照しない")
	var path := folder.path_join("moved").path_join(Assets.FILE_NAME)
	var doc := Document.new()
	if not _check(doc.open(path) == OK, "移した作品がプリセットの登録なしで開く"):
		return
	var events: Array = doc.data.events.filter(func(event: Dictionary) -> bool: return event.id == "preset_fixture")
	if not _check(events.size() == 1, "移した作品に両方の場面がある"):
		return
	var scenes: Array = events[0].nodes
	var hot: Dictionary = Cuts.sample(scenes[0].shot, 0.6).particles[0]
	var cool: Dictionary = Cuts.sample(scenes[1].shot, 1.6).particles[0]
	_check(hot.pose.color == Color(HOT) and cool.pose.color == Color(COOL)
		and float(hot.track.emitter.rate) == 28.0 and float(cool.track.emitter.rate) == 41.0,
		"読み直した両場面で色と発生数がそれぞれ違ったまま")
	var battle := BattleCutscene.copy_shot(scenes[1].shot, path)
	_check(Cuts.validate(battle).is_empty()
		and float(battle.tracks[0].emitter.wind_strength) == 80.0, "同じ設定を戦闘の演出へ持ち込める")

	var next := _shot("fresh", 0.0, 200.0, false)
	editor.edit_shot(next)
	var panel := _open_presets(editor)
	if not _check(panel != null, "別環境でも編集欄からプリセットの読み込みを開く"):
		return
	_file_menu(panel, false)
	var list := panel.find_child("ParticlePresetList", true, false) as ItemList
	_check(_pick_file(panel, folder.path_join("received-fire.json"))
		and list.item_count == 1 and list.get_item_text(0) == TITLE,
		"別の環境へ移したJSONを実際のファイル選択欄から取り込む")
	_press(panel, "ParticlePresetApply")
	await process_frame
	_check(Color(next.tracks[0].properties.color) == Color(HOT) and float(next.tracks[0].emitter.rate) == 28.0,
		"別環境で再利用すると登録時の火の粉が戻る")


func _shot(id: String, at: float, x: float, hot: bool) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate()
	if hot:
		emitter.merge({"rate": 28.0, "wind_angle": 90.0, "wind_strength": 80.0, "drag": 0.7,
			"continuous": true, "bursts": [[3, 9]], "burst_period": 30}, true)
	return {"duration": at + 3.0, "tracks": [{"id": id, "kind": Cuts.PARTICLE,
		"start": at, "end": at + 3.0, "emitter": emitter,
		"properties": {"x": x, "y": 690.0, "color": HOT if hot else "#a1b8c8"},
		"keys": {"x": [[0.0, x], [2.0, x + 20.0]]}}]}


func _open_presets(editor: Workbench) -> Window:
	if editor.find_child("ParticlePresets", true, false) == null:
		for child in editor._fields.get_children():
			if child is Button and child.text.contains("素材と時間"):
				child.pressed.emit()
				break
	if not _press(editor, "ParticlePresets"):
		return null
	return editor.find_child("ParticlePresetWindow", true, false) as Window


# 保存元を指定し、作者が名前を確定するまでを通す。
func _save_named(panel: Window, title: String, example := false) -> ConfirmationDialog:
	if not _press(panel, "ParticlePresetSave"):
		return null
	var dialog := panel.find_child("ParticlePresetNameDialog", true, false) as ConfirmationDialog
	if dialog == null:
		return null
	if example:
		var source := dialog.find_child("ParticlePresetSaveSource", true, false) as OptionButton
		source.select(1)
		source.item_selected.emit(1)
	var field := dialog.find_child("ParticlePresetName", true, false) as LineEdit
	if not title.is_empty():
		field.text = title
	dialog.confirmed.emit()
	return dialog


# ファイルを受け渡す操作は、一覧のメニュー項目から開く。
func _file_menu(panel: Window, exporting: bool) -> void:
	var menu := panel.find_child("ParticlePresetFiles", true, false) as MenuButton
	menu.get_popup().id_pressed.emit(1 if exporting else 0)


func _pick_file(panel: Window, path: String) -> bool:
	var dialog := panel.find_child("ParticlePresetFile", true, false) as FileDialog
	if dialog == null:
		return false
	dialog.hide()
	dialog.file_selected.emit(path)
	return true


func _press(node: Node, button_name: String) -> bool:
	var button := node.find_child(button_name, true, false) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _same(a: Variant, b: Variant) -> bool:
	return JSON.parse_string(JSON.stringify(a)) == JSON.parse_string(JSON.stringify(b))


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: ", label)
	return ok
