# ボーン・動きの画面で歩き始め・止まるときの切り替え時間を編集し、
# 待機と歩きで別々の値が保存され、取り消しや再読込でも戻ることを確認する。
extends "res://tests/check_motion_maker.gd"


# 実際の制作画面から編集欄を開き、作品の保存まで通す。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	editor.set_mode("motion_maker")
	var maker: Maker = editor.motion_maker
	maker._new_draft()
	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	var clip_choice := maker.find_child("MotionClipChoice", true, false) as OptionButton
	var original := maker.draft.duplicate(true)
	var idle := _blend_field(maker)
	_verify("旧設定の待機は0秒を表示し、表示しただけでは文書を変えない",
		idle != null and idle.value == 0.0 and not maker.current_clip().has("blend_seconds"))
	if idle != null:
		idle.value = 0.45
		maker.undo()
		_verify("取り消しで値のなかった元の文書と0秒表示に戻る",
			maker.draft == original and _shows_seconds(maker, 0.0))
		maker.redo()
		_verify("やり直しで待機へ移る秒数と表示が戻る",
			is_equal_approx(maker.current_clip().get("blend_seconds", -1), 0.45) and _shows_seconds(maker, 0.45))
		clip_choice.select(1)
		clip_choice.item_selected.emit(1)
		var walk := _blend_field(maker)
		_verify("歩きには独立した0秒の設定欄がある", walk != null and walk.value == 0.0)
		if walk != null:
			walk.value = 0.2
			_verify("待機と歩きを編集しても槍突きの設定を保つ", maker.draft.clips.spear == original.clips.spear)
			var path := "user://motion-battle-blend-%d.json" % Time.get_ticks_usec()
			maker._save_to(path)
			maker._new_draft()
			maker._load_draft(path)
			_verify("通常の保存と再読込で、待機と歩きの個別設定を保つ",
				is_equal_approx(maker.draft.clips.idle.get("blend_seconds", -1), 0.45)
				and is_equal_approx(maker.draft.clips.walk.get("blend_seconds", -1), 0.2)
				and _shows_seconds(maker, 0.2))
			DirAccess.remove_absolute(path)
	clip_choice.select(2)
	clip_choice.item_selected.emit(2)
	_verify("槍突きには歩行の切り替え設定を表示しない",
		maker.clip_id == "spear" and _blend_field(maker) == null and not maker.current_clip().has("blend_seconds"))
	editor.queue_free()
	await _settle()
	print("待機・歩きの切り替え設定　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


# 現在の動きの設定欄から実際の秒数入力を探す。
func _blend_field(maker: Maker) -> SpinBox:
	return maker.find_child("MotionBattleBlendSeconds", true, false) as SpinBox


# 履歴や再読込で作り直された編集欄も、指定した秒数を表示しているか確かめる。
func _shows_seconds(maker: Maker, seconds: float) -> bool:
	var field := _blend_field(maker)
	return field != null and is_equal_approx(field.value, seconds)
