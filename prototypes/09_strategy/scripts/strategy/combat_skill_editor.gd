# 戦略シナリオに技を保存し、選んだ人材の攻撃として使う。
extends AcceptDialog

const CastLua := preload("res://scripts/skill_cast_lua.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")

const Skill := preload("res://scripts/combat_skill.gd")
const VolleyFlight := preload("projectile_volley_preview.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RigArt := preload("res://scripts/motion_rig_art.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const Equipment := preload("scenario_equipment.gd")
const TargetPanel := preload("combat_skill_target_panel.gd")
const TargetField := preload("combat_skill_target_field.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")
const ClassicEditor := preload("classic_skill_editor.gd")
const HooksPanel := preload("res://scripts/strategy/combat_skill_hooks_panel.gd")
const SummonPanel := preload("res://scripts/strategy/combat_skill_summon_panel.gd")
# 新方式の戦闘の欄（#1581、BATTLE-VT-COMBAT.md §3〜§5）：威力の元 str・属性 attr・消費魔力 mp・状態 add・add_per。
#   [種類, 画面の名前]。保存は {"type": 種類, "pct": 数}。fixed は守りを引かない固定の量。
const VT_STR_CHOICES := [["attack", "攻撃"], ["magic", "魔力"], ["attack_magic", "攻撃＋魔力"],
	["attack_dext", "攻撃＋技量"], ["magic_dext", "魔力＋技量"], ["fixed", "固定の量"]]
# 威力の元の欄を出さない種類（ダメージを与えない技・原作式の技）。
const VT_FIELDS_SKIP := ["ally_buff", "summon_wave", "passive", "classic"]

# Row-major 3x5 digits at 2px per bit; no external texture or font needed.
const SKILL_BADGE_DIGITS := [
	0b111101101101111, 0b010110010010111, 0b111001111100111, 0b111001111001111,
	0b101101111001001, 0b111100111001111, 0b111100111101111, 0b111001010010010,
	0b111101111101111, 0b111101111001111,
]

signal edited

var scenario: Dictionary
var unit_defs: Dictionary
var _preview_caster_id := ""
var _classic_preview_editor: Control
var _effect_catalog: Dictionary
var _effect_choices: Array[String]
var _skills: ItemList
var _skill_badges: Dictionary[int, ImageTexture] = {}
var _duplicate_button: Button
var _delete_button: Button
var _preview_panel: VBoxContainer
var _show_hit_guide := false
var _people: OptionButton
var _notice: Label
var _settings: VBoxContainer
var _active := ""
var _volley_preview: VolleyTimeline
var _muzzle_preview: MuzzlePreview
var _muzzle_bone: LineEdit
var _muzzle_bones: OptionButton

const STRIKE_FIELDS := [
	["reach", "SkillReach", "射程（マス）", 0.05, 20.0],
	["radius", "SkillRadius", "当たりの半径（マス）", 0.05, 8.0],
	["hit_start", "SkillHitStart", "判定開始（秒）", 0.0, 10.0],
	["hit_end", "SkillHitEnd", "判定終了（秒）", 0.01, 10.0],
	["duration", "SkillDuration", "動作の長さ（秒）", 0.01, 10.0],
]
const PROJECTILE_FIELDS := [
	["reach", "SkillReach", "発射できる射程（マス）", 0.05, 20.0],
	["speed", "SkillShotSpeed", "弾の速さ（マス/秒）", 0.1, 120.0],
	["distance", "SkillShotDistance", "弾が飛べる総距離（マス）", 0.1, 120.0],
]
const PIERCING_HITS_FIELD := ["max_hits", "SkillShotMaxHits", "命中する上限（体）", 1.0, Skill.PIERCING_HITS_MAX, 1.0]
const BEAM_FIELDS := [
	["reach", "SkillReach", "射程（発射点から・マス）", 0.05, 20.0],
	["width", "SkillBeamWidth", "光線の幅（マス）", 0.05, Skill.BEAM_WIDTH_MAX],
	["forward", "SkillBeamForward", "発射点の前後（マス）", -Skill.BEAM_OFFSET_MAX, Skill.BEAM_OFFSET_MAX],
	["side", "SkillBeamSide", "発射点の左右（＋で右・マス）", -Skill.BEAM_OFFSET_MAX, Skill.BEAM_OFFSET_MAX],
]
const RICOCHET_BOUNCES_FIELD := ["max_bounces", "SkillRicochetBounces", "跳ね返る上限（回）", 0.0, Skill.RICOCHET_BOUNCES_MAX, 1.0]
const CHAIN_FIELDS := [
	PROJECTILE_FIELDS[0],
	PROJECTILE_FIELDS[1],
	["distance", "SkillShotDistance", "1区間の最大飛距離（マス）", 0.1, 120.0],
	["hop_range", "SkillChainHopRange", "次の敵を探す範囲（マス）", 0.05, 20.0],
	["max_hops", "SkillChainMaxHops", "最初の命中後に連鎖する上限（回）", 0.0, Skill.CHAIN_HOPS_MAX, 1.0],
]
const AREA_FIELDS := [
	["reach", "SkillReach", "対象を決める射程（マス）", 0.05, 20.0],
	["radius", "SkillRadius", "円の半径（マス）", 0.05, 8.0],
	["windup", "SkillWindup", "初回までの溜め（秒）", 0.01, 10.0],
	["pulse_count", "SkillPulseCount", "発動回数", 1.0, Skill.PULSE_COUNT_MAX, 1.0],
	["pulse_interval", "SkillPulseInterval", "発動の間隔（秒）", 0.10, 3.0],
]
const ARC_FIELDS := [
	AREA_FIELDS[0],
	AREA_FIELDS[1],
	["windup", "SkillWindup", "着弾までの飛行時間（秒）", 0.01, 10.0],
	["arc_height", "SkillArcHeight", "弧の高さ（段）", 1.0, 64.0],
]
const GROUND_FIELDS := [
	["reach", "SkillReach", "対象を決める射程（マス）", 0.05, 20.0],
	["radius", "SkillRadius", "残る範囲の半径（マス）", 0.25, 8.0],
	["duration", "SkillGroundDuration", "地面に残る時間（秒）", 0.1, 20.0],
	["interval", "SkillGroundInterval", "判定の間隔（秒）", 0.1, 5.0],
]
const ORBIT_FIELDS := [
	GROUND_FIELDS[0],
	["radius", "SkillRadius", "判定範囲の半径（マス）", 0.25, 8.0],
	["duration", "SkillGroundDuration", "周回する時間（秒）", 0.1, 20.0],
	GROUND_FIELDS[3],
	["orbit_radius", "SkillOrbitRadius", "周回の半径（マス）", 0.5, 12.0],
	["orbit_period", "SkillOrbitPeriod", "一周の時間（秒）", 0.2, 10.0],
]
const FIELD_DEFAULTS := {"pulse_count": 1, "pulse_interval": Skill.PULSE_INTERVAL_DEFAULT,
	"max_hits": Skill.PIERCING_HITS_DEFAULT, "max_bounces": Skill.RICOCHET_BOUNCES_DEFAULT,
	"max_hops": Skill.CHAIN_HOPS_DEFAULT}
const SUMMON_REACH_MAX := 20.0
const SUMMON_FIELDS := [
	["reach", "SkillReach", "発動を始める射程（マス）", 0.05, SUMMON_REACH_MAX],
	["windup", "SkillWindup", "発動までの溜め（秒）", 0.01, 10.0],
	["count", "SkillSummonCount", "一度に呼ぶ数（体）", 1.0, Skill.SUMMON_COUNT_MAX, 1.0],
	["alive_cap", "SkillSummonAliveCap", "同時に場に残る上限（体）", 1.0, Skill.SUMMON_ALIVE_MAX, 1.0],
]
const HEAL_FIELDS := [
	["reach", "SkillReach", "回復が届く射程（マス）", 0.05, 20.0],
	["amount", "SkillHealAmount", "回復量（体力）", 1.0, Skill.HEAL_AMOUNT_MAX],
]
const VOLLEY_FIELDS := [
	["windup", "SkillVolleyWindup", "発射までの溜め（秒）", 0.0, 10.0, 0.01],
	["shot_count", "SkillVolleyShotCount", "発射数（発）", 1.0, Skill.VOLLEY_SHOT_COUNT_MAX, 1.0],
	["shot_interval", "SkillVolleyShotInterval", "発射の間隔（秒）", 0.0, 5.0, 0.01],
	["recovery", "SkillVolleyRecovery", "連射終了後の硬直（秒）", 0.0, 10.0, 0.01],
	["move_percent", "SkillVolleyMovePercent", "発技中の移動速度（%）", 0.0, 100.0, 1.0],
	["launch_step", "SkillVolleyLaunchStep", "初弾の踏み込み・反動（マス）", -Skill.VOLLEY_LAUNCH_STEP_MAX, Skill.VOLLEY_LAUNCH_STEP_MAX, 0.1],
]
const PREVIEW_TICK_RATE := 30.0
const WINDOW_SETTINGS := "user://combat-skill-editor.cfg"
const DEFAULT_WINDOW := Vector2i(1420, 820)
const MINIMUM_WINDOW := Vector2i(980, 570)

class SkillPreview extends Control:
	signal seek_requested(seconds: float)

	const PULSE_RECENT_TICKS := 4
	const PULSE_TRACK_HEIGHT := 38.0
	const RICOCHET_MAP := Vector2(8.0, 5.0)
	const CHAIN_TARGETS := [Vector2(4, 0), Vector2(7, -1), Vector2(10, 1),
		Vector2(13, -1), Vector2(16, 1), Vector2(19, -1), Vector2(22, 1), Vector2(25, -1), Vector2(28, 0)]
	const HEAL_CASTER := 3
	const HEAL_LABELS := ["味方1", "味方2", "敵", "術者"]
	const HEAL_COLORS := [Color("#73dca1"), Color("#73dca1"), Color("#ee897f"), Color("#70a8e2")]
	const PIERCING_TARGET_RADIUS := 0.25
	const PIERCING_REHIT_TARGET_RADIUS := 0.75
	const PIERCING_REHIT_ORIGIN := Vector2(2.5, 4.5)
	const BEAM_TARGET_RADIUS := 0.25
	const BEAM_TARGETS := [Vector2(2, 0), Vector2(4, 0.75), Vector2(6, -1.5), Vector2(9.5, 0)]
	const HOMING_ORIGIN := Vector2(4.5, 5.5)
	const HOMING_TARGET_RADIUS := 0.35
	const BEAM_FIRE_FRAME := 1
	const ARC_ORIGIN := Vector2(3.5, 8.5)
	const ARC_RATE := 30
	const ARC_CASTERS := [1]
	var skill: Dictionary
	var unit_defs: Dictionary
	var buff_labels: Dictionary
	var time := 0.0
	var show_hit_guide := false
	var volley_target_invalid_tick := -1
	var volley_target_defeated := false
	var volley_preview_terrain := "flat"
	var arc_caster_defeat_frame := -1
	var _arc_battle: Object
	var _arc_key: Array = []
	var _arc_aim := Vector2.ZERO
	var _arc_history: Array[Dictionary] = []
	var _orbit_key: Array = []
	var _orbit_history: Array[Dictionary] = []
	var _orbit_pulse_times := PackedFloat64Array()
	var _volley_flight: VolleyFlight
	var _volley_flight_key: Array = []
	var volley_cooldown_ticks := 0
	var heal_health := PackedFloat64Array([40, 100, 40, 100])
	var heal_maxima := PackedFloat64Array([100, 100, 100, 100])
	var heal_gaps := PackedFloat64Array([2, 3, 2.5, 0])
	var heal_at_tick := 1
	var _heal_lua: CastLua
	var _heal_source := ""
	var _heal_problem := ""
	var beam_native: Object
	var _homing_inputs := Vector3.ZERO
	var _homing_flight: Dictionary
	var _piercing_flight := PackedFloat32Array()
	var _piercing_distances := PackedFloat64Array([0.0])
	var _piercing_rehit_key: Array = []
	var _piercing_rehit_battle: Object
	var _piercing_rehit_history: Array[Dictionary] = []
	var _piercing_rehit_hits := PackedInt32Array()
	var _piercing_rehit_past_target := false
	var active: bool:
		get:
			if skill.kind == "instant_beam":
				return beam_frame() == BEAM_FIRE_FRAME
			if skill.kind == "area_burst":
				return active_pulse >= 0
			if skill.kind == "summon_wave":
				return floori(time * PREVIEW_TICK_RATE + 0.0001) == windup_frame(float(skill.windup))
			if skill.kind == "ground_field":
				return int(ground_sample().hit) >= 0
			if skill.kind == "homing_shot":
				var flight := volley_flight_frame()
				return flight.hit_center != null if not flight.is_empty() else _homing_hits_now()
			if skill.kind == "fixed_strike":
				var tick := floori(time * PREVIEW_TICK_RATE + 1e-7)
				var window := strike_frames(skill)
				return tick >= window.x and tick <= window.y
			return false
	var active_pulse: int:
		get: return _matching_pulse(0)
	var recent_pulse: int:
		get: return _matching_pulse(PULSE_RECENT_TICKS)
	var piercing_hit_count: int:
		get:
			return piercing_sample(piercing_targets()).hits.size()

	# 通常の槍は戦闘側と同じ単精度で刻みに換算する。短い区間にも最低1コマはある。
	static func strike_frames(data: Dictionary) -> Vector2i:
		var ticks := Vector2(float(data.hit_start), float(data.hit_end)) * PREVIEW_TICK_RATE
		var first := ceili(ticks.x)
		var last := floori(ticks.y)
		if float(data.get("lunge", {}).get("distance", 0.0)) > 0.0:
			first = ceili(float(data.hit_start) * PREVIEW_TICK_RATE - 1e-7)
			last = floori(float(data.hit_end) * PREVIEW_TICK_RATE + 1e-7)
		return Vector2i(first, maxi(first, last))

	# 判定の印だけがクリックで移動できる。
	func _get_cursor_shape(at_position: Vector2) -> int:
		return CURSOR_POINTING_HAND if skill.kind in ["area_burst", "ground_field"] and _pulse_track().has_point(at_position) else CURSOR_ARROW

	func _ready() -> void:
		if skill.kind == "instant_beam" and ClassDB.class_has_method("BattleNative", "preview_beam_hits"):
			beam_native = ClassDB.instantiate("BattleNative")
		if skill.kind in ["area_burst", "ground_field"]:
			tooltip_text = "下の印を押すとその判定時刻へ移動"
			gui_input.connect(_seek_pulse)

	# 小数の誤差で発動が遅れないよう、戦闘側と同じ境目で数える。
	static func windup_frame(seconds: float) -> int:
		return maxi(1, ceili(seconds * PREVIEW_TICK_RATE - 1e-7))

	# 回数を省いた古い文書は1回のまま扱う。
	static func area_count(data: Dictionary) -> int:
		return clampi(int(data.get("pulse_count", FIELD_DEFAULTS.pulse_count)), 1, Skill.PULSE_COUNT_MAX)

	static func area_frame(data: Dictionary, pulse: int) -> int:
		return windup_frame(float(data.windup)
			+ float(pulse) * float(data.get("pulse_interval", FIELD_DEFAULTS.pulse_interval)))

	static func area_preview_duration(data: Dictionary) -> float:
		return float(area_frame(data, area_count(data) - 1)) / PREVIEW_TICK_RATE + 0.25

	# 時刻を前後させても、現在の刻みと発動の時刻だけで強調を決める。
	func _matching_pulse(lookback: int) -> int:
		if skill.get("kind") != "area_burst":
			return -1
		if skill.has("arc_height"):
			var frame_now := floori(time * PREVIEW_TICK_RATE + 0.0001)
			for offset: int in lookback + 1:
				var ago := frame_now - offset
				if ago >= 0 and not arc_frame(ago).impacts.is_empty():
					return 0
			return -1
		var frame := floori(time * PREVIEW_TICK_RATE + 0.0001)
		for i in range(area_count(skill) - 1, -1, -1):
			var since := frame - area_frame(skill, i)
			if since >= 0:
				return i if since <= lookback else -1
		return -1

	# 下見の印は、戦闘で判定が起こる刻みを秒に直して並べる。
	func pulse_times() -> PackedFloat64Array:
		var times := PackedFloat64Array()
		for i in area_count(skill):
			times.append(float(area_frame(skill, i)) / PREVIEW_TICK_RATE)
		return times

	# 初回は発生と同時。次からの時刻と消滅時刻は、別々に戦闘の刻みへ合わせる。
	static func ground_frame(data: Dictionary, pulse: int) -> int:
		return ceili(float(pulse) * float(data.interval) * PREVIEW_TICK_RATE - 1e-7)

	static func ground_preview_duration(data: Dictionary) -> float:
		return float(windup_frame(float(data.duration))) / PREVIEW_TICK_RATE + 0.25

	func ground_pulse_times() -> PackedFloat64Array:
		if skill.has("orbit_radius"):
			_sample_orbit()
			return _orbit_pulse_times
		var times := PackedFloat64Array()
		var expiry := windup_frame(float(skill.duration))
		var pulse := 0
		var tick := 0
		while tick < expiry:
			times.append(float(tick) / PREVIEW_TICK_RATE)
			pulse += 1
			tick = ground_frame(skill, pulse)
		return times

	# 時刻を戻しても、範囲・今の判定・残り時間は同じ値になる。
	func ground_sample() -> Dictionary:
		var tick := floori(time * PREVIEW_TICK_RATE + 0.0001)
		if skill.has("orbit_radius"):
			_sample_orbit()
			if _orbit_history.is_empty():
				return {"live": false, "hit": -1, "recent": -1, "left": 0.0}
			var last := _orbit_history.size() - 1
			return _orbit_history[mini(tick, last)].merged({"left": float(maxi(0, last - tick)) / PREVIEW_TICK_RATE})
		var expiry := windup_frame(float(skill.duration))
		var live := tick < expiry
		var pulse := floori((float(tick) / PREVIEW_TICK_RATE + 1e-7) / float(skill.interval))
		var since := tick - ground_frame(skill, pulse)
		return {"live": live, "hit": pulse if live and since == 0 else -1,
			"recent": pulse if live and since <= PULSE_RECENT_TICKS else -1,
			"left": float(maxi(0, expiry - tick)) / PREVIEW_TICK_RATE}

	func _pulse_track() -> Rect2:
		return Rect2(16.0, size.y - 27.0, maxf(1.0, size.x - 32.0), 21.0)

	# 目盛りを押すと一番近い発動に合わせ、狭い間隔でもその刻みを見せる。
	func _seek_pulse(event: InputEvent) -> void:
		if event is not InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
			return
		var line := _pulse_track()
		if not line.has_point(event.position):
			return
		var ground: bool = skill.kind == "ground_field"
		var length := ground_preview_duration(skill) if ground else area_preview_duration(skill)
		var at: float = (event.position.x - line.position.x) / line.size.x * length
		var closest := INF
		var hit_time := 0.0
		var times := ground_pulse_times() if ground else pulse_times()
		for due: float in times:
			var distance := absf(at - due)
			if distance < closest:
				closest = distance
				hit_time = due
		seek_requested.emit(hit_time)
		accept_event()

	# 過ぎた印と直前の印を別の明るさで描く。
	func _draw_pulse_track(frames: PackedFloat64Array, length: float, hitting: int, recent: int, expiry := -1.0) -> void:
		var line := _pulse_track()
		var start := Vector2(line.position.x, line.get_center().y)
		draw_line(start, start + Vector2(line.size.x, 0), Color("#526579"), 1.0)
		if expiry > 0:
			var end := start + Vector2(line.size.x * expiry / length, 0)
			draw_line(start, end, Color("#416c69"), 5.0)
			draw_line(end - Vector2(0, 7), end + Vector2(0, 7), Color("#c5deda"), 1.0)
		var cursor := start + Vector2(line.size.x * clampf(time / length, 0.0, 1.0), 0)
		draw_line(cursor - Vector2(0, 8), cursor + Vector2(0, 8), Color("#a9fff1"), 1.0)
		var marker_size := 2.5
		if expiry > 0 and frames.size() > 1:
			marker_size = clampf((frames[1] - frames[0]) / length * line.size.x * 0.33, 0.8, 2.5)
		for i in frames.size():
			var point := start + Vector2(line.size.x * frames[i] / length, 0)
			var ink := Color("#829bb3")
			if i == hitting:
				ink = Color("#ffefb6")
			elif i == recent:
				ink = Color("#ffc17c")
			elif frames[i] < time:
				ink = Color("#9b7658")
			draw_circle(point, 4.0 if i == hitting else marker_size, ink, true, -1.0, true)

	func _draw_hit_guide(origin: Vector2, center: Vector2, radius: float, hit_only := false) -> void:
		if not show_hit_guide:
			return
		var ink := Color("#ffe493") if active else Color("#9ba9bb")
		draw_circle(origin, 10.0, Color("#94c5fa"), false, 1.5, true)
		if not hit_only or active:
			draw_dashed_line(origin, center, Color(ink, 0.65), 1.0, 5.0)
			draw_circle(center, radius, ink, false, 2.0, true)
			for axis: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				draw_line(center + axis * (radius + 2.0), center + axis * (radius + 7.0), ink, 2.0, true)
		var label := "このコマに判定あり" if active else "このコマは判定なし"
		if active and skill.kind == "fixed_strike":
			label = "判定区間（命中は一度）"
		draw_string(get_theme_default_font(), Vector2(12.0, 21.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)

	# 本番と同じ地点指定を、平らな小さな戦場で一度だけ実行する。
	func _start_arc_preview() -> void:
		_arc_aim = ARC_ORIGIN + Vector2(float(skill.reach), 0)
		var board := Vector2i(ceili(_arc_aim.x + float(skill.radius)) + 4, 18)
		var target := _arc_aim if float(skill.reach) >= 0.25 else _arc_aim + Vector2(0, 0.3)
		var defeat := arc_caster_defeat_frame
		_arc_battle = _single_cast_battle(ARC_ORIGIN, target, _arc_aim, board, {}, {}, defeat >= 1)
		if defeat >= 1:
			# 下見の0コマが発射する1刻目。術者の足元だけに1刻みの危険を置く。
			_arc_battle.add_hazard({"shape": "circle", "center": ARC_ORIGIN, "radius": 0.04,
				"t0": defeat + 1, "t1": defeat + 2, "dps": 6000.0})

	# 飛行と周回の下見で共通の、使用者と静止した相手のいる戦場を作る。
	func _single_cast_battle(origin: Vector2, target: Vector2, aim: Vector2, board: Vector2i,
			cast_skill: Dictionary = {}, target_type: Dictionary = {}, reserve := false) -> Object:
		var heights := PackedInt32Array()
		var walk := PackedByteArray()
		var costs := PackedInt32Array()
		heights.resize(board.x * board.y)
		walk.resize(heights.size())
		costs.resize(heights.size())
		walk.fill(1)
		costs.fill(10)
		var battle: Object = ClassDB.instantiate("BattleNative")
		battle.set_map(board.x, board.y, heights, walk, costs, heights)
		battle.set_rules({"tick_rate": ARC_RATE, "damage_random": 0.0, "time_limit_sec": 1800})
		var caster: int = battle.add_unit_type(Skill.apply({
			"hp": 100, "atk": 10, "radius": 0.1, "speed": 0.0, "cooldown": 0.0}, skill if cast_skill.is_empty() else cast_skill))
		var idle: int = battle.add_unit_type({"hp": 100, "radius": 0.1, "speed": 0.0, "range": 0.0}.merged(target_type, true))
		battle.begin(9017)
		battle.add_squad(0, caster, origin, Vector2.RIGHT)
		battle.add_squad(1, idle, target, Vector2.LEFT)
		# 術者が倒れた後も戦闘が決着して弾が止まらないよう、離れた場所に味方を置く。
		if reserve:
			battle.add_squad(0, idle, Vector2(1.5, 15.5), Vector2.RIGHT)
		battle.finish_setup()
		battle.set_auto_team(0, false)
		battle.set_auto_team(1, false)
		battle.queue_person_skill_at(0, aim, -1)
		return battle

	# 古い戦闘ライブラリで落下弾を放物線として下見しない。
	func _arc_preview_available() -> bool:
		return ClassDB.class_has_method("BattleNative", "get_arc_shots") and (
			not skill.get("arc_drop", false) or ClassDB.class_has_method("BattleNative", "supports_arc_drop"))

	# UIの0コマは発射を行う戦闘の1刻目。戻したときは記録した状態を読む。
	func arc_frame(frame := -1) -> Dictionary:
		if not skill.has("arc_height") or not _arc_preview_available():
			return {"shots": PackedVector3Array(), "impacts": PackedFloat32Array(), "caster_alive": false}
		var key := [skill.reach, skill.radius, skill.windup, skill.arc_height, skill.get("arc_drop", false),
			arc_caster_defeat_frame]
		if _arc_battle == null or key != _arc_key:
			_arc_key = key
			_arc_history.clear()
			_start_arc_preview()
		var wanted := frame if frame >= 0 else floori(time * PREVIEW_TICK_RATE + 0.0001)
		while _arc_history.size() <= wanted:
			_arc_battle.step_author_lua(PackedByteArray(), Callable(), PackedByteArray(ARC_CASTERS), _allow_once)
			_arc_history.append({"shots": _arc_battle.get_arc_shots(), "impacts": _arc_battle.get_area_impacts(),
				"caster_alive": _arc_battle.get_alive()[0] != 0})
		return _arc_history[wanted]

	func _allow_once(_type: int, tick: int, _hp: float, _max_hp: float, _target_hp: Variant, _target_max: Variant) -> bool:
		return tick == 1

	func _draw_arc() -> void:
		var drop: bool = skill.get("arc_drop", false)
		if not _arc_preview_available():
			var kind := "落下弾" if drop else "放物線"
			draw_string(get_theme_default_font(), Vector2(14, 36), "この戦闘ライブラリでは%sを下見できません。" % kind)
			return
		var frame := floori(time * PREVIEW_TICK_RATE + 0.0001)
		var shown := arc_frame(frame)
		var floor_y := size.y - 56.0
		var origin := Vector2(44, floor_y)
		var reach := float(skill.reach)
		var radius := float(skill.radius)
		var scale_x := maxf(1.0, size.x - 100.0) / (reach + radius + 1.0)
		# 高さを変えても同じ目盛りで比べる。飛行済みとこれからの区間を分ける。
		var scale_z := maxf(1.0, floor_y - 26.0) / 64.0
		var landing := origin + Vector2(reach * scale_x, 0)
		for height: int in [0, 16, 32, 48, 64]:
			var y := floor_y - height * scale_z
			draw_line(Vector2(origin.x, y), Vector2(size.x - 24.0, y), Color("#344658"), 1.0)
			draw_string(get_theme_default_font(), Vector2(12, y + 4), str(height), HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var arrival := windup_frame(float(skill.windup))
		arc_frame(arrival)
		var path := PackedVector2Array()
		for i in range(arrival + 1):
			var samples: PackedVector3Array = _arc_history[i].shots
			if not samples.is_empty():
				path.append(origin + Vector2((samples[0].x - ARC_ORIGIN.x) * scale_x, -samples[0].z * scale_z))
			elif not _arc_history[i].impacts.is_empty():
				path.append(landing)
		if path.size() > 1:
			draw_polyline(path, Color("#526b80"), 1.5, true)
			var traveled := path.slice(0, mini(frame + 1, path.size()))
			if traveled.size() > 1:
				draw_polyline(traveled, Color("#73d6ea"), 2.0, true)
		draw_circle(origin, 5.0, Color("#70a8e2") if shown.caster_alive else Color("#d7726a"), true, -1.0, true)
		if not shown.caster_alive:
			draw_line(origin - Vector2(4, 4), origin + Vector2(4, 4), Color("#241c22"), 2.0, true)
			draw_line(origin + Vector2(-4, 4), origin + Vector2(4, -4), Color("#241c22"), 2.0, true)
		if drop and not path.is_empty():
			draw_circle(path[0], 4.0, Color("#73d6ea"), false, 1.5, true)
		draw_circle(landing, 5.0, Color("#e89d59"), false, 2.0, true)
		if not shown.shots.is_empty() and frame < path.size():
			draw_circle(path[frame], 5.0, Color("#a9fff1"), true, -1.0, true)
		var hitting := active_pulse
		if hitting >= 0 or show_hit_guide:
			var affected := float(shown.impacts[2]) if hitting >= 0 else radius
			var extent := affected * scale_x
			var edge := Vector2(maxf(16.0, landing.x - extent), floor_y)
			draw_line(edge, landing + Vector2(extent, 0), Color("#ffc17c") if hitting >= 0 else Color("#819bb6"), 4.0, true)
		var label := "判定終了"
		if hitting >= 0:
			label = "着弾　半径 %.2f マスに判定" % radius
		elif not shown.shots.is_empty():
			label = "落下中　着弾地点の真上" if drop else "弾が飛行中"
		if arc_caster_defeat_frame >= 1:
			label += "　｜　術者 " + ("生存" if shown.caster_alive else "戦闘不能")
		draw_string(get_theme_default_font(), Vector2(14, floor_y + 19), "%.2f 秒　%s" % [time, label])
		_draw_pulse_track(pulse_times(), area_preview_duration(skill), hitting, recent_pulse)

	# 設定が変わったときだけ一度発動し、実戦から各コマの中心と判定を読む。
	func _sample_orbit() -> void:
		if not ClassDB.class_has_method("BattleNative", "supports_orbiting_field"):
			return
		var key := [skill.reach, skill.radius, skill.duration, skill.interval, skill.orbit_radius, skill.orbit_period]
		if key == _orbit_key:
			return
		_orbit_key = key
		_orbit_history.clear()
		_orbit_pulse_times.clear()
		var origin := Vector2(22.5, 22.5)
		var battle := _single_cast_battle(origin, Vector2(2.5, 2.5), origin, Vector2i(45, 45))
		var caster_flags := PackedByteArray(ARC_CASTERS)
		var last_pulse := -PULSE_RECENT_TICKS - 1
		for frame: int in range(windup_frame(float(skill.duration)) + 2):
			battle.step_author_lua(PackedByteArray(), Callable(), caster_flags, _allow_once)
			var fields: PackedFloat32Array = battle.get_ground_fields()
			var impacts: PackedFloat32Array = battle.get_area_impacts()
			var live := not fields.is_empty()
			var hit := -1
			if live and not impacts.is_empty():
				hit = _orbit_pulse_times.size()
				_orbit_pulse_times.append(float(frame) / PREVIEW_TICK_RATE)
				last_pulse = frame
			var recent := _orbit_pulse_times.size() - 1 if live and frame - last_pulse <= PULSE_RECENT_TICKS else -1
			_orbit_history.append({"live": live, "hit": hit, "recent": recent,
				"origin": battle.get_positions()[0], "center": Vector2(fields[1], fields[2]) if live else origin,
				"radius": fields[3] if live else 0.0})
			if not live:
				break

	# 使用者と動く判定範囲を上から見せ、実戦の判定時刻をコマ送りの帯に重ねる。
	func _draw_orbit() -> void:
		if not ClassDB.class_has_method("BattleNative", "supports_orbiting_field"):
			draw_string(get_theme_default_font(), Vector2(14, 36), "この戦闘ライブラリでは周回する技を下見できません。")
			return
		var shown := ground_sample()
		var height := size.y - PULSE_TRACK_HEIGHT
		var center := Vector2(size.x * 0.5, (height - 25.0) * 0.5)
		var radius := float(skill.orbit_radius)
		var units_to_px := maxf(1.0, minf(size.x - 50.0, height - 60.0)) / (2.0 * (radius + float(skill.radius)))
		draw_arc(center, radius * units_to_px, 0.0, TAU, 72, Color("#526b80"), 1.5, true)
		draw_circle(center, 5.0, Color("#70a8e2"), true, -1.0, true)
		var font := get_theme_default_font()
		draw_string(font, center + Vector2(8, -8), "使用者", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a9ccef"))
		var label := "周回する範囲が消滅"
		if shown.live:
			var field_center := center + (Vector2(shown.center) - Vector2(shown.origin)) * units_to_px
			var extent := float(shown.radius) * units_to_px
			var ink := Color("#ffe493") if int(shown.hit) >= 0 else Color("#89d8c3")
			draw_circle(field_center, extent, Color(ink, 0.24), true, -1.0, true)
			draw_circle(field_center, extent, ink, false, 2.0, true)
			draw_circle(field_center, 3.0, ink, true, -1.0, true)
			_draw_hit_guide(center, field_center, extent)
			label = "第%d回　判定あり" % (int(shown.hit) + 1) if int(shown.hit) >= 0 else "使用者の周りを移動中"
			label += "　残り %.2f 秒" % float(shown.left)
		draw_string(font, Vector2(12, height - 9), "%.2f 秒　%s" % [time, label])
		var expiry := float(_orbit_history.size() - 1) / PREVIEW_TICK_RATE
		_draw_pulse_track(_orbit_pulse_times, ground_preview_duration(skill), shown.hit, shown.recent, expiry)

	# 狙った点と半径は、最初の溜めから最後の発動まで同じ場所に残す。
	func _draw_area(origin: Vector2) -> void:
		var reach := float(skill.reach)
		var radius := float(skill.radius)
		var height := size.y - PULSE_TRACK_HEIGHT
		origin.y = height * 0.5
		var scale := minf((size.x - 88.0) / (maxf(reach, radius) + radius), (height - 34.0) / (2.0 * radius))
		origin.x = maxf(origin.x, 16.0 + (radius - reach) * scale)
		var target := origin + Vector2(reach * scale, 0.0)
		var frame := floori(time * PREVIEW_TICK_RATE + 0.0001)
		var count := area_count(skill)
		var waiting := frame < area_frame(skill, 0)
		var finished := frame > area_frame(skill, count - 1)
		var hitting := active_pulse
		var recent := recent_pulse
		var marked := recent >= 0 and count > 1
		var ring := Color("#ffc17c") if not finished or marked else Color("#718195")
		draw_dashed_line(origin, target, Color("#718195"), 1.0)
		draw_circle(origin, 6.0, Color("#70a8e2"))
		draw_circle(target, radius * scale, Color(ring, 0.48 if hitting >= 0 else (0.25 if marked else 0.14)), true, -1.0, true)
		draw_circle(target, radius * scale, ring, false, 2.0, true)
		draw_line(target - Vector2(4, 0), target + Vector2(4, 0), ring, 1.0)
		draw_line(target - Vector2(0, 4), target + Vector2(0, 4), ring, 1.0)
		_draw_hit_guide(origin, target, radius * scale)
		var label := "判定終了"
		if hitting >= 0:
			label = "第%d回　円内の敵に命中" % (hitting + 1)
		elif waiting:
			label = "中心を固定して溜める"
		elif not finished:
			label = "次の発動待ち"
		draw_string(get_theme_default_font(), Vector2(12, height - 9),
			"%.2f 秒　全%d回　%s" % [time, count, label])
		_draw_pulse_track(pulse_times(), area_preview_duration(skill), hitting, recent)

	# 発動後の中心を固定し、消滅までの帯と判定の時刻を同じ下見に出す。
	func _draw_ground(origin: Vector2) -> void:
		var reach := float(skill.reach)
		var radius := float(skill.radius)
		var height := size.y - PULSE_TRACK_HEIGHT
		var drawing_height := height - 22.0
		origin.y = drawing_height * 0.5
		var scale := minf((size.x - 88.0) / (maxf(reach, radius) + radius),
			(drawing_height - 16.0) / (2.0 * radius))
		origin.x = maxf(origin.x, 16.0 + (radius - reach) * scale)
		var center := origin + Vector2(reach * scale, 0.0)
		var shown := ground_sample()
		var ink := Color("#89d8c3")
		var expiry := float(windup_frame(float(skill.duration))) / PREVIEW_TICK_RATE
		draw_dashed_line(origin, center, Color("#718195"), 1.0)
		draw_circle(origin, 6.0, Color("#70a8e2"))
		if shown.live:
			var strength := 0.12 + 0.16 * float(shown.left) / expiry
			if int(shown.recent) >= 0:
				strength += 0.16
			draw_circle(center, radius * scale, Color(ink, strength), true, -1.0, true)
			draw_circle(center, radius * scale, ink, false, 2.0, true)
		draw_line(center - Vector2(4, 0), center + Vector2(4, 0), ink, 1.0)
		draw_line(center - Vector2(0, 4), center + Vector2(0, 4), ink, 1.0)
		_draw_hit_guide(origin, center, radius * scale)
		var label := "範囲が消滅"
		if shown.live and int(shown.hit) >= 0:
			label = "第%d回　範囲内の敵に判定　残り %.2f 秒" % [int(shown.hit) + 1, shown.left]
		elif shown.live:
			label = "発動した場所に範囲が残る　残り %.2f 秒" % shown.left
		draw_string(get_theme_default_font(), Vector2(12, height - 9), "%.2f 秒　%s" % [time, label])
		draw_string(get_theme_default_font(), Vector2(size.x - 171.0, height - 9.0),
			"帯：残る時間　点：判定", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a1c1bf"))
		_draw_pulse_track(ground_pulse_times(), ground_preview_duration(skill), shown.hit, shown.recent, expiry)

	# 戦闘と同じく、最初の溜めからの絶対時刻を刻みに切り上げる。
	static func volley_release_tick(data: Dictionary, index: int) -> int:
		return ceili((float(data.windup) + index * float(data.shot_interval)) * PREVIEW_TICK_RATE - 1e-7)

	static func volley_recovery_ticks(data: Dictionary) -> int:
		return ceili(float(data.recovery) * PREVIEW_TICK_RATE - 1e-7)


	# 攻撃間隔は、硬直と異なり実戦の単精度の残り秒から毎刻み引く。
	static func volley_cooldown_frames(seconds: float) -> int:
		var step := _single(1.0 / PREVIEW_TICK_RATE)
		var remaining := _single(seconds)
		var ticks := 0
		while remaining > 0.0:
			remaining = _single(remaining - step)
			ticks += 1
		return ticks

	func volley_shot_times() -> PackedFloat64Array:
		var times := PackedFloat64Array()
		if skill.has("projectile_volley"):
			var data: Dictionary = skill.projectile_volley
			for index in int(data.shot_count):
				times.append(float(volley_release_tick(data, index)) / PREVIEW_TICK_RATE)
		return times

	# 進めても戻しても、同じ刻みでは最後に発射した弾と発射数は同じ。
	func volley_state() -> Dictionary:
		if not skill.has("projectile_volley"):
			return {"phase": "legacy", "age": time, "fired": 1}
		var data: Dictionary = skill.projectile_volley
		var count := int(data.shot_count)
		var latest := volley_release_tick(data, 0)
		var recovery_start := volley_release_tick(data, count - 1)
		var cancel_tick := -1
		var frame := floori(time * PREVIEW_TICK_RATE + 0.0001)
		var fired := 0
		for index in count:
			var incoming := volley_release_tick(data, index)
			if volley_target_invalid_tick >= 0 and incoming >= volley_target_invalid_tick:
				cancel_tick = incoming
				recovery_start = incoming
				break
			if incoming <= frame:
				fired += 1
				latest = incoming
		var end := recovery_start + volley_recovery_ticks(data)
		var ready := maxi(end, recovery_start + volley_cooldown_ticks)
		var canceled := cancel_tick >= 0 and frame >= cancel_tick
		var phase := "windup" if fired == 0 else "burst"
		if canceled or fired == count:
			phase = "recovery" if frame < end else "finished"
		var age := float(frame - latest) / PREVIEW_TICK_RATE
		return {"phase": phase, "age": age if fired > 0 else minf(-1.0 / PREVIEW_TICK_RATE, age),
			"fired": fired, "cancel_tick": cancel_tick, "canceled": canceled,
			"recovery_start": float(recovery_start) / PREVIEW_TICK_RATE,
			"recovery_end": float(end) / PREVIEW_TICK_RATE, "reuse_ready_at": float(ready) / PREVIEW_TICK_RATE,
			"waiting_for_reuse": frame >= end and frame < ready}


	func volley_target_is_invalid() -> bool:
		return (skill.has("projectile_volley") and volley_target_invalid_tick >= 0
			and floori(time * PREVIEW_TICK_RATE + 0.0001) >= volley_target_invalid_tick)

	func _projectile_age() -> float:
		return float(volley_state().age)

	# 戦闘の単精度の演算結果を次の刻みに渡す。
	static func _single(value: float) -> float:
		return Vector2(value, 0).x

	# 静止した相手への下見。fly_toward と同じく、各刻みで現在の座標と残距離を更新する。
	static func homing_flight(data: Dictionary, miss := false, hit_case := false) -> Dictionary:
		var reach := minf(float(data.reach), float(data.distance)) if hit_case else float(data.reach)
		if miss:
			# 発射は射程内で成立し、最初の飛行刻みまでに標的が離れた例。
			reach = maxf(reach, float(data.distance) + HOMING_TARGET_RADIUS + 1.0)
		var target := HOMING_ORIGIN + Vector2(reach, 0)
		var point := HOMING_ORIGIN
		var left := _single(float(data.distance))
		var step := _single(_single(float(data.speed)) * _single(1.0 / PREVIEW_TICK_RATE))
		var positions := PackedFloat32Array([0.0])
		while left > 0.0 and step > 0.0:
			var direction := target - point
			var center := direction.length()
			var gap := maxf(0.0, _single(center - _single(HOMING_TARGET_RADIUS)))
			var travel := minf(left, step)
			if gap <= travel:
				positions.append(point.x - HOMING_ORIGIN.x + gap)
				return {"positions": positions, "hit": positions.size() - 1}
			var next := point + direction * (travel / center)
			if next == point:
				break
			point = next
			positions.append(point.x - HOMING_ORIGIN.x)
			left = _single(left - travel)
		return {"positions": positions, "hit": -1, "end": positions.size() - 1}

	func _current_homing_flight() -> Dictionary:
		var miss: bool = followup_preview_range_end or impact_followup.get("trigger", "hit") == "range_end"
		var reach := minf(float(skill.reach), float(skill.distance)) if followup_preview_hit else float(skill.reach)
		var inputs := Vector3(-reach if miss else reach, float(skill.speed), float(skill.distance))
		if _homing_flight.is_empty() or _homing_inputs != inputs:
			_homing_flight = homing_flight(skill, miss, followup_preview_hit)
			_homing_inputs = inputs
		return _homing_flight

	static func followup_start_frame(hit: int, followup: Dictionary) -> int:
		if hit < 0:
			return -1
		return hit + (windup_frame(float(followup.delay)) if float(followup.delay) > 0.0 else 0)

	var impact_followup: Dictionary = {}
	var flight_followup: Dictionary = {}
	var resolved_followups: Dictionary = {}
	var followup_preview_range_end := false
	var followup_preview_hit := false

	func followup_state() -> Dictionary:
		if impact_followup.is_empty():
			return {}
		var flight := _current_homing_flight()
		var trigger_frame := int(flight.get("end", -1)) if impact_followup.get("trigger", "hit") == "range_end" else int(flight.hit)
		var first := followup_start_frame(trigger_frame, impact_followup)
		if first < 0:
			return {}
		var frame := floori(time * PREVIEW_TICK_RATE + 0.0001)
		var delay := float(impact_followup.delay)
		var delay_frames := windup_frame(delay) if delay > 0.0 else 0
		var duration := windup_frame(float(impact_followup.field.duration))
		var volley: Dictionary = skill.get("projectile_volley", {})
		var active := 0
		var pending := 0
		for index in int(volley.get("shot_count", 1)):
			var release := volley_release_tick(volley, index) if not volley.is_empty() else 0
			var start := release + first
			if frame >= start and frame < start + duration:
				active += 1
			elif frame < start and frame >= start - delay_frames:
				pending += 1
		return {"active": active, "pending": pending}

	# 発射コマと終了コマは周期から除く。各弾の発射コマを起点にする。
	func flight_followup_centers() -> PackedFloat32Array:
		var centers := PackedFloat32Array()
		if flight_followup.is_empty():
			return centers
		var path := _current_homing_flight()
		var positions: PackedFloat32Array = path.positions
		var interval := float(flight_followup.interval) * PREVIEW_TICK_RATE
		var duration := windup_frame(float(flight_followup.field.duration))
		var frame := floori(time * PREVIEW_TICK_RATE + 0.0001)
		var volley: Dictionary = skill.get("projectile_volley", {})
		for index in int(volley.get("shot_count", 1)):
			var release := volley_release_tick(volley, index) if not volley.is_empty() else 0
			var age := frame - release
			var first := maxi(1, 1 + floori((age - duration + 1e-7) / interval))
			var last := floori((mini(positions.size() - 2, age) + 1e-7) / interval)
			for occurrence in range(first, last + 1):
				var pulse := ceili(occurrence * interval - 1e-7)
				centers.append(positions[pulse])
		return centers

	# 後続の弾を発射した後でも、先に撃った弾の着弾コマは残る。
	func _homing_hits_now() -> bool:
		var travel := int(_current_homing_flight().hit)
		if travel < 0:
			return false
		var tick := floori(time * PREVIEW_TICK_RATE + 1e-7)
		var volley: Dictionary = skill.get("projectile_volley", {})
		if volley.is_empty():
			return tick == travel
		for i in int(volley.shot_count):
			if tick == volley_release_tick(volley, i) + travel:
				return true
		return false

	func _draw_homing(origin: Vector2) -> void:
		var reach := float(skill.reach)
		var distance := float(skill.distance)
		var splash: Dictionary = skill.get("impact_splash", {})
		var radius := float(splash.get("radius", 0.0))
		var field: Dictionary = impact_followup.get("field", {})
		var field_radius := float(field.get("radius", 0.0))
		var flight_radius := float(flight_followup.get("field", {}).get("radius", 0.0))
		var outer_radius := maxf(maxf(radius, field_radius), flight_radius)
		var miss: bool = followup_preview_range_end or impact_followup.get("trigger", "hit") == "range_end"
		if miss:
			reach = maxf(reach, distance + HOMING_TARGET_RADIUS + 1.0)
		elif followup_preview_hit:
			reach = minf(reach, distance)
		var step := (size.x - 88.0) / maxf(4.0, maxf(reach + outer_radius, distance))
		if outer_radius > 0.0:
			step = minf(step, (size.y - 38.0) / (2.0 * outer_radius))
			origin.x = maxf(origin.x, 10.0 + (outer_radius - reach) * step)
		var target := origin + Vector2(reach * step, 0)
		var limit := origin + Vector2(distance * step, 0)
		# 戦闘で普段使う毎秒30刻みで、下見の弾も1コマずつ進む。
		var age := _projectile_age()
		var frames := floori(age * PREVIEW_TICK_RATE + 0.0001)
		var flight := _current_homing_flight()
		var positions: PackedFloat32Array = flight.positions
		if miss and frames <= 0:
			target.x = origin.x + float(skill.reach) * step
		var traveled := positions[clampi(frames, 0, positions.size() - 1)]
		draw_dashed_line(origin, limit, Color("#526579"), 2.0)
		draw_circle(origin, 6.0, Color("#70a8e2"))
		draw_circle(target, 7.0, Color("#e89d59"), false, 2.0)
		draw_line(limit + Vector2(0, -11), limit + Vector2(0, 11), Color("#70839a"), 2.0)
		var status := "発射" if age == 0.0 else "飛行中"
		if age < 0.0:
			status = "溜め"
		elif int(flight.hit) >= 0 and frames >= int(flight.hit):
			status = "着弾後"
		elif frames >= positions.size() - 1:
			status = "飛距離を使い切り消失"
		else:
			draw_circle(origin + Vector2(traveled * step, 0), 4.0, Color("#a9fff1"))
		if active:
			status = "命中"
			if radius > 0.0:
				draw_circle(target, radius * step, Color("#dc855042"))
				draw_circle(target, radius * step, Color("#e89d59"), false, 1.5, true)
				status = "命中・周囲に威力 %.0f%%" % float(splash.power)
			draw_circle(origin + Vector2(positions[-1] * step, 0), 4.0, Color("#ffe59b"))
		var trails := flight_followup_centers()
		for offset in trails:
			var center := origin + Vector2(offset * step, 0)
			draw_circle(center, flight_radius * step, Color("#e9b65b35"))
			draw_circle(center, flight_radius * step, Color("#f4c77d"), false, 1.5, true)
		if not trails.is_empty():
			status += "　飛行中の設置 %d 件" % trails.size()
		var next := followup_state()
		if int(next.get("active", 0)) > 0:
			var field_center := limit if miss else target
			draw_circle(field_center, field_radius * step, Color("#50c7b444"))
			draw_circle(field_center, field_radius * step, Color("#78e4d2"), false, 2.0, true)
			status += "　設置技 %d 件" % int(next.active)
		if int(next.get("pending", 0)) > 0:
			status += "　発動待ち %d 件" % int(next.pending)
		_draw_hit_guide(origin, target, (radius if radius > 0.0 else HOMING_TARGET_RADIUS) * step)
		draw_string(get_theme_default_font(), Vector2(12, size.y - 9),
			"%s　%.2f 秒　%s" % ["発射後に標的が離れた例" if miss else "静止した相手で下見", time, status])

	# 標的の例を飛距離内に並べる。最初の標的は狙える射程内に置く。
	func piercing_marks() -> PackedFloat64Array:
		var count := int(skill.get("max_hits", Skill.PIERCING_HITS_DEFAULT))
		var distance := float(skill.distance)
		var first := minf(float(skill.reach), distance / float(count + 1))
		var spacing := (distance - first) / float(count)
		var marks := PackedFloat64Array()
		for i in count:
			marks.append(first + float(i) * spacing)
		return marks

	# 下見に並べる敵は右向きの弾に対して静止し、当たり半径もそろえる。
	func piercing_targets() -> PackedVector2Array:
		if skill.has("rehit_distance"):
			return PackedVector2Array([Vector2(minf(float(skill.reach), float(skill.distance) * 0.35), 0)])
		var targets := PackedVector2Array()
		for mark: float in piercing_marks():
			targets.append(Vector2(mark, 0))
		return targets

	# 戦闘が各刻みで足す距離を保つ。行き戻りの下見では計算済みの刻みを使う。
	func _piercing_traveled(frame: int) -> float:
		var flight := PackedFloat32Array([skill.speed, skill.distance])
		if flight != _piercing_flight:
			_piercing_flight = flight
			_piercing_distances.resize(1)
		var limit := float(flight[1])
		var step := float(flight[0]) / PREVIEW_TICK_RATE
		var traveled := _piercing_distances[-1]
		while _piercing_distances.size() <= frame and traveled < limit:
			traveled = minf(limit, traveled + step)
			_piercing_distances.append(traveled)
		return _piercing_distances[mini(frame, _piercing_distances.size() - 1)]

	# 始点から現在位置までに、右向きの弾が円の縁へ触れた順で標的を返す。
	func piercing_sample(targets: PackedVector2Array) -> Dictionary:
		var age := _projectile_age()
		var frame := maxi(0, floori(age * PREVIEW_TICK_RATE + 0.0001))
		if skill.has("rehit_distance"):
			return _piercing_rehit_sample(targets[0], age, frame)
		var traveled := _piercing_traveled(frame)
		var hits := PackedInt32Array()
		if frame > 0:
			var contacts: Array[Array] = []
			for id in targets.size():
				var target := targets[id]
				var square := PIERCING_TARGET_RADIUS * PIERCING_TARGET_RADIUS - target.y * target.y
				if square < 0.0:
					continue
				var half := sqrt(square)
				var contact := maxf(0.0, target.x - half)
				if target.x + half >= 0.0 and contact <= traveled:
					contacts.append([contact, id])
			contacts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
			for i in mini(contacts.size(), int(skill.get("max_hits", Skill.PIERCING_HITS_DEFAULT))):
				hits.append(contacts[i][1])
		return {"age": age, "traveled": traveled, "hits": hits}

	# 慣例の標的例とは別に、再命中は一発だけの試戦から本物の命中通知を読む。
	func _piercing_rehit_sample(target: Vector2, age: float, frame: int) -> Dictionary:
		if age < 0.0 or not ClassDB.class_has_method("BattleNative", "supports_piercing_rehit"):
			return {"age": age, "traveled": 0.0, "hits": PackedInt32Array(), "hits_now": PackedInt32Array(), "flying": false}
		var key := [skill, target]
		if _piercing_rehit_key != key:
			_piercing_rehit_key = key.duplicate(true)
			_piercing_rehit_history.clear()
			_piercing_rehit_hits.clear()
			_piercing_rehit_past_target = false
			var shot := skill.duplicate(true)
			shot.erase("projectile_volley")
			var origin := PIERCING_REHIT_ORIGIN
			var board := Vector2i(ceili(origin.x + float(skill.distance)) + 4, 10)
			_piercing_rehit_battle = _single_cast_battle(origin, origin + target, origin + target, board, shot,
				{"hp": 10000, "radius": PIERCING_REHIT_TARGET_RADIUS})
		var casters := PackedByteArray(ARC_CASTERS)
		while _piercing_rehit_battle != null and _piercing_rehit_history.size() <= frame:
			_piercing_rehit_battle.step_author_lua(PackedByteArray(), Callable(), casters, _allow_once)
			var shots: PackedFloat32Array = _piercing_rehit_battle.get_piercing_shots()
			var events: PackedFloat32Array = _piercing_rehit_battle.get_events()
			var hits_now := PackedInt32Array()
			for i: int in range(0, events.size(), 5):
				# HIT 通知の種類、使用者、静止した標的を照合する。
				if int(events[i]) == 0 and int(events[i + 1]) == 0 and int(events[i + 2]) == 1:
					hits_now.append(0)
			_piercing_rehit_hits.append_array(hits_now)
			var flying := not shots.is_empty()
			var traveled := float(shots[0]) - PIERCING_REHIT_ORIGIN.x if flying else 0.0
			_piercing_rehit_history.append({"traveled": traveled,
				"hits": _piercing_rehit_hits.duplicate(), "hits_now": hits_now, "flying": flying})
			# 唯一の静止標的を抜けたら、その先の飛距離にだけ既存の刻み計算を使う。
			if flying and traveled > target.x + PIERCING_REHIT_TARGET_RADIUS:
				var target_x: float = _piercing_rehit_battle.get_positions()[1].x
				_piercing_rehit_past_target = shots[0] > target_x + PIERCING_REHIT_TARGET_RADIUS + 0.001
			if not flying or _piercing_rehit_past_target:
				_piercing_rehit_battle = null
		var last := _piercing_rehit_history.size() - 1
		var sample := _piercing_rehit_history[mini(frame, last)].merged({"age": age})
		if frame > last:
			sample.hits_now = PackedInt32Array()
			if _piercing_rehit_past_target:
				sample.traveled = _piercing_traveled(frame)
				sample.flying = sample.traveled < _piercing_flight[1]
		return sample

	# 30刻みで、発動の前・発動・発動後を切り替える。
	func beam_frame() -> int:
		return roundi(time * PREVIEW_TICK_RATE)

	# 発射点の指定は右向きの使用者を基準に表示する。
	func beam_origin() -> Vector2:
		return Vector2(skill.projectile_muzzle.forward, skill.projectile_muzzle.side)

	# 実戦と同じ式を読み、発動コマだけ命中した標的の番号を返す。
	func beam_hit_ids() -> PackedInt32Array:
		if not active or beam_native == null:
			return PackedInt32Array()
		var start := beam_origin()
		return beam_native.preview_beam_hits(start, start + Vector2(float(skill.reach), 0),
			float(skill.width), PackedVector2Array(BEAM_TARGETS), BEAM_TARGET_RADIUS)

	# 発射点と丸い両端を含む範囲を真上から描き、命中した標的を光らせる。
	func _draw_beam() -> void:
		var start := beam_origin()
		var reach := float(skill.reach)
		var radius := float(skill.width) * 0.5
		var min_x := minf(0.0, start.x - radius)
		var max_x := maxf(BEAM_TARGETS[-1].x + BEAM_TARGET_RADIUS, start.x + reach + radius)
		var min_y := minf(-1.5 - BEAM_TARGET_RADIUS, start.y - radius)
		var max_y := maxf(0.75 + BEAM_TARGET_RADIUS, start.y + radius)
		var pixels_per_tile := minf((size.x - 40.0) / (max_x - min_x), (size.y - 44.0) / (max_y - min_y))
		var center := Vector2(size.x * 0.5, (size.y - 20.0) * 0.5)
		var caster := center - Vector2(min_x + max_x, min_y + max_y) * (pixels_per_tile * 0.5)
		var from := caster + start * pixels_per_tile
		var to := from + Vector2(reach * pixels_per_tile, 0)
		var ink := Color("#69d9ef") if active else Color("#31495d")
		var wide := radius * pixels_per_tile
		draw_line(from, to, ink, wide * 2.0)
		draw_circle(from, wide, ink, true, -1, true)
		draw_circle(to, wide, ink, true, -1, true)
		draw_line(from, to, Color("#deffff") if active else Color("#7594a7"), 1.0, true)
		draw_circle(caster, 4.0, Color("#70a8e2"), true, -1, true)
		draw_circle(from, 5.5, Color("#9df1ff"), false, 1.5, true)
		var hits := beam_hit_ids()
		for i in BEAM_TARGETS.size():
			var hit := i in hits
			draw_circle(caster + BEAM_TARGETS[i] * pixels_per_tile, maxf(2.0, BEAM_TARGET_RADIUS * pixels_per_tile),
				Color("#ffd78b") if hit else Color("#c6cdd7"), hit, -1.0 if hit else 1.0, true)
		var status: String = ["発動前", "発動　命中 %d 体" % hits.size(), "発動後"][clampi(beam_frame(), 0, 2)]
		if active and beam_native == null:
			status = "この環境では命中判定の下見を利用できません"
		draw_string(get_theme_default_font(), Vector2(12, size.y - 9),
			"%d コマ　%s　○ 発射点　（静止した標的）" % [beam_frame(), status])

	# 射程と飛距離を別の印にし、通った標的は時刻に応じて明るくする。
	func _draw_piercing(origin: Vector2) -> void:
		var rehit := skill.has("rehit_distance")
		if rehit and not ClassDB.class_has_method("BattleNative", "supports_piercing_rehit"):
			draw_string(get_theme_default_font(), Vector2(14, 36), "この戦闘ライブラリでは貫通弾の再命中を下見できません。")
			return
		var reach := float(skill.reach)
		var distance := float(skill.distance)
		var step := (size.x - 88.0) / maxf(4.0, maxf(reach, distance))
		var aim := origin + Vector2(reach * step, 0)
		var limit := origin + Vector2(distance * step, 0)
		var targets := piercing_targets()
		var sample := piercing_sample(targets)
		var traveled: float = sample.traveled
		var hits: PackedInt32Array = sample.hits
		var radius := clampf((distance - targets[0].x) * step / float(targets.size()) * 0.34, 1.0, 6.0)
		if rehit:
			radius = minf(PIERCING_REHIT_TARGET_RADIUS * step, size.y * 0.25)
		draw_dashed_line(origin, limit, Color("#526579"), 2.0)
		draw_circle(origin, 6.0, Color("#70a8e2"))
		draw_line(aim - Vector2(0, 25), aim - Vector2(0, 12), Color("#e89d59"), 2.0)
		draw_line(limit + Vector2(0, 12), limit + Vector2(0, 25), Color("#70a8e2"), 2.0)
		for i in targets.size():
			var point := origin + targets[i] * step
			var hit := i in hits
			if rehit:
				var hits_now: PackedInt32Array = sample.hits_now
				var ink := Color("#ffd78b") if i in hits_now else Color("#828e9b")
				draw_circle(point, radius, ink, false, 1.5, true)
				if hit:
					draw_circle(point, radius, Color(ink, 0.24), true, -1.0, true)
			else:
				draw_circle(point, radius, Color("#ffd78b") if hit else Color("#828e9b"),
					hit, -1.0 if hit else 1.2, true)
		var age: float = sample.age
		var status := "発射" if age == 0.0 else "直進中"
		var hit_limit := int(skill.get("max_hits", Skill.PIERCING_HITS_DEFAULT)) if rehit else targets.size()
		var flying: bool = sample.flying if rehit else traveled < _piercing_flight[1]
		if age < 0.0:
			status = "溜め"
		elif hits.size() == hit_limit:
			status = "上限に達して消失"
		elif not flying:
			status = "飛距離を使い切り消失"
		else:
			var tip := origin + Vector2(traveled * step + 5.0, 0)
			draw_line(tip - Vector2(13, 0), tip, Color("#a9fff1"), 2.0)
			draw_line(tip - Vector2(5, -4), tip, Color("#a9fff1"), 2.0)
			draw_line(tip - Vector2(5, 4), tip, Color("#a9fff1"), 2.0)
		var font := get_theme_default_font()
		if rehit and not sample.hits_now.is_empty():
			status += "・このコマに命中"
		draw_string(font, Vector2(12, 19), "上の印：発射の射程　下の印：飛距離　丸：標的の例")
		var count_unit := "回" if rehit else "体"
		draw_string(font, Vector2(12, size.y - 9),
			"%.2f 秒　命中 %d／%d %s　%s" % [time, hits.size(), hit_limit, count_unit, status])

	# 模式図の小さな地図で、残りの距離と回数から折れ線を作る。
	func ricochet_route() -> PackedVector2Array:
		var point := Vector2(2.0, 3.5)
		var direction := Vector2(2.0, -1.0).normalized()
		var distance := float(skill.distance)
		var points := PackedVector2Array([point])
		var legs := int(skill.get("max_bounces", Skill.RICOCHET_BOUNCES_DEFAULT)) + 1
		for leg in legs:
			var edge_x := RICOCHET_MAP.x if direction.x > 0.0 else 0.0
			var edge_y := RICOCHET_MAP.y if direction.y > 0.0 else 0.0
			var to_x := (edge_x - point.x) / direction.x
			var to_y := (edge_y - point.y) / direction.y
			var edge := minf(to_x, to_y)
			var travel := minf(distance, edge)
			point = (point + direction * travel).clamp(Vector2.ZERO, RICOCHET_MAP)
			points.append(point)
			distance -= travel
			if distance <= 0.0001:
				break
			if is_equal_approx(to_x, edge):
				direction.x = -direction.x
			if is_equal_approx(to_y, edge):
				direction.y = -direction.y
		return points

	# 再生位置より前の区間をたどり、今の弾の位置を求める。
	func ricochet_position() -> Vector2:
		var route := ricochet_route()
		var tick := maxi(0, floori(_projectile_age() * PREVIEW_TICK_RATE + 0.0001))
		var traveled := float(tick) * float(skill.speed) / PREVIEW_TICK_RATE
		for i in range(1, route.size()):
			var segment := route[i - 1].distance_to(route[i])
			if traveled < segment:
				return route[i - 1].lerp(route[i], traveled / segment)
			traveled -= segment
		return route[-1]

	# 図の外周と軌跡を重ね、跳ね返る箇所を丸で示す。
	func _draw_ricochet() -> void:
		var box := Rect2(Vector2(22, 26), Vector2(size.x - 44, size.y - 50))
		var scale := box.size / RICOCHET_MAP
		draw_rect(box, Color("#10161f"))
		draw_rect(box, Color("#71829a"), false, 1.0)
		var route := ricochet_route()
		for i in range(1, route.size()):
			draw_line(box.position + route[i - 1] * scale, box.position + route[i] * scale,
				Color("#98c4dc"), 1.5, true)
			if i < route.size() - 1:
				draw_circle(box.position + route[i] * scale, 4.0, Color("#f4bb7b"), false, 1.5, true)
		if _projectile_age() >= 0.0:
			var tip := box.position + ricochet_position() * scale
			draw_circle(tip, 4.5, Color("#b4f7e6"), true, -1, true)
		var font := get_theme_default_font()
		draw_string(font, Vector2(12, 18), "軌道の例　枠で跳ね返り、地図の中の障害で止まる")
		draw_string(font, Vector2(12, size.y - 8),
			"%.2f 秒　跳ね返り %d 回の軌道" % [time, route.size() - 2])

	# 動かない標的を並べ、届く区間だけを示す。次の飛距離は命中するたびに使い直す。
	static func chain_route_for(data: Dictionary) -> PackedVector2Array:
		var route := PackedVector2Array([Vector2.ZERO])
		var max_hops := int(data.get("max_hops", Skill.CHAIN_HOPS_DEFAULT))
		var distance := float(data.distance)
		for i in range(max_hops + 1):
			var target: Vector2 = CHAIN_TARGETS[i]
			var reach: float = data.reach if i == 0 else data.hop_range
			if route[-1].distance_to(target) > minf(reach, distance):
				break
			route.append(target)
		return route

	func chain_route() -> PackedVector2Array:
		return chain_route_for(skill)

	# 下見の区間を飛び終わったところまで時間を進められる。
	static func chain_preview_duration(data: Dictionary) -> float:
		var route := chain_route_for(data)
		var length := 0.0
		for i in range(1, route.size()):
			length += route[i - 1].distance_to(route[i])
		return length / float(data.speed) + 0.25

	# 過去の下見の状態に頼らず、時刻から弾の位置と命中済みの標的を求める。
	func chain_sample() -> Dictionary:
		return _chain_sample(chain_route())

	func _chain_sample(route: PackedVector2Array) -> Dictionary:
		var age := _projectile_age()
		if age < 0.0:
			return {"point": route[0], "hits": 0, "active": false, "left": 0.0}
		var frames := floori(age * PREVIEW_TICK_RATE + 0.0001)
		var traveled := float(frames) * float(skill.speed) / PREVIEW_TICK_RATE
		for i in range(1, route.size()):
			var segment := route[i - 1].distance_to(route[i])
			if traveled < segment:
				return {"point": route[i - 1].lerp(route[i], traveled / segment), "hits": i - 1,
					"active": true, "left": float(skill.distance) - traveled}
			traveled -= segment
		return {"point": route[-1], "hits": route.size() - 1, "active": false, "left": 0.0}

	# 区間を進む弾と、先に当たった敵をそれぞれ色で示す。
	func _draw_chain() -> void:
		var origin := Vector2(36, size.y * 0.50)
		var unit := (size.x - 66.0) / 28.0
		var scale := Vector2(unit, minf(unit, 20.0))
		var route := chain_route()
		var shot := _chain_sample(route)
		var highlighted := Color("#ffe49b")
		var font := get_theme_default_font()
		draw_string(font, Vector2(12, 19), "術者 → 敵　最初の射程 %.2f　次の敵まで %.2f マス" % [skill.reach, skill.hop_range])
		for i in range(1, route.size()):
			var last := origin + route[i - 1] * scale
			var next := origin + route[i] * scale
			if i <= int(shot.hits):
				draw_line(last, next, highlighted, 2.0, true)
			else:
				draw_dashed_line(last, next, Color("#68819a"), 1.5, 5.0, true, true)
		draw_circle(origin, 6.0, Color("#70a8e2"), true, -1.0, true)
		for i in CHAIN_TARGETS.size():
			var target: Vector2 = origin + CHAIN_TARGETS[i] * scale
			var reached := i < int(shot.hits)
			var color := highlighted if reached else (Color("#9cb5ca") if i < route.size() - 1 else Color("#687583"))
			draw_circle(target, 8.0, color, false, 1.5, true)
			draw_string(font, target + Vector2(-7, 5), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 14, 12, color)
		if shot.active:
			draw_circle(origin + Vector2(shot.point) * scale, 4.5, Color("#a9fff1"), true, -1, true)
		var status := "範囲内に最初の敵がいない" if route.size() == 1 else "終了"
		if _projectile_age() < 0.0:
			status = "溜め"
		elif shot.active:
			status = "区間 %d　残り %.2f マス" % [int(shot.hits) + 1, shot.left]
		draw_string(font, Vector2(12, size.y - 9), "%.2f 秒　命中 %d 体　%s" % [time, shot.hits, status])

	# 実戦と同じ順で、術者を含む生存中の味方から候補を1人選ぶ。
	func heal_preview_target() -> int:
		if heal_health[HEAL_CASTER] <= 0:
			return -1
		var best := -1
		var best_loss := 0.0
		var best_gap := INF
		var reach := _single(float(skill.reach))
		for index in [HEAL_CASTER, 0, 1]:
			var current := _single(heal_health[index])
			var loss := _single(_single(heal_maxima[index]) - current)
			var gap := _single(heal_gaps[index])
			if current <= 0.0 or loss <= 0.0 or gap > reach or loss < best_loss or (loss == best_loss and gap >= best_gap):
				continue
			best = index
			best_loss = loss
			best_gap = gap
		return best


	func _heal_cast_result(index: int) -> Dictionary:
		var source := String(skill.get("cast_lua", ""))
		if source.strip_edges().is_empty():
			return {"allowed": true, "problem": ""}
		if _heal_lua == null or _heal_source != source:
			_heal_lua = CastLua.new()
			_heal_source = source
			_heal_problem = _heal_lua.compile("回復の下見", source)
		if not _heal_problem.is_empty():
			return {"allowed": false, "problem": _heal_problem}
		return _heal_lua.evaluate("回復の下見", heal_at_tick, _single(heal_health[HEAL_CASTER]),
			_single(heal_maxima[HEAL_CASTER]), _single(heal_health[index]), _single(heal_maxima[index]))


	func heal_preview_sample() -> Dictionary:
		var health := heal_health.duplicate()
		var target := heal_preview_target()
		var status := "射程内に回復の対象がいません"
		if heal_health[HEAL_CASTER] <= 0.0:
			status = "術者が倒れているため発動しません"
		if target >= 0:
			var cast := _heal_cast_result(target)
			var caption: String = HEAL_LABELS[target]
			if not String(cast.problem).is_empty():
				status = "発動条件Luaでエラー"
			elif not cast.allowed:
				status = "%sへの回復を発動条件Luaで保留" % caption
			elif time * PREVIEW_TICK_RATE < 1.0:
				status = "回復の対象　" + caption
			else:
				health[target] = minf(_single(heal_maxima[target]),
					_single(_single(health[target]) + _single(float(skill.amount))))
				status = "%sに ＋%.2f" % [caption, health[target] - heal_health[target]]
		return {"health": health, "target": target, "status": status}


	func heal_preview_health() -> PackedFloat64Array:
		return heal_preview_sample().health


	func _draw_heal() -> void:
		var font := get_theme_default_font()
		var sample := heal_preview_sample()
		var health: PackedFloat64Array = sample.health
		draw_string(font, Vector2(12, 19), "1回分の回復　射程 %.2f マス" % float(skill.reach))
		var spacing := (size.x - 20.0) / health.size()
		for i in health.size():
			var point := Vector2(10.0 + (i + 0.5) * spacing, size.y * 0.39)
			var tint: Color = HEAL_COLORS[i]
			draw_circle(point, 6.0, tint, true, -1.0, true)
			if i == int(sample.target):
				draw_circle(point, 12.0, tint, false, 2.0, true)
			var width := minf(86.0, spacing - 12.0)
			var bar := Rect2(point + Vector2(-width * 0.5, 16), Vector2(width, 4))
			draw_rect(bar, Color("#49576b"))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * health[i] / heal_maxima[i], 4)), tint)
			draw_string(font, point + Vector2(-spacing * 0.5, 37), HEAL_LABELS[i],
				HORIZONTAL_ALIGNMENT_CENTER, spacing, 14)
			draw_string(font, point + Vector2(-spacing * 0.5, 54), "%.2f／%.0f" % [health[i], heal_maxima[i]],
				HORIZONTAL_ALIGNMENT_CENTER, spacing, 14)
		draw_string(font, Vector2(12, size.y - 9), sample.status)

	# 敵を見つける射程と、術者の近くに出る兵の模式図を並べる。
	func _draw_summon() -> void:
		var font := get_theme_default_font()
		var half_width := size.x * 0.5
		var center_y := size.y * 0.5
		var start := Vector2(20.0, center_y)
		var limit := Vector2(half_width - 20.0, center_y)
		var reach_end := start.lerp(limit, float(skill.reach) / SUMMON_REACH_MAX)
		var range_color := Color("#ffc17c")
		draw_string(font, Vector2(0.0, center_y - 40.0), "詠唱の基本射程",
			HORIZONTAL_ALIGNMENT_CENTER, half_width, 14)
		draw_line(start, limit, Color("#567388"), 2.0, true)
		draw_line(start, reach_end, range_color, 2.0, true)
		draw_line(reach_end - Vector2(0, 6), reach_end + Vector2(0, 6), range_color, 2.0, true)
		draw_circle(start, 5.0, Color("#70a8e2"), true, -1.0, true)
		draw_string(font, start + Vector2(-5.0, 24.0), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		draw_string(font, Vector2(0.0, center_y + 24.0), "%d マス" % int(SUMMON_REACH_MAX),
			HORIZONTAL_ALIGNMENT_RIGHT, half_width - 16.0, 12)

		var center := Vector2(half_width * 1.5, center_y)
		draw_string(font, Vector2(half_width, center_y - 40.0), "出現位置の模式図",
			HORIZONTAL_ALIGNMENT_CENTER, half_width, 14)
		var waiting := floori(time * PREVIEW_TICK_RATE + 0.0001) < windup_frame(float(skill.windup))
		var mark := Color("#9de8ba")
		var count := _summon_count()
		draw_circle(center, 28.0, Color("#567388"), false, 2.0, true)
		draw_circle(center, 7.0, Color("#70a8e2"), true, -1.0, true)
		for i in count:
			var spot := center + Vector2.from_angle(-PI / 2.0 + TAU * float(i) / count) * 28.0
			draw_circle(spot, 5.0, Color(mark, 0.45 if waiting else 1.0), not waiting, 2.0 if waiting else -1.0, true)
		var label := "溜め" if waiting else ("召喚" if active else "一時部隊が戦う")
		draw_string(font, Vector2(12, size.y - 9),
			"%.2f 秒　%s　%s" % [time, label, _summon_names()])

	func _summon_count() -> int:
		var value: Variant = Skill.summon_count_of(skill)
		return maxi(1, int(value)) if value is int or value is float else 1

	# 呼ぶ兵種（並べたときは「、」でつなぐ）。人材を呼ぶ技は人数だけを出す。
	func _summon_names() -> String:
		var summon: Dictionary = skill.get("summon", {}) if skill.get("summon") is Dictionary else {}
		if summon.has("persons"):
			return "人材 %d 人" % _summon_count()
		var units: Array = skill.unit if skill.get("unit") is Array else [skill.get("unit", "")]
		var names := PackedStringArray()
		for unit: Variant in units:
			names.append(String((unit_defs.get(String(unit), {}) as Dictionary).get("name", String(unit))))
		return "、".join(names)

	# 変化より前に発射した弾だけが下見の戦場に残る。
	func volley_shots_before_change() -> PackedFloat64Array:
		var earlier := PackedFloat64Array()
		var change_at := float(volley_target_invalid_tick) / PREVIEW_TICK_RATE
		for release: float in volley_shot_times():
			if release >= change_at:
				break
			earlier.append(release)
		return earlier

	# 変化の理由・刻み・技が変わった場合だけ、下見の戦場を作り直す。
	func volley_flight_frame() -> Dictionary:
		if skill.has("rehit_distance") and not ClassDB.class_has_method("BattleNative", "supports_piercing_rehit"):
			return {}
		if skill.has("orbit_radius") and not ClassDB.class_has_method("BattleNative", "supports_orbiting_field"):
			return {}
		var has_child: bool = (resolved_followups.has("child") or resolved_followups.has("child_ends")) \
			and ClassDB.class_has_method("BattleNative", "get_homing_shot_children")
		var has_fields: bool = resolved_followups.has("field_choices") and ClassDB.class_has_method("BattleNative", "get_ground_field_slots")
		var volley: Dictionary = skill.get("projectile_volley", {})
		var interrupted: bool = volley_target_invalid_tick >= 0 and not volley.is_empty()
		var supports_chain := "supports_ground_expiry_followup" if skill.kind == "ground_field" else "supports_homing_chain"
		var has_chain: bool = resolved_followups.has("chain_profiles") and ClassDB.class_has_method("BattleNative", supports_chain)
		var can_move := Skill.volley_can_move(volley) or float(volley.get("launch_step", 0.0)) != 0.0
		var has_motion := Skill.volley_has_spread(volley) or can_move
		var simultaneous := int(volley.get("shot_count", 1)) > 1 and float(volley.get("shot_interval", 0.1)) == 0.0
		if (not interrupted and not has_child and not has_fields and not has_chain and not has_motion and not simultaneous) \
				or not ClassDB.class_has_method("BattleNative", "step_author_lua"):
			_volley_flight = null
			_volley_flight_key.clear()
			return {}
		var change_at := volley_target_invalid_tick if interrupted else -1
		var force_range_end := not interrupted and followup_preview_range_end
		if force_range_end:
			change_at = 1 if volley.is_empty() else volley_release_tick(volley, 0) + 1
		var defeated := interrupted and volley_target_defeated
		var allowed := volley_shots_before_change().size() if interrupted else int(volley.get("shot_count", 1))
		var hit_case := not interrupted and followup_preview_hit
		var terrain := volley_preview_terrain if can_move else "flat"
		var key := [skill, change_at, defeated, resolved_followups, hit_case, force_range_end, terrain]
		if _volley_flight_key != key:
			_volley_flight_key = key.duplicate(true)
			_volley_flight = VolleyFlight.new(skill, change_at, defeated, allowed, resolved_followups, hit_case, force_range_end, terrain)
		return _volley_flight.sample(floori(time * PREVIEW_TICK_RATE + 0.0001))

	# 飛んでいる弾と標的を、時間を移動しても同じ縮尺の地図に描く。
	func _draw_volley_flight(shown: Dictionary) -> void:
		var field := Rect2(Vector2(16, 12), size - Vector2(32, 39))
		var board_size := Vector2(_volley_flight.board)
		var scale := minf(field.size.x / board_size.x, field.size.y / board_size.y)
		var bounds := board_size * scale
		field = Rect2(field.get_center() - bounds * 0.5, bounds)
		draw_rect(field, Color("#344658"), false, 1.0)
		var terrain: String = _volley_flight._movement_terrain
		if terrain != "flat":
			var slope := terrain == "slope"
			var edge := field.position + Vector2((floorf(_volley_flight.origin.x) + 1.0) * scale, 0)
			var tint := Color("#91b38c") if slope else Color("#db9a82")
			draw_rect(Rect2(edge, field.end - edge), Color(tint, 0.09))
			draw_line(edge, Vector2(edge.x, field.end.y), tint, 1.0, true)
			draw_string(get_theme_default_font(), edge + Vector2(6, 16), "斜面" if slope else "通れない段差",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
		var caster := field.position + Vector2(shown.caster) * scale
		if _volley_flight.move_goal != _volley_flight.origin:
			var from := field.position + _volley_flight.origin * scale
			var goal := field.position + _volley_flight.move_goal * scale
			draw_dashed_line(from, goal, Color("#a7bddd"), 1.0, 3.0)
			draw_circle(goal, 4.0, Color("#a7bddd"), false, 1.0, true)
		var aim := field.position + _volley_flight.aim * scale
		var target: Vector2 = field.position + shown.target * scale
		var changed: bool = shown.target_changed
		draw_line(caster, aim, Color("#56697e"), 1.0, true)
		var volley: Dictionary = skill.get("projectile_volley", {})
		var random_fan: bool = volley.get("fan_random", false)
		var launch_step := float(volley.get("launch_step", 0.0))
		if launch_step != 0.0:
			var launch_origin := field.position + _volley_flight.origin * scale
			draw_dashed_line(launch_origin, caster, Color("#e2ae77"), 1.0, 3.0)
			draw_circle(launch_origin, 4.0, Color("#e2ae77"), false, 1.0, true)
		var count := 2 if random_fan else int(volley.get("shot_count", 1))
		var fan := deg_to_rad(float(volley.get("fan_degrees", 0.0)))
		var has_spread := Skill.volley_has_spread(volley)
		if has_spread:
			var guide := (aim - caster).limit_length(float(skill.distance) * scale)
			for index: int in count:
				var angle := (float(index) / (count - 1) - 0.5) * fan
				draw_dashed_line(caster, caster + guide.rotated(angle), Color("#607688"), 1.0, 5.0)
		draw_circle(caster, 6.0, Color("#70a8e2"), true, -1.0, true)
		if changed and shown.alive:
			draw_dashed_line(aim, target, Color("#819bb6"), 1.0, 4.0)
			draw_circle(aim, 6.0, Color("#819bb6"), false, 1.0, true)
		var font := get_theme_default_font()
		draw_string(font, caster - Vector2(14, 11), "使用者", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a9ccef"))
		if shown.alive:
			draw_circle(target, 7.0, Color("#ee897f"), true, -1.0, true)
		else:
			draw_line(target - Vector2(5, 5), target + Vector2(5, 5), Color("#ee897f"), 2.0, true)
			draw_line(target - Vector2(5, -5), target + Vector2(5, -5), Color("#ee897f"), 2.0, true)
		draw_string(font, target + Vector2(9, 4), "標的", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#f4b1a9"))
		var chain_fields: PackedInt32Array = shown.chain_fields
		var chain_shots: PackedInt32Array = shown.chain_shots
		var chain_meta: Array = _volley_flight.chain_metadata
		var areas: PackedFloat32Array = shown.fields
		var channels: PackedByteArray = shown.field_channels
		var field_slots: PackedInt32Array = shown.field_slots
		for row in range(0, areas.size(), 7):
			var center := field.position + Vector2(areas[row + 1], areas[row + 2]) * scale
			var radius := areas[row + 3] * scale
			var trail := not channels.is_empty() and channels[row / 7] == 2
			var index := row / 7
			var slot := field_slots[index] if index < field_slots.size() else -1
			var color := _child_preview_color(slot) if slot >= 0 else (Color("#f4c77d") if trail else Color("#78e4d2"))
			var chain_slot := chain_fields[index] if index < chain_fields.size() else -1
			if chain_slot >= 0:
				color = _child_preview_color(chain_slot)
				draw_string(font, center + Vector2(8, -10), String(chain_meta[chain_slot].name),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
			draw_circle(center, radius, Color(color, 0.23))
			draw_circle(center, radius, color, false, 1.5, true)
			if slot >= 0:
				var channel := int(channels[index]) if index < channels.size() else 0
				var groups: Dictionary = resolved_followups.get("field_choices", {})
				var branch: Dictionary = groups.get(Skill.FIELD_OPTION_BRANCHES[channel], {})
				var choices: Array = branch.get("fields", [])
				if slot < choices.size():
					draw_string(font, center + Vector2(8, -10 - slot * 15), String(choices[slot].get("name", "設置技")),
						HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
		var children: PackedByteArray = shown.children
		var slots: PackedInt32Array = shown.child_slots
		var child_count := 0
		var named := {}
		for index in shown.shots.size():
			var shot: Vector2 = shown.shots[index]
			var child: bool = index < children.size() and children[index] != 0
			child_count += int(child)
			var slot := slots[index] if index < slots.size() else -1
			var color := Color("#a9fff1") if not child and not children.is_empty() else _child_preview_color(slot)
			var chain_slot := chain_shots[index] if index < chain_shots.size() else -1
			if chain_slot >= 0:
				color = _child_preview_color(chain_slot)
				if not named.has(-chain_slot - 2):
					draw_string(font, field.position + shot * scale + Vector2(7, -9), String(chain_meta[chain_slot].name),
						HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
					named[-chain_slot - 2] = true
			draw_circle(field.position + shot * scale, 3.0 if child else 4.0, color, true, -1.0, true)
			if slot >= Skill.CHILD_OPTION_LIMIT and not named.has(slot):
				var projectile := Skill.resolved_child_projectile(resolved_followups, slot)
				draw_string(font, field.position + shot * scale + Vector2(7, -9 - float(slot % Skill.CHILD_OPTION_LIMIT) * 13),
					String(projectile.get("name", "子弾")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
				named[slot] = true
		if skill.kind in ["homing_shot", "ground_field"] and show_hit_guide:
			var center: Vector2 = shown.hit_center if shown.hit_center != null else shown.target
			var splash: Dictionary = skill.get("impact_splash", {})
			var radius := float(skill.radius) if skill.kind == "ground_field" else float(splash.get("radius", VolleyFlight.TARGET_RADIUS))
			_draw_hit_guide(caster, field.position + center * scale, radius * scale, true)
			for child_hit: Dictionary in shown.child_hits:
				var slot: int = child_hit.slot
				var nested_slot: int = child_hit.chain_slot
				var projectile := Skill.resolved_child_projectile(resolved_followups, slot)
				var child_radius := float(projectile.get("impact_splash", {}).get("radius", VolleyFlight.TARGET_RADIUS))
				if nested_slot >= 0:
					child_radius = maxf(VolleyFlight.TARGET_RADIUS, float(chain_meta[nested_slot].splash_radius))
				draw_circle(field.position + Vector2(child_hit.center) * scale, child_radius * scale,
					_child_preview_color(nested_slot if nested_slot >= 0 else slot), false, 1.5, true)
		if fan > 0.0 and show_hit_guide and shown.hit_center != null:
			var hit_at := field.position + Vector2(shown.hit_center) * scale
			draw_circle(hit_at, VolleyFlight.TARGET_RADIUS * scale + 7.0, Color("#f9c77c"), false, 2.0, true)
		var status := "射程内"
		if changed:
			status = "指定の射程外" if shown.alive else "倒れた"
		if random_fan and has_spread:
			status += "／散布の一例"
		if _volley_flight.move_goal != _volley_flight.origin:
			status += "／移動命令の下見"
		if launch_step != 0.0:
			status += "／初弾の踏み込み" if launch_step > 0.0 else "／初弾の反動"
		var children_label := "（うち子弾 %d 発）" % child_count if child_count > 0 else ""
		draw_string(font, Vector2(16, size.y - 8),
			"標的：%s　｜　飛行中：%d 発%s　｜　設置：%d 件" % [status, shown.shots.size(), children_label, areas.size() / 7])

	func _child_preview_color(slot: int) -> Color:
		if slot < 0:
			return Color("#ffd482")
		return Color.from_hsv(fposmod(0.10 + slot * 0.17, 1.0), 0.40, 1.0)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#171e28"))
		var flight := volley_flight_frame()
		if not flight.is_empty():
			_draw_volley_flight(flight)
			return
		if volley_target_is_invalid():
			draw_string(get_theme_default_font(), Vector2(12, size.y * 0.5),
				"対象が変わった後の発射と硬直は、下の帯で確認できます。")
			return
		var origin := Vector2(44, size.y * 0.5)
		match skill.kind:
			"homing_shot":
				_draw_homing(origin)
				return
			"piercing_shot":
				_draw_piercing(origin)
				return
			"instant_beam":
				_draw_beam()
				return
			"ricochet_shot":
				_draw_ricochet()
				return
			"chain_shot":
				_draw_chain()
				return
			"area_burst":
				if skill.has("arc_height"):
					_draw_arc()
				else:
					_draw_area(origin)
				return
			"ground_field":
				if skill.has("orbit_radius"):
					_draw_orbit()
				else:
					_draw_ground(origin)
				return
			"summon_wave":
				_draw_summon()
				return
			"ally_heal":
				_draw_heal()
				return
			"ally_buff":
				TargetPanel.draw_preview(self, skill, buff_labels)
				return
		var distance := float(skill.get("lunge", {}).get("distance", 0.0))
		var aim := float(skill.reach) + distance
		var scale := (size.x - 88.0) / maxf(6.0, aim + float(skill.radius))
		var target := origin + Vector2(aim * scale, 0)
		draw_line(origin, target, Color("#819bb6"), 2.0)
		if distance > 0.0:
			draw_line(origin, origin + Vector2(distance * scale, 0), Color("#52cdb2"), 3.0)
		var attacker := origin + Vector2(lunge_traveled() * scale, 0)
		draw_circle(attacker, 7.0, Color("#70a8e2"))
		draw_circle(target, clampf(float(skill.radius) * scale, 4, size.y * 0.4),
			Color("#e89d59") if active else Color("#394b62"))
		draw_circle(target, 3.0, Color.WHITE)
		_draw_hit_guide(origin, target, float(skill.radius) * scale)
		var waiting := floori(time * PREVIEW_TICK_RATE + 1e-7) < strike_frames(skill).x
		var phase := "判定中" if active else ("溜め" if waiting else "硬直")
		if distance > 0.0 and not active:
			var motion: Dictionary = skill.lunge
			if time >= motion.start and time < motion.end:
				phase = "踏み込み中"
			elif waiting:
				phase = "構え"
		draw_string(get_theme_default_font(), Vector2(12, size.y - 9),
			"攻撃者　・　最大射程の固定点　・　" + phase)

	# 下見は平地で、通常戦闘と同じ刻みの位置を表示する。
	func lunge_traveled() -> float:
		var motion: Dictionary = skill.get("lunge", {})
		if motion.is_empty():
			return 0.0
		var at := floorf(time * PREVIEW_TICK_RATE + 1e-7) / PREVIEW_TICK_RATE
		return float(motion.distance) * clampf(inverse_lerp(float(motion.start), float(motion.end), at), 0.0, 1.0)


class VolleyTimeline extends Control:
	const PHASE_NAMES := {"windup": "溜め", "burst": "連射", "recovery": "硬直", "finished": "発射と硬直は終了"}
	const AXIS_LEFT := 12.0
	const AXIS_Y := 29.0
	var preview: SkillPreview
	var seek: HSlider
	var interval: SpinBox
	var terrain_row: HBoxContainer

	func _ready() -> void:
		custom_minimum_size.y = 73.0
		tooltip_text = "発射・最短再使用の印をクリックするとその時刻へ移動"
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _track_end() -> float:
		var times := preview.volley_shot_times()
		return maxf(times[-1] if not times.is_empty() else 0.0, float(preview.volley_state().reuse_ready_at)) + 0.1

	func _track_x(seconds: float, total: float) -> float:
		return lerpf(AXIS_LEFT, size.x - AXIS_LEFT, clampf(seconds / total, 0.0, 1.0))

	func _gui_input(event: InputEvent) -> void:
		if event is not InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
			return
		var times := preview.volley_shot_times()
		if times.is_empty():
			return
		var total := _track_end()
		var nearest := times[0]
		times.append(preview.volley_state().reuse_ready_at)
		for mark: float in times:
			if absf(_track_x(mark, total) - event.position.x) < absf(_track_x(nearest, total) - event.position.x):
				nearest = mark
		preview.seek_requested.emit(nearest)
		accept_event()

	func _draw() -> void:
		var times := preview.volley_shot_times()
		if times.is_empty():
			return
		var shown := preview.volley_state()
		var total := _track_end()
		var first := _track_x(times[0], total)
		var last := _track_x(shown.recovery_start, total)
		var end := _track_x(shown.recovery_end, total)
		var ready := _track_x(shown.reuse_ready_at, total)
		var font := get_theme_default_font()
		draw_rect(Rect2(Vector2.ZERO, size), Color("#171e28"))
		var phase: String = PHASE_NAMES[shown.phase]
		if shown.canceled:
			phase = "中断・硬直" if shown.phase == "recovery" else "中断後の硬直は終了"
		if shown.waiting_for_reuse:
			phase = "再使用待ち"
		var simultaneous := times.size() > 1 and float(preview.skill.projectile_volley.shot_interval) == 0.0
		var explanation := "×は取り消す発射" if shown.cancel_tick >= 0 else "一斉射" if simultaneous else "軌道は最後に発射した弾"
		draw_string(font, Vector2(AXIS_LEFT, 17), "%s　%d／%d 発　%s" %
			[phase, shown.fired, times.size(), explanation], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		draw_line(Vector2(AXIS_LEFT, AXIS_Y), Vector2(size.x - AXIS_LEFT, AXIS_Y), Color("#465364"), 4.0)
		draw_line(Vector2(AXIS_LEFT, AXIS_Y), Vector2(first, AXIS_Y), Color("#6da6d4"), 4.0)
		draw_line(Vector2(first, AXIS_Y), Vector2(last, AXIS_Y), Color("#8acdc0"), 4.0)
		draw_line(Vector2(last, AXIS_Y), Vector2(end, AXIS_Y), Color("#b69fdd"), 4.0)
		if ready > end:
			draw_line(Vector2(end, AXIS_Y), Vector2(ready, AXIS_Y), Color("#e2b477"), 4.0)
		draw_line(Vector2(ready, AXIS_Y - 6), Vector2(ready, AXIS_Y + 6), Color("#ffe49b"), 2.0)
		draw_string(font, Vector2(AXIS_LEFT, 64), "硬直終了 %.2f 秒　最短再使用 %.2f 秒（対象・条件が有効な場合）" %
			[shown.recovery_end, shown.reuse_ready_at], HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		for index in (1 if simultaneous else times.size()):
			var x := _track_x(times[index], total)
			var tint := Color("#ffe49b") if index < int(shown.fired) else Color("#a5b2c0")
			var canceled := int(shown.cancel_tick) >= 0 and times[index] >= float(shown.cancel_tick) / PREVIEW_TICK_RATE
			if canceled:
				tint = Color("#eca590")
				draw_line(Vector2(x - 3, AXIS_Y - 3), Vector2(x + 3, AXIS_Y + 3), tint, 1.5, true)
				draw_line(Vector2(x + 3, AXIS_Y - 3), Vector2(x - 3, AXIS_Y + 3), tint, 1.5, true)
			else:
				draw_circle(Vector2(x, AXIS_Y), 3.0, tint, true, -1, true)
			if index == 0 or index == times.size() - 1 or x - _track_x(times[index - 1], total) >= 14.0:
				var mark := "×%d" % times.size() if simultaneous else str(index + 1)
				draw_string(font, Vector2(x - 4.0, 44.0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
		var cursor := _track_x(preview.time, total)
		draw_line(Vector2(cursor, AXIS_Y - 8.0), Vector2(cursor, AXIS_Y + 8.0), Color("#f8fafc"), 1.0)


class MuzzlePreview extends Control:
	signal offset_dragged(value: Vector2)

	const FALLBACK := Vector2(0, -9)
	const HANDLE_RADIUS := 13.0
	var _handle_at := Vector2.INF
	var _to_bone := Transform2D.IDENTITY
	var _dragging := false
	var _drag_at_start := Transform2D.IDENTITY
	var _placement := Transform2D.IDENTITY
	var _drag_placement := Transform2D.IDENTITY
	var _grab_delta := Vector2.ZERO
	var skill: Dictionary
	var rig: Dictionary
	var rig_path := ""
	var facing := "near"
	var time := 0.0
	var _textures := {}

	# 人材を選び直したときだけ、参照先から絵と骨を読み直す。
	func set_rig(path: String) -> void:
		if path == rig_path:
			return
		rig_path = path
		rig = Rig.load_file(path) if not path.is_empty() else {}
		_textures.clear()
		queue_redraw()

	# 骨のローカル座標を構えの姿勢へ移す。骨が無ければ戦闘と同じ通常位置を使う。
	func muzzle_sample() -> Dictionary:
		var settings: Dictionary = skill.get("projectile_muzzle", {})
		var pose := Rig.sample(rig, "idle", time, facing)
		var transform: Variant = pose.bones.get(settings.get("bone", ""))
		if transform is Transform2D:
			return {"found": true, "point": transform * Vector2(settings.offset_x, settings.offset_y), "parts": pose.parts, "transform": transform}
		return {"found": false, "point": FALLBACK, "parts": pose.parts}

	# 向きが変わっても同じ画像を繰り返し読み込まない。
	func _texture(image: String) -> Texture2D:
		if not _textures.has(image):
			_textures[image] = Rig.read_image(rig_path, image)
		return _textures[image]

	# ドラッグ中は開始時の表示倍率で骨の座標へ戻す。絵の収まり直しで値を跳ねさせない。
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and _handle_at.distance_to(event.position) <= HANDLE_RADIUS:
				_dragging = true
				_drag_at_start = _to_bone
				_drag_placement = _placement
				_grab_delta = event.position - _handle_at
				accept_event()
			elif not event.pressed and _dragging:
				_dragging = false
				queue_redraw()
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			offset_dragged.emit(_drag_at_start * (event.position - _grab_delta))
			accept_event()

	func _get_cursor_shape(at_position: Vector2) -> int:
		return CURSOR_DRAG if _dragging or _handle_at.distance_to(at_position) <= HANDLE_RADIUS else CURSOR_ARROW

	func _get_tooltip(at_position: Vector2) -> String:
		return "黄色い発射点をドラッグして、選んだ骨からのずれを調整します。" if _handle_at.distance_to(at_position) <= HANDLE_RADIUS else ""

	func _draw() -> void:
		_handle_at = Vector2.INF
		if not skill.has("projectile_muzzle"):
			return
		var sample := muzzle_sample()
		var point: Vector2 = sample.point
		var displayed: Array[Dictionary] = []
		var bounds := Rect2(Vector2(-12, -25), Vector2(24, 36)).expand(point)
		for part: Dictionary in sample.parts:
			var texture := _texture(part.image)
			if texture == null:
				continue
			displayed.append({"part": part, "texture": texture})
			for corner in Rig.corner_positions(part, texture.get_size()):
				bounds = bounds.expand(corner)
		var diagram := Rect2(9.0, 6.0, 196.0, size.y - 12.0)
		var fit := minf(diagram.size.x / bounds.size.x, diagram.size.y / bounds.size.y)
		var placement := _drag_placement if _dragging else Transform2D(0.0, Vector2.ONE * fit,
			0.0, diagram.get_center() - bounds.get_center() * fit)
		_placement = placement
		draw_rect(Rect2(Vector2.ZERO, size), Color("#171e28"))
		for entry in displayed:
			RigArt.draw_part(self, entry.part, entry.texture, placement, Color("#b0bbc9"))
		var foot: Vector2 = placement * Vector2.ZERO
		var muzzle: Vector2 = placement * point
		if sample.found:
			var bone_transform: Transform2D = sample.transform
			if not is_zero_approx(bone_transform.determinant()):
				_handle_at = muzzle
				_to_bone = bone_transform.affine_inverse() * placement.affine_inverse()
		draw_line(foot, muzzle, Color("#8acdc0"), 1.0, true)
		draw_circle(foot, 3.0, Color("#83a8cc"), true, -1.0, true)
		draw_circle(muzzle, 6.0, Color("#ffe69b"), false, 1.5, true)
		draw_circle(muzzle, 2.0, Color("#ffe69b"), true, -1.0, true)
		var font := get_theme_default_font()
		var label := "発射の骨：%s" % skill.projectile_muzzle.bone if sample.found else "骨が見つからないため通常の位置"
		draw_string(font, Vector2(215, 20), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 225, 14)
		draw_string(font, Vector2(215, 41), "青：足元　黄：発射演出の位置", HORIZONTAL_ALIGNMENT_LEFT, size.x - 225, 13)
		draw_string(font, Vector2(215, 59), "この設定は発射の光に使います。", HORIZONTAL_ALIGNMENT_LEFT, size.x - 225, 13)


func _ready() -> void:
	_effect_catalog = DataLoader.effects_for(scenario)
	_effect_choices = Skill.on_hit_effect_ids(_effect_catalog)
	title = "戦闘の技を作る"
	ok_button_text = "閉じる"
	unresizable = false
	min_size = MINIMUM_WINDOW
	confirmed.connect(_close_editor)
	canceled.connect(_close_editor)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 204
	columns.add_child(left)
	_add_skill_menu(left)
	_skills = ItemList.new()
	_skills.name = "SkillList"
	_skills.icon_mode = ItemList.ICON_MODE_LEFT
	_skills.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_skills.item_selected.connect(func(i: int): _show_skill(String(_skills.get_item_metadata(i))))
	left.add_child(_skills)
	var actions := HBoxContainer.new()
	left.add_child(actions)
	_duplicate_button = _button(actions, "複製", _duplicate_skill)
	_duplicate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_delete_button = _button(actions, "削除", _confirm_skill_deletion)
	_delete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(HSeparator.new())
	_build_assignment(left)

	_preview_panel = VBoxContainer.new()
	_preview_panel.name = "SkillPreviewPanel"
	_preview_panel.custom_minimum_size.x = 280
	_preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_preview_panel)

	var scroll := ScrollContainer.new()
	scroll.name = "SkillSettingsScroll"
	scroll.custom_minimum_size.x = 428
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(scroll)
	_settings = VBoxContainer.new()
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_settings)

	about_to_popup.connect(func(): _restore_editor_size.call_deferred(), CONNECT_ONE_SHOT)
	_reload()


# popup_centered の初回表示が最小寸法になるため、開いた直後に保存済みの寸法で置き直す。
func _restore_editor_size() -> void:
	if not is_inside_tree() or not visible:
		return
	var stored := ConfigFile.new()
	stored.load(WINDOW_SETTINGS)
	var saved: Variant = stored.get_value("window", "size", DEFAULT_WINDOW)
	var available := Vector2i(get_tree().root.get_visible_rect().size) - Vector2i(60, 72)
	size = (saved if saved is Vector2i else DEFAULT_WINDOW).clamp(MINIMUM_WINDOW, available.max(MINIMUM_WINDOW))
	position = (available + Vector2i(60, 72) - size) / 2


# 追加の項目は、ボタンを押したときだけ開く一覧に置く。
func _add_skill_menu(parent: VBoxContainer) -> void:
	var popup := PopupPanel.new()
	popup.name = "SkillAddPopup"
	add_child(popup)
	var items := VBoxContainer.new()
	items.custom_minimum_size.x = 216
	popup.add_child(items)
	_button(items, "槍突きを追加", _add_skill.bind("spear", "槍突き", Skill.spear))
	_button(items, "追尾弾を追加", _add_skill.bind("homing", "追尾弾", Skill.homing_shot))
	_button(items, "貫通弾を追加", _add_skill.bind("piercing", "貫通弾", Skill.piercing_shot))
	_button(items, "光線を追加", _add_skill.bind("beam", "光線", Skill.instant_beam))
	_button(items, "連鎖弾を追加", _add_skill.bind("chain", "連鎖弾", Skill.chain_shot))
	_button(items, "跳ね返る弾を追加", _add_skill.bind("ricochet", "跳ね返る弾", Skill.ricochet_shot))
	_button(items, "範囲技を追加", _add_skill.bind("area", "範囲技", Skill.area_burst))
	_button(items, "放物線の弾を追加", _add_skill.bind("arc", "放物線の弾", _new_arc_skill))
	_button(items, "落下弾を追加", _add_skill.bind("drop", "落下弾", _new_drop_skill)).name = &"SkillAddDrop"
	_button(items, "地面に残る技を追加", _add_skill.bind("ground", "地面に残る技", Skill.ground_field))
	_button(items, "周回する技を追加", _add_skill.bind("orbit", "周回する技", _new_orbit_skill)).name = &"SkillAddOrbit"
	_button(items, "召喚を追加", _add_summon)
	_button(items, "回復を追加", _add_skill.bind("heal", "回復", Skill.ally_heal))
	_button(items, "補助を追加", _add_skill.bind("buff", "補助", Skill.ally_buff)).name = &"SkillAddBuff"
	_button(items, "原作式の技を追加", _add_skill.bind("classic", "原作式の技", _new_classic_skill)).name = &"SkillAddClassic"
	_button(items, "常に効く技を追加", _add_skill.bind("passive", "常に効く技", _new_passive_skill)).name = &"SkillAddPassive"
	for choice: Button in items.get_children():
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.pressed.connect(popup.hide)
	var opener := Button.new()
	opener.name = "SkillAddMenu"
	opener.text = "技を追加 ▾"
	parent.add_child(opener)
	opener.pressed.connect(func():
		var rect := opener.get_global_rect()
		popup.popup_on_parent(Rect2i(Vector2i(rect.position.x, rect.end.y), Vector2i(opener.size.x, 0)))
		(items.get_child(0) as Button).grab_focus())
	popup.popup_hide.connect(opener.grab_focus)


# 割り当ては一覧の下へ置き、今の人材と技を同時に見せる。
func _build_assignment(parent: VBoxContainer) -> void:
	_people = OptionButton.new()
	_people.name = &"SkillAssignmentPerson"
	_people.fit_to_longest_item = false
	_people.clip_text = true
	var names := {}
	for person: Dictionary in scenario.persons:
		var label := String(person.get("name", person.id))
		names[label] = int(names.get(label, 0)) + 1
	for person: Dictionary in scenario.persons:
		var label := String(person.get("name", person.id))
		_people.add_item("%s（%s）" % [label, person.id] if names[label] > 1 else label)
		_people.set_item_metadata(_people.item_count - 1, person.id)
	parent.add_child(_people)
	_people.item_selected.connect(func(i: int):
		focus_classic_preview_person(String(_people.get_item_metadata(i)))
		_status()
		_refresh_volley_reuse_from_person())
	_button(parent, "選んだ人材に割り当てる", _assign)
	# 1人に複数の技（#1112）：1つ目の技の後に使う技として足す。戦闘では1つ目から順に、使える最初の技を使う。
	_button(parent, "ほかの技として足す", _assign_extra).name = &"SkillAssignExtra"
	_button(parent, "割り当てを外す", _clear)
	_notice = Label.new()
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size.x = 200
	_notice.max_lines_visible = 6
	parent.add_child(_notice)


# PCを閉じた後でも、次に開くときに最後の大きさを使う。
func _close_editor() -> void:
	var stored := ConfigFile.new()
	stored.set_value("window", "size", size)
	stored.save(WINDOW_SETTINGS)
	queue_free()


func _reload() -> void:
	_skills.clear()
	var skills: Dictionary = scenario.get("battle_skills", {})
	for id: String in skills:
		_skills.add_item(skills[id].name)
		_skills.set_item_metadata(_skills.item_count - 1, id)
	_refresh_skill_labels(skills)
	if not skills.has(_active):
		_active = skills.keys()[0] if not skills.is_empty() else ""
	if not _active.is_empty():
		_skills.select(skills.keys().find(_active))
	_show_skill(_active)


# Keep natural labels for ItemList type-ahead and mark only duplicate rows.
func _refresh_skill_labels(skills: Dictionary, previous: Variant = null, current: Variant = null) -> void:
	var rows_by_name := {}
	for row in _skills.item_count:
		var id: String = _skills.get_item_metadata(row)
		var label: String = skills[id].name
		if previous != null and label != previous and label != current:
			continue
		var rows: Array = rows_by_name.get(label, [])
		rows.append(row)
		rows_by_name[label] = rows
	for label: String in rows_by_name:
		var rows: Array = rows_by_name[label]
		var duplicate := rows.size() > 1
		for rank in rows.size():
			var row: int = rows[rank]
			_skills.set_item_text(row, label)
			_skills.set_item_icon(row, _skill_badge(rank + 1) if duplicate else null)
			_skills.set_item_tooltip(row, _skills.get_item_metadata(row) if duplicate else "")


func _skill_badge(rank: int) -> ImageTexture:
	if not _skill_badges.has(rank):
		var digits := str(rank)
		var badge := Image.create_empty(digits.length() * 8 + 4, 14, false, Image.FORMAT_RGBA8)
		badge.fill(Color("#34465a"))
		for i in digits.length():
			var mask: int = SKILL_BADGE_DIGITS[int(digits[i])]
			for y in 5:
				for x in 3:
					if mask & (1 << (14 - y * 3 - x)):
						badge.fill_rect(Rect2i(3 + i * 8 + x * 2, 2 + y * 2, 2, 2), Color.WHITE)
		_skill_badges[rank] = ImageTexture.create_from_image(badge)
	return _skill_badges[rank]


# 放物線は着弾時に一度だけ範囲判定を行う。
func _new_arc_skill(name: String) -> Dictionary:
	return Skill.area_burst(name).merged({"arc_height": 12.0})


# 着弾地点の真上で発生し、真下へ落ちる弾を作る。
func _new_drop_skill(name: String) -> Dictionary:
	return _new_arc_skill(name).merged({"arc_drop": true})


# 使用者の周りを移動する周期判定を作る。
func _new_orbit_skill(name: String) -> Dictionary:
	return Skill.ground_field(name).merged({"orbit_radius": 3.0, "orbit_period": 2.0})


# 作った技に、ほかの技と重ならない参照用の名前を付ける。
func _add_skill(prefix: String, label: String, make: Callable) -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	_active = _available_skill_id(skills, prefix)
	skills[_active] = make.call("%s %s" % [label, _active.get_slice("_", 1)])
	scenario["battle_skills"] = skills
	edited.emit()
	_reload()


# 常に効く技（BATTLE-HOOKS §2.1、#1608）：攻撃の形を変えず、合図だけを持つ。例は「盾の心得」と同じ形。
static func _new_passive_skill(skill_name: String) -> Dictionary:
	return {"name": skill_name, "kind": "passive",
		"hooks": [{"on": "attacked", "lua": "exp_add(hook_unit(), hook_amount() * 0.5)"}]}


# 原作式の技（#1497）：まっすぐ飛ぶ矢の部品1つから始める（自作の数値）。
static func _new_classic_skill(skill_name: String) -> Dictionary:
	return {"name": skill_name, "kind": Skill.Classic.KIND, "entry": "shot", "parts": {"shot": {
		"note": "まっすぐ飛ぶ矢", "func": "missile", "str": {"type": "attack", "pct": 100},
		"check": 256, "range": 320, "speed": 10, "w": 8, "h": 8}}}


# 新規と複製のどちらでも既存の割り当てに使うIDを上書きしない。
func _available_skill_id(skills: Dictionary, prefix: String) -> String:
	var number := 1
	while skills.has("%s_%d" % [prefix, number]):
		number += 1
	return "%s_%d" % [prefix, number]


func _duplicate_skill() -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	if not skills.has(_active):
		return
	var source: Dictionary = skills[_active]
	var copy := source.duplicate(true)
	copy.name = String(source.name) + "（複製）"
	_active = _available_skill_id(skills, _active)
	skills[_active] = copy
	edited.emit()
	_reload()


func _next_skill_user(id: String) -> String:
	var skills: Dictionary = scenario.get("battle_skills", {})
	for other: String in skills:
		for key: String in Skill.FIELD_OPTION_LINKS + Skill.CHILD_LINKS:
			var link: Variant = skills[other].get(key)
			if link is Dictionary and (link.get("skill") == id or id in Skill.child_option_ids(link)):
				var label := String(skills[other].get("name", "")).strip_edges()
				return other if label.is_empty() else label
		var expiry: Variant = skills[other].get("field_expiry_followup")
		if expiry is Dictionary and id in Skill.child_option_ids(expiry):
			var label := String(skills[other].get("name", "")).strip_edges()
			return other if label.is_empty() else label
		var groups: Dictionary = skills[other].get("mixed_followup", {})
		for group: Dictionary in groups.values():
			if id in Skill.child_option_ids(group):
				var label := String(skills[other].get("name", "")).strip_edges()
				return other if label.is_empty() else label
	return ""


# 使用中のものだけ確認し、決定するまで技も人材も変えない。
func _confirm_skill_deletion() -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	if not skills.has(_active):
		return
	var user_name := _next_skill_user(_active)
	if not user_name.is_empty():
		_notice.text = "「%s」の着弾後の技で使用中です。先にその割り当てを外してください。" % user_name
		return
	var names := PackedStringArray()
	for person: Dictionary in scenario.persons:
		if person.get("battle_skill", "") == _active or _active in person.get("battle_passives", []) \
				or _active in person.get("battle_extra_skills", []):
			names.append(String(person.get("name", person.id)))
	if names.is_empty():
		_delete_skill(_active)
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "SkillDeleteConfirm"
	dialog.title = "技の削除"
	dialog.ok_button_text = "割り当てを外して削除"
	var affected := "、".join(names.slice(0, 4))
	if names.size() > 4:
		affected += " ほか%d人" % (names.size() - 4)
	dialog.dialog_text = "「%s」を使う人材：%s\n削除すると、この技の割り当てを外します。" % [skills[_active].name, affected]
	dialog.confirmed.connect(_delete_skill.bind(_active))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(520, 0))


func _delete_skill(id: String) -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	if not _next_skill_user(id).is_empty() or not skills.erase(id):
		return
	for person: Dictionary in scenario.persons:
		if person.get("battle_skill", "") == id:
			person.erase("battle_skill")
		var passives: Variant = person.get("battle_passives")
		if passives is Array and (passives as Array).has(id):
			(passives as Array).erase(id)
			if (passives as Array).is_empty():
				person.erase("battle_passives")
		Skill.person_forget_skill(person, id)
	edited.emit()
	_reload()


# 選べる兵種がなければ、保存できない召喚の技を作らない。
func _add_summon() -> void:
	var choices := _summon_choices()
	if choices.is_empty():
		_notice.text = "召喚できる兵種がありません。"
		return
	var first: String = "soldier" if "soldier" in choices else choices[0]
	# 新しく作る召喚の技には★の召喚の設定を書く（BATTLE-SUMMON-SKILLS §1.1・§10、段階 S7）。
	_add_skill("summon", "召喚", func(label: String) -> Dictionary:
		var made := Skill.summon_wave(label, first)
		made["summon"] = SummonPanel.star()
		return made)


# 表示名順に並べ、選択欄には名前と別に参照用のIDを保持する。
func _summon_choices() -> Array[String]:
	var choices: Array[String] = []
	for id: String in unit_defs:
		if Skill.summon_unit_exists(id, unit_defs):
			choices.append(id)
	choices.sort_custom(func(a: String, b: String) -> bool:
		return String(unit_defs[a].name).naturalnocasecmp_to(String(unit_defs[b].name)) < 0)
	return choices


# 発動の条件と、一回の設定数・同時に残れる上限を読み分けられるようにする。
func _update_summon_summary(summary: Label, skill: Dictionary) -> void:
	summary.text = ("基本射程 %.2f マス以内の敵を狙って詠唱します。\n" +
		"一度に最大 %d 体　術者ごとの生存上限 %d 体\n" +
		"出現位置は空き足場で決まり、足場や生存枠が足りなければ出る数が減ります。") % [
		skill.reach, int(Skill.summon_count_of(skill)), skill.alive_cap]


# 同名の兵種にはIDを補い、空の項目や自由入力を使わせない。
func _add_summon_picker(grid: GridContainer, skill: Dictionary, preview: Control) -> void:
	var label := Label.new()
	label.text = "召喚する兵種"
	grid.add_child(label)
	var picker := OptionButton.new()
	picker.name = "SkillSummonUnit"
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(picker)
	var choices := _summon_choices()
	var names := {}
	for id: String in choices:
		var unit_name: String = unit_defs[id].name
		names[unit_name] = int(names.get(unit_name, 0)) + 1
	for id: String in choices:
		var unit_name: String = unit_defs[id].name
		picker.add_item("%s（%s）" % [unit_name, id] if names[unit_name] > 1 else unit_name)
		picker.set_item_metadata(picker.item_count - 1, id)
	picker.select(choices.find(skill.unit))
	picker.item_selected.connect(func(i: int):
		skill.unit = String(picker.get_item_metadata(i))
		preview.queue_redraw()
		edited.emit())


# 味方への当たり方。0=当たらない（既定） 1=味方の建物だけ 2=味方の兵と建物。
func _add_friendly_fire_picker(grid: GridContainer, skill: Dictionary) -> void:
	var label := Label.new()
	label.text = "味方への当たり方"
	grid.add_child(label)
	var options := OptionButton.new()
	options.name = "SkillFriendlyFire"
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.tooltip_text = "敵側の建物には必ず当たります。味方に当てるかを選びます。"
	options.add_item("当たらない")
	options.add_item("味方の建物だけ")
	options.add_item("味方の兵と建物")
	options.select(clampi(int(skill.get("friendly_fire", 0)), 0, 2))
	options.item_selected.connect(func(index: int):
		if index == 0:
			skill.erase("friendly_fire")
		else:
			skill.friendly_fire = index
		edited.emit()
		_status())
	grid.add_child(options)


# 当てるたびに奪う経験値（成長④ #1362）。0 は欄を書かず、従来と同じ保存のままにする。
#   成長（growth）のある作品の戦闘でだけ効く。
func _add_exp_steal_field(grid: GridContainer, skill: Dictionary) -> void:
	var label := Label.new()
	label.text = "当てるたびに奪う経験値"
	grid.add_child(label)
	var field := SpinBox.new()
	field.name = "SkillExpSteal"
	field.min_value = 0.0
	field.max_value = Skill.EXP_STEAL_MAX
	field.step = 0.1
	field.value = float(skill.get("exp_steal", 0.0))
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.tooltip_text = "当たるたびに、相手（の本人）から自分（の本人）へ経験値を移します。相手に残っている分まで。0 で使いません。成長のある作品だけで効きます。"
	field.value_changed.connect(func(value: float):
		if value <= 0.0:
			skill.erase("exp_steal")
		else:
			skill["exp_steal"] = value
		edited.emit()
		_status())
	grid.add_child(field)


# 命中で付く状態を選ぶ。効果なしの技は従来と同じ保存のままにする。
func _add_on_hit_picker(grid: GridContainer, skill: Dictionary) -> void:
	var label := Label.new()
	label.text = "命中で付く状態"
	grid.add_child(label)
	var options := OptionButton.new()
	options.name = "SkillOnHitEffect"
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.tooltip_text = "攻撃が当たり、相手が生き残った場合に、耐性に応じて状態が付きます。続く時間のある効果を選べます。"
	var active_effect: String = skill.get("on_hit_effect", "")
	options.add_item("なし")
	options.set_item_metadata(0, "")
	for id: String in _effect_choices:
		options.add_item(_effect_catalog[id].name)
		var index := options.item_count - 1
		options.set_item_metadata(index, id)
		if id == active_effect:
			options.select(index)
	if not active_effect.is_empty() and active_effect not in _effect_choices:
		var named := String(_effect_catalog.get(active_effect, {}).get("name", active_effect))
		var legacy := Skill.ON_HIT_EFFECTS.has(active_effect) and _effect_catalog.has(active_effect)
		options.add_item(named + ("（旧設定）" if legacy else "（効果がないか、時間が未設定）"))
		var index := options.item_count - 1
		options.set_item_metadata(index, active_effect)
		options.select(index)
		options.set_item_disabled(index, true)
	options.item_selected.connect(_choose_on_hit.bind(options, skill))
	if skill.has("on_hit_lua"):
		options.disabled = true
		options.tooltip_text = "命中時のLuaが状態を決めます。Luaを消すと、この選択を再び使えます。"
	grid.add_child(options)
	if Skill.supports_hit_lua(skill.kind):
		var caption := Label.new()
		caption.text = "命中時のLua"
		grid.add_child(caption)
		var edit := _button(grid, "Luaを編集…" if skill.has("on_hit_lua") else "Luaを書く…", _open_hit_lua.bind(skill))
		edit.name = "SkillHitLuaOpen"
		_add_extra_lua_buttons(grid, skill)


# 補助の技の欄を直したら、下見と保存の印と左下の案内を更新する。
func _buff_changed(preview: SkillPreview) -> void:
	preview.queue_redraw()
	edited.emit()
	_status()


# 補助の技は「命中時のLua」と同じ画面を「かけたときのLua」として使う。
func _add_buff_lua_button(grid: GridContainer, skill: Dictionary) -> void:
	var caption := Label.new()
	caption.text = "かけたときのLua"
	grid.add_child(caption)
	var edit := _button(grid, "Luaを編集…" if skill.has("on_hit_lua") else "Luaを書く…", _open_hit_lua.bind(skill))
	edit.name = "SkillHitLuaOpen"
	edit.tooltip_text = "状態がかかった味方1人ずつに動くLuaを書きます。"
	_add_extra_lua_buttons(grid, skill)


# 命中する技・補助の技だけに、戻る直前のLuaと印のLuaの入口を足す（#1468 段階E2）。
func _add_extra_lua_buttons(grid: GridContainer, skill: Dictionary) -> void:
	for key: String in ["rewind_lua", "timer_lua"]:
		var rewind := key == "rewind_lua"
		var caption := Label.new()
		caption.text = "戻る直前のLua" if rewind else "印のLua"
		grid.add_child(caption)
		var edit := _button(grid, "Luaを編集…" if skill.has(key) else "Luaを書く…", _open_hit_lua.bind(skill, key))
		edit.name = "SkillRewindLuaOpen" if rewind else "SkillTimerLuaOpen"
		edit.tooltip_text = ("時が保存の刻みへ戻る直前に、戻る前の戦場で1回動くLuaを書きます。" if rewind
			else "技のLuaが付けた時限の印の時刻が来たときに動くLuaを書きます。")


# 命中のLuaとは独立に、技を始める前の発動条件を編集する。
func _add_cast_lua_button(grid: GridContainer, skill: Dictionary) -> void:
	var caption := Label.new()
	caption.text = "発動条件のLua"
	grid.add_child(caption)
	var edit := _button(grid, "条件を編集…" if skill.has("cast_lua") else "条件を書く…", _open_cast_lua.bind(skill))
	edit.name = "SkillCastLuaOpen"
	edit.tooltip_text = "使う側と対象の体力などを読み、発動を許す条件をLuaで書きます。"


# 本文と試し実行の入力を分け、戦闘で使うのと同じLuaで確かめる。
func _open_cast_lua(skill: Dictionary) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "SkillCastLuaDialog"
	dialog.title = String(skill.name) + "の発動条件Lua"
	dialog.ok_button_text = "保存"
	dialog.cancel_button_text = "キャンセル"
	dialog.dialog_hide_on_ok = false
	var fields := VBoxContainer.new()
	dialog.add_child(fields)
	var intro := Label.new()
	intro.text = ("true を返すと発動でき、false を返すと保留します。空欄なら既定のままです。\n"
		+ "使う側：caster_hp() / caster_max_hp()　　対象：target_hp() / target_max_hp()\n"
		+ "経過した戦闘の刻み：battle_tick()")
	fields.add_child(intro)
	var source := CodeEdit.new()
	source.name = "SkillCastLuaSource"
	source.custom_minimum_size = Vector2(610, 156)
	source.size_flags_vertical = Control.SIZE_EXPAND_FILL
	source.gutters_draw_line_numbers = true
	source.placeholder_text = "return target_hp() < target_max_hp() * 0.5"
	source.text = skill.get("cast_lua", "")
	fields.add_child(source)
	preload("res://scripts/strategy/lua_author_reference.gd").add_source_button(fields, source, "cast")

	var sample := GridContainer.new()
	sample.columns = 4
	fields.add_child(sample)
	var inputs: Array[SpinBox] = [
		_cast_lua_sample(sample, "使う側の体力", "SkillCastLuaCasterHp", 100, 0),
		_cast_lua_sample(sample, "最大体力", "SkillCastLuaCasterMaxHp", 100, 1),
		_cast_lua_sample(sample, "対象の体力", "SkillCastLuaTargetHp", 60, 0),
		_cast_lua_sample(sample, "最大体力", "SkillCastLuaTargetMaxHp", 100, 1),
	]
	var trial := HBoxContainer.new()
	fields.add_child(trial)
	inputs.append(_cast_lua_sample(trial, "戦闘の刻み", "SkillCastLuaTick", 1, 0, 1000000, 1))
	inputs[4].size_flags_horizontal = Control.SIZE_FILL
	var notice := Label.new()
	notice.name = "SkillCastLuaProblem"
	notice.custom_minimum_size = Vector2(610, 55)
	notice.max_lines_visible = 3
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.text = "試すと、指定した体力と刻みでの発動条件を表示します。"
	_button(trial, "試す", _trial_cast_lua.bind(source, inputs, notice)).name = "SkillCastLuaTry"
	fields.add_child(notice)

	dialog.confirmed.connect(_save_cast_lua.bind(dialog, skill, source, notice))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(678, 440))
	source.grab_focus()


# 試し実行だけで使う入力値を、ラベル付きで用意する。
func _cast_lua_sample(parent: Container, caption: String, id: StringName, initial: float,
		minimum: float, maximum := 100000.0, step := 0.1) -> SpinBox:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	var sample := SpinBox.new()
	sample.name = id
	sample.min_value = minimum
	sample.max_value = maximum
	sample.step = step
	sample.value = initial
	sample.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(sample)
	return sample


# この場で試した結果だけを表示し、技や作品の本文には書き込まない。
func _trial_cast_lua(source: CodeEdit, inputs: Array[SpinBox], notice: Label) -> void:
	if source.text.strip_edges().is_empty():
		notice.text = "Luaは空欄です。技の既定の条件を使います。"
		return
	var caster_hp := inputs[0].value
	var caster_max := inputs[1].value
	var target_hp := inputs[2].value
	var target_max := inputs[3].value
	if caster_hp > caster_max or target_hp > target_max:
		notice.text = "試しの体力は、それぞれの最大体力以下にしてください。"
		return
	var trial := CastLua.new()
	var problem := trial.compile("試し", source.text)
	if not problem.is_empty():
		notice.text = "発動条件Lua：%s" % problem
		return
	var result := trial.evaluate("試し", int(inputs[4].value), caster_hp, caster_max, target_hp, target_max)
	if not String(result.problem).is_empty():
		notice.text = "発動条件Lua：%s" % result.problem
	else:
		notice.text = "この条件では発動できます。" if result.allowed else "この条件では発動を保留します。"


# 本文は構文を確認してからそのまま保存し、空欄では条件を外す。
func _save_cast_lua(dialog: ConfirmationDialog, skill: Dictionary, source: CodeEdit, notice: Label) -> void:
	var text := source.text
	if text.strip_edges().is_empty():
		skill.erase("cast_lua")
	else:
		var problem := CastLua.new().compile("発動条件", text)
		if not problem.is_empty():
			notice.text = "発動条件Lua：%s" % problem
			return
		skill.cast_lua = text
	dialog.queue_free()
	_show_skill(_active)
	edited.emit()


# 本文を試す欄は保存から分け、試し実行では作品にも戦闘にも変更を加えない。
func _open_hit_lua(skill: Dictionary, key := "on_hit_lua") -> void:
	var extra := key != "on_hit_lua"
	var prefix := "SkillRewindLua" if key == "rewind_lua" else ("SkillTimerLua" if key == "timer_lua" else "SkillHitLua")
	var dialog := ConfirmationDialog.new()
	dialog.name = prefix + "Dialog"
	var buff: bool = skill.get("kind") == "ally_buff"
	dialog.title = String(skill.name) + ("のかけたときのLua" if buff else "の命中時のLua")
	if extra:
		dialog.title = String(skill.name) + ("の戻る直前のLua" if key == "rewind_lua" else "の印のLua")
	dialog.ok_button_text = "保存"
	dialog.cancel_button_text = "キャンセル"
	dialog.dialog_hide_on_ok = false
	var fields := VBoxContainer.new()
	dialog.add_child(fields)
	var intro := Label.new()
	intro.text = "命中した敵の状態を apply_status(効果ID) で付与、remove_status(効果ID) で解除します。\nLuaを空欄で保存すると、固定の状態を使います。"
	if buff:
		intro.text = "かかった味方1人ずつに動きます。hit_target() がかかった人、hit_attacker() が使った人です。\nLuaを空欄で保存すると、Luaを使いません。"
	if extra:
		intro.text = ("時が保存の刻みへ戻る直前に、戻る前の戦場で1回動きます。" if key == "rewind_lua"
			else "この技のLuaが付けた時限の印の時刻が来たときに動きます。") + "\nLuaを空欄で保存すると、Luaを使いません。"
	fields.add_child(intro)
	var source := CodeEdit.new()
	source.name = prefix + "Source"
	source.custom_minimum_size = Vector2(560, 170)
	source.size_flags_vertical = Control.SIZE_EXPAND_FILL
	source.gutters_draw_line_numbers = true
	source.placeholder_text = "if hit_damage() >= 12 then\n    apply_status(\"poison\")\nend"
	source.text = skill.get(key, "")
	fields.add_child(source)
	preload("res://scripts/strategy/lua_author_reference.gd").add_source_button(fields, source,
		"rewind" if key == "rewind_lua" else ("timer" if key == "timer_lua" else "hit"))
	if extra:
		var problem_only := Label.new()
		problem_only.name = prefix + "Problem"
		problem_only.custom_minimum_size = Vector2(560, 40)
		problem_only.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fields.add_child(problem_only)
		dialog.confirmed.connect(_save_hit_lua.bind(dialog, skill, source, problem_only, key))
		dialog.canceled.connect(dialog.queue_free)
		add_child(dialog)
		dialog.popup_centered(Vector2i(620, 300))
		source.grab_focus()
		return
	_add_hit_lua_help(fields, source, buff)
	var trial := HBoxContainer.new()
	fields.add_child(trial)
	var label := Label.new()
	label.text = "試しのダメージ"
	trial.add_child(label)
	var damage := SpinBox.new()
	damage.name = "SkillHitLuaDamage"
	damage.max_value = 10000
	damage.step = 0.1
	damage.value = 12
	trial.add_child(damage)
	var tick_label := Label.new()
	tick_label.text = "刻み"
	trial.add_child(tick_label)
	var tick := SpinBox.new()
	tick.name = "SkillHitLuaTick"
	tick.max_value = 1000000
	tick.step = 1
	tick.value = 1
	trial.add_child(tick)
	var problem := Label.new()
	problem.name = "SkillHitLuaProblem"
	problem.custom_minimum_size = Vector2(560, 60)
	problem.size.x = 560
	problem.max_lines_visible = 3
	problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problem.text = "試すと、指定したダメージと刻みでの結果を表示します。"
	_button(trial, "試す", _trial_hit_lua.bind(source, damage, tick, problem)).name = "SkillHitLuaTry"
	fields.add_child(problem)
	dialog.confirmed.connect(_save_hit_lua.bind(dialog, skill, source, problem))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(620, 360))
	source.grab_focus()


# 命中Luaに公開している関数と、試すときと同じ効果候補をその場で示す。buff は補助の技の「かけたときのLua」。
func _add_hit_lua_help(fields: VBoxContainer, source: CodeEdit, buff := false) -> void:
	var toggle := CheckButton.new()
	toggle.name = "SkillHitLuaHelpToggle"
	toggle.text = "関数と効果ID"
	fields.add_child(toggle)
	var help := VBoxContainer.new()
	help.name = "SkillHitLuaHelp"
	fields.add_child(help)
	help.hide()
	toggle.toggled.connect(help.set_visible)

	var functions := Label.new()
	functions.name = "SkillHitLuaFunctions"
	functions.text = (
		"hit_damage()  命中で与えたダメージを読む\n"
		+ "battle_tick()  命中した戦闘の刻みを読む\n"
		+ "apply_status(effect_id)  当たった敵に指定の状態を付ける\n"
		+ "remove_status(effect_id)  当たった敵の指定状態を全段解除する（1命中で付与か解除を1件）"
	)
	if buff:
		functions.text = (
			"hit_target()  かかった味方の番号を読む（hit_attacker() は使った人）\n"
			+ "apply_status(effect_id)  かかった人に別の状態も付ける\n"
			+ "remove_status(effect_id)  かかった人の指定状態を全段解除する（1回で付与か解除を1件）\n"
			+ "status_apply(unit, effect_id)  指定した人に状態をかける（select_units{...} で選んだ人など）"
		)
	help.add_child(functions)

	var row := HBoxContainer.new()
	help.add_child(row)
	var effects := OptionButton.new()
	effects.name = "SkillHitLuaHelpEffect"
	effects.fit_to_longest_item = false
	effects.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	effects.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	effects.tooltip_text = "続く時間がある効果を、名前とIDで選びます。"
	row.add_child(effects)
	for id: String in _effect_choices:
		effects.add_item("%s（%s）" % [_effect_catalog[id].name, id])
		effects.set_item_metadata(effects.item_count - 1, id)
	var copy := _button(row, "呼び出しをコピー", _copy_hit_effect_call.bind(effects))
	copy.name = "SkillHitLuaHelpCopy"
	var insert := _button(row, "カーソル位置に挿入", _insert_hit_effect_call.bind(effects, source))
	insert.name = "SkillHitLuaHelpInsert"
	if effects.item_count == 0:
		effects.add_item("選べる効果がありません")
		effects.disabled = true
		copy.disabled = true
		insert.disabled = true


# 効果IDをLuaの文字列にして、コピーと挿入で同じ呼び出しを使う。
func _hit_effect_call(effects: OptionButton) -> String:
	return "apply_status(%s)" % JSON.stringify(effects.get_selected_metadata())


# 選んだ呼び出しだけをクリップボードに写す。
func _copy_hit_effect_call(effects: OptionButton) -> void:
	DisplayServer.clipboard_set(_hit_effect_call(effects))


# 本文のカーソル位置に呼び出しを入れ、キーボードで編集を続けられるようにする。
func _insert_hit_effect_call(effects: OptionButton, source: CodeEdit) -> void:
	source.insert_text_at_caret(_hit_effect_call(effects))
	source.grab_focus()

# 実戦と同じLuaで、作者が指定したダメージと刻みの結果を表示する。
func _trial_hit_lua(source: CodeEdit, damage: SpinBox, tick: SpinBox, notice: Label) -> void:
	var trial := HitLua.new()
	var problem := trial.compile("試し", source.text)
	if not problem.is_empty():
		notice.text = problem
		return
	var result := trial.evaluate("試し", damage.value, int(tick.value), _effect_choices)
	if not String(result.problem).is_empty():
		notice.text = result.problem
	elif result.has("remove"):
		notice.text = "「%s」の解除を要求します。相手に付いていれば全段解除します。" % result.remove
	elif String(result.effect).is_empty():
		notice.text = "この条件では状態を付けません。"
	else:
		notice.text = "「%s」を要求します。通常戦闘では相手の耐性も使います。" % result.effect


# 空欄なら固定の設定を復帰し、構文が正しい本文だけを作品へ書く。
func _save_hit_lua(dialog: ConfirmationDialog, skill: Dictionary, source: CodeEdit, notice: Label, key := "on_hit_lua") -> void:
	var text := source.text
	if text.strip_edges().is_empty():
		skill.erase(key)
	else:
		var label := "かけたときのLua" if skill.get("kind") == "ally_buff" else "命中時のLua"
		if key == "rewind_lua":
			label = "戻る直前のLua"
		elif key == "timer_lua":
			label = "印のLua"
		var problem := HitLua.new().compile("命中時", text, label)
		if not problem.is_empty():
			notice.text = problem
			return
		skill[key] = text
	dialog.queue_free()
	_show_skill(_active)
	edited.emit()


# 保存値は表示名と分け、各言語で同じ状態を使う。
func _choose_on_hit(index: int, options: OptionButton, skill: Dictionary) -> void:
	var id: String = options.get_item_metadata(index)
	if id.is_empty():
		skill.erase("on_hit_effect")
	else:
		skill.on_hit_effect = id
	edited.emit()
	_status()


func _show_skill(id: String) -> void:
	_active = id
	_classic_preview_editor = null
	_muzzle_preview = null
	_volley_preview = null
	_muzzle_bone = null
	_muzzle_bones = null
	for panel in [_settings, _preview_panel]:
		for child in panel.get_children():
			panel.remove_child(child)
			child.queue_free()
	_duplicate_button.disabled = id.is_empty()
	_delete_button.disabled = id.is_empty()
	_status()
	if id.is_empty():
		return
	var skill: Dictionary = scenario.battle_skills[id]
	var name_field := LineEdit.new()
	name_field.name = "SkillName"
	name_field.placeholder_text = "技の名前"
	name_field.text = skill.name
	name_field.text_changed.connect(func(value: String):
		var previous: String = skill.name
		skill.name = value
		_refresh_skill_labels(scenario.battle_skills, previous, value)
		edited.emit())
	_settings.add_child(name_field)
	# 原作式の技（#1492）は部品の木を持つ。専用の画面（#1497）で、真ん中の列に部品の木・再生・Lua、
	# 右の列に選んだ部品の欄を出す。今の種類の欄（射程など）は原作式の技には書かない。
	if skill.kind == Skill.Classic.KIND:
		var classic := ClassicEditor.new(scenario, id)
		classic.edited.connect(func():
			edited.emit()
			_status())
		_settings.add_child(classic)
		_preview_panel.add_child(classic.side)
		_classic_preview_editor = classic
		classic.preview_owner_cleared.connect(func(): focus_classic_preview_person(""))
		focus_classic_preview_person(_preview_caster_id)
		return
	# 常に効く技（#1608）は攻撃の欄を持たず、合図の部品だけを出す。
	if skill.kind == "passive":
		var about := Label.new()
		about.name = &"SkillPassiveAbout"
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.text = "常に効く技：攻撃の形は変えず、合図と常にかかる状態だけを足します（人材の隊長は兵種の普通の攻撃のままです）。"
		_settings.add_child(about)
		_add_passive_statuses(skill, id)
		_add_hooks_panel(skill)
		return
	var grid := GridContainer.new()
	grid.columns = 2
	_settings.add_child(grid)
	var numbers := {}
	var strike: bool = skill.kind == "fixed_strike"
	var area: bool = skill.kind == "area_burst"
	var repeating_area := area and not skill.has("arc_height")
	var ground: bool = skill.kind == "ground_field"
	var orbit := ground and skill.has("orbit_radius")
	var summoning: bool = skill.kind == "summon_wave"
	var chain: bool = skill.kind == "chain_shot"
	var beam: bool = skill.kind == "instant_beam"
	var fields := STRIKE_FIELDS
	match skill.kind:
		"homing_shot": fields = PROJECTILE_FIELDS
		"piercing_shot": fields = PROJECTILE_FIELDS + [PIERCING_HITS_FIELD]
		"instant_beam": fields = BEAM_FIELDS
		"ricochet_shot": fields = PROJECTILE_FIELDS + [RICOCHET_BOUNCES_FIELD]
		"chain_shot": fields = CHAIN_FIELDS
		"area_burst": fields = AREA_FIELDS if repeating_area else ARC_FIELDS
		"ground_field": fields = ORBIT_FIELDS if orbit else GROUND_FIELDS
		"summon_wave": fields = SUMMON_FIELDS
		"ally_heal": fields = HEAL_FIELDS
		"ally_buff": fields = []
	for spec: Array in fields:
		var key: String = spec[0]
		var data: Dictionary = skill.projectile_muzzle if beam and key in ["forward", "side"] else skill
		var label := Label.new()
		label.text = "落下開始の高さ（段）" if key == "arc_height" and skill.get("arc_drop", false) else spec[2]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = spec[1]
		field.min_value = spec[3]
		field.max_value = spec[4]
		field.step = float(spec[5]) if spec.size() > 5 else 0.01
		field.value = float(data.get(key, FIELD_DEFAULTS.get(key, spec[3])))
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(field)
		numbers[spec[0]] = field
		if key == "max_hits":
			label.name = &"SkillPiercingMaxHitsLabel"
	var preview := SkillPreview.new()
	preview.name = "SkillPreview"
	preview.skill = skill
	preview.unit_defs = unit_defs
	if skill.kind == "ally_buff":
		preview.buff_labels = TargetPanel.preview_labels(scenario.persons, _effect_catalog)
		TargetPanel.add_to(grid, skill, scenario.persons, _effect_catalog, _effect_choices, _buff_changed.bind(preview))
	# 範囲の技・回復の技の対象の選び方（#1836）。書かなければ今までどおり。
	if skill.kind in TargetField.KINDS:
		TargetField.add_to(grid, skill, scenario.persons, _effect_catalog, _buff_changed.bind(preview))
	if skill.kind == "piercing_shot":
		_add_piercing_rehit_settings(grid, skill, preview)
	# 召喚の設定がある技は、呼ぶもの（兵種・人材の一覧）を召喚の設定の部品で選ぶ（段階 S7）。
	if summoning and not skill.has("summon"):
		_add_summon_picker(grid, skill, preview)
	if summoning and SummonPanel.new(skill, unit_defs, [], {}).calls_persons():
		# 人材を呼ぶ技は、呼ぶ数＝並べた人数（count は書かない）。
		numbers.count.visible = false
		grid.get_child(numbers.count.get_index() - 1).visible = false
	_add_cast_lua_button(grid, skill)
	if _shows_vt_fields(skill):
		_add_vt_damage_fields(grid, skill)
	if skill.kind == "ally_buff":
		_add_buff_lua_button(grid, skill)
	if Skill.supports_friendly_fire(skill.kind):
		_add_friendly_fire_picker(grid, skill)
	if Skill.accepts_on_hit(skill.kind):
		_add_on_hit_picker(grid, skill)
		_add_exp_steal_field(grid, skill)
	if skill.kind == "homing_shot":
		_add_impact_splash_settings(grid, skill, preview)
	if strike:
		_add_lunge_settings(grid, skill, numbers.hit_start, preview)
		_add_particle_settings(grid, skill, "fixed_strike_particles")
	elif summoning:
		_add_particle_settings(grid, skill, "summon_particles")
	elif ground:
		_add_particle_settings(grid, skill, "ground_particles")
	elif area:
		_add_particle_settings(grid, skill, "area_burst_particles")
	elif beam or Skill.supports_volley(skill.kind):
		_add_particle_settings(grid, skill, "beam_particles" if beam else "projectile_particles")
	preview.custom_minimum_size.y = 142 if area or ground or beam or summoning else 126 if skill.kind in ["ally_heal", "ally_buff", "ricochet_shot", "chain_shot"] else 104
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_panel.add_child(preview)
	if skill.kind == "ally_heal":
		_add_heal_preview_inputs(preview)
	var summon_summary: Label
	if summoning:
		summon_summary = Label.new()
		summon_summary.name = "SkillSummonPreviewSummary"
		# 初回の折り返しにも中央列の幅を使い、窓が縦に広がりすぎないようにする。
		summon_summary.size.x = _preview_panel.custom_minimum_size.x
		summon_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview_panel.add_child(summon_summary)
		_update_summon_summary(summon_summary, skill)
	var seek := HSlider.new()
	if ground:
		_add_ground_expiry_settings(grid, skill, preview, seek)
	if skill.kind == "homing_shot":
		_add_impact_followup_settings(grid, skill, preview, seek)
	var volley_timeline: VolleyTimeline
	if Skill.supports_volley(skill.kind):
		volley_timeline = VolleyTimeline.new()
		volley_timeline.name = "SkillVolleyTimeline"
		volley_timeline.preview = preview
		volley_timeline.seek = seek
		_volley_preview = volley_timeline
		volley_timeline.visible = skill.has("projectile_volley")
		var interruption := _add_volley_interruption_preview(volley_timeline)
		_add_volley_terrain_preview(volley_timeline)
		_add_volley_settings(skill, volley_timeline, interruption)
		_refresh_volley_reuse_from_person()
		_add_muzzle_settings(skill, seek)
	if volley_timeline != null:
		_preview_panel.add_child(volley_timeline)
	seek.name = "SkillPreviewTime"
	seek.max_value = _skill_preview_end(skill, volley_timeline)
	seek.step = 1.0 / PREVIEW_TICK_RATE if beam else 0.01
	seek.tooltip_text = "ドラッグで再生位置を移動します。光線は左・右キーで1コマずつ移動します。"
	seek.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	var clock := Label.new()
	clock.name = "SkillPreviewClock"
	clock.text = _preview_clock(0.0)
	_preview_panel.add_child(clock)
	seek.value_changed.connect(func(at: float):
		clock.text = _preview_clock(at)
		preview.time = at
		preview.queue_redraw()
		if volley_timeline != null:
			volley_timeline.queue_redraw()
		if _muzzle_preview != null:
			_muzzle_preview.time = at
			_muzzle_preview.queue_redraw())
	_preview_panel.add_child(seek)
	# 0.01秒のつまみでも、発動する刻みの手前に丸めない。
	preview.seek_requested.connect(func(seconds: float):
		seek.value = ceilf(seconds / seek.step - 1e-7) * seek.step)
	if strike or area or ground or skill.kind in ["homing_shot", "piercing_shot", "ricochet_shot"]:
		_add_hit_guide_controls(preview, seek)
	var update_arc_defeat := Callable()
	if area and skill.has("arc_height"):
		update_arc_defeat = _add_arc_caster_defeat(preview)
	if strike:
		_limits(numbers, skill)
	elif summoning:
		_summon_limits(numbers, skill)
	elif chain:
		_chain_limits(numbers, skill)
	elif ground:
		_ground_limits(numbers, skill)
	elif repeating_area:
		numbers.pulse_interval.editable = SkillPreview.area_count(skill) > 1
	if summoning:
		_add_summon_panel(skill, id, preview, summon_summary)
	for key: String in numbers:
		var data: Dictionary = skill.projectile_muzzle if beam and key in ["forward", "side"] else skill
		numbers[key].value_changed.connect(func(value: float):
			data[key] = int(value) if key in ["count", "alive_cap", "pulse_count", "max_hits", "max_bounces", "max_hops"] else value
			if strike:
				_limits(numbers, skill)
			elif summoning:
				_summon_limits(numbers, skill)
				_update_summon_summary(summon_summary, skill)
			elif chain:
				_chain_limits(numbers, skill)
			elif ground:
				_ground_limits(numbers, skill)
			elif repeating_area:
				numbers.pulse_interval.editable = SkillPreview.area_count(skill) > 1
			seek.max_value = _skill_preview_end(skill, volley_timeline)
			preview.time = seek.value
			if key == "windup" and update_arc_defeat.is_valid():
				update_arc_defeat.call()
			preview.queue_redraw()
			if volley_timeline != null:
				volley_timeline.queue_redraw()
			edited.emit())
	_add_hooks_panel(skill)


# 召喚の設定の部品（BATTLE-SUMMON-SKILLS §10、段階 S7）。呼ぶものの切り替えなどで数の欄が変わるときは画面を作り直す。
func _add_summon_panel(skill: Dictionary, id: String, preview: Control, summary: Label) -> void:
	var panel := SummonPanel.new(skill, unit_defs, scenario.get("persons", []), scenario.get("battle_skills", {}))
	panel.edited.connect(func():
		preview.queue_redraw()
		if is_instance_valid(summary):
			_update_summon_summary(summary, skill)
		edited.emit()
		_status())
	panel.layout_changed.connect(func(): _show_skill.call_deferred(id))
	_settings.add_child(panel)


# 合図の部品（#1608）。どの種類の技の欄の下にも置く（BATTLE-HOOKS §7）。
func _add_hooks_panel(skill: Dictionary) -> void:
	var panel := HooksPanel.new(skill)
	panel.edited.connect(func():
		edited.emit()
		_status())
	_settings.add_child(panel)


# 常に効く技の「常にかかる状態」（#1539 段階 H5b、BATTLE-HOOKS §2.1・§7）：状態と重ね数の行（最大8行）。
#   戦闘の始めと遅れて着いた部隊に、時間で切れない形でかかる。選べる状態は続く時間を持つ作品の状態だけ。
#   行を足す・消すと画面を作り直す（合図の欄の「1件以上要る」が変わるため）。
func _add_passive_statuses(skill: Dictionary, id: String) -> void:
	var box := VBoxContainer.new()
	box.name = &"SkillPassiveStatuses"
	var head := Label.new()
	head.text = "常にかかる状態（倒れる代わりに残る「踏みとどまる」状態などを、時間で切れない形でかけます）"
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(head)
	var rows: Array = skill.get("statuses", [])
	for index in rows.size():
		var row: Dictionary = rows[index]
		var line := HBoxContainer.new()
		line.name = "SkillPassiveStatus%d" % index
		var pick := OptionButton.new()
		pick.name = &"SkillPassiveStatusId"
		pick.custom_minimum_size.x = 220
		for choice: String in _effect_choices:
			pick.add_item(String(_effect_catalog[choice].get("name", choice)) + "（" + choice + "）")
			pick.set_item_metadata(pick.item_count - 1, choice)
			if choice == String(row.get("id", "")):
				pick.select(pick.item_count - 1)
		pick.item_selected.connect(func(at: int):
			row["id"] = String(pick.get_item_metadata(at))
			edited.emit()
			_status())
		line.add_child(pick)
		var count_label := Label.new()
		count_label.text = "重ね数"
		line.add_child(count_label)
		var count := SpinBox.new()
		count.name = &"SkillPassiveStatusStacks"
		count.min_value = 1
		count.max_value = Skill.PASSIVE_STACKS_MAX
		count.step = 1
		count.value = int(row.get("stacks", 1))
		count.value_changed.connect(func(value: float):
			if int(value) == 1:
				row.erase("stacks")
			else:
				row["stacks"] = int(value)
			edited.emit()
			_status())
		line.add_child(count)
		var remove := Button.new()
		remove.name = &"SkillPassiveStatusRemove"
		remove.text = "削除"
		remove.pressed.connect(func():
			rows.erase(row)
			if rows.is_empty():
				skill.erase("statuses")
			_passive_rows_changed(skill, id))
		line.add_child(remove)
		box.add_child(line)
	var add := Button.new()
	add.name = &"SkillPassiveStatusAdd"
	add.text = "＋ 常にかかる状態を足す"
	add.disabled = rows.size() >= Skill.PASSIVE_STATUS_LIMIT or _effect_choices.is_empty()
	if _effect_choices.is_empty():
		add.tooltip_text = "続く時間を持つ状態がこの作品にありません。状態の画面で作ってください。"
	elif add.disabled:
		add.tooltip_text = "常にかかる状態は%d件までです。" % Skill.PASSIVE_STATUS_LIMIT
	add.pressed.connect(func():
		var used := {}
		for row: Dictionary in skill.get("statuses", []):
			used[String(row.get("id", ""))] = true
		var choice: String = _effect_choices[0]
		for candidate: String in _effect_choices:
			if not used.has(candidate):
				choice = candidate
				break
		var list: Array = skill.get_or_add("statuses", [])
		list.append({"id": choice})
		_passive_rows_changed(skill, id))
	box.add_child(add)
	_settings.add_child(box)


func _passive_rows_changed(skill: Dictionary, id: String) -> void:
	# 状態が無くなったら合図が1件以上要る（無ければ例の1件を足して、保存できる形を保つ）。
	if not skill.has("statuses") and (skill.get("hooks", []) as Array).is_empty():
		skill["hooks"] = _new_passive_skill("").hooks
	edited.emit()
	_show_skill.call_deferred(id)


# 新方式の戦闘の欄（#1581）は、新方式の作品か、技にもう欄が書いてあるときだけ出す
#   （旧方式の作品では計算に使われないので、今までの画面のままにする）。
func _shows_vt_fields(skill: Dictionary) -> bool:
	if skill.kind in VT_FIELDS_SKIP:
		return false
	if UnitStats.vt_combat(scenario):
		return true
	for key: String in ["str", "attr", "mp", "add", "add_per"]:
		if skill.has(key):
			return true
	return false


func _add_vt_damage_fields(grid: GridContainer, skill: Dictionary) -> void:
	var caption := Label.new()
	caption.name = "SkillVtCaption"
	caption.text = "新方式の戦闘"
	caption.tooltip_text = "作品の rules に \"combat\": \"vt\" があるときに使う欄です。"
	grid.add_child(caption)
	grid.add_child(Control.new())
	# 威力の元：種類と%。「指定なし」は欄を消す（新方式では攻撃の100%として読む）。
	var parsed := UnitStats.parse_str(skill.get("str"))
	var kind_label := Label.new()
	kind_label.text = "威力の元"
	grid.add_child(kind_label)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(row)
	var kind := OptionButton.new()
	kind.name = "SkillVtStrType"
	kind.add_item("指定なし（攻撃の100%）")
	kind.set_item_metadata(0, "")
	var selected := 0
	for choice: Array in VT_STR_CHOICES:
		kind.add_item(choice[1])
		kind.set_item_metadata(kind.item_count - 1, choice[0])
		if not parsed.is_empty() and UnitStats.STR_TYPES[choice[0]] == parsed.type:
			selected = kind.item_count - 1
	kind.select(selected)
	row.add_child(kind)
	var pct := SpinBox.new()
	pct.name = "SkillVtStrPct"
	pct.min_value = 0.0
	pct.max_value = 100000.0
	pct.step = 1.0
	pct.suffix = "%"
	pct.value = float(parsed.get("pct", 100.0))
	pct.editable = selected > 0
	row.add_child(pct)
	if skill.has("str") and parsed.is_empty():
		kind.tooltip_text = "今の値（%s）は読めません。選び直すと直ります。" % JSON.stringify(skill.str)
	var write_str := func():
		var type := String(kind.get_item_metadata(kind.selected))
		pct.editable = not type.is_empty()
		if type.is_empty():
			skill.erase("str")
		else:
			var value := {"type": type, "pct": pct.value}
			if skill.get("str") is Dictionary and _vt_number(skill.str.get("ratio")):
				value["ratio"] = skill.str.ratio
			skill["str"] = value
		edited.emit()
	kind.item_selected.connect(func(_index: int): write_str.call())
	pct.value_changed.connect(func(_value: float): write_str.call())
	# 属性：作品の属性の一覧から選ぶ。一覧に無い今の値も残して選べるようにする。
	var attr_label := Label.new()
	attr_label.text = "属性"
	grid.add_child(attr_label)
	var attr := OptionButton.new()
	attr.name = "SkillVtAttr"
	attr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attr.add_item("なし")
	attr.set_item_metadata(0, "")
	var current := String(skill.get("attr", "")) if skill.get("attr") is String else ""
	var attributes := UnitStats.load_attributes()
	var known := false
	for id: Variant in attributes:
		var entry: Variant = attributes[id]
		var shown := String(entry.get("name", id)) if entry is Dictionary else String(id)
		attr.add_item(shown if shown == String(id) else "%s（%s）" % [shown, id])
		attr.set_item_metadata(attr.item_count - 1, String(id))
		if current == String(id) or (entry is Dictionary and current == String(entry.get("name", ""))):
			attr.select(attr.item_count - 1)
			known = true
	if not current.is_empty() and not known:
		attr.add_item("%s（一覧に無い）" % current)
		attr.set_item_metadata(attr.item_count - 1, current)
		attr.select(attr.item_count - 1)
	attr.item_selected.connect(func(index: int):
		var value := String(attr.get_item_metadata(index))
		if value.is_empty():
			skill.erase("attr")
		elif not (skill.get("attr") is String and _same_attribute(skill.attr, value, attributes)):
			skill["attr"] = value
		edited.emit())
	grid.add_child(attr)
	# 消費魔力：0 は欄を消す。−1 は原作の「魔力が無くても撃てる」。
	var mp := _vt_spin(grid, "SkillVtMp", "使う魔力", -1.0, 100000.0, 1.0, float(skill.get("mp", 0.0)) if _vt_number(skill.get("mp")) else 0.0)
	mp.value_changed.connect(func(value: float):
		if value == 0.0:
			skill.erase("mp")
		else:
			skill["mp"] = int(value)
		edited.emit())
	# 掛ける状態：「、」か「,」で区切る。空なら欄を消す。
	var add_label := Label.new()
	add_label.text = "掛ける状態"
	grid.add_child(add_label)
	var add := LineEdit.new()
	add.name = "SkillVtAdd"
	add.placeholder_text = "例：毒、麻痺"
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.text = "、".join(_vt_status_list(skill.get("add")))
	add.text_changed.connect(func(text: String):
		var names := _vt_status_list(text)
		if names.is_empty():
			skill.erase("add")
		else:
			skill["add"] = names
		edited.emit())
	grid.add_child(add)
	var per := _vt_spin(grid, "SkillVtAddPer", "状態の確率", 0.0, 100.0, 1.0, float(skill.get("add_per", 100.0)) if _vt_number(skill.get("add_per")) else 100.0)
	per.suffix = "%"
	per.value_changed.connect(func(value: float):
		if value == 100.0:
			skill.erase("add_per")
		else:
			skill["add_per"] = int(value)
		edited.emit())


func _vt_spin(grid: GridContainer, id: String, caption: String, minimum: float, maximum: float, step: float, value: float) -> SpinBox:
	var label := Label.new()
	label.text = caption
	grid.add_child(label)
	var field := SpinBox.new()
	field.name = id
	field.min_value = minimum
	field.max_value = maximum
	field.step = step
	field.value = value
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(field)
	return field


static func _vt_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


# 「毒、麻痺」「毒,麻痺」または配列 → 名前の配列（空は除く、同じ名前は1つ）。
static func _vt_status_list(value: Variant) -> Array[String]:
	var out: Array[String] = []
	var items: Array = []
	if value is String:
		items = Array(value.replace("，", ",").replace("、", ",").split(","))
	elif value is Array:
		items = value
	for item: Variant in items:
		if item is String and not item.strip_edges().is_empty() and not item.strip_edges() in out:
			out.append(item.strip_edges())
	return out


# 今の値が表示名で書かれていても、選んだ ID と同じ属性なら書き換えない（作者の書き方を残す）。
static func _same_attribute(current: String, id: String, attributes: Dictionary) -> bool:
	if current == id:
		return true
	var entry: Variant = attributes.get(id)
	return entry is Dictionary and current == String(entry.get("name", ""))


# 発射から着弾までの間で、下見の術者が倒れる時刻を選ぶ。
func _add_arc_caster_defeat(preview: SkillPreview) -> Callable:
	var row := HBoxContainer.new()
	_preview_panel.add_child(row)
	var toggle := CheckButton.new()
	toggle.name = &"SkillArcPreviewCasterDefeat"
	toggle.text = "発射後に術者が倒れる"
	toggle.tooltip_text = "この下見だけで戦闘不能を起こし、発射した弾を追います。"
	row.add_child(toggle)
	var frame := SpinBox.new()
	frame.name = &"SkillArcPreviewCasterDefeatTick"
	frame.min_value = 1
	frame.step = 1
	frame.suffix = "刻み目"
	frame.tooltip_text = "発射を0刻みとして数えます。設定は技には保存しません。"
	row.add_child(frame)
	var update := func():
		var last := SkillPreview.windup_frame(float(preview.skill.windup)) - 1
		toggle.disabled = last < 1 or not preview._arc_preview_available()
		frame.set_block_signals(true)
		frame.max_value = maxi(1, last)
		frame.set_block_signals(false)
		frame.editable = toggle.button_pressed and not toggle.disabled
		preview.arc_caster_defeat_frame = int(frame.value) if frame.editable else -1
		preview.queue_redraw()
	toggle.toggled.connect(func(_checked: bool): update.call())
	frame.value_changed.connect(func(_value: float): update.call())
	update.call()
	frame.value = maxi(1, floori(frame.max_value * 0.5))
	return update


# 再命中は任意。無効に戻すと保存する項目も取り除く。
func _add_piercing_rehit_settings(grid: GridContainer, skill: Dictionary, preview: SkillPreview) -> void:
	var toggle := CheckButton.new()
	toggle.name = &"SkillPiercingRehit"
	toggle.text = "同じ相手に再命中"
	toggle.tooltip_text = "弾が前の命中から指定の距離を進み、同じ相手に触れていると再び当たります。"
	toggle.button_pressed = skill.has("rehit_distance")
	grid.add_child(toggle)
	grid.add_child(Control.new())
	var label := Label.new()
	label.text = "再命中までに進む距離（マス）"
	grid.add_child(label)
	var distance := SpinBox.new()
	distance.name = &"SkillRehitDistance"
	distance.min_value = 0.05
	distance.max_value = 20.0
	distance.step = 0.01
	distance.value = float(skill.get("rehit_distance", 0.25))
	distance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(distance)
	var hit_limit := grid.get_node("SkillPiercingMaxHitsLabel") as Label
	var refresh := func():
		distance.editable = toggle.button_pressed
		hit_limit.text = "命中する上限（回）" if toggle.button_pressed else PIERCING_HITS_FIELD[2]
	refresh.call()
	toggle.toggled.connect(func(enabled: bool):
		if enabled:
			skill["rehit_distance"] = distance.value
		else:
			skill.erase("rehit_distance")
		refresh.call()
		preview.queue_redraw()
		_status()
		edited.emit())
	distance.value_changed.connect(func(value: float):
		if toggle.button_pressed:
			skill["rehit_distance"] = value
			preview.queue_redraw()
			edited.emit())


# ここで入力した値は、保存される技や人材の設定を変更しない。
func _add_heal_preview_inputs(preview: SkillPreview) -> void:
	var fold := FoldableContainer.new()
	fold.name = &"SkillHealPreviewInputs"
	fold.title = "下見の体力・距離"
	fold.folded = true
	_preview_panel.add_child(fold)
	var fields := GridContainer.new()
	fields.columns = 4
	fold.add_child(fields)
	for title in ["対象", "現在の体力", "最大体力", "体の縁の間隔（マス）"]:
		var label := Label.new()
		label.text = title
		label.clip_text = true
		label.tooltip_text = title
		fields.add_child(label)
	for i in SkillPreview.HEAL_LABELS.size():
		var label := Label.new()
		label.text = SkillPreview.HEAL_LABELS[i]
		fields.add_child(label)
		var current_hp := _heal_preview_number(fields, "SkillHealSampleHp%d" % i, preview.heal_health[i],
			0, preview.heal_maxima[i], 0.1)
		var maximum := _heal_preview_number(fields, "SkillHealSampleMax%d" % i, preview.heal_maxima[i],
			1, 10000, 0.1)
		var gap := _heal_preview_number(fields, "SkillHealSampleGap%d" % i, preview.heal_gaps[i],
			0, 80, 0.05)
		gap.editable = i != SkillPreview.HEAL_CASTER
		current_hp.value_changed.connect(func(value: float):
			preview.heal_health[i] = value
			preview.queue_redraw())
		maximum.value_changed.connect(func(value: float):
			preview.heal_maxima[i] = value
			current_hp.max_value = value
			preview.heal_health[i] = current_hp.value
			preview.queue_redraw())
		gap.value_changed.connect(func(value: float):
			preview.heal_gaps[i] = value
			preview.queue_redraw())
	var tick_label := Label.new()
	tick_label.text = "条件を試す刻み"
	fields.add_child(tick_label)
	var tick := _heal_preview_number(fields, "SkillHealSampleTick", preview.heal_at_tick, 0, 1000000, 1)
	tick.tooltip_text = "発動条件Luaの battle_tick() に渡す値"
	tick.value_changed.connect(func(value: float):
		preview.heal_at_tick = int(value)
		preview.queue_redraw())


func _heal_preview_number(parent: Container, id: StringName, value: float, minimum: float,
		maximum: float, step: float) -> SpinBox:
	var field := SpinBox.new()
	field.name = id
	field.min_value = minimum
	field.max_value = maximum
	field.step = step
	field.value = value
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(field)
	return field


# 作品データから独立した表示切替と、現在コマからの前後移動。
func _add_hit_guide_controls(preview: SkillPreview, seek: HSlider) -> void:
	var row := HBoxContainer.new()
	_preview_panel.add_child(row)
	var shift := func(offset: int):
		var frame := floori(seek.value * PREVIEW_TICK_RATE + 1e-7) + offset
		preview.seek_requested.emit(float(frame) / PREVIEW_TICK_RATE)
	var back := _button(row, "前のコマ", shift.bind(-1))
	back.name = "SkillFrameBack"
	var next := _button(row, "次のコマ", shift.bind(1))
	next.name = "SkillFrameNext"
	var sync := func():
		var frame := floori(seek.value * PREVIEW_TICK_RATE + 1e-7)
		back.disabled = frame == 0
		next.disabled = frame >= floori(seek.max_value * PREVIEW_TICK_RATE + 1e-7)
	sync.call()
	seek.value_changed.connect(func(_value: float): sync.call())
	seek.changed.connect(sync)
	var guide := CheckButton.new()
	guide.name = "SkillHitGuide"
	guide.text = "判定を重ねる"
	guide.tooltip_text = "青い丸が始点、十字の輪が判定の範囲です。判定のあるコマでは輪が黄色になります。"
	if preview.skill.kind in ["piercing_shot", "ricochet_shot"]:
		guide.tooltip_text = "扇・散布の下見で、このコマに命中した標的を黄色い輪で示します。"
	preview.show_hit_guide = _show_hit_guide
	guide.button_pressed = _show_hit_guide
	guide.toggled.connect(func(enabled: bool):
		_show_hit_guide = enabled
		preview.show_hit_guide = enabled
		preview.queue_redraw())
	row.add_child(guide)


# 秒に加えて、戦闘の1秒30刻みに合うコマ番号を示す。
func _preview_clock(at: float) -> String:
	return "再生位置　%.2f 秒　%02d コマ" % [at, floori(at * PREVIEW_TICK_RATE + 1e-7)]


# 命中と射程切れに割り当てる設置技を独立して編集し、下見を切り替える。
func _add_ground_expiry_settings(grid: GridContainer, skill: Dictionary, preview: SkillPreview, seek: HSlider) -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	var link: Dictionary = skill.get("field_expiry_followup", {})
	var candidates: Array[String] = []
	for id: String in skills:
		if id != _active and Skill.usable_as_mixed(skills[id], _effect_catalog):
			candidates.append(id)
	candidates.sort()
	var row := _followup_row(grid, "消えたときの最初の候補", "SkillGroundExpiry", link, skills, candidates, false, true, false)
	row.picker.tooltip_text = "持続が終わった地点で発生します。追尾弾は射程内で一番近い敵を追います。"
	row.merge(_followup_candidates(grid, "消えたとき", row.picker, link, candidates, skills, false, true))
	var strength_label := Label.new()
	strength_label.text = "次の追尾弾の威力（%）"
	grid.add_child(strength_label)
	var strength := SpinBox.new()
	strength.name = "SkillGroundExpiryPower"
	strength.min_value = 5.0
	strength.max_value = 200.0
	strength.value = float(link.get("power", 0.5)) * 100.0
	grid.add_child(strength)
	var refresh := func():
		strength.editable = not row.entries.is_empty()
		preview.resolved_followups = Skill.resolve_impact_followup(skill, skills, _effect_catalog)
		seek.max_value = _preview_duration(skill)
		preview.time = seek.value
		preview.queue_redraw()
	var write := func():
		if row.entries.is_empty():
			skill.erase("field_expiry_followup")
		else:
			skill.field_expiry_followup = {"skills": row.entries.duplicate(), "mode": Skill.CHILD_MODES[row.mode.selected],
				"power": strength.value / 100.0}
		refresh.call()
		_status()
		edited.emit()
	row.mode.item_selected.connect(func(_index: int): write.call())
	strength.value_changed.connect(func(_number: float): write.call())
	refresh.call()


func _add_impact_followup_settings(grid: GridContainer, skill: Dictionary, preview: SkillPreview, seek: HSlider) -> void:
	var skills: Dictionary = scenario.get("battle_skills", {})
	var legacy: Dictionary = skill.get("impact_followup", {})
	var legacy_expiry: bool = legacy.get("trigger", "hit") == "range_end"
	var hit_link: Dictionary = {} if legacy_expiry else legacy
	var expiry_link: Dictionary = skill.get("range_end_followup", legacy if legacy_expiry else {})
	var ids: Array = skills.keys()
	ids.sort()
	var fields: Array[String] = []
	for id: String in ids:
		var child: Dictionary = skills[id]
		if child.get("kind") == "ground_field" and not child.has("orbit_radius") and Skill.valid(child, _effect_catalog):
			fields.append(id)
	var child_ids: Array[String] = []
	for id: String in ids:
		if id != _active and Skill.usable_as_child(skills[id], _effect_catalog):
			child_ids.append(id)
	var mixed_ids := fields + child_ids
	mixed_ids.sort()
	var mixed_rows := _add_mixed_followups(grid, skill, mixed_ids, skills)
	var field_rows: Array[Dictionary] = []
	var field_links := [hit_link, expiry_link, skill.get("flight_followup", {})]
	var field_titles := ["命中時", "射程切れ", "飛行中"]
	var field_names := ["SkillImpactFollowup", "SkillRangeEndFollowup", "SkillFlightFollowup"]
	for channel in field_links.size():
		var link: Dictionary = field_links[channel]
		var title: String = field_titles[channel]
		var row := _followup_row(grid, title, field_names[channel], link, skills, fields, channel == 2)
		row.merge(_followup_candidates(grid, title, row.picker, link, fields, skills))
		row.time.editable = not row.entries.is_empty()
		field_rows.append(row)
	var endings: Array[Dictionary] = []
	for channel in Skill.CHILD_BRANCHES.size():
		var route_name: String = ["SkillImpactChild", "SkillRangeEndChild"][channel]
		var title: String = ["命中時", "射程切れ"][channel]
		var link: Dictionary = skill.get(Skill.CHILD_LINKS[channel + 1], {})
		var row := _followup_row(grid, title + "の子弾", route_name, link, skills, child_ids, false, true, false)
		row.picker.tooltip_text = "終点から発射し、元の標的が無効か射程外なら射程内の最も近い敵を追います。"
		row.merge(_followup_candidates(grid, title, row.picker, link, child_ids, skills, true))
		var power_caption := Label.new()
		power_caption.text = title + "の子弾の威力（%）"
		grid.add_child(power_caption)
		var strength := SpinBox.new()
		strength.name = route_name + "Power"
		strength.min_value = 5
		strength.max_value = 200
		strength.step = 1
		strength.value = float(link.get("power", 0.5)) * 100.0
		strength.editable = not row.entries.is_empty()
		grid.add_child(strength)
		row.power = strength
		endings.append(row)
	var child_link: Dictionary = skill.get("flight_child_followup", {})
	var child_order := Skill.child_option_ids(child_link)
	var first_link := child_link.duplicate()
	if not child_order.is_empty():
		first_link.skill = child_order[0]
	var child := _followup_row(grid, "飛行中の子弾", "SkillFlightChild", first_link, skills, child_ids, true, true)
	child.picker.tooltip_text = "飛行中の弾から、同じ標的を追う別の弾を出します。子弾から続く派生は発動しません。"
	var power_label := Label.new()
	power_label.text = "子弾の威力（%）"
	grid.add_child(power_label)
	var power := SpinBox.new()
	power.name = "SkillFlightChildPower"
	power.min_value = 5
	power.max_value = 200
	power.step = 1
	power.value = float(child_link.get("power", 0.5)) * 100.0
	power.editable = child.picker.selected > 0
	grid.add_child(power)
	var mode_label := Label.new()
	mode_label.text = "子弾の選び方"
	grid.add_child(mode_label)
	var mode := OptionButton.new()
	mode.name = "SkillFlightChildMode"
	mode.add_item("順番")
	mode.add_item("抽選")
	mode.add_item("同時発射")
	mode.tooltip_text = "順番は上から繰り返します。抽選は毎回1つを同じ確率で選び、同時発射はすべてを放ちます。"
	mode.select(maxi(0, Skill.CHILD_MODES.find(child_link.get("mode", "ordered"))))
	grid.add_child(mode)
	var order_label := Label.new()
	order_label.text = "子弾の候補順"
	grid.add_child(order_label)
	var candidates := VBoxContainer.new()
	grid.add_child(candidates)
	var order := ItemList.new()
	order.name = "SkillFlightChildOrder"
	order.custom_minimum_size.y = 72
	candidates.add_child(order)
	var buttons := HBoxContainer.new()
	candidates.add_child(buttons)
	var add_picker := OptionButton.new()
	add_picker.name = "SkillFlightChildCandidate"
	add_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_picker.fit_to_longest_item = false
	add_picker.clip_text = true
	for id: String in child_ids:
		add_picker.add_item(String(skills[id].get("name", id)))
		add_picker.set_item_metadata(add_picker.item_count - 1, id)
	buttons.add_child(add_picker)
	var append := Button.new()
	append.name = "SkillFlightChildAdd"
	append.text = "追加"
	buttons.add_child(append)
	var up := Button.new()
	up.name = "SkillFlightChildUp"
	up.text = "↑"
	up.tooltip_text = "選んだ候補を1つ上へ"
	buttons.add_child(up)
	var down := Button.new()
	down.name = "SkillFlightChildDown"
	down.text = "↓"
	down.tooltip_text = "選んだ候補を1つ下へ"
	buttons.add_child(down)
	var drop := Button.new()
	drop.name = "SkillFlightChildRemove"
	drop.text = "削除"
	buttons.add_child(drop)

	var chain_label := Label.new()
	chain_label.text = "子弾の先も派生"
	grid.add_child(chain_label)
	var chain_toggle := CheckButton.new()
	chain_toggle.name = "SkillContinueHomingChain"
	chain_toggle.tooltip_text = "子弾に設定した派生も使います。連鎖は4段までです。"
	chain_toggle.button_pressed = bool(skill.get("continue_homing_chain", false))
	grid.add_child(chain_toggle)
	var picker := OptionButton.new()
	picker.name = "SkillFollowupPreview"
	picker.add_item("命中する例")
	picker.add_item("射程を使い切る例")
	var mixed_links: Dictionary = skill.get("mixed_followup", {})
	var has_hit := not hit_link.is_empty() or mixed_links.has("impact") or skill.has("impact_child_followup")
	var has_expiry := not expiry_link.is_empty() or mixed_links.has("range_end") or skill.has("range_end_child_followup")
	picker.select(int(not has_hit and has_expiry))
	if not ClassDB.class_has_method("BattleNative", "get_ground_field_slots"):
		for row: Dictionary in field_rows:
			row.mode.tooltip_text += "\n複数候補の実戦には新しい戦闘ライブラリが必要です。"
	var label := Label.new()
	label.text = "派生の下見"
	grid.add_child(label)
	grid.add_child(picker)
	var show_case := func():
		var resolved := Skill.resolve_impact_followup(skill, skills, _effect_catalog)
		var old_expiry: bool = resolved.get("trigger", "hit") == "range_end"
		preview.impact_followup = {}
		preview.resolved_followups = Skill.expand_mixed_followups(resolved)
		preview.flight_followup = resolved.get("flight", {})
		if picker.selected == 0 and resolved.has("field") and not old_expiry:
			preview.impact_followup = resolved
		elif picker.selected == 1:
			if resolved.has("range_end"):
				preview.impact_followup = resolved.range_end.duplicate()
				preview.impact_followup.trigger = "range_end"
			elif old_expiry:
				preview.impact_followup = resolved
		picker.disabled = resolved.is_empty()
		preview.followup_preview_range_end = picker.selected == 1 and not picker.disabled
		preview.followup_preview_hit = picker.selected == 0 and not picker.disabled
		seek.max_value = _skill_preview_end(skill, _volley_preview)
		preview.time = seek.value
		preview.queue_redraw()
	var refresh_order := func(selected: int):
		order.clear()
		for id: String in child_order:
			var slot := order.item_count
			order.add_item("%d  %s" % [slot + 1, skills.get(id, {}).get("name", id)])
			order.set_item_metadata(slot, id)
		if selected >= 0 and selected < order.item_count:
			order.select(selected)
		mode.disabled = child_order.is_empty()
		order_label.visible = not child_order.is_empty()
		candidates.visible = order_label.visible
		append.disabled = add_picker.item_count == 0 or child_order.size() >= Skill.CHILD_OPTION_LIMIT
		up.disabled = selected <= 0
		down.disabled = selected < 0 or selected >= child_order.size() - 1
		drop.disabled = selected < 0
		child.picker.select(0)
		if not child_order.is_empty():
			for index in range(1, child.picker.item_count):
				if child.picker.get_item_metadata(index) == child_order[0]:
					child.picker.select(index)
					break
	var write := func():
		for channel in field_rows.size():
			var row := field_rows[channel]
			var key: String = Skill.FIELD_OPTION_LINKS[channel]
			var choices: Array[String] = row.entries
			row.time.editable = not choices.is_empty()
			if row.time.editable:
				var time_key := "interval" if channel == 2 else "delay"
				var config := {time_key: row.time.value}
				if choices.size() == 1 and row.mode.selected == 0:
					config.skill = choices[0]
				else:
					config.skills = choices.duplicate()
					config.mode = Skill.CHILD_MODES[row.mode.selected]
				skill[key] = config
			else:
				skill.erase(key)
		for channel in endings.size():
			var row := endings[channel]
			var key: String = Skill.CHILD_LINKS[channel + 1]
			row.power.editable = not row.entries.is_empty()
			if row.power.editable:
				skill[key] = {"skills": row.entries.duplicate(), "mode": Skill.CHILD_MODES[row.mode.selected],
					"power": row.power.value / 100.0}
			else:
				skill.erase(key)
		power.editable = not child_order.is_empty()
		child.time.editable = power.editable
		if power.editable:
			var child_config := {"interval": child.time.value, "power": power.value / 100.0}
			if child_order.size() == 1 and mode.selected == 0:
				child_config.skill = child_order[0]
			else:
				child_config.skills = child_order.duplicate()
				child_config.mode = Skill.CHILD_MODES[mode.selected]
			skill.flight_child_followup = child_config
		else:
			skill.erase("flight_child_followup")
		var mixed := {}
		for channel in mixed_rows.size():
			var row := mixed_rows[channel]
			var entries: Array[String] = row.entries
			row.power.editable = not entries.is_empty()
			if entries.is_empty():
				continue
			var mixed_config := {"skills": entries.duplicate(), "mode": Skill.CHILD_MODES[row.mode.selected],
				"power": row.power.value / 100.0}
			if channel == 2:
				mixed_config.interval = row.interval.value
			mixed[Skill.FIELD_OPTION_BRANCHES[channel]] = mixed_config
		if mixed.is_empty():
			skill.erase("mixed_followup")
		else:
			skill.mixed_followup = mixed
		show_case.call()
		_status()
		edited.emit()
	chain_toggle.toggled.connect(func(enabled: bool):
		if enabled:
			skill.continue_homing_chain = true
		else:
			skill.erase("continue_homing_chain")
		show_case.call()
		_status()
		edited.emit())
	picker.item_selected.connect(func(_index: int): show_case.call())
	power.value_changed.connect(func(_next: float): write.call())
	for row: Dictionary in field_rows:
		row.mode.item_selected.connect(func(_index: int): write.call())
		row.time.value_changed.connect(func(_seconds: float): write.call())
	for row: Dictionary in endings:
		row.mode.item_selected.connect(func(_index: int): write.call())
		row.power.value_changed.connect(func(_strength: float): write.call())
	for row: Dictionary in mixed_rows:
		row.mode.item_selected.connect(func(_index: int): write.call())
		row.power.value_changed.connect(func(_strength: float): write.call())
		if row.has("interval"):
			row.interval.value_changed.connect(func(_seconds: float): write.call())
	child.picker.item_selected.connect(func(index: int):
		if index == 0:
			child_order.clear()
		else:
			var id: String = child.picker.get_item_metadata(index)
			var old := child_order.find(id)
			if child_order.is_empty():
				child_order.append(id)
			elif old > 0:
				child_order[old] = child_order[0]
				child_order[0] = id
			else:
				child_order[0] = id
		refresh_order.call(0 if not child_order.is_empty() else -1)
		write.call())
	child.time.value_changed.connect(func(_seconds: float): write.call())
	mode.item_selected.connect(func(_index: int): write.call())
	order.item_selected.connect(func(index: int):
		up.disabled = index == 0
		down.disabled = index == child_order.size() - 1
		drop.disabled = false)
	append.pressed.connect(func():
		var id: String = add_picker.get_selected_metadata()
		if id not in child_order and child_order.size() < Skill.CHILD_OPTION_LIMIT:
			child_order.append(id)
			refresh_order.call(child_order.size() - 1)
			write.call())
	var move := func(delta: int):
		var selected := order.get_selected_items()
		if selected.is_empty():
			return
		var from := selected[0]
		var to := from + delta
		if to >= 0 and to < child_order.size():
			var id := child_order[from]
			child_order[from] = child_order[to]
			child_order[to] = id
			refresh_order.call(to)
			write.call()
	up.pressed.connect(func(): move.call(-1))
	down.pressed.connect(func(): move.call(1))
	drop.pressed.connect(func():
		var selected := order.get_selected_items()
		if not selected.is_empty():
			child_order.remove_at(selected[0])
			refresh_order.call(mini(selected[0], child_order.size() - 1))
			write.call())
	refresh_order.call(0 if not child_order.is_empty() else -1)
	show_case.call()


# 条件を選んで、異なる種類の技を一つの候補一覧に置く。
func _add_mixed_followups(grid: GridContainer, skill: Dictionary, ids: Array[String], skills: Dictionary) -> Array[Dictionary]:
	var mixed: Dictionary = skill.get("mixed_followup", {})
	var label := Label.new()
	label.text = "派生候補を混ぜる"
	grid.add_child(label)
	var expand := CheckButton.new()
	expand.name = "SkillMixedOpen"
	expand.tooltip_text = "ここに候補がある条件は、下の一覧を使います。別々に設定した子弾・設置技は控えとして残ります。"
	grid.add_child(expand)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var spacer := Label.new()
	grid.add_child(spacer)
	grid.add_child(controls)
	var on := OptionButton.new()
	on.name = "SkillMixedBranch"
	controls.add_child(on)
	var rows: Array[Dictionary] = []
	var panels: Array[GridContainer] = []
	for channel in Skill.FIELD_OPTION_BRANCHES.size():
		var title: String = ["命中時", "射程切れ", "飛行中"][channel]
		on.add_item(title)
		var key: String = Skill.FIELD_OPTION_BRANCHES[channel]
		var link: Dictionary = mixed.get(key, {})
		var panel := GridContainer.new()
		panel.columns = 2
		controls.add_child(panel)
		panels.append(panel)
		var identifier: String = "SkillMixed" + ["Impact", "Expiry", "Flight"][channel]
		var row := _followup_row(panel, "先頭候補", identifier, link, skills, ids, false, true, false)
		row.merge(_followup_candidates(panel, title, row.picker, link, ids, skills, false, true))
		var power_label := Label.new()
		power_label.text = "子弾の威力（%）"
		panel.add_child(power_label)
		var power := SpinBox.new()
		power.min_value = 5
		power.max_value = 200
		power.value = float(link.get("power", 0.5)) * 100.0
		power.editable = not row.entries.is_empty()
		panel.add_child(power)
		row.power = power
		if channel == 2:
			var interval_label := Label.new()
			interval_label.text = "間隔（秒）"
			panel.add_child(interval_label)
			var interval := SpinBox.new()
			interval.min_value = 0.1
			interval.max_value = 10.0
			interval.step = 0.01
			interval.value = float(link.get("interval", 0.2))
			panel.add_child(interval)
			row.interval = interval
		rows.append(row)
	var initial := 0
	if not mixed.is_empty():
		initial = maxi(0, Skill.FIELD_OPTION_BRANCHES.find(mixed.keys()[0]))
	on.select(initial)
	on.item_selected.connect(func(index: int):
		for channel in panels.size():
			panels[channel].visible = channel == index)
	on.item_selected.emit(initial)
	expand.toggled.connect(func(is_open: bool):
		controls.visible = is_open
		spacer.visible = is_open)
	expand.button_pressed = not mixed.is_empty()
	controls.visible = expand.button_pressed
	spacer.visible = controls.visible
	return rows


# 候補を増やすときだけ一覧と並べ替えを開く。
func _followup_candidates(grid: GridContainer, title: String, primary: OptionButton, link: Dictionary,
		ids: Array[String], skills: Dictionary, projectile := false, mixed := false) -> Dictionary:
	var entries := Skill.child_option_ids(link)
	var label := Label.new()
	label.text = title
	grid.add_child(label)
	var box := VBoxContainer.new()
	grid.add_child(box)
	var expand := CheckButton.new()
	var caption := "派生先の候補" if mixed else ("子弾の候補" if projectile else "設置技の候補")
	expand.text = caption
	box.add_child(expand)
	var controls := VBoxContainer.new()
	box.add_child(controls)
	expand.toggled.connect(func(enabled: bool): controls.visible = enabled)
	var mode := OptionButton.new()
	mode.name = String(primary.name) + "Mode"
	for text: String in ["順番", "抽選", "同時に出す" if mixed else ("同時発射" if projectile else "同時に設置")]:
		mode.add_item(text)
	mode.select(maxi(0, Skill.CHILD_MODES.find(link.get("mode", "ordered"))))
	mode.tooltip_text = "順番は、術者と発生条件ごとに上から繰り返します。" if projectile else \
		"順番は、命中・射程切れでは術者と条件ごと、飛行中では弾ごとに上から繰り返します。"
	controls.add_child(mode)
	var list := ItemList.new()
	list.name = String(primary.name) + "Order"
	list.custom_minimum_size.y = 72
	controls.add_child(list)
	var buttons := HBoxContainer.new()
	controls.add_child(buttons)
	var picker := OptionButton.new()
	picker.name = String(primary.name) + "Candidate"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var candidate_title := func(id: String) -> String:
		var skill: Dictionary = skills.get(id, {})
		var title_text := String(skill.get("name", id))
		if mixed and not skill.is_empty():
			return ("設置技・" if skill.kind == "ground_field" else "追尾弾・") + title_text
		return title_text
	for id: String in ids:
		picker.add_item(candidate_title.call(id))
		picker.set_item_metadata(picker.item_count - 1, id)
		if mixed:
			primary.set_item_text(picker.item_count, candidate_title.call(id))
	buttons.add_child(picker)
	var refresh := func(selected: int):
		list.clear()
		for id: String in entries:
			list.add_item(candidate_title.call(id))
		if selected >= 0 and selected < list.item_count:
			list.select(selected)
		primary.select(0)
		if not entries.is_empty():
			for index in range(1, primary.item_count):
				if primary.get_item_metadata(index) == entries[0]:
					primary.select(index)
					break
		expand.text = "%s（%d）" % [caption, entries.size()]
	for actions: Array in [["追加", "Add"], ["↑", "Up"], ["↓", "Down"], ["削除", "Remove"]]:
		var button := Button.new()
		button.text = actions[0]
		var action: String = actions[1]
		button.name = String(primary.name) + action
		buttons.add_child(button)
		button.pressed.connect(func():
			var selected := list.get_selected_items()
			var index := selected[0] if not selected.is_empty() else -1
			if action == "Add":
				var id: Variant = picker.get_selected_metadata()
				if not id is String or id in entries or entries.size() >= Skill.CHILD_OPTION_LIMIT:
					return
				entries.append(id)
				index = entries.size() - 1
			elif index < 0:
				return
			elif action == "Remove":
				entries.remove_at(index)
				index = mini(index, entries.size() - 1)
			else:
				var to := index + (-1 if action == "Up" else 1)
				if to < 0 or to >= entries.size():
					return
				var id := entries[index]
				entries[index] = entries[to]
				entries[to] = id
				index = to
			refresh.call(index)
			mode.item_selected.emit(mode.selected))
	primary.item_selected.connect(func(index: int):
		if index == 0:
			entries.clear()
		else:
			var id: String = primary.get_item_metadata(index)
			var previous := entries.find(id)
			if entries.is_empty():
				entries.append(id)
			elif previous > 0:
				entries[previous] = entries[0]
				entries[0] = id
			else:
				entries[0] = id
		refresh.call(0)
		mode.item_selected.emit(mode.selected))
	expand.button_pressed = mixed or link.has("skills")
	controls.visible = expand.button_pressed
	refresh.call(0)
	return {"entries": entries, "mode": mode}


func _followup_row(grid: GridContainer, title: String, id: String, link: Dictionary, skills: Dictionary, fields: Array[String], periodic := false, projectile := false, has_time := true) -> Dictionary:
	var label := Label.new()
	label.text = title if projectile else title + "の設置技"
	grid.add_child(label)
	var picker := OptionButton.new()
	picker.name = id
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_item("なし")
	picker.set_item_metadata(0, "")
	for field: String in fields:
		picker.add_item(String(skills[field].get("name", field)))
		picker.set_item_metadata(picker.item_count - 1, field)
		if link.get("skill") == field:
			picker.select(picker.item_count - 1)
	grid.add_child(picker)
	if not has_time:
		return {"picker": picker}
	var delay_label := Label.new()
	delay_label.text = "子弾の発射間隔（秒）" if projectile else ("飛行中の設置間隔（秒）" if periodic else title + "からの遅れ（秒）")
	grid.add_child(delay_label)
	var time := SpinBox.new()
	time.name = id + ("Interval" if periodic else "Delay")
	time.min_value = 0.1 if periodic else 0.0
	time.max_value = 10.0
	time.step = 0.01
	time.value = float(link.get("interval" if periodic else "delay", 0.2 if periodic else 0.0))
	time.editable = picker.selected > 0
	grid.add_child(time)
	return {"picker": picker, "time": time}


# 追尾弾の実命中を起点にする追加効果を設定する。
func _add_impact_splash_settings(grid: GridContainer, skill: Dictionary, preview: SkillPreview) -> void:
	var toggle := CheckButton.new()
	toggle.name = "SkillImpactSplash"
	toggle.text = "着弾で周囲にも当たる"
	toggle.tooltip_text = "弾が当たった位置を中心に、周りの敵へ1回当たります。直接当たった敵と味方は対象から外します。"
	toggle.button_pressed = skill.has("impact_splash")
	grid.add_child(toggle)
	grid.add_child(Control.new())
	var draft: Dictionary = skill.get("impact_splash", {"radius": 1.25, "power": 50.0})
	var fields: Array[SpinBox] = []
	for spec: Array in [["radius", "SkillImpactRadius", "着弾の半径（マス）", Skill.SPLASH_RADIUS_MIN, Skill.SPLASH_RADIUS_MAX, 0.01],
			["power", "SkillImpactPower", "着弾の威力（%）", 1.0, Skill.SPLASH_POWER_MAX, 1.0]]:
		var key: String = spec[0]
		var label := Label.new()
		label.text = spec[2]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = spec[1]
		field.min_value = spec[3]
		field.max_value = spec[4]
		field.step = spec[5]
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.value = draft[key]
		field.editable = toggle.button_pressed
		field.value_changed.connect(func(value: float):
			draft[key] = value
			preview.queue_redraw()
			edited.emit())
		grid.add_child(field)
		fields.append(field)
	toggle.toggled.connect(func(on: bool):
		for field: SpinBox in fields:
			field.editable = on
		if on:
			skill.impact_splash = draft
		else:
			skill.erase("impact_splash")
		preview.queue_redraw()
		_status()
		edited.emit())


# 開始より後に終了し、命中区間へ入る前に踏み込みを終える。
func _add_lunge_settings(grid: GridContainer, skill: Dictionary, hit_start: SpinBox, preview: SkillPreview) -> void:
	var toggle := CheckButton.new()
	toggle.name = "SkillLunge"
	toggle.text = "地上で踏み込む"
	toggle.tooltip_text = "狙いへ直進します。通れない地形や閉門で止まると攻撃を中止します。判定開始を0秒より後に設定すると使えます。"
	toggle.button_pressed = skill.has("lunge")
	grid.add_child(toggle)
	grid.add_child(Control.new())
	var draft: Dictionary = skill.get("lunge", {"distance": 1.0, "start": 0.0,
		"end": clampf(float(skill.hit_start), 0.01, 0.2)})
	var spin := {}
	for spec: Array in [["distance", "SkillLungeDistance", "踏み込みの距離（マス）", Skill.LUNGE_DISTANCE_MAX],
			["start", "SkillLungeStart", "踏み込み開始（秒）", 10.0],
			["end", "SkillLungeEnd", "踏み込み終了（秒）", 10.0]]:
		var label := Label.new()
		label.text = spec[2]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = spec[1]
		field.max_value = spec[3]
		field.step = 0.01
		field.set_value_no_signal(draft[spec[0]])
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(field)
		spin[spec[0]] = field
	var set_limits := func():
		toggle.disabled = not toggle.button_pressed and float(skill.hit_start) < 0.01
		hit_start.min_value = float(draft.end) if toggle.button_pressed else 0.0
		if toggle.button_pressed:
			spin.start.max_value = maxf(0.0, float(draft.end) - 0.01)
			spin.end.min_value = float(draft.start) + 0.01
			spin.end.max_value = float(skill.hit_start)
		for field: SpinBox in spin.values():
			field.editable = toggle.button_pressed
	set_limits.call()
	hit_start.value_changed.connect(func(value: float):
		toggle.disabled = not toggle.button_pressed and value < 0.01
		if toggle.button_pressed:
			spin.end.max_value = value)
	toggle.toggled.connect(func(on: bool):
		if on:
			draft.end = minf(float(draft.end), float(skill.hit_start))
			draft.start = clampf(float(draft.start), 0.0, maxf(0.0, float(draft.end) - 0.01))
			spin.start.set_value_no_signal(draft.start)
			spin.end.set_value_no_signal(draft.end)
			skill.lunge = draft
		else:
			skill.erase("lunge")
		set_limits.call()
		preview.queue_redraw()
		_status()
		edited.emit())
	for key: String in spin:
		spin[key].value_changed.connect(func(value: float):
			draft[key] = value
			set_limits.call()
			preview.queue_redraw()
			edited.emit())


# 登録済みのプリセットを発射と命中へ別々に写す。元のライブラリを持たない環境でも同じ技を使える。
func _add_particle_settings(grid: GridContainer, skill: Dictionary, field: String) -> void:
	var prefix := "Projectile"
	var phases := Skill.PARTICLE_PHASES
	if field == "beam_particles":
		prefix = "Beam"
	elif field == "ground_particles":
		prefix = "Ground"
		phases = Skill.GROUND_PARTICLE_PHASES
	elif field == "summon_particles":
		prefix = "Summon"
		phases = Skill.SUMMON_PARTICLE_PHASES
	elif field == "fixed_strike_particles":
		prefix = "Strike"
		phases = Skill.STRIKE_PARTICLE_PHASES
	elif field == "area_burst_particles":
		prefix = "Area"
		phases = Skill.AREA_PARTICLE_PHASES
	var presets: Array = Skill.ParticlePresets.library().presets
	for phase: String in phases:
		var label := Label.new()
		label.text = phases[phase]
		grid.add_child(label)
		var options := OptionButton.new()
		options.name = prefix + phase.capitalize() + "Particles"
		options.fit_to_longest_item = false
		options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		options.tooltip_text = "選んだ設定を技に保存します。"
		options.add_item("なし")
		options.set_item_metadata(0, {})
		var saved: Dictionary = skill.get(field, {}).get(phase, {})
		var selected := 0
		for preset: Dictionary in presets:
			var option := options.item_count
			var problem := Skill.particle_problem(preset)
			options.add_item(preset.name)
			options.set_item_metadata(option, preset)
			if not problem.is_empty():
				options.set_item_disabled(option, true)
				options.get_popup().set_item_tooltip(option, problem)
			elif preset == saved:
				selected = option
		if not saved.is_empty() and selected == 0:
			selected = options.item_count
			options.add_item("%s（作品に保存済み）" % saved.name)
			options.set_item_metadata(selected, saved)
		options.select(selected)
		options.item_selected.connect(_set_skill_particles.bind(options, skill, field, phase))
		grid.add_child(options)


func _set_skill_particles(index: int, options: OptionButton, skill: Dictionary, field: String, phase: String) -> void:
	var preset: Dictionary = options.get_item_metadata(index)
	var settings: Dictionary = skill.get(field, {})
	if preset.is_empty():
		settings.erase(phase)
	elif Skill.particle_problem(preset).is_empty():
		settings[phase] = preset.duplicate(true)
	else:
		return
	if settings.is_empty():
		skill.erase(field)
	else:
		skill[field] = settings
	edited.emit()


# この操作は下見の発射予定にだけ作用し、技の保存データを触らない。
func _add_volley_interruption_preview(timeline: VolleyTimeline) -> HBoxContainer:
	var row := HBoxContainer.new()
	_preview_panel.add_child(row)
	row.visible = timeline.visible
	var label := Label.new()
	label.text = "下見の対象"
	row.add_child(label)
	var choice := OptionButton.new()
	choice.name = &"SkillVolleyPreviewTarget"
	choice.add_item("射程内にいる")
	choice.add_item("射程外に出る")
	choice.add_item("倒れる")
	row.add_child(choice)
	var frame := SpinBox.new()
	frame.name = &"SkillVolleyPreviewTargetTick"
	frame.custom_minimum_size.x = 106
	frame.min_value = 0
	frame.max_value = 1800
	frame.step = 1
	frame.value = 12
	frame.suffix = "刻み目"
	frame.editable = false
	frame.tooltip_text = "溜めの開始から数えた刻み。同じ刻みに予定した発射も中断します。"
	row.add_child(frame)
	var interval_label := Label.new()
	interval_label.text = "攻撃間隔"
	row.add_child(interval_label)
	timeline.interval = SpinBox.new()
	timeline.interval.name = &"SkillVolleyPreviewCooldown"
	timeline.interval.custom_minimum_size.x = 105
	timeline.interval.min_value = 0
	timeline.interval.max_value = 120
	timeline.interval.step = 0.001
	timeline.interval.suffix = "秒"
	timeline.interval.tooltip_text = "選んだ人材の兵種と装備から設定。戦闘中の補正込みの値を下見だけで試せます。"
	row.add_child(timeline.interval)
	var refresh := func():
		frame.editable = choice.selected != 0
		timeline.preview.volley_target_invalid_tick = int(frame.value) if frame.editable else -1
		timeline.preview.volley_target_defeated = choice.selected == 2
		_refresh_volley_preview(timeline)
	choice.item_selected.connect(func(_index: int): refresh.call())
	frame.value_changed.connect(func(_value: float): refresh.call())
	timeline.interval.value_changed.connect(func(value: float):
		timeline.preview.volley_cooldown_ticks = SkillPreview.volley_cooldown_frames(value)
		_refresh_volley_preview(timeline))
	return row


# 試験地形は下見だけの操作として、作品を編集済みにしない。
func _add_volley_terrain_preview(timeline: VolleyTimeline) -> void:
	var row := HBoxContainer.new()
	timeline.terrain_row = row
	_preview_panel.add_child(row)
	var label := Label.new()
	label.text = "下見の地形"
	row.add_child(label)
	var choice := OptionButton.new()
	choice.name = &"SkillVolleyPreviewTerrain"
	choice.add_item("平地")
	choice.add_item("斜面")
	choice.add_item("通れない段差")
	choice.tooltip_text = "移動命令と初弾の踏み込みを試すための地形です。作品には保存しません。"
	row.add_child(choice)
	var terrains := ["flat", "slope", "blocked"]
	choice.item_selected.connect(func(index: int):
		timeline.preview.volley_preview_terrain = terrains[index]
		_refresh_volley_preview(timeline))


func _add_volley_settings(skill: Dictionary, timeline: VolleyTimeline, interruption: Control) -> void:
	var toggle := CheckButton.new()
	toggle.name = "SkillVolleyEnabled"
	toggle.text = "溜め・連射・硬直を設定する"
	toggle.button_pressed = skill.has("projectile_volley")
	_settings.add_child(toggle)
	var data: Dictionary = skill.get("projectile_volley", Skill.VOLLEY_DEFAULT.duplicate())
	var fields := GridContainer.new()
	fields.columns = 2
	fields.visible = toggle.button_pressed
	_settings.add_child(fields)
	var refresh := func():
		_refresh_volley_preview(timeline)
		edited.emit()
	var fields_spec := VOLLEY_FIELDS.duplicate()
	var supports_spread := Skill.supports_volley_fan(skill.kind)
	if supports_spread:
		fields_spec.append(["fan_degrees", "SkillVolleyFanDegrees", "広がりの全角度（度）", 0.0, Skill.VOLLEY_FAN_MAX_DEGREES, 1.0])
	for spec: Array in fields_spec:
		var key: String = spec[0]
		var label := Label.new()
		label.text = spec[2]
		fields.add_child(label)
		var field := SpinBox.new()
		field.name = spec[1]
		field.min_value = spec[3]
		field.max_value = spec[4]
		field.step = spec[5]
		field.value = float(data.get(key, 0.0))
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fields.add_child(field)
		if key == "shot_interval":
			field.editable = int(data.shot_count) > 1
			field.tooltip_text = "0秒なら全弾を同時に撃ちます。"
		if key == "move_percent":
			field.tooltip_text = "移動命令があるときの通常の歩行速度に対する割合です。段階ごとの設定がなければ溜め・連射・硬直に共通です。"
		if key == "launch_step":
			field.tooltip_text = "初弾の後に、正なら狙いへ踏み込み、負なら反動で後退します。一斉射では全弾の後に一度だけ移動します。通れない経路では移動しません。"
		if key == "fan_degrees":
			field.editable = bool(data.get("fan_random", false)) or int(data.shot_count) > 1
			field.tooltip_text = "照準の左右に広げる角度の合計です。60度なら左30度から右30度。0度は全弾正面です。"
		field.value_changed.connect(func(value: float):
			data[key] = int(value) if key == "shot_count" else value
			# 値の反映は隠した行からも同じ設定を再使用できるようにする。
			if key == "shot_count":
				var interval_field: SpinBox = fields.get_node("SkillVolleyShotInterval")
				interval_field.editable = int(value) > 1
				var fan_field := fields.get_node_or_null("SkillVolleyFanDegrees") as SpinBox
				if fan_field != null:
					fan_field.editable = bool(data.get("fan_random", false)) or int(value) > 1
			refresh.call())
	if supports_spread:
		var label := Label.new()
		label.text = "発射方向"
		fields.add_child(label)
		var pattern := OptionButton.new()
		pattern.name = &"SkillVolleyDirectionPattern"
		pattern.add_item("等間隔の扇")
		pattern.add_item("ランダム散布")
		pattern.select(int(data.get("fan_random", false)))
		pattern.tooltip_text = "ランダム散布では各弾の向きを角度の範囲内で選びます。下見では一例を繰り返し再生します。"
		fields.add_child(pattern)
		pattern.item_selected.connect(func(index: int):
			data.fan_random = index == 1
			var fan_field := fields.get_node("SkillVolleyFanDegrees") as SpinBox
			fan_field.editable = index == 1 or int(data.shot_count) > 1
			refresh.call())
	var base_move := fields.get_node("SkillVolleyMovePercent") as SpinBox
	var movement := _add_volley_move_overrides(data, base_move, refresh)
	movement.visible = toggle.button_pressed
	toggle.toggled.connect(func(enabled: bool):
		if enabled:
			skill.projectile_volley = data
		else:
			skill.erase("projectile_volley")
		fields.visible = enabled
		movement.visible = enabled
		timeline.visible = enabled
		interruption.visible = enabled
		refresh.call())


func _add_volley_move_overrides(data: Dictionary, base: SpinBox, refresh: Callable) -> Control:
	var panel := VBoxContainer.new()
	_settings.add_child(panel)
	var split := CheckButton.new()
	split.name = &"SkillVolleySplitMove"
	split.text = "溜め・硬直の移動率を分ける"
	split.tooltip_text = "溜めと硬直の移動速度を個別に設定します。連射中は発技中の移動速度を使い、オフでは全段階が同じ速度です。"
	panel.add_child(split)
	var grid := GridContainer.new()
	grid.columns = 2
	panel.add_child(grid)
	var fields: Dictionary[String, SpinBox] = {}
	var specs := [
		["windup_move_percent", "SkillVolleyWindupMovePercent", "溜め中の移動速度（%）"],
		["recovery_move_percent", "SkillVolleyRecoveryMovePercent", "硬直中の移動速度（%）"],
	]
	for spec: Array in specs:
		var key: String = spec[0]
		var label := Label.new()
		label.text = spec[2]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = spec[1]
		field.max_value = 100.0
		field.step = 1.0
		field.value = float(data.get(key, base.value))
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.tooltip_text = "通常の歩行速度に対する割合です。0%では移動命令があってもこの段階では歩きません。"
		grid.add_child(field)
		fields[key] = field
		field.value_changed.connect(func(value: float):
			data[key] = value
			refresh.call())
	split.button_pressed = data.has("windup_move_percent") or data.has("recovery_move_percent")
	grid.visible = split.button_pressed
	base.value_changed.connect(func(value: float):
		for key: String in fields:
			if not data.has(key):
				fields[key].set_value_no_signal(value))
	split.toggled.connect(func(enabled: bool):
		grid.visible = enabled
		for key: String in fields:
			if enabled:
				data[key] = fields[key].value
			else:
				data.erase(key)
				fields[key].set_value_no_signal(base.value)
		refresh.call())
	return panel


func _skill_preview_end(skill: Dictionary, timeline: VolleyTimeline) -> float:
	var seconds := _preview_duration(skill)
	if timeline != null and skill.has("projectile_volley"):
		var change_at := float(timeline.preview.volley_target_invalid_tick) / PREVIEW_TICK_RATE
		seconds = maxf(seconds, maxf(change_at, float(timeline.preview.volley_state().reuse_ready_at)) + 0.1)
		var releases := timeline.preview.volley_shots_before_change()
		if not releases.is_empty():
			seconds = maxf(seconds, releases[-1] + VolleyFlight.flight_seconds(skill)
				+ VolleyFlight.followup_tail(timeline.preview.resolved_followups))
	return seconds


func _refresh_volley_preview(timeline: VolleyTimeline) -> void:
	var volley: Dictionary = timeline.preview.skill.get("projectile_volley", {})
	timeline.terrain_row.visible = Skill.volley_can_move(volley) or float(volley.get("launch_step", 0.0)) != 0.0
	timeline.seek.max_value = _skill_preview_end(timeline.preview.skill, timeline)
	timeline.preview.time = timeline.seek.value
	timeline.preview.queue_redraw()
	timeline.queue_redraw()


func _refresh_volley_reuse_from_person() -> void:
	if not is_instance_valid(_volley_preview):
		return
	var seconds := 1.0
	if _people.selected >= 0:
		var person: Dictionary = scenario.persons[_people.selected]
		var unit_type: Dictionary = unit_defs.get(person.get("leader", ""), {})
		var gear := Equipment.resolve(person.get("equipment", {}), scenario.get("equipment_defs", {}))
		seconds = float(Equipment.apply(unit_type, gear).get("cooldown", seconds))
	_volley_preview.interval.set_value_no_signal(seconds)
	_volley_preview.preview.volley_cooldown_ticks = SkillPreview.volley_cooldown_frames(seconds)
	_refresh_volley_preview(_volley_preview)


# 選んだ人材の専用リグを優先し、無ければ兵種が使うリグを引く。
func _muzzle_rig_path() -> String:
	if _people.selected < 0:
		return ""
	var person: Dictionary = scenario.persons[_people.selected]
	var path := String(person.get("leader_motion", ""))
	return path if not path.is_empty() else String(unit_defs.get(person.get("leader", ""), {}).get("motion", ""))


# 骨の名前が変わっても技に残るIDを、選択欄と文字入力の両方から扱う。
func _refresh_muzzle_bones() -> void:
	if _muzzle_preview == null:
		return
	_muzzle_preview.set_rig(_muzzle_rig_path())
	_muzzle_bones.clear()
	_muzzle_bones.add_item("選んだ人材の骨")
	_muzzle_bones.set_item_metadata(0, "")
	var selected := 0
	for bone: Dictionary in _muzzle_preview.rig.get("bones", []):
		var label := String(bone.get("name", bone.id))
		_muzzle_bones.add_item("%s（%s）" % [label, bone.id] if label != bone.id else label)
		var index := _muzzle_bones.item_count - 1
		_muzzle_bones.set_item_metadata(index, bone.id)
		if bone.id == _muzzle_bone.text:
			selected = index
	_muzzle_bones.select(selected)
	_muzzle_bones.disabled = _muzzle_bones.item_count == 1
	_muzzle_preview.queue_redraw()


func _add_muzzle_settings(skill: Dictionary, seek: HSlider) -> void:
	var toggle := CheckButton.new()
	toggle.name = "SkillMuzzleEnabled"
	toggle.text = "発射の光を骨につける"
	toggle.button_pressed = skill.has("projectile_muzzle")
	_settings.add_child(toggle)
	var panel := VBoxContainer.new()
	panel.visible = toggle.button_pressed
	_settings.add_child(panel)
	var preview := MuzzlePreview.new()
	preview.name = "SkillMuzzlePreview"
	preview.skill = skill
	preview.custom_minimum_size.y = 66.0
	var data: Dictionary = skill.get("projectile_muzzle", {})
	var links := HBoxContainer.new()
	panel.add_child(links)
	var label := Label.new()
	label.text = "発射の骨"
	links.add_child(label)
	_muzzle_bones = OptionButton.new()
	_muzzle_bones.name = "SkillMuzzleBoneChoices"
	_muzzle_bones.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	links.add_child(_muzzle_bones)
	_muzzle_bone = LineEdit.new()
	_muzzle_bone.name = "SkillMuzzleBone"
	_muzzle_bone.placeholder_text = "骨のID"
	_muzzle_bone.max_length = 64
	_muzzle_bone.custom_minimum_size.x = 122.0
	_muzzle_bone.text = String(data.get("bone", ""))
	links.add_child(_muzzle_bone)
	var offsets := HFlowContainer.new()
	panel.add_child(offsets)
	var offset_fields: Array[SpinBox] = []
	for spec: Array in [["offset_x", "SkillMuzzleOffsetX", "左右 X（px）"], ["offset_y", "SkillMuzzleOffsetY", "上下 Y（px）"]]:
		var key: String = spec[0]
		var caption := Label.new()
		caption.text = spec[2]
		offsets.add_child(caption)
		var field := SpinBox.new()
		field.name = spec[1]
		field.min_value = -Skill.MUZZLE_OFFSET_MAX
		field.max_value = Skill.MUZZLE_OFFSET_MAX
		field.step = 0.1
		field.value = float(data.get(key, 0.0))
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		offsets.add_child(field)
		offset_fields.append(field)
		field.value_changed.connect(func(value: float):
			data[key] = value
			preview.queue_redraw()
			edited.emit())
	var facing := OptionButton.new()
	facing.add_item("手前向き")
	facing.add_item("奥向き")
	facing.item_selected.connect(func(index: int):
		preview.facing = "far" if index == 1 else "near"
		preview.queue_redraw())
	offsets.add_child(facing)
	preview.custom_minimum_size.y = 116
	preview.visible = toggle.button_pressed
	_preview_panel.add_child(preview)
	preview.offset_dragged.connect(func(value: Vector2):
		offset_fields[0].value = value.x
		offset_fields[1].value = value.y)
	_muzzle_preview = preview
	_refresh_muzzle_bones()
	var enter_id := func(value: String):
		if not value.strip_edges().is_empty():
			data.bone = value.strip_edges()
			_refresh_muzzle_bones()
			edited.emit()
	_muzzle_bone.text_changed.connect(enter_id)
	_muzzle_bone.focus_exited.connect(func():
		_muzzle_bone.text = String(data.get("bone", "")))
	_muzzle_bones.item_selected.connect(func(index: int):
		if index > 0:
			_muzzle_bone.text = String(_muzzle_bones.get_item_metadata(index))
			enter_id.call(_muzzle_bone.text))
	toggle.toggled.connect(func(enabled: bool):
		if enabled:
			if data.is_empty():
				var default_id := "body"
				if _muzzle_bones.item_count > 1:
					default_id = String(_muzzle_bones.get_item_metadata(1))
					for index in range(1, _muzzle_bones.item_count):
						if _muzzle_bones.get_item_metadata(index) == "body":
							default_id = "body"
							break
				data.merge({"bone": default_id, "offset_x": 0.0, "offset_y": 0.0})
				_muzzle_bone.text = default_id
			skill.projectile_muzzle = data
		else:
			skill.erase("projectile_muzzle")
		panel.visible = enabled
		preview.visible = enabled
		preview.time = seek.value
		_refresh_muzzle_bones()
		edited.emit())


# 弾が消えた後の下見まで時間を進められるようにする。
func _preview_duration(skill: Dictionary) -> float:
	if Skill.supports_volley(skill.kind):
		var distance := minf(float(skill.reach), float(skill.distance)) if skill.kind == "homing_shot" else float(skill.distance)
		var flight := SkillPreview.chain_preview_duration(skill) if skill.kind == "chain_shot" else distance / float(skill.speed) + 0.1
		if skill.kind == "homing_shot":
			var followup := Skill.resolve_impact_followup(skill, scenario.get("battle_skills", {}), _effect_catalog)
			if followup.has("child") or followup.has("child_ends") or followup.has("field_choices") \
					or followup.has("mixed") or followup.has("chain_profiles"):
				flight = maxf(flight, float(skill.distance) / float(skill.speed) + VolleyFlight.followup_tail(followup) + 0.1)
			if followup.has("flight"):
				flight = maxf(flight, float(skill.distance) / float(skill.speed) + float(followup.flight.field.duration) + 0.1)
			for branch: Dictionary in [followup, followup.get("range_end", {})]:
				if not branch.has("field"):
					continue
				var miss: bool = branch.get("trigger", "hit") == "range_end" or is_same(branch, followup.get("range_end"))
				var path := SkillPreview.homing_flight(skill, miss, not miss)
				var trigger_frame := int(path.get("end", -1)) if miss else int(path.hit)
				var start := SkillPreview.followup_start_frame(trigger_frame, branch)
				if start >= 0:
					flight = maxf(flight, float(start) / PREVIEW_TICK_RATE + float(branch.field.duration) + 0.1)
		if not skill.has("projectile_volley"):
			return flight
		var data: Dictionary = skill.projectile_volley
		var last := float(SkillPreview.volley_release_tick(data, int(data.shot_count) - 1)) / PREVIEW_TICK_RATE
		var recovery := float(SkillPreview.volley_recovery_ticks(data)) / PREVIEW_TICK_RATE
		return last + maxf(flight, recovery + 0.1)
	if skill.kind == "area_burst":
		return SkillPreview.area_preview_duration(skill)
	if skill.kind == "ground_field":
		var followup := Skill.resolve_impact_followup(skill, scenario.get("battle_skills", {}), _effect_catalog)
		return SkillPreview.ground_preview_duration(skill) + VolleyFlight.followup_tail(followup)
	if skill.kind == "summon_wave":
		return float(SkillPreview.windup_frame(float(skill.windup))) / PREVIEW_TICK_RATE + 0.25
	if skill.kind == "ally_heal" or skill.kind == "ally_buff":
		return 0.35
	if skill.kind == "instant_beam":
		return 2.0 / PREVIEW_TICK_RATE
	# 判定が最終時刻より後の刻みに丸まっても、判定直後まで見られるようにする。
	var after := float(SkillPreview.strike_frames(skill).y + 1) / PREVIEW_TICK_RATE
	return maxf(float(skill.duration), ceilf(after * 100.0 - 1e-7) / 100.0)


func _limits(fields: Dictionary, skill: Dictionary) -> void:
	fields.hit_start.max_value = maxf(0.0, float(skill.hit_end) - 0.01)
	fields.hit_end.min_value = float(skill.hit_start) + 0.01
	fields.hit_end.max_value = skill.duration
	fields.duration.min_value = skill.hit_end


# 探す範囲が区間の最大飛距離より大きくならないようにする。
func _chain_limits(fields: Dictionary, skill: Dictionary) -> void:
	var field: SpinBox = fields.hop_range
	var limit := minf(20.0, float(skill.distance))
	field.set_block_signals(true)
	field.max_value = limit
	field.set_block_signals(false)
	if float(skill.hop_range) > limit:
		skill.hop_range = limit


# 残る時間を縮めたときも、次の判定の間隔がはみ出さないようにする。
func _ground_limits(fields: Dictionary, skill: Dictionary) -> void:
	var field: SpinBox = fields.interval
	var limit := minf(5.0, float(skill.duration))
	field.set_block_signals(true)
	field.max_value = limit
	field.set_block_signals(false)
	if float(skill.interval) > limit:
		skill.interval = limit


# 数は1回の上限と同時に場にいる上限の両方に収める。
func _summon_limits(fields: Dictionary, skill: Dictionary) -> void:
	fields.count.max_value = mini(Skill.SUMMON_COUNT_MAX, int(skill.alive_cap))
	fields.alive_cap.min_value = int(Skill.summon_count_of(skill))


func _assign() -> void:
	if _people.selected < 0 or _active.is_empty():
		return
	var person: Dictionary = scenario.persons[_people.selected]
	if _active_is_passive():
		# 常に効く技は攻撃の技と別の一覧 battle_passives へ足す（段階 S6、#1773）。
		var passives: Array = person.get("battle_passives", []).duplicate()
		if passives.has(_active):
			_status()
			return
		if passives.size() >= Skill.PERSON_PASSIVE_LIMIT:
			_status()
			_notice.text += "\n常に効く技は1人%d件までです。" % Skill.PERSON_PASSIVE_LIMIT
			return
		passives.append(_active)
		person["battle_passives"] = passives
	else:
		person["battle_skill"] = _active
		Skill.person_forget_skill(person, _active)   # 1つ目にした技は、ほかの技から外す
	edited.emit()
	_status()


# ほかの攻撃の技（#1112、battle_extra_skills）へ足す。常に効く技・回復・補助の技と、1つ目と同じ技は足さない。
func _assign_extra() -> void:
	if _people.selected < 0 or _active.is_empty():
		return
	var person: Dictionary = scenario.persons[_people.selected]
	var skills: Dictionary = scenario.get("battle_skills", {})
	if String(skills.get(_active, {}).get("kind", "")) in Skill.EXTRA_SKIP_KINDS:
		_status()
		_notice.text += "\n常に効く技・回復・補助の技は、ほかの技には足せません。"
		return
	if person.get("battle_skill", "") == _active or _active in person.get("battle_extra_skills", []):
		_status()
		return
	if not Skill.person_learn_skill(person, _active, skills):
		_status()
		_notice.text += "\nほかの技は1人%d件までです。" % Skill.PERSON_EXTRA_LIMIT
		return
	edited.emit()
	_status()


func _clear() -> void:
	if _people.selected < 0:
		return
	var person: Dictionary = scenario.persons[_people.selected]
	if _active_is_passive():
		var passives: Array = person.get("battle_passives", []).duplicate()
		if passives.has(_active):
			passives.erase(_active)
			if passives.is_empty():
				person.erase("battle_passives")
			else:
				person["battle_passives"] = passives
			edited.emit()
	elif Skill.person_forget_skill(person, _active):
		edited.emit()
	# 1つ目の技は、選んでいる技と同じとき、または技が見つからないときだけ外す。
	# 前は無条件だったので、ほかの技を外した後にもう一度押すと1つ目まで消えた（#2834 E）。
	elif person.has("battle_skill") and (person.battle_skill == _active \
			or not scenario.get("battle_skills", {}).has(person.battle_skill)):
		person.erase("battle_skill")
		edited.emit()
	_status()


func _active_is_passive() -> bool:
	return scenario.get("battle_skills", {}).get(_active, {}).get("kind", "") == "passive"


func _status() -> void:
	_refresh_muzzle_bones()
	if _people.selected < 0:
		_notice.text = "人材を作ってから技を割り当てます。"
		return
	var id: String = scenario.persons[_people.selected].get("battle_skill", "")
	var skill: Dictionary = scenario.get("battle_skills", {}).get(id, {})
	_notice.text = "現在の攻撃：%s" % skill.get("name", "兵種の既定")
	var passive_names := PackedStringArray()
	for passive: Variant in scenario.persons[_people.selected].get("battle_passives", []):
		passive_names.append(String(scenario.get("battle_skills", {}).get(passive, {}).get("name", passive)))
	if not passive_names.is_empty():
		_notice.text += "\n常に効く技：%s" % "、".join(passive_names)
	var extra_names := PackedStringArray()
	for extra: Variant in scenario.persons[_people.selected].get("battle_extra_skills", []):
		extra_names.append(String(scenario.get("battle_skills", {}).get(extra, {}).get("name", extra)))
	if not extra_names.is_empty():
		_notice.text += "\nほかの技（この順に使う）：%s" % "、".join(extra_names)
	var selected: Dictionary = scenario.get("battle_skills", {}).get(_active, {})
	var drop: bool = selected.get("arc_drop", false)
	var orbit := selected.has("orbit_radius")
	var rehit := selected.has("rehit_distance")
	var method := Skill.native_method(String(selected.get("kind", "")), 1, selected.has("arc_height"), drop, orbit, rehit)
	if not method.is_empty() and not ClassDB.class_has_method("BattleNative", method):
		var kind := "貫通弾の再命中" if rehit else "周回する技" if orbit else "落下弾" if drop else "この技"
		_notice.text += "\nこの環境の戦闘機能では%sを試せません。" % kind
	if selected.has("lunge") and not ClassDB.class_has_method("BattleNative", "supports_lunge_strike"):
		_notice.text += "\nこの環境の戦闘では踏み込みなしの固定点攻撃になります。"
	if selected.has("impact_splash") and not ClassDB.class_has_method("BattleNative", "get_homing_impact_splashes"):
		_notice.text += "\nこの環境の戦闘では追尾弾の追加効果が出ません。"
	if selected.has("impact_followup"):
		if not ClassDB.class_has_method("BattleNative", "set_unit_type_impact_field_effect"):
			_notice.text += "\nこの環境の戦闘では派生先の設置技を試せません。"
		elif selected.impact_followup.get("trigger", "hit") == "range_end" \
				and not ClassDB.class_has_method("BattleNative", "supports_range_end_followup"):
			_notice.text += "\nこの環境の戦闘では射程切れの設置技を試せません。"
	if selected.has("range_end_followup") and not ClassDB.class_has_method("BattleNative", "set_unit_type_range_end_field_effect"):
		_notice.text += "\nこの環境の戦闘では独立した射程切れの設置技を試せません。"
	if selected.has("flight_followup") and not ClassDB.class_has_method("BattleNative", "set_unit_type_flight_field_effect"):
		_notice.text += "\nこの環境の戦闘では飛行中の設置技を試せません。"
	if not ClassDB.class_has_method("BattleNative", "get_ground_field_slots"):
		for key: String in Skill.FIELD_OPTION_LINKS:
			if selected.get(key, {}).has("skills"):
				_notice.text += "\nこの環境の戦闘では設置技の候補を切り替えられません。"
				break
	if selected.has("flight_child_followup"):
		if not ClassDB.class_has_method("BattleNative", "get_homing_shot_children"):
			_notice.text += "\nこの環境の戦闘では子弾を試せません。"
		elif selected.flight_child_followup.has("skills") and not ClassDB.class_has_method("BattleNative", "get_homing_child_slots"):
			_notice.text += "\nこの環境の戦闘では子弾の候補を切り替えられません。"
	if (selected.has("impact_child_followup") or selected.has("range_end_child_followup")) \
			and not ClassDB.class_has_method("BattleNative", "supports_terminal_homing_children"):
		_notice.text += "\nこの環境の戦闘では終点から子弾を発射できません。"
	if selected.has("mixed_followup") and not ClassDB.class_has_method("BattleNative", "supports_mixed_homing"):
		_notice.text += "\nこの環境の戦闘では一つの一覧から設置技と子弾を選べません。"
	if selected.get("continue_homing_chain", false) and not ClassDB.class_has_method("BattleNative", "supports_homing_chain"):
		_notice.text += "\nこの環境の戦闘では子弾からの連鎖を実行できません。"
	if selected.has("field_expiry_followup") and not ClassDB.class_has_method("BattleNative", "supports_ground_expiry_followup"):
		_notice.text += "\nこの環境の戦闘では設置技の終了から次の技を出せません。"
	if selected.has("on_hit_lua") and (not ClassDB.class_exists("LuaAPI")
			or not ClassDB.class_has_method("BattleNative", "apply_effect")
			or not ClassDB.class_has_method("BattleNative", "get_fixed_units")
			or (selected.kind == "fixed_strike" and not ClassDB.class_has_method("BattleNative", "get_fixed_strikes"))):
		_notice.text += "\nこの環境の戦闘では命中時のLuaを実行できません。"
	if selected.has("cast_lua") and (not ClassDB.class_exists("LuaAPI")
			or not ClassDB.class_has_method("BattleNative", "step_author_lua")):
		_notice.text += "\nこの環境の戦闘では発動条件のLuaを実行できません。"
	var on_hit: String = selected.get("on_hit_effect", "")
	if not on_hit.is_empty() and not selected.has("on_hit_lua"):
		if on_hit not in _effect_choices:
			if Skill.ON_HIT_EFFECTS.has(on_hit) and _effect_catalog.has(on_hit):
				_notice.text += "\n命中時の効果は保存した旧設定を使います。"
			else:
				_notice.text += "\n命中時の効果が見つからないか、続く時間が設定されていません。"
		elif not ClassDB.class_has_method("BattleNative", "set_unit_type_on_hit_effect"):
			_notice.text += "\nこの環境の戦闘機能では命中時の状態を試せません。"


func _button(parent: Container, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


# 明示された人材だけを下見に使う。共通技や初期選択から術者は推定しない。
func focus_classic_preview_person(person_id: String) -> void:
	_preview_caster_id = person_id
	if not is_instance_valid(_classic_preview_editor):
		return
	for person: Dictionary in scenario.get("persons", []):
		if person_id.is_empty() or String(person.get("id", "")) != person_id:
			continue
		var unit: Dictionary = unit_defs.get(String(person.get("leader", "")), {})
		var chip: Dictionary = unit.get("chip", {})
		var path := String(chip.get("image", "")).replace("%d", "0")
		_classic_preview_editor.set_preview_owner(path, String(person.get("name", person_id)))
		return
	_classic_preview_editor.set_preview_owner("", "")
