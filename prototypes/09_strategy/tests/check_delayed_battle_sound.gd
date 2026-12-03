# 戦場を閉じてから雷鳴の予定時刻に達しても、古い音を再生しないことを調べる。
extends SceneTree

const Effects := preload("res://scripts/gimmick_view.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_check_lifetimes.call_deferred()


# 戦場が閉じた場合、同じ表示を再設定する場合、通常どおり鳴る場合を分ける。
func _check_lifetimes() -> void:
	var closed := Effects.new()
	root.add_child(closed)
	closed._play_later("thunder", 0.06, -12.0)
	var closed_player: AudioStreamPlayer = closed.get_child(0)
	var closed_id := closed_player.get_instance_id()
	_check(not closed_player.playing, "削除前の効果音はまだ鳴っていない")
	closed.queue_free()
	await create_timer(0.10).timeout
	_check(not is_instance_id_valid(closed_id), "戦場を閉じると古いプレイヤーは破棄される")

	var view := Effects.new()
	root.add_child(view)
	view._play_later("thunder", 0.06, -9.0)
	var old: AudioStreamPlayer = view.get_child(0)
	var old_id := old.get_instance_id()
	# 同じ表示の設定を替える setup と同じく、前の台本の子を先に破棄する。
	old.queue_free()
	view._play_later("thunder", 0.12, -18.0)
	var current: AudioStreamPlayer = view.get_child(1)
	_check(not current.playing and current.volume_db == -18.0, "新しい効果音は元の遅延と音量を持つ")
	await create_timer(0.08).timeout
	_check(not is_instance_id_valid(old_id) and not current.playing, "古いタイマーは新しい効果音を鳴らさない")
	await create_timer(0.09).timeout
	_check(current.playing, "場面に残る効果音は予定時刻に鳴る")
	var current_id := current.get_instance_id()
	current.finished.emit()
	await process_frame
	await process_frame
	_check(not is_instance_id_valid(current_id), "再生の終了でプレイヤーを片付ける")
	view.queue_free()
	await process_frame
	print("遅延効果音　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 失敗時だけ、確認した条件を表示する。
func _check(condition: bool, label: String) -> void:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
