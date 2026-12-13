# 戦闘の設定（stage.json）の「イベント」を、刻みに合わせて調べて動かす（計算側。試作）。
# マップギミック（地図ファイル側）とは別のもの。物語ごとに違う出来事を書く。
#   {"name": 名前, "when": きっかけ, "do": [やること, ...]}
#   きっかけ
#     {"type": "time", "t": 秒}                                  … 戦闘が始まって t 秒
#     {"type": "squad_hp_below", "squad": 部隊の番号, "ratio": 0.5} … 部隊の体力の合計が ratio を下回った
#   やること
#     {"type": "switch_map", "map": "maps/○○.json", "mode": "keep" か "arrive", "delay": 秒, "effect": "white"}
#        … delay 秒の演出（画面が白くなる）のあと、地図を差し替える。戦闘はそのまま続く
#        register_destination_structures: true で切替先の耐久建物を登録する。戦略の制作画面では既定で有効。
#          mode：keep（基本）同じ位置のまま／arrive 新しい地図の到着区域に並べ直す
# 使う地図は戦闘の始めに読み込んでおく（途中でファイルを読まないので止まらない）。
extends RefCounted

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")

# 計算本体がこの係を所有するので、逆向きの参照では寿命を延ばさない。
var _sim_ref: WeakRef
var sim:
	get: return _sim_ref.get_ref() if _sim_ref != null else null
	set(value): _sim_ref = weakref(value) if value != null else null
var events: Array = []
var _fired := {}
var _scheduled: Array = []          # [刻み, やること]
var maps := {}                      # パス → 地図の中身（先に読んでおく）
var gimmick_files := {}             # パス → その地図のマップギミックの台本


func setup(p_sim, list: Array) -> void:
	sim = p_sim
	events = list
	for e in events:
		for a in e.get("do", []):
			if String(a.get("type", "")) == "switch_map":
				var path := String(a["map"])
				if not maps.has(path):
					var map_path := DataLoader.battle_map_path(path)
					var m = DataLoader.load_json(map_path)
					if m is Dictionary:
						# 同梱された戦場の演出も新しく選んだ地図の場所から読む。
						if a.get("resolve_map_assets", false):
							var resolved := BattleCutscene.resolve_map(m, map_path)
							if not resolved.problem.is_empty():
								push_warning(resolved.problem)
						DataLoader.resolve_gimmick_sprites(m, map_path)
						DataLoader.resolve_backdrop(m, map_path)
						DataLoader.ObjectLoops.attach_origin(m, map_path)
						DataLoader.TerrainAssets.attach_origin(m, map_path)
						maps[path] = m
						gimmick_files[path] = DataLoader.load_gimmicks(m.get("gimmicks", []), m.get("gimmick_scripts", {}), DataLoader.TerrainAssets.aliases_for(m))


# 刻み tick を進める前に呼ぶ（状態は1つ前の刻みのもの）
func step(tick: int) -> void:
	for k in events.size():
		if _fired.has(k):
			continue
		if _check(events[k].get("when", {}), tick):
			_fired[k] = true
			for a in events[k].get("do", []):
				var switching: bool = a.get("type") == "switch_map"
				if switching and not maps.has(a.get("map")):
					continue
				var delay := int(round(float(a.get("delay", 0.0)) * sim.rate()))
				_scheduled.append([tick + delay, a])
				if switching:
					sim.view_events.append({"type": "switch_begin", "effect": String(a.get("effect", "white")), "ticks": delay})
	var keep: Array = []
	for s in _scheduled:
		if int(s[0]) <= tick:
			_do(s[1])
		else:
			keep.append(s)
	_scheduled = keep


func _check(w: Dictionary, tick: int) -> bool:
	match String(w.get("type", "")):
		"time":
			return tick >= int(round(float(w["t"]) * sim.rate()))
		"squad_hp_below":
			var s := int(w["squad"])
			if s < 0 or s >= sim.squad_n or sim.squad_alive[s] == 0:
				return false
			var hp := 0.0
			var mx := 0.0
			for id in sim.squad_members[s]:
				hp += sim.hp[id]
				mx += sim.max_hp[id]
			return mx > 0.0 and hp / mx < float(w.get("ratio", 0.5))
	return false


func _do(a: Dictionary) -> void:
	match String(a.get("type", "")):
		"switch_map":
			var path := String(a["map"])
			if maps.has(path):
				# 戦略の制作画面から出す切替は同梱地図を使う。従来の台本は以前の方式を保つ。
				var durable: bool = bool(a.get("register_destination_structures", a.get("resolve_map_assets", false)))
				sim.switch_map(maps[path], gimmick_files[path], String(a.get("mode", "keep")), path, durable)
				sim.view_events.append({"type": "switch_done", "effect": String(a.get("effect", "white"))})
