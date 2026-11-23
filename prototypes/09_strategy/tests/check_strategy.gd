# 戦略の計算を画面なしで確かめる：全部 CPU で2年回して、同じ種で同じ結果か・セーブして読み直しても続きが同じか
#   最後に、おまかせ戦闘（本物の戦闘の計算）を1回回す
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const CpuQuick := preload("res://scripts/strategy/cpu_quick.gd")


func cpu_turn(c) -> int:
	return CpuQuick.run_turn(c)


func run(months: int, p_seed: int, save_at := -1):
	var c = StrategyData.make_core()
	c.new_game(p_seed)
	var saved := ""
	var start_round: int = c.round_no
	while c.round_no - start_round < months and c.game_over == "":
		if c.round_no - start_round == save_at and c.turn_index == 0 and saved == "":
			saved = JSON.stringify(c.to_dict())   # その場で文字にする（辞書のままだと、後の変化が混ざる）
		cpu_turn(c)
	return [c, saved]


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var r1 = run(24, 777, 10)
	var r2 = run(24, 777)
	var a = r1[0]
	print("2年後：%d年%d月　%s" % [a.year, a.month, a.game_over])
	for f in a.factions:
		print("  %s　拠点 %d　人材 %d　お金 %d　%s" % [f["name"], a.faction_bases(f["id"]).size(), a.faction_persons(f["id"]).size(), int(f["money"]), "" if f["alive"] else "（滅亡）"])
	print("天気：", a.weather, "　行動順：", a.turn_order)
	print("同じ種で同じ結果：", "はい" if a.state_hash() == r2[0].state_hash() else "いいえ", "　hash=", a.state_hash(), "　%d ms" % (Time.get_ticks_msec() - t0))
	# セーブ → JSON 文字列 → 読み直し → 同じだけ進める
	var b = StrategyData.make_core()
	var text: String = r1[1]
	b.from_dict(JSON.parse_string(text))
	var start_round: int = b.round_no
	while b.round_no - start_round < 14 and b.game_over == "":
		cpu_turn(b)
	print("セーブして読み直しても続きが同じ：", "はい" if b.state_hash() == a.state_hash() else "いいえ（%d年%d月 / %d年%d月）" % [b.year, b.month, a.year, a.month])
	# 内政：学校で弓術を学ぶ
	var c = StrategyData.make_core()
	c.new_game(5)
	var pid: String = c.persons_in("b01", "blue")[1]["id"]
	print("内政（弓術を学ぶ）：", c.run_domestic("learn_archery", pid, "b01", "blue") if c.persons[pid]["skills"].has("archery") == false else "もう持っている", " → 技 ", c.persons[pid]["skills"])
	var pid2: String = c.persons_in("b01", "blue")[0]["id"]
	print("内政（グリフォン、技なし）：", c.run_domestic("hire_griffin", pid2, "b01", "blue"))
	# おまかせ戦闘：青が峠の関所（空き地）の隣の白樺の砦から、魔物のいる雪原の砦へ
	var ids: Array = c.persons_in("b01", "blue").map(func(p): return p["id"])
	var at: Dictionary = c.make_attack(ids, "b15")
	var stage := StrategyBattle.build_stage(c, at, "attack")
	print("戦闘の設定：", stage["name"], "　地図 ", stage["map"], "　部隊 ", stage["squads"].size(), "　向き ", stage["sides"])
	var t1 := Time.get_ticks_msec()
	var res := StrategyBattle.run_auto(stage)
	print("おまかせの結果：", res["winner"], "　", res["ticks"], " 刻み　", Time.get_ticks_msec() - t1, " ms")
	print("  生き残り：", res["survivors"])
	c.apply_battle(at, res)
	print("  雪原の砦の持ち主：", c.faction_name(c.bases["b15"]["owner"]))
	print("  ", c.log_lines.slice(-3))
	quit()
