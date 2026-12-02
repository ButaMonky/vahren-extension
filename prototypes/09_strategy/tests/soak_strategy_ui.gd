# 通しの確認：戦略画面をプレイヤー（青）として自動で遊び、何か月も進める。
#   プレイヤーの番：兵を補充 → 勝てそうな隣の拠点へ出撃（おまかせの戦闘）→ ターン終了
#   攻められたら「おまかせ」で受ける。結果の窓は閉じる。途中で1回セーブ → ロードする
#   最後に「戦う（戦闘画面）」で1回戦って戦略画面へ戻る
# 使い方：xvfb-run godot --path . --script res://tests/soak_strategy_ui.gd -- months=12
extends SceneTree

var ui
var months := 12
var battles := 0
var defends := 0
var battle_ms := 0
var slowest := 0
var issues: Array[String] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("months="): months = int(a.substr(7))
	var bridge = root.get_node("Bridge")
	bridge.settings["skip_effects"] = true
	bridge.settings["auto_battle_default"] = true
	ui = load("res://scenes/strategy.tscn").instantiate()
	root.add_child(ui)
	current_scene = ui
	await process_frame
	ui._start_new("blue")
	ui.core.new_game(2026)
	ui._on_player_turn_start()
	var start_round: int = ui.core.round_no
	var saved_once := false
	var guard := 0
	while ui.core != null and ui.core.round_no - start_round < months and ui.core.game_over == "" and guard < 200000:
		guard += 1
		await process_frame
		if ui.dialog != null:
			# 結果の窓は閉じる（おまかせで戦っている最中の窓は待つ）
			if _waiting():
				continue
			if not ui.dialog.has_meta("closable"):
				# 攻められたときの窓：「おまかせ」を押す
				var pressed := false
				for b in ui.dialog.find_children("*", "Button", true, false):
					if String(b.text).begins_with("おまかせ"):
						b.pressed.emit()
						pressed = true
						break
				if not pressed: issues.append("閉じられない窓に、おまかせのボタンがない")
				defends += 1
				continue
			ui._close_dialog()
			continue
		if not ui.core.is_player_turn():
			continue
		await _player_turn()
		if not saved_once and ui.core.round_no - start_round >= months / 2:
			saved_once = true
			_save_load()
		ui._on_button("end")
	var c = ui.core
	print("通し：%d年%d月まで（%d か月）　勝敗：%s" % [c.year, c.month, c.round_no - start_round, c.game_over])
	for f in c.factions:
		print("  %s　拠点 %d　人材 %d　お金 %d" % [f["name"], c.faction_bases(f["id"]).size(), c.faction_persons(f["id"]).size(), int(f["money"])])
	print("攻められた（おまかせで受けた）%d 回" % defends)
	print("おまかせ戦闘 %d 回　平均 %d ms　最長 %d ms" % [battles, battle_ms / maxi(1, battles), slowest])
	await _real_battle()
	print("気づいたこと：", issues if not issues.is_empty() else "なし")
	quit()


func _player_turn() -> void:
	var c = ui.core
	var pf: String = c.player_faction()
	# 兵の補充（お金があるだけ）
	for p in c.faction_persons(pf):
		if int(p["troops"]) < c.max_troops(p) and not bool(p["acted"]):
			var r: String = c.hire_troops(String(p["id"]), String(p["troop"]))
			if r.begins_with("お金"): break
	# 出撃：拠点ごとに、まだ行動していない人材で、勝てそうな隣の敵の拠点へ
	for bid in c.faction_bases(pf):
		var ids: Array = c.persons_in(bid, pf).filter(func(p): return not bool(p["acted"]) and int(p["troops"]) > 0).map(func(p): return p["id"])
		if ids.is_empty(): continue
		var best := ""
		var best_ratio := 0.8
		for to in c.roads[bid]:
			if String(c.bases[to]["owner"]) == pf: continue
			if c.can_attack(ids, to) != "": continue
			var mine: float = c.power_of(ids.map(func(id): return c.persons[id]))
			var theirs: float = c.power_of(c.persons_in(to)) * c.defend_bonus(to) + 1.0
			if mine / theirs > best_ratio:
				best_ratio = mine / theirs
				best = to
		if best == "": continue
		var at: Dictionary = c.make_attack(ids, best)
		if at["defenders"].is_empty():
			c.apply_battle(at, {"winner": "attack", "survivors": {}})
			continue
		var stage: Dictionary = preload("res://scripts/strategy/strategy_battle.gd").build_stage(c, at, "attack")
		var t0 := Time.get_ticks_msec()
		await ui._auto_battle(at, stage)
		var ms := Time.get_ticks_msec() - t0
		battles += 1
		battle_ms += ms
		slowest = maxi(slowest, ms)
		if ms > 8000: issues.append("おまかせ戦闘が %d ms かかった（%s）" % [ms, stage["map"]])
		if ui.dialog != null: ui._close_dialog()
		await process_frame


func _waiting() -> bool:
	# 「おまかせで戦っています」の窓のあいだは待つ。結果の窓に変わったら終わり
	var lbls: Array = ui.dialog.find_children("*", "Label", true, false)
	for l in lbls:
		if String(l.text).begins_with("しばらく"): return true
	return false


func _save_load() -> void:
	var c = ui.core
	var text := JSON.stringify(c.to_dict())
	var h: String = c.state_hash()
	var StrategyData = load("res://scripts/strategy/strategy_data.gd")
	var b = StrategyData.make_core()
	b.from_dict(JSON.parse_string(text))
	if b.state_hash() != h: issues.append("セーブして読み直すと中身が変わる")
	print("セーブ・ロード：", "同じ" if b.state_hash() == h else "違う")


func _real_battle() -> void:
	var c = ui.core
	if c.game_over != "": return
	while not c.is_player_turn():
		await process_frame
		if ui.dialog != null: ui._close_dialog()
	var pf: String = c.player_faction()
	for bid in c.faction_bases(pf):
		var ids: Array = c.persons_in(bid, pf).filter(func(p): return not bool(p["acted"])).map(func(p): return p["id"])
		for to in c.roads[bid]:
			if ids.is_empty() or String(c.bases[to]["owner"]) == pf or c.can_attack(ids, to) != "": continue
			var at: Dictionary = c.make_attack(ids, to)
			if at["defenders"].is_empty(): continue
			var stage: Dictionary = preload("res://scripts/strategy/strategy_battle.gd").build_stage(c, at, "attack")
			ui._fight(at, stage)
			for i in 10: await process_frame
			var main = current_scene
			main.paused = true
			main.sim.set_auto(0, true)
			while main.sim.winner == -1 and main.sim.tick < 9500:
				main.sim.step()
			print("戦闘画面で決着：", stage["map"], " ", main.sim.tick, " 刻み winner ", main.sim.winner)
			main._back_to_strategy()
			for i in 20: await process_frame
			print("戦略画面に戻った：", current_scene.name, "　", current_scene.core.log_lines.slice(-1))
			return
	issues.append("最後の戦闘画面の確認ができる出撃先がなかった")
