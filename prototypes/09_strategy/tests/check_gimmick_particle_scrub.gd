# 地図の土煙と土砂の描画用の値を、画面を使わず再生位置だけで確認する。
extends SceneTree

const Sampler := preload("res://scripts/gimmick_ground_particles.gd")
const MAP_SIZE := Vector2i(90, 64)
const SEED := 417
const STORM := "res://data/gimmicks/storm.json"

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_check_existing_script()
	_check_lifetime()
	_check_rate()
	_check_area()
	_check_seeds_and_limits()
	_check_prepared_cache()
	print("地図の粒子の時間評価　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 既存の谷の台本から、途中の再生・直接移動・巻き戻しを比較する。
func _check_existing_script() -> void:
	var storm: Variant = JSON.parse_string(FileAccess.get_file_as_string(STORM))
	if not _check(storm is Dictionary and storm.get("tracks") is Array, "谷の土砂崩れの台本を読み込む"):
		return
	var tracks: Dictionary = {}
	for track: Dictionary in storm.tracks:
		if track.get("type") == "particles":
			tracks[track.preset] = track
	if not _check(tracks.has("dust") and tracks.has("debris"), "元の台本に土煙と土砂の帯がある"):
		return
	for preset: String in ["dust", "debris"]:
		var track: Dictionary = tracks[preset]
		var saved := track.duplicate(true)
		var direct := Sampler.sample(track, 28.5, MAP_SIZE, SEED)
		_check(not direct.is_empty(), "%s：崩落中に粒が出る" % preset)
		_check(Sampler.sample(track, 25.9, MAP_SIZE, SEED).is_empty()
			and Sampler.sample(track, 35.0, MAP_SIZE, SEED).is_empty(),
			"%s：発生前と残りの粒の寿命を過ぎた時刻では空" % preset)
		var previous: Array[Dictionary] = []
		for tick in range(26 * 30, 28 * 30 + 16):
			previous = Sampler.sample(track, float(tick) / 30.0, MAP_SIZE, SEED)
		_check(previous == direct, "%s：前方向の再生と直接移動で同じコマの全粒子が一致" % preset)
		for time: float in [34.0, 31.0, 29.8, 28.5]:
			previous = Sampler.sample(track, time, MAP_SIZE, SEED)
		_check(previous == direct and Sampler.sample(track, 28.5, MAP_SIZE, SEED) == direct,
			"%s：逆方向のドラッグと停止・再開でも同じ値" % preset)
		var reopened: Dictionary = JSON.parse_string(JSON.stringify(track))
		_check(track == saved and Sampler.sample(reopened, 28.5, MAP_SIZE, SEED) == direct,
			"%s：台本を変更せず、保存・再読込でも同じ値" % preset)


# 発生開始・発生終了と、止めた後の残粒の寿命を別々に調べる。
func _check_lifetime() -> void:
	var track := _track("debris", 0.0, 0.55)
	var full := _track("debris", 0.0, 1.0)
	_check(Sampler.sample(track, -0.001, MAP_SIZE, SEED).is_empty()
		and not Sampler.sample(track, 0.0, MAP_SIZE, SEED).is_empty(),
		"開始時刻を含み、その直前には粒がない")
	var before := Sampler.sample(track, 0.54999, MAP_SIZE, SEED)
	var finish := Sampler.sample(track, 0.55, MAP_SIZE, SEED)
	var still_emitting := Sampler.sample(full, 0.55, MAP_SIZE, SEED)
	_check(not finish.is_empty() and finish.size() == before.size() and still_emitting.size() > finish.size(),
		"終了時刻の発生は除き、先に発生した粒を残す")
	var near_expiry := Sampler.sample(track, 1.5, MAP_SIZE, SEED)
	_check(not near_expiry.is_empty() and near_expiry.size() < finish.size()
		and Sampler.sample(track, 1.65, MAP_SIZE, SEED).is_empty(),
		"終了後に粒が減り、寿命が尽きると残らない")
	var no_span := _track("debris", 1.0, 1.0)
	_check(Sampler.sample(no_span, 1.0, MAP_SIZE, SEED).is_empty(), "長さのない帯からは発生しない")


# 強さは表示時ではなく各粒の発生時のキーで決まり、既定の強さは最大。
func _check_rate() -> void:
	var track := _track("debris", 1.0, 3.0)
	var full := Sampler.sample(track, 1.7, MAP_SIZE, SEED)
	track.rate = [[1.0, 1.0]]
	_check(not full.is_empty() and Sampler.sample(track, 1.7, MAP_SIZE, SEED) == full,
		"強さの指定なしは一定の最大と一致")
	track.rate = [[1.0, 0.0], [3.0, 0.0]]
	_check(Sampler.sample(track, 1.7, MAP_SIZE, SEED).is_empty(), "強さがゼロなら発生しない")
	track.rate = []
	_check(Sampler.sample(track, 1.7, MAP_SIZE, SEED).is_empty(), "空の強さのキーはゼロと同じ")
	track.rate = [[1.0, 1.0, "step"], [1.5, 0.0]]
	var closing := Sampler.sample(track, 1.7, MAP_SIZE, SEED)
	_check(not closing.is_empty() and closing.size() < full.size(),
		"強さが途中でゼロになっても、それ以前に発生した粒は残る")
	track.rate = [[1.0, 0.0, "linear"], [2.0, 1.0]]
	var linear := Sampler.sample(track, 1.7, MAP_SIZE, SEED)
	track.rate[0][2] = "curve"
	track.rate[0].append([0.6, 0.0, 0.9, 0.25])
	var curved := Sampler.sample(track, 1.7, MAP_SIZE, SEED)
	_check(not curved.is_empty() and curved.size() < linear.size() and linear.size() < full.size(),
		"発生時の強さに線形とカーブの違いが反映される")


# 範囲の両端は含み、地図外や逆に指定した範囲は候補にしない。
func _check_area() -> void:
	var track := _track("dust", 0.0, 3.0)
	track.area = [[-8, -6], [1, 1]]
	var rows := Sampler.sample(track, 1.0, Vector2i(2, 2), SEED)
	var cells := {}
	for pose: Dictionary in rows:
		cells[pose.cell] = true
	_check(cells.size() == 4 and cells.has(Vector2(0.5, 0.5)) and cells.has(Vector2(1.5, 0.5))
		and cells.has(Vector2(0.5, 1.5)) and cells.has(Vector2(1.5, 1.5)),
		"一部が地図外の範囲を切り詰め、両端のマスの中心を選ぶ")
	track.area = [[1, 2], [1, 2]]
	rows = Sampler.sample(track, 1.0, MAP_SIZE, SEED)
	_check(not rows.is_empty() and rows.all(func(p: Dictionary) -> bool: return p.cell == Vector2(1.5, 2.5)),
		"1マスだけの範囲から発生できる")
	track.area = [[91, 65], [100, 80]]
	_check(Sampler.sample(track, 1.0, MAP_SIZE, SEED).is_empty(), "範囲全体が地図外なら空")
	track.area = [[4, 2], [3, 1]]
	_check(Sampler.sample(track, 1.0, MAP_SIZE, SEED).is_empty(), "範囲の両端が逆なら空")


# 最大数と描画に渡る値を確認し、散り方の番号が他の乱数へ影響しないことを調べる。
func _check_seeds_and_limits() -> void:
	for preset: String in ["dust", "debris"]:
		var track := _track(preset, 0.0, 10.0)
		var rows := Sampler.sample(track, 4.5, MAP_SIZE, SEED)
		var limit := 420 if preset == "dust" else 260
		_check(rows.size() > 0 and rows.size() <= limit, "%s：最大の強さでも粒数が上限内" % preset)
		_check(rows.all(func(pose: Dictionary) -> bool: return _valid_pose(pose, preset)),
			"%s：座標・色・回転・大きさを描画へ渡せる" % preset)
		_check(Sampler.sample(track, 4.5, MAP_SIZE, SEED + 1) != rows,
			"%s：別の散り方の番号なら配置が変わる" % preset)
	seed(56482)
	var expected := [randi(), randf()]
	seed(56482)
	Sampler.sample(_track("dust", 0.0, 10.0), 4.5, MAP_SIZE, SEED)
	_check([randi(), randf()] == expected, "地図の粒子はゲーム全体の乱数を消費しない")


# 準備した同じ帯の発生キャッシュを一周以上使い、巻き戻しで古い粒を再現する。
func _check_prepared_cache() -> void:
	for preset: String in ["dust", "debris"]:
		var limit := 420 if preset == "dust" else 260
		var track := _track(preset, 2.0, 25.0)
		track.rate = [[2.0, 1.0, "inout"], [8.0, 0.3, "curve", [0.3, 0.0, 0.7, 1.0]], [16.0, 0.8]]
		var state := Sampler.prepare(track, MAP_SIZE, SEED)
		Sampler.sample_prepared(state, 2.0)
		var first_birth: Dictionary = state.births[0]
		Sampler.sample_prepared(state, 2.05)
		_check(not first_birth.is_empty() and is_same(state.births[0], first_birth),
			"%s：同じ粒が残る間は発生時の値を再利用する" % preset)
		var earlier := 2.52
		var expected_earlier := Sampler.sample(track, earlier, MAP_SIZE, SEED)
		var forward_matches := true
		var bounded := true
		for tick in range(1, 49):
			var time := 2.0 + float(tick) / 4.0
			var poses := Sampler.sample_prepared(state, time)
			bounded = bounded and state.births.size() <= limit + 2
			if tick % 8 == 0:
				forward_matches = forward_matches and poses == Sampler.sample(track, time, MAP_SIZE, SEED)
		_check(bounded and state.ordinals[0] > state.births.size() * 2,
			"%s：発生番号がキャッシュを二周しても保持数は上限内" % preset)
		_check(forward_matches, "%s：キャッシュを使った順再生は各時刻の直接評価と一致" % preset)
		_check(not expected_earlier.is_empty() and Sampler.sample_prepared(state, earlier) == expected_earlier,
			"%s：上書き済みの時刻に戻しても直接評価と一致" % preset)


# 描画用の値が有限で、画面に置けることを確かめる。
func _valid_pose(pose: Dictionary, preset: String) -> bool:
	var scale: Variant = pose.get("scale")
	var positive_scale: bool = scale is Vector2 and scale.x > 0.0 and scale.y > 0.0 and scale.is_finite() \
		or (scale is float or scale is int) and is_finite(float(scale)) and float(scale) > 0.0
	return pose.get("preset") == preset and pose.get("cell") is Vector2 and pose.cell.is_finite() \
		and pose.get("offset") is Vector2 and pose.offset.is_finite() and positive_scale \
		and is_finite(float(pose.get("rotation", INF))) and pose.get("color") is Color \
		and pose.color.a >= 0.0 and pose.color.a <= 1.0


# 元の台本と同じ形式で、早送り用の短い帯を作る。
func _track(preset: String, start: float, finish: float) -> Dictionary:
	return {"type": "particles", "preset": preset, "t0": start, "t1": finish,
		"area": [[10, 11], [15, 14]]}


# 失敗した条件だけを表示する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
	return ok
