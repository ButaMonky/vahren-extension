# #773：戦略画面の記録の板をたたむ・薄くする・後ろの地図をクリックできることを確かめる。
extends SceneTree

var ok := 0
var ng := 0


func check(cond: bool, what: String) -> void:
	if cond:
		ok += 1
	else:
		ng += 1
		print("失敗：", what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bridge = root.get_node("Bridge")
	var saved_collapsed = bridge.settings.get("log_collapsed", false)
	var saved_fade = bridge.settings.get("log_fade", true)
	bridge.settings["skip_effects"] = true
	bridge.settings["log_collapsed"] = false
	bridge.settings["log_fade"] = true
	var ui = load("res://scenes/strategy.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui._start_new("blue")
	ui.core.new_game(42)
	ui._on_player_turn_start()
	for i in 4:
		ui.core.add_log("試験の行 %d" % i)
	ui._refresh()
	await process_frame
	var panel = ui.find_child("StrategyLogPanel", true, false)
	check(panel != null, "記録の板がある")
	if panel == null:
		_finish(bridge, saved_collapsed, saved_fade)
		return
	var text := panel.find_child("LogText", true, false) as Label
	var toggle := panel.find_child("LogToggle", true, false) as Button
	check(text != null and toggle != null, "文字とたたむボタンがある")

	# 広げた状態：最大8行、画面の下にぴったり
	check(not panel.collapsed, "最初は広げた状態")
	check(is_equal_approx(panel.size.y, panel.FULL_H), "広げたときの高さ")
	check(is_equal_approx(panel.position.y + panel.size.y, 1080.0), "画面の下端にそろう")
	ui._refresh()
	var last8: Array = ui.core.log_lines.slice(maxi(0, ui.core.log_lines.size() - 8))
	check(text.text == "\n".join(last8) and last8.size() <= 8, "最新の8行まで出る")

	# たたむ：最新の1行だけ、設定に覚える
	toggle.pressed.emit()
	await process_frame
	check(panel.collapsed, "ボタンでたためる")
	check(is_equal_approx(panel.size.y, panel.ONE_H), "たたむと1行の高さ")
	check(is_equal_approx(panel.position.y + panel.size.y, 1080.0), "たたんでも下端にそろう")
	check(text.text == String(ui.core.log_lines[-1]), "たたむと最新の1行だけ")
	check(bool(bridge.setting("log_collapsed")), "たたんだことを設定に覚える")
	check(toggle.text.contains("広げる"), "ボタンの文字が「広げる」に変わる")
	# たたんだまま新しい行が来ても最新の1行
	ui.core.add_log("新しい行")
	ui._refresh()
	await process_frame
	check(text.text == "新しい行", "たたんだまま新しい行に入れ替わる")
	toggle.pressed.emit()
	await process_frame
	check(not panel.collapsed and is_equal_approx(panel.size.y, panel.FULL_H), "もう一度押すと広がる")
	check(not bool(bridge.setting("log_collapsed")), "広げたことも設定に覚える")

	# 後ろの地図をクリックできる：押せるのはボタンだけ
	check(panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "板そのものはマウスを受けない")
	check(text.mouse_filter == Control.MOUSE_FILTER_IGNORE, "文字はマウスを受けない")
	var bg_ignores := true
	for c in panel.get_children():
		if c is ColorRect and (c as ColorRect).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			bg_ignores = false
	check(bg_ignores, "黒い板はマウスを受けない")
	check(toggle.mouse_filter == Control.MOUSE_FILTER_STOP, "ボタンだけは押せる")

	# 薄くなる：しばらく新しい行がなく、マウスが外にあるとき
	root.warp_mouse(Vector2(1500, 300))
	panel._idle = panel.FADE_AFTER + 1.0
	for i in 60:
		panel._process(0.05)
	check(panel.modulate.a < 0.5, "しばらくすると薄くなる（%.2f）" % panel.modulate.a)
	# 新しい行が来るとまた濃くなる
	ui.core.add_log("もう一つ")
	ui._refresh()
	for i in 30:
		panel._process(0.05)
	check(panel.modulate.a > 0.95, "新しい行が来ると濃くなる（%.2f）" % panel.modulate.a)
	# 設定で切ると薄くならない
	panel.fade_enabled = false
	panel._idle = panel.FADE_AFTER + 1.0
	for i in 60:
		panel._process(0.05)
	check(panel.modulate.a > 0.95, "設定を切ると薄くならない")
	# 設定の項目が画面に出る
	var keys: Array = []
	for it in bridge.settings.keys():
		keys.append(it)
	check(keys.has("log_collapsed") and keys.has("log_fade"), "設定に2項目がある")
	ui.queue_free()
	await process_frame
	_finish(bridge, saved_collapsed, saved_fade)


func _finish(bridge, saved_collapsed, saved_fade) -> void:
	bridge.set_setting("log_collapsed", saved_collapsed)
	bridge.set_setting("log_fade", saved_fade)
	print("記録の板の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
