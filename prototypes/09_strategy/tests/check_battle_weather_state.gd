# 戦闘の天気の状態（#1558、TASK-126 の一部）を確かめる。
#   ・移り変わり：刻みに沿って強さが変わる。途中で呼び直すと、その時点の値から続ける。
#   ・ギミックの開始条件の battle_weather()・weather_strength()：「雨で30秒たった」は雨の戦闘だけで始まり、晴れでは始まらない。
#   ・途中保存（F5 の再開）：始まる直前・移り変わりの途中から読み直しても、同じ刻みに同じ結果になる。
#   ・途中保存の欄 weather：版を上げずに足す。晴れのまま変えていない戦闘では書かない。壊れた欄は読み込みを拒否する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Weather := preload("res://scripts/battle_weather.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")

const RAIN_30_TITLE := "battle_weather()　戦闘中の天気"
const STRONG_RAIN := "return battle_weather() == \"rain\" and weather_strength() >= 0.9 and battle_seconds() >= 20"

var passed := 0
var failed := 0


func check(label: String, condition: bool) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return condition


func _initialize() -> void:
	await process_frame
	_check_transitions()
	_check_read()
	var data := Loader.load_all()
	var rain_30 := _reference_example(RAIN_30_TITLE)
	if check("関数一覧に「雨で30秒」の例がある", rain_30.contains("battle_weather()") and rain_30.contains("30")):
		_check_start(data)
		_check_lua(data, rain_30)
		_check_resume_before_firing(data, rain_30)
		_check_resume_mid_transition(data, rain_30)
		_check_checkpoint_field(data, rain_30)
	print("戦闘の天気の状態：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _near(a: float, b: float, eps := 0.0001) -> bool:
	return absf(a - b) <= eps


# 移り変わりの計算（BattleWeather だけ）。1刻み＝1/30秒として 6 秒＝180刻み。
func _check_transitions() -> void:
	var w := Weather.new()
	w.setup("")
	check("空の天気は晴れ・強さ 0", w.kind == "clear" and w.strength == 0.0)
	w.setup("rain")
	check("雨で始まる戦闘は強さ 1", w.kind == "rain" and w.strength == 1.0)
	w.setup("clear")
	w.change("rain", 180)
	check("晴れから雨：始めは雨で強さ 0", w.kind == "rain" and w.strength == 0.0 and w.transitioning())
	w.step(90)
	check("3秒で 0.5：%f" % w.strength, _near(w.strength, 0.5))
	w.step(45)
	var early := w.strength
	w.step(135)
	check("ゆっくり始まりゆっくり終わる：%f %f" % [early, w.strength], early < 0.25 and w.strength > 0.75)
	w.step(90)
	w.change("clear", 120)
	check("途中で晴れへ：呼んだ刻みの強さから続ける：%f" % w.strength, w.kind == "rain" and _near(w.strength, 0.5))
	w.step(150)
	check("止む途中は 0 と 0.5 の間：%f" % w.strength, w.kind == "rain" and w.strength > 0.0 and w.strength < 0.5)
	w.step(210)
	check("4秒で止んで晴れ", w.kind == "clear" and w.strength == 0.0 and not w.transitioning())
	# 雨から雪：前半で雨が止み、後半で雪が強まる。
	w.setup("rain")
	w.step(1000)
	w.change("snow", 120)
	w.step(1030)
	check("雨から雪の前半は雨が弱まる：%s %f" % [w.kind, w.strength], w.kind == "rain" and w.strength > 0.0 and w.strength < 1.0)
	w.step(1060)
	check("半分で雨が止み、雪が 0 から", w.kind == "snow" and w.strength == 0.0)
	w.step(1090)
	check("後半は雪が強まる：%f" % w.strength, w.kind == "snow" and w.strength > 0.0 and w.strength < 1.0)
	w.step(1120)
	check("終わりで雪が 1", w.kind == "snow" and w.strength == 1.0)
	# 雪が弱まる途中で雨に戻すと、残りの雪の強さに合わせて前半を短くする。
	w.change("clear", 100)
	w.step(1170)
	var left := w.strength
	w.change("rain", 100)
	check("弱まる途中の呼び直しも同じ値から：%f %f" % [left, w.strength], w.kind == "snow" and _near(w.strength, left))
	check("前半の長さは強さの動く量で分ける：%d" % (w.mid_tick - w.from_tick),
		w.mid_tick - w.from_tick == int(round(100.0 * left / (left + 1.0))))
	w.step(1270)
	check("最後は雨が 1", w.kind == "rain" and w.strength == 1.0)
	w.change("snow", 0)
	check("0 秒ならすぐ変わる", w.kind == "snow" and w.strength == 1.0 and not w.transitioning())


# 途中保存の欄の読み取り。知らない欄は無視し、壊れた欄は null。
func _check_read() -> void:
	var w := Weather.new()
	w.setup("rain")
	w.change("snow", 60)
	var good := w.to_dict()
	good["future"] = 1
	var read: Variant = Weather.read(good)
	check("知らない欄があっても読める", read is Dictionary and not read.has("future") and read.kind == "rain")
	var bad := [
		{}, w.to_dict().merged({"strength": 1.5}, true), w.to_dict().merged({"kind": ""}, true),
		w.to_dict().merged({"target": 3}, true), w.to_dict().merged({"mid_tick": 999999}, true),
		w.to_dict().merged({"at": -1}, true), w.to_dict().merged({"from_strength": NAN}, true)]
	var rejected := 0
	for row: Variant in bad:
		if Weather.read(row) == null:
			rejected += 1
	check("壊れた欄を読まない：%d/%d" % [rejected, bad.size()], rejected == bad.size())


func _reference_example(title: String) -> String:
	for entry: Array in Reference.EXAMPLES:
		if entry[1] == title and String(entry[0]).split(",").has("gimmick"):
			return String(entry[3])
	return ""


func _fixture(data: Dictionary, weather: Variant, programs: Array, map_weather := "") -> Sim:
	var map := Map.new()
	var doc := Map.blank_dict(24, 20)
	if not map_weather.is_empty():
		doc["weather"] = map_weather
	map.setup(doc, data.terrains, data.rules, data.objects)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 3.5, "y": 3.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "soldier", "x": 20.5, "y": 16.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	if weather is String:
		stage["weather"] = weather
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 41, programs.duplicate(true), data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _program(title: String, lua: String) -> Dictionary:
	return {"name": title, "tracks": [{"type": "rain", "keys": [[0, 0.1]]}], "trigger": {"lua": lua}}


# 始まった台本の名前 → 始まった刻み。
func _started(sim: Sim) -> Dictionary:
	var out := {}
	for g: Dictionary in sim.gimmicks.gimmicks:
		out[String(g.data.name)] = int(g.start)
	return out


func _run_to(sim: Sim, target: int) -> void:
	while sim.tick < target and sim.winner == -1:
		sim.step()


# 始めの天気：戦闘の設定の weather、無ければ地図の weather。
func _check_start(data: Dictionary) -> void:
	var by_map := _fixture(data, null, [], "rain")
	check("戦闘の設定に天気が無ければ地図の天気", by_map.weather.kind == "rain" and by_map.weather.strength == 1.0)
	var overridden := _fixture(data, "clear", [], "rain")
	check("戦闘の設定の天気が地図より先", overridden.weather.kind == "clear" and overridden.weather.strength == 0.0)
	var none := _fixture(data, null, [])
	check("どちらにも無ければ晴れ", none.weather.kind == "clear")
	var storm := _fixture(data, "storm", [])
	check("読み取り係は種類と強さを返す", storm.battle_query_read("battle_weather", 0, "") == "storm"
		and storm.battle_query_read("weather_strength", 0, "") == 1.0)
	check("天気を変える命令は誤った指定を受け付けない", not storm.change_weather(" rain", 1.0)
		and not storm.change_weather("rain", -1.0) and not storm.change_weather("rain", INF) and storm.weather.kind == "storm")


# 「雨で30秒たった」：雨の戦闘だけで、30秒の刻みに始まる。晴れでは始まらない。
func _check_lua(data: Dictionary, rain_30: String) -> void:
	var rate := 30
	var rain := _fixture(data, "rain", [_program("雨30秒", rain_30)])
	rate = rain.rate()
	_run_to(rain, 30 * rate - 1)
	check("29.97秒ではまだ始まらない", not _started(rain).has("雨30秒"))
	_run_to(rain, 30 * rate)
	check("雨の戦闘では30秒の刻みに始まる：%s" % [_started(rain)], _started(rain).get("雨30秒", -1) == 30 * rate)
	var clear := _fixture(data, "clear", [_program("雨30秒", rain_30)])
	_run_to(clear, 40 * rate)
	check("晴れの戦闘では始まらない：%s" % [_started(clear)], clear.tick == 40 * rate and not _started(clear).has("雨30秒"))
	var monitor_problem := ""
	for entry: Dictionary in clear.gimmicks._pending:
		monitor_problem += String(entry.monitor.problem)
	check("開始条件の誤りが出ない：%s" % monitor_problem, monitor_problem.is_empty() and clear.gimmicks._pending.size() == 1)
	# 晴れの戦闘でも、途中で雨に変われば読む（表示の雨粒ではなく計算の状態）。
	var later := _fixture(data, "clear", [_program("雨30秒", rain_30)])
	_run_to(later, 35 * rate)
	later.change_weather("rain", 4.0)
	_run_to(later, 36 * rate)
	check("途中で雨になったら次の刻みに始まる：%s" % [_started(later)], _started(later).get("雨30秒", -1) == 35 * rate + 1)


# 始まる直前（29.97秒）の途中保存から読み直すと、同じ30秒の刻みに始まる。
func _check_resume_before_firing(data: Dictionary, rain_30: String) -> void:
	var programs := [_program("雨30秒", rain_30)]
	var sim := _fixture(data, "rain", programs)
	var rate := sim.rate()
	if not check("再開の準備（直前）", sim.prepare_checkpoint()):
		return
	_run_to(sim, 30 * rate - 1)
	var saved := sim.capture_checkpoint()
	_run_to(sim, 31 * rate)
	var restored := _fixture(data, "rain", programs)
	var loaded := not saved.is_empty() and restored.prepare_checkpoint() and restored.restore_checkpoint(saved)
	if not check("直前の途中保存を読める：%s" % restored.checkpoint_problem, loaded):
		return
	check("読み直した直後は始まっていない", restored.tick == 30 * rate - 1 and not _started(restored).has("雨30秒")
		and restored.weather.kind == "rain" and restored.weather.strength == 1.0)
	_run_to(restored, 31 * rate)
	check("読み直しても同じ刻みに始まる：%s %s" % [_started(sim), _started(restored)],
		_started(restored) == _started(sim) and _started(restored).get("雨30秒", -1) == 30 * rate)
	# 晴れの戦闘の直前保存（欄 weather なし）を読み直しても始まらない。
	var clear := _fixture(data, "clear", programs)
	clear.prepare_checkpoint()
	_run_to(clear, 30 * rate - 1)
	var clear_saved := clear.capture_checkpoint()
	var clear_restored := _fixture(data, "clear", programs)
	var clear_loaded := clear_restored.prepare_checkpoint() and clear_restored.restore_checkpoint(clear_saved)
	_run_to(clear_restored, 31 * rate)
	check("晴れの直前保存から読み直しても始まらない：%s" % clear_restored.checkpoint_problem,
		clear_loaded and not _started(clear_restored).has("雨30秒") and clear_restored.weather.kind == "clear")


# 天気を刻みごとに記録する（種類と強さ）。
func _trace(sim: Sim, target: int) -> Array:
	var rows: Array = []
	while sim.tick < target and sim.winner == -1:
		sim.step()
		rows.append([sim.tick, sim.weather.kind, sim.weather.strength])
	return rows


# 移り変わりの途中（呼び直した後）の途中保存から読み直すと、天気の値も始まる刻みも同じ。
func _check_resume_mid_transition(data: Dictionary, rain_30: String) -> void:
	var programs := [_program("雨30秒", rain_30), _program("強い雨", STRONG_RAIN)]
	var sim := _fixture(data, "rain", programs)
	var rate := sim.rate()
	if not check("再開の準備（途中）", sim.prepare_checkpoint()):
		return
	_run_to(sim, 10 * rate)
	sim.change_weather("snow", 20.0)      # 10〜約20秒で雨が止み、その後 30 秒まで雪が強まる
	_run_to(sim, 15 * rate)
	var at_respecify := sim.weather.strength
	sim.change_weather("rain", 10.0)      # 雨が弱まる途中で呼び直す：いまの強さから 25 秒で雨が 1
	check("呼び直しは同じ強さから続ける：%f %f" % [at_respecify, sim.weather.strength],
		sim.weather.kind == "rain" and sim.weather.strength == at_respecify and at_respecify > 0.0 and at_respecify < 1.0)
	_run_to(sim, 18 * rate)
	check("保存の時点は移り変わりの途中", sim.weather.transitioning() and sim.weather.strength < 0.9)
	var saved := sim.capture_checkpoint()
	var expected := _trace(sim, 40 * rate)
	var restored := _fixture(data, "rain", programs)
	var loaded := not saved.is_empty() and restored.prepare_checkpoint() and restored.restore_checkpoint(saved)
	if not check("移り変わりの途中の保存を読める：%s" % restored.checkpoint_problem, loaded):
		return
	check("読み直した直後の天気が同じ", restored.weather.kind == "rain" and restored.weather.transitioning())
	var actual := _trace(restored, 40 * rate)
	check("読み直した後も刻みごとの天気が同じ（%d刻み）" % expected.size(), actual == expected and expected.size() == 22 * rate)
	var fired: Dictionary = _started(sim)
	check("強い雨は移り変わりが終わってから始まる：%s" % [fired],
		fired.has("強い雨") and fired["強い雨"] > 20 * rate and fired["強い雨"] < 25 * rate and fired.get("雨30秒", -1) == 30 * rate)
	check("読み直しても同じ刻みに始まる：%s" % [_started(restored)], _started(restored) == fired)


func _payload(bytes: PackedByteArray) -> Dictionary:
	var state: Variant = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	return state if state is Dictionary else {}


func _sealed(payload: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(payload)
	bytes.append_array(Sim._checkpoint_hash(bytes))
	return bytes


# 欄 weather：版は上げず、要るときだけ書く。無い保存は始めの天気、壊れた欄は拒否。
func _check_checkpoint_field(data: Dictionary, rain_30: String) -> void:
	var programs := [_program("雨30秒", rain_30)]
	var clear := _fixture(data, "clear", programs)
	clear.prepare_checkpoint()
	_run_to(clear, 10)
	var plain := clear.capture_checkpoint()
	var plain_state := _payload(plain)
	check("晴れのまま変えていなければ欄を書かない", not plain_state.is_empty() and not plain_state.has("weather"))
	check("版は上げない：%s" % plain_state.get("version"), plain_state.get("version") == Sim.CHECKPOINT_BASE_VERSION)
	clear.change_weather("rain", 2.0)
	_run_to(clear, 20)
	var changed_state := _payload(clear.capture_checkpoint())
	check("天気を変えたら欄を書き、版はそのまま", changed_state.has("weather")
		and changed_state.weather.target == "rain" and changed_state.get("version") == Sim.CHECKPOINT_BASE_VERSION)
	# 欄の無い保存を、天気を変えた後の戦闘へ読み直すと、始めの天気（晴れ）へ戻る。
	if check("欄の無い保存を読み直せる：%s" % clear.checkpoint_problem, clear.restore_checkpoint(plain)):
		check("欄が無ければ始めの天気に戻る", clear.weather.kind == "clear" and clear.weather.strength == 0.0
			and not clear.weather.transitioning() and clear.tick == 10)
	var rain := _fixture(data, "rain", programs)
	rain.prepare_checkpoint()
	_run_to(rain, 10)
	var rain_state := _payload(rain.capture_checkpoint())
	check("雨で始まった戦闘は欄を書く", rain_state.has("weather") and rain_state.weather.kind == "rain")
	var broken := rain_state.duplicate(true)
	broken.weather.strength = 3.0
	check("壊れた天気の欄は読み込みを拒否する", not rain.restore_checkpoint(_sealed(broken))
		and rain.checkpoint_problem.contains("天気"))
	var extra := rain_state.duplicate(true)
	extra.weather["future"] = "x"
	check("天気の欄の知らない項目は無視して読む：%s" % rain.checkpoint_problem, rain.restore_checkpoint(_sealed(extra))
		and rain.weather.kind == "rain")
