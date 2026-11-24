# 「効果」パネル（TASK-012）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_effects_panel.gd
# 全部通れば最後に「効果パネルの試験：成功 N、失敗 0」と出て、終了コード 0。
extends SceneTree

const EffectData := preload("res://scripts/effect_data.gd")
const EffectsPanel := preload("res://scripts/editor/panel_effects.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	var p = EffectsPanel.new()
	p.editor = ed
	check("タブの名前", p.title, "効果")

	# ---- 項目を変える ----
	p.select("poison")
	check("上限を変える", [p.set_field("max_stacks", 5), ed.data.effects.poison.max_stacks], ["", 5])
	check("上限は整数", typeof(ed.data.effects.poison.max_stacks), TYPE_INT)
	check("記録の名前", ed.history.undo_label(), "効果のmax_stacks")
	ed.undo()
	check("元に戻す", int(ed.data.effects.poison.max_stacks), 10)
	ed.redo()
	check("やり直す", ed.data.effects.poison.max_stacks, 5)
	check("上限 0 はだめ", p.set_field("max_stacks", 0) != "", true)
	check("だめなときは変わらない", ed.data.effects.poison.max_stacks, 5)
	check("間隔 0 はだめ", p.set_field("period_sec", 0.0) != "", true)
	check("重なり方を変える", [p.set_field("stack", "max"), ed.data.effects.poison.stack], ["", "max"])
	check("重なり方の名前がだめ", p.set_field("stack", "many") != "", true)
	check("体力の増減", [p.set_field("hp_per_period", -3.5), ed.data.effects.poison.hp_per_period], ["", -3.5])
	check("飛行を除外しない", [p.set_field("fly_immune", false), ed.data.effects.poison.fly_immune], ["", false])
	check("耐性の名前（空白を取る）", [p.set_field("resist", " toxin "), ed.data.effects.poison.resist], ["", "toxin"])
	check("色", [p.set_field("color", Color(0, 1, 0)), ed.data.effects.poison.color], ["", "#00ff00"])
	check("名前が空はだめ", p.set_field("name", " ") != "", true)
	check("無い項目はだめ", p.set_field("power", 1) != "", true)
	check("保存していない印", p.unsaved, true)

	# ---- 足す・消す ----
	check("名前の形がだめ", p.add_effect("Stun!") != "", true)
	check("同じ名前はだめ", p.add_effect("poison") != "", true)
	check("足す", p.add_effect("stun"), "")
	check("足した効果は何もしない初期値", [ed.data.effects.stun.stack, ed.data.effects.stun.max_stacks, ed.data.effects.stun.speed_mul, p.selected], ["refresh", 1, 1.0, "stun"])
	check("使われている効果は消せない（地形 poison）", p.remove_effect("poison") != "", true)
	check("使っている所", p.used_by("poison").has("地形 poison"), true)
	ed.map.zones.append({"name": "痺れの霧", "effect": "stun", "shape": "rect", "rect": Rect2i(0, 0, 2, 2)})
	check("効果範囲が使っていると消せない", p.remove_effect("stun") != "", true)
	ed.map.zones.pop_back()
	ed.data.units.knight["on_tags"] = {"沼": ["stun"]}
	check("兵種の on_tags が使っていると消せない", p.remove_effect("stun") != "", true)
	check("使っている所に兵種が出る", p.used_by("stun"), ["兵種 knight（沼 の地形で）"])
	ed.data.units.knight["on_tags"] = {"沼": [{"id": "stun", "stacks": 2}]}
	check("on_tags が辞書の形でも見つける", p.used_by("stun").size(), 1)
	ed.data.units.knight.erase("on_tags")
	check("消す", [p.remove_effect("stun"), ed.data.effects.has("stun")], ["", false])
	ed.undo()
	check("消したのを元に戻す", ed.data.effects.has("stun"), true)
	check("無い効果は消せない", p.remove_effect("nothing") != "", true)

	# ---- 保存 ----
	var fd: Dictionary = p.to_file_dict()
	check("保存の形は v2", [fd["format"], fd["version"]], ["vahren-effects", 2])
	var keys: Array = fd["effects"].keys()
	var sorted_keys := keys.duplicate()
	sorted_keys.sort()
	check("名前の文字の順", keys, sorted_keys)
	var path := "user://effects_panel_%d.json" % Time.get_ticks_usec()
	check("保存できる", p.save_to(path), true)
	var back := EffectData.effects_v2(JSON.parse_string(FileAccess.get_file_as_string(path)))
	check("読み直すと数が同じ", back.size(), ed.data.effects.size())
	check("読み直すと変えた所が残る", [back.poison.stack, int(back.poison.max_stacks), back.poison.hp_per_period, back.poison.resist, back.poison.fly_immune], ["max", 5, -3.5, "toxin", false])
	DirAccess.remove_absolute(path)

	# ---- 画面 ----
	ed.open_data_window()
	await process_frame
	var tabs: TabContainer = ed.data_window.find_child("Tabs", true, false)
	var names: Array[String] = []
	for k in tabs.get_tab_count():
		names.append(tabs.get_tab_title(k))
	check("データの窓に「地形の種類」と「効果」", [names.has("地形の種類"), names.has("効果")], [true, true])
	var box := VBoxContainer.new()
	ed._ui.add_child(box)
	var p2 = EffectsPanel.new()
	p2.editor = ed
	p2.build(box)
	p2.select("burn")
	await process_frame
	check("画面を作っても落ちない", is_instance_valid(box), true)

	print("効果パネルの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
