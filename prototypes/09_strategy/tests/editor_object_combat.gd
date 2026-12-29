# 「物を作る」の戦いの欄（材質・音・爆発・遮蔽）と看板の文字の欄。
extends "res://tests/editor_split_overlays.gd"


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_combat")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("town_house_red")
	await settle()
	var mat: OptionButton = maker.find_child("ObjectMakerMaterial", true, false)
	mat.select(2)
	mat.item_selected.emit(2)
	check("材質を選ぶ", maker.draft.material == "stone")
	check("材質に合わせると燃えず固さ 6", maker.combat_section.apply_material() and maker.draft.burnable == false and int(maker.draft.armor) == 6)
	(maker.find_child("ObjectMakerHitSound", true, false) as LineEdit).text_changed.emit("hit_stone")
	(maker.find_child("ObjectMakerBreakSound", true, false) as LineEdit).text_changed.emit("crumble")
	check("当たった音と壊れる音", maker.draft.hit_sound == "hit_stone" and maker.draft.break_sound == "crumble")
	(maker.find_child("ObjectMakerBlastRadius", true, false) as Range).value = 2.5
	(maker.find_child("ObjectMakerBlastDamage", true, false) as Range).value = 300
	check("爆発の広さと力", float(maker.draft.break_blast.radius) == 2.5 and int(maker.draft.break_blast.damage) == 300)
	(maker.find_child("ObjectMakerBlastRadius", true, false) as Range).value = 0
	(maker.find_child("ObjectMakerBlastDamage", true, false) as Range).value = 0
	check("両方 0 で爆発を消す", not maker.draft.has("break_blast"))
	(maker.find_child("ObjectMakerCover", true, false) as Range).value = 40
	check("遮蔽は記録され、戦闘で効くので「記録だけ」とは知らせない（#3118）", int(maker.draft.cover) == 40 and not maker.current_problems().any(func(p): return String(p.text).contains("遮蔽")))
	# 看板
	(maker.find_child("ObjectMakerSignText", true, false) as LineEdit).text_changed.emit("宿屋\\n二階")
	check("看板の文字（\\n で改行）", maker.draft.sign.text == "宿屋\n二階")
	(maker.find_child("ObjectMakerSignSize", true, false) as Range).value = 16
	(maker.find_child("ObjectMakerSignY", true, false) as Range).value = -50
	check("文字の大きさとずれ", int(maker.draft.sign.size) == 16 and maker.draft.sign.offset == [0, -50])
	(maker.find_child("ObjectMakerSignOutline", true, false) as CheckBox).button_pressed = false
	check("ふち取りを外す", maker.draft.sign.outline == false)
	await settle()
	(maker.find_child("ObjectMakerSignText", true, false) as LineEdit).text_changed.emit("")
	check("文字を消すと看板の欄も消える", not maker.draft.has("sign"))
	# 動きの欄
	(maker.find_child("ObjectMakerFootprintChange", true, false) as Range).value = 4
	check("占めるマスが変わるコマ", int(maker.draft.footprint_change_index) == 4)
	(maker.find_child("ObjectMakerBreakEventAdd", true, false) as Button).pressed.emit()
	await settle()
	var ev: Control = maker.find_child("BreakEvent_0", true, false)
	check("コマの音・エフェクトを足す", ev != null and maker.draft.break_events[0].effect == "smoke")
	(ev.find_child("Frame", true, false) as SpinBox).value = 3
	(ev.find_child("Sound", true, false) as LineEdit).text_changed.emit("crack")
	check("コマと音", int(maker.draft.break_events[0].frame) == 3 and maker.draft.break_events[0].sound == "crack")
	check("壊れる動きが無いと注意", maker.current_problems().any(func(p): return String(p.text).contains("コマの音")))
	(ev.find_child("Remove", true, false) as Button).pressed.emit()
	await settle()
	check("消すと欄も消える", not maker.draft.has("break_events"))
	var mode: OptionButton = maker.find_child("ObjectMakerAnimMode", true, false)
	mode.select(3)
	mode.item_selected.emit(3)
	(maker.find_child("ObjectMakerAnimSpeed", true, false) as Range).value = 2.0
	check("ふだんの動きの再生と速さ", maker.draft.anim_mode == "pingpong" and float(maker.draft.anim_speed) == 2.0)
	(maker.find_child("ObjectMakerFootprintChange", true, false) as Range).value = 0
	check("保存できる", maker.save_current())
	# 瓦礫の体力（壊れた後の欄、broken.rubble_hp。#3117 の続き）
	await settle()
	var rubble_hp: Range = maker.find_child("ObjectMakerRubbleHp", true, false)
	check("壊れた後の欄に瓦礫の体力がある（はじめは 0）", rubble_hp != null and rubble_hp.value == 0)
	rubble_hp.value = 120
	check("瓦礫の体力を broken に入れる", int(maker.draft.broken.rubble_hp) == 120 and maker.draft.broken.has("height"))
	check("壊れた後に弾を止めないと、瓦礫の体力は効かないと知らせる",
		maker.current_problems().any(func(p): return String(p.text).contains("瓦礫の体力は効きません")))
	maker._set_broken("blocks_shots", true)
	check("壊れた後も弾を止めれば知らせない", not maker.current_problems().any(func(p): return String(p.text).contains("瓦礫の体力")))
	check("瓦礫の体力を保存できる", maker.save_current())
	maker.draft.broken.erase("rubble_hp")   # 保存した定義から読み直すことを確かめる（下書きを崩してから選び直す）
	maker.select_object("town_house_red")
	await settle()
	var loaded: Range = maker.find_child("ObjectMakerRubbleHp", true, false)
	check("読み直しても瓦礫の体力が出る", loaded != null and loaded.value == 120 and int(maker.draft.broken.rubble_hp) == 120)
	loaded.value = 0
	check("0 で瓦礫の体力の欄を消す（壊れた後のほかの欄は残る）", not maker.draft.broken.has("rubble_hp") and maker.draft.broken.has("height"))
	check("壊れた後も弾を止めるのに瓦礫の体力が無ければ案内（info）", maker.current_problems().any(func(p):
		return String(p.level) == "info" and String(p.text).contains("ずっと止め続けます")))
	# 削り切った瓦礫の絵（壊れた後の欄、broken.cleared_image・cleared_foot。#3117 の続き）
	await settle()
	var pick: Button = maker.find_child("ObjectMakerRubbleClearedImage", true, false)
	var shown: Label = maker.find_child("ObjectMakerRubbleClearedPath", true, false)
	check("壊れた後の欄に削り切った瓦礫の絵がある（はじめは無し・外すボタンも無い）", pick != null and shown != null and shown.text == "（なし）"
		and maker.find_child("ObjectMakerRubbleClearedClear", true, false) == null)
	check("削り切った瓦礫の絵を取り込む", maker.combat_section.import_cleared_image("res://library/共通/objects/street_lamp.png"))
	await settle()
	var file := lib.path_join(maker.world).path_join("objects/town_house_red_cleared.png")
	check("絵を世界のフォルダに写し、broken に入れる（足元は絵の下の真ん中）", FileAccess.file_exists(file)
		and String(maker.draft.broken.cleared_image) == "objects/town_house_red_cleared.png" and _point(maker.draft.broken.cleared_foot) == Vector2(10, 46)
		and maker.draft.broken.has("height"))
	var foot_x: Range = maker.find_child("ObjectMakerRubbleClearedFootX", true, false)
	check("取り込むと足元の欄と外すボタンが出る", foot_x != null and maker.find_child("ObjectMakerRubbleClearedClear", true, false) != null)
	foot_x.value = 7
	check("足元（横）を直す", _point(maker.draft.broken.cleared_foot) == Vector2(7, 46))
	check("削り切った瓦礫の絵を保存できる", maker.save_current())
	maker.draft.broken.erase("cleared_image")   # 保存した定義から読み直すことを確かめる
	maker.select_object("town_house_red")
	await settle()
	var again: Label = maker.find_child("ObjectMakerRubbleClearedPath", true, false)
	check("読み直しても削り切った瓦礫の絵が出る", again != null and again.text == "objects/town_house_red_cleared.png"
		and _point(maker.draft.broken.cleared_foot) == Vector2(7, 46))
	check("新しい知らせは出ない（検査は増やさない）", not maker.current_problems().any(func(p): return String(p.text).contains("削り切")))
	maker.combat_section.clear_cleared_image()
	await settle()
	check("絵を外すと欄から消える（壊れた後のほかの欄は残る）", not maker.draft.broken.has("cleared_image") and not maker.draft.broken.has("cleared_foot")
		and maker.draft.broken.has("height") and (maker.find_child("ObjectMakerRubbleClearedPath", true, false) as Label).text == "（なし）")
	await finish("物の戦いの欄と看板")


# 足元の [横, 縦]（保存して読み直すと小数になる）を点にする
static func _point(v: Variant) -> Vector2:
	return Vector2(float(v[0]), float(v[1])) if v is Array and (v as Array).size() >= 2 else Vector2(-1, -1)
