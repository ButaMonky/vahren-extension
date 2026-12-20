# 効果を作る画面の使いやすさ（#496）：名前から作る・色の表示・ダメージと回復・消す前の確認。
extends SceneTree

const EffectWindow := preload("res://scripts/strategy/scenario_effect_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.gui_embed_subwindows = true
	var scenario := {"battle_skills": {"blast": {"name": "灰の爆発", "on_hit_effect": "used"}},
		"effect_defs": {"used": {"name": "使用中", "duration_sec": 2.0}}}
	var window := EffectWindow.new()
	window.scenario = scenario
	var edits := [0]
	window.edited.connect(func(): edits[0] += 1)
	root.add_child(window)
	window.popup_centered()
	await process_frame
	var new_name := _field(window, "ScenarioEffectNewName") as LineEdit
	var id := _field(window, "ScenarioEffectId") as LineEdit
	var add := _field(window, "ScenarioEffectAdd") as Button
	var status := _field(window, "ScenarioEffectStatus") as Label
	_check(new_name != null and id != null and add != null, "名前の欄・IDの欄・足すボタンがある")

	add.pressed.emit()
	_check(status.text.contains("名前を入力") and scenario.effect_defs.size() == 1, "名前もIDも空なら作らずに知らせる")

	new_name.text = "灰霧"
	new_name.text_changed.emit(new_name.text)
	_check(id.placeholder_text.contains("effect_1"), "日本語の名前ならIDの見本に effect_1 を示す")
	new_name.text_submitted.emit(new_name.text)
	_check(scenario.effect_defs.has("effect_1") and scenario.effect_defs.effect_1.name == "灰霧"
		and new_name.text.is_empty(), "名前だけで効果を作り、IDは自動で effect_1 になる")
	new_name.text = "毒霧"
	add.pressed.emit()
	_check(scenario.effect_defs.has("effect_2"), "次の日本語の名前は空いている effect_2 になる")
	new_name.text = "Ash Cloud"
	add.pressed.emit()
	_check(scenario.effect_defs.has("ash_cloud") and scenario.effect_defs.ash_cloud.name == "Ash Cloud",
		"英字の名前は小文字と下線のIDにする")
	new_name.text = "Ash Cloud"
	add.pressed.emit()
	_check(scenario.effect_defs.has("ash_cloud_2"), "同じIDがあれば番号を付ける")
	new_name.text = "炎"
	id.text = "scorch"
	add.pressed.emit()
	_check(scenario.effect_defs.has("scorch") and scenario.effect_defs.scorch.name == "炎", "IDを書けばそのIDで作る")
	id.text = "Bad ID"
	add.pressed.emit()
	_check(status.text.contains("小文字の英字") and not scenario.effect_defs.has("Bad ID"), "使えないIDは知らせて作らない")
	id.text = ""

	# いま選ばれているのは最後に作った scorch。
	var code := _field(window, "ScenarioEffect_color_code") as Label
	var picker := _field(window, "ScenarioEffect_color") as ColorPickerButton
	_check(code != null and code.text == "#ffffff" and picker != null and not picker.tooltip_text.is_empty()
		and _field(window, "ScenarioEffect_color_pick") != null, "色の見本・色の値・色を選ぶボタンがある")
	picker.color = Color("#ff8800")
	picker.color_changed.emit(picker.color)
	picker.popup_closed.emit()
	_check(code.text == "#ff8800" and scenario.effect_defs.scorch.color == "#ff8800", "選んだ色を値と保存の両方に出す")

	var kind := _field(window, "ScenarioEffect_hp_kind") as OptionButton
	var amount := _field(window, "ScenarioEffect_hp_amount") as SpinBox
	_check(kind != null and amount != null and kind.selected == 0 and not amount.editable
		and _field(window, "ScenarioEffect_hp_per_period") == null, "体力は「変化なし」から始まり、量は入れられない")
	kind.select(1)
	kind.item_selected.emit(1)
	amount.value = 6.0
	_check(is_equal_approx(float(scenario.effect_defs.scorch.hp_per_period), -6.0) and amount.editable,
		"ダメージ6は今までどおり -6 で保存する")
	kind.select(2)
	kind.item_selected.emit(2)
	_check(is_equal_approx(float(scenario.effect_defs.scorch.hp_per_period), 6.0), "回復に変えると +6 で保存する")
	kind.select(0)
	kind.item_selected.emit(0)
	_check(is_zero_approx(float(scenario.effect_defs.scorch.hp_per_period)) and not amount.editable, "変化なしは 0")

	# 消す前の確認。
	var remove := _field(window, "ScenarioEffectRemove") as Button
	var confirm := _field(window, "ScenarioEffectRemoveConfirm") as ConfirmationDialog
	remove.pressed.emit()
	_check(confirm != null and confirm.visible and confirm.dialog_text.contains("炎")
		and scenario.effect_defs.has("scorch"), "使われていない効果でも、消す前に確認を出す")
	confirm.hide()
	confirm.canceled.emit()
	_check(scenario.effect_defs.has("scorch"), "やめると消さない")
	remove.pressed.emit()
	confirm.hide()
	confirm.confirmed.emit()
	_check(not scenario.effect_defs.has("scorch"), "消すを押すと消える")
	var list := _field(window, "ScenarioEffectList") as ItemList
	for i in list.item_count:
		if list.get_item_metadata(i) == "used":
			list.select(i)
			list.item_selected.emit(i)
	remove.pressed.emit()
	_check(not confirm.visible and status.text.contains("灰の爆発") and scenario.effect_defs.has("used"),
		"技で使っている効果は確認を出さずに、使っている技を知らせる")
	_check(edits[0] > 0, "変更は作品の未保存として知らせる")
	window.queue_free()
	await process_frame
	await _passive_delete_guard()
	print("効果を作る画面の使いやすさ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _field(panel: Node, node_name: String) -> Node:
	return panel.find_child(node_name, true, false)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)

# #496: regular project skill/status references must survive the authored deletion flow.
func _passive_delete_guard() -> void:
	var scenario := {"format": "vahren-strategy", "version": 1, "name": "Status probe",
		"start": {"year": 1, "month": 1}, "bases": [], "roads": [], "persons": [], "factions": [],
		"effect_defs": {
			"aura": {"name": "Aura", "duration_sec": 2.0, "speed_mul": 0.8},
			"aura_unused": {"name": "Unreferenced alias", "duration_sec": 2.0},
			"hit_status": {"name": "Hit status", "duration_sec": 2.0}},
		"battle_skills": {
			"guard": {"name": "Guard skill", "kind": "passive", "statuses": [{"id": "aura", "stacks": 1}]},
			"hit": {"name": "Hit skill", "kind": "area_burst", "on_hit_effect": "hit_status",
				"reach": 4.0, "radius": 1.0, "windup": 0.2, "power": 1.0}}}
	var window := EffectWindow.new()
	window.scenario = scenario
	var edits := [0]
	window.edited.connect(func(): edits[0] += 1)
	root.add_child(window)
	window.popup_centered_clamped(Vector2i(820, 620), 0.85)
	await _effect_settle()
	var list := _field(window, "ScenarioEffectList") as ItemList
	var remove := _field(window, "ScenarioEffectRemove") as Button
	var confirm := _field(window, "ScenarioEffectRemoveConfirm") as ConfirmationDialog
	var status := _field(window, "ScenarioEffectStatus") as Label
	var valid_before := Document.validate(scenario)
	_check(valid_before.is_empty(), "削除前の作品検査は成功: " + valid_before)
	var initial := scenario.duplicate(true)

	_check(_effect_select(window, list, "hit_status"), "命中時効果を選ぶ")
	await _effect_settle()
	_effect_button(window, remove)
	await _effect_settle()
	_check(not confirm.visible and status.text.contains("Hit skill") and scenario == initial and edits[0] == 0,
		"命中時に使用中の効果は従来どおり拒否する")
	_check(_effect_select(window, list, "stock:poison"), "内蔵効果を選ぶ")
	await _effect_settle()
	_check(remove.disabled and scenario == initial and edits[0] == 0, "内蔵効果の保護は不変")

	_check(_effect_select(window, list, "aura"), "常に効く技が使う効果を選ぶ")
	await _effect_settle()
	_effect_button(window, remove)
	await _effect_settle()
	_check(not confirm.visible and status.text.contains("Guard skill"),
		"常に効く技で使用中なら技名を表示して拒否する")
	# On the pre-fix red, take the offered action to check the actual corruption.
	if confirm.visible:
		_effect_button(confirm, confirm.get_ok_button())
		await _effect_settle()
	_check(scenario == initial and edits[0] == 0 and Document.validate(scenario).is_empty(),
		"使用中の効果と作品の検査結果を変えない")

	_check(_effect_select(window, list, "aura_unused"), "接頭辞だけ同じ未使用効果を選ぶ")
	await _effect_settle()
	_effect_button(window, remove)
	await _effect_settle()
	_check(confirm.visible and scenario.effect_defs.has("aura_unused"), "未使用の効果は確認へ進む")
	_effect_button(confirm, confirm.get_cancel_button())
	await _effect_settle()
	_check(not confirm.visible and scenario.effect_defs.has("aura_unused"), "取り消すと未使用の効果を残す")
	_effect_button(window, remove)
	await _effect_settle()
	_effect_button(confirm, confirm.get_ok_button())
	await _effect_settle()
	var expected := initial.duplicate(true)
	expected.effect_defs.erase("aura_unused")
	_check(not confirm.visible and scenario == expected and edits[0] == 1
		and Document.validate(scenario).is_empty(), "確定した未使用の効果だけを消し、作品は検査を通る")
	window.queue_free()
	await process_frame


func _effect_settle() -> void:
	for frame in 3:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw


func _effect_select(window: Window, list: ItemList, id: String) -> bool:
	for index in list.item_count:
		if list.get_item_metadata(index) != id:
			continue
		if DisplayServer.get_name() == "headless":
			list.select(index)
			list.item_selected.emit(index)
		else:
			_effect_mouse(Vector2(window.position) + list.get_global_rect().position
				+ list.get_item_rect(index).get_center())
		return list.is_selected(index)
	return false


func _effect_button(window: Window, button: Button) -> void:
	if not window.visible or button.disabled:
		return
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
	else:
		_effect_mouse(Vector2(window.position) + button.get_global_rect().get_center())


func _effect_mouse(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)
