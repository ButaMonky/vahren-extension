# 戦闘の天気の状態（計算側。#1558、TASK-126 の一部）。BattleSim が1つ持つ。
#   種類（kind）：天気の id（data/strategy/rules.json の weathers のキー。rain・snow・storm など）。天気が無いときは "clear"。
#   強さ（strength）：0.0〜1.0 の小数（1.0＝その天気がいちばん強い）。晴れ（clear）は強さを持たず、いつも 0.0。
#     0〜1 にしたのは、台本の雨の強さ（rain トラックのキー）と同じ書き方で、掛け算しやすいため。
#     0〜100 に変えたくなったら、strength を返す所（BattleSim.battle_query_read）で 100 倍するだけでよい。
#   表示の雨粒からは推定しない。開始条件の Lua はこの状態を読む。
#
# 移り変わり（change）：刻み（tick。戦闘の計算の1コマ）に沿って強さを変える。
#   ・晴れ → 雨：雨が 0 → 1。
#   ・雨 → 晴れ：雨が いまの強さ → 0。0 になった刻みで種類が clear になる。
#   ・雨 → 雪：前半で雨が いまの強さ → 0、後半で雪が 0 → 1。前半と後半の長さは、強さの動く量で分ける。
#   ・同じ種類をもう一度：いまの強さ → 1。
#   ・移り変わりの途中で呼び直すと、その刻みの種類と強さから続ける（最初からやり直さない）。
#   ・変わり方は「ゆっくり始まりゆっくり終わる」（inout）。
# 強さは「始めの強さ・始めの刻み・終わりの刻み」からその刻みごとに計算し直す（小数の足し算を積み重ねない）。
#   そのため途中保存から読み直しても、同じ刻みなら同じ値になる。
extends RefCounted

const CLEAR := "clear"
const MAX_ID_BYTES := 64

var kind := CLEAR          # いまの種類（移り変わりの前半は、弱まっていく前の天気）
var strength := 0.0        # いまの強さ 0〜1
var at := 0                # 最後に step した刻み（物語の時計）
var from_kind := CLEAR     # 移り変わりを始めたときの種類
var from_strength := 0.0   # 移り変わりを始めたときの強さ
var target := CLEAR        # 移り変わり先の種類
var from_tick := 0         # 移り変わりの始まり
var mid_tick := 0          # 前半（弱まる）と後半（強まる）の境目
var to_tick := 0           # 移り変わりの終わり（from_tick と同じなら移り変わりなし）


# 戦闘の始めの天気。空の id は晴れ。晴れ以外は強さ 1 から始める。
func setup(id: String) -> void:
	var start := normalize(id)
	kind = start
	strength = 0.0 if start == CLEAR else 1.0
	at = 0
	from_kind = start
	from_strength = strength
	target = start
	from_tick = 0
	mid_tick = 0
	to_tick = 0


# 天気の id をそろえる。空は晴れ。
static func normalize(id: String) -> String:
	return CLEAR if id.strip_edges().is_empty() else id


# 天気の id として使える文字か（1〜64バイト、前後に空白なし）。
static func valid_id(id: Variant) -> bool:
	return id is String and not id.is_empty() and id == id.strip_edges() and id.to_utf8_buffer().size() <= MAX_ID_BYTES


# いまの刻み（at）から、ticks 刻みかけて id の天気へ移る。ticks が 0 以下ならすぐ変わる。
func change(id: String, ticks: int) -> void:
	var next := normalize(id)
	ticks = maxi(0, ticks)
	from_kind = kind
	from_strength = strength
	target = next
	from_tick = at
	if next == CLEAR:
		# 弱まるだけ。後半は無い。
		mid_tick = at + ticks
	elif kind == next or kind == CLEAR or strength <= 0.0:
		# 前半は無い。いまの強さ（別の天気からなら 0）から 1 へ。
		mid_tick = at
	else:
		# 前半で いまの強さ → 0、後半で 0 → 1。強さの動く量（strength と 1）の割合で時間を分ける。
		mid_tick = at + int(round(float(ticks) * strength / (strength + 1.0)))
	to_tick = at + ticks
	_update()


# 刻み t の状態にする（BattleSim が毎刻み、ギミックの開始条件を調べる前に呼ぶ）。
func step(t: int) -> void:
	at = t
	_update()


func transitioning() -> bool:
	return at < to_tick


func _update() -> void:
	if at >= to_tick:
		kind = target
		strength = 0.0 if target == CLEAR else 1.0
		return
	if at < mid_tick:
		# 前半：もとの天気が弱まる。
		kind = from_kind
		strength = from_strength * (1.0 - _ease(at - from_tick, mid_tick - from_tick))
		return
	# 後半：移り変わり先が強まる（同じ種類なら始めの強さから、別の種類なら 0 から）。
	kind = target
	var base := from_strength if from_kind == target else 0.0
	strength = base + (1.0 - base) * _ease(at - mid_tick, to_tick - mid_tick)


# ゆっくり始まりゆっくり終わる（keyframes.gd の inout と同じ式）。
static func _ease(done: int, total: int) -> float:
	if total <= 0:
		return 1.0
	var p := clampf(float(done) / float(total), 0.0, 1.0)
	return p * p * (3.0 - 2.0 * p)


# 途中保存の欄。強さは刻みから計算し直せるが、読み込みの照合に使うので一緒に残す。
func to_dict() -> Dictionary:
	return {"kind": kind, "strength": strength, "at": at, "from_kind": from_kind, "from_strength": from_strength,
		"target": target, "from_tick": from_tick, "mid_tick": mid_tick, "to_tick": to_tick}


# 途中保存の欄を確かめて読む。正しければ欄をそろえた表、正しくなければ null（読み込みを拒否する）。知らない欄は無視する。
static func read(saved: Variant) -> Variant:
	if not saved is Dictionary:
		return null
	for key: String in ["kind", "from_kind", "target"]:
		if not valid_id(saved.get(key)):
			return null
	for key: String in ["at", "from_tick", "mid_tick", "to_tick"]:
		var value: Variant = saved.get(key)
		if not value is int or value < 0 or value > 2000000000:
			return null
	for key: String in ["strength", "from_strength"]:
		var value: Variant = saved.get(key)
		if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0.0 or float(value) > 1.0:
			return null
	if not (saved.from_tick <= saved.mid_tick and saved.mid_tick <= saved.to_tick):
		return null
	return {"kind": saved.kind, "strength": float(saved.strength), "at": saved.at,
		"from_kind": saved.from_kind, "from_strength": float(saved.from_strength), "target": saved.target,
		"from_tick": saved.from_tick, "mid_tick": saved.mid_tick, "to_tick": saved.to_tick}


# read で確かめた表を入れる。
func from_dict(d: Dictionary) -> void:
	kind = d.kind
	strength = d.strength
	at = d.at
	from_kind = d.from_kind
	from_strength = d.from_strength
	target = d.target
	from_tick = d.from_tick
	mid_tick = d.mid_tick
	to_tick = d.to_tick
