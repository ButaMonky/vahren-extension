# 原作式の技の下見（#1497 段階7）：小さな戦場で撃ち手が的へ技を使い、弾の位置と当たりを刻みごとに記録する。
# 弾の動きと当たりは本番の戦闘と同じ C++ に任せ、ここでは画面用の位置だけを取る。作者の Lua は動かさない。
# 見た目（#1689）：弾の高さ・不透明度・射線も刻みごとに取り、弾ごとの経過・出た弾の揺れ・命中した相手への光を前もって数える
# （刻みの位置を動かしても同じ絵になるように）。決まりは戦闘画面と同じ classic_shot_looks.gd。
extends RefCounted

const Skill := preload("res://scripts/combat_skill.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")
const FRAMES := 150          # 5秒ぶん（1秒30刻み）
const TICK_RATE := 30
const CASTER_X := 2.5
const MARGIN := 4
const EVENT_HIT := 0
const EVENT_CLASSIC_FLASH := 13
const EVENT_STRIDE := 5
const TARGET_HP := 100000.0

var problem := ""
var board := Vector2i.ZERO
var caster := Vector2.ZERO
var target := Vector2.ZERO
# 刻みごとの弾：8つ組（部品の番号・x・y（マス）・向きx・向きy・幅・高さ（px）・撃った人）。
var frames: Array[PackedFloat32Array] = []
# 刻みごとの、そこまでの当たりの数。
var hits := PackedInt32Array()
# 部品の番号 → 「技ID#部品名」。
var names := PackedStringArray()
# 刻みごとの弾の見た目の値（get_classic_shot_looks：地面からの高さ px・不透明度・動きの型・drop の傾き）と
# 射線（get_classic_shot_rays）。frames と同じ順。
var looks: Array[PackedFloat32Array] = []
var rays: Array[PackedFloat32Array] = []
# 刻みごとの弾の経過（秒）と進んだ向き（マス）。frames と同じ順。
var ages: Array[PackedFloat32Array] = []
var anime_activity: Array[PackedInt32Array] = []
var headings: Array[PackedVector2Array] = []
# 出た弾の揺れ [出た刻み, 幅 px] と、命中した相手への光 {"frame": 刻み, "pos": マス, "size": px, "part": 番号}。
var shakes: Array = []
var flashes: Array[Dictionary] = []
# 部品の番号（C++）→ 見た目（classic_shot_looks.gd の style）。
var styles := {}
var _skill_id := ""


# skills は作品の battle_skills 全体（別の技の部品を辿るため）。attr_index は属性の名前 → 番号。
func _init(skill: Dictionary, skill_id: String, skills: Dictionary, attr_index := {}) -> void:
	_skill_id = skill_id
	if not ClassDB.class_exists(&"BattleNative") or not ClassDB.class_has_method(&"BattleNative", &"add_classic_skill"):
		problem = "戦闘の部品が原作式の技に対応していないため、再生できません。"
		return
	var all := skills.duplicate()
	all[skill_id] = skill
	var flat := Classic.resolve(skill, skill_id, all)
	if flat.is_empty():
		problem = "部品の形かつなぎに誤りがあるため、再生できません。"
		return
	for key: String in flat.get("names", []):
		names.append(key)
	var reach := maxf(1.0, float(flat.check) / Classic.PX_PER_TILE)
	var near := float(flat.range_min) / Classic.PX_PER_TILE
	var distance := clampf(reach * 0.75, minf(near + 0.5, reach), reach)
	caster = Vector2(CASTER_X, 0)
	target = caster + Vector2(distance, 0)
	board = Vector2i(ceili(target.x + reach) + MARGIN, ceili(reach) + MARGIN)
	caster.y = board.y * 0.5
	target.y = caster.y
	_run(skill, flat, attr_index)


func _run(skill: Dictionary, flat: Dictionary, attr_index: Dictionary) -> void:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	heights.resize(board.x * board.y)
	var walk := PackedByteArray()
	walk.resize(heights.size())
	walk.fill(1)
	var costs := PackedInt32Array()
	costs.resize(heights.size())
	costs.fill(10)
	var effects := PackedInt32Array()
	effects.resize(heights.size())
	battle.set_map(board.x, board.y, heights, walk, costs, effects)
	battle.set_rules({"tick_rate": TICK_RATE, "time_limit_sec": 1800, "max_step": 6})
	var shooter_def := Skill.apply({"hp": 1000, "atk": 30, "def": 0, "radius": 0.3, "speed": 0.0, "cooldown": 1.0}, skill)
	var shooter: int = battle.add_unit_type(shooter_def)
	var idle: int = battle.add_unit_type({"hp": TARGET_HP, "atk": 0, "def": 0, "radius": 0.3, "speed": 0.0, "range": 0.0})
	var numbers := PackedInt32Array()
	for part: Dictionary in flat.parts:
		var number: int = battle.add_classic_part(Classic.native_part(part, attr_index))
		numbers.append(number)
		styles[number] = Looks.style(part)
	for link: Array in flat.next:
		var targets := PackedInt32Array()
		for to: int in link[2]:
			targets.append(numbers[to])
		battle.set_classic_part_next(numbers[link[0]], link[1], targets)
	var skill_number: int = battle.add_classic_skill(numbers[0])
	if skill_number < 0 or not battle.set_unit_type_classic_skill(shooter, skill_number, float(flat.range_min), float(flat.check)):
		problem = "技を撃ち手に持たせられなかったため、再生できません。"
		return
	battle.begin(1497)
	battle.add_squad(0, shooter, caster, Vector2.RIGHT)
	battle.add_squad(1, idle, target, Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	var total := 0
	var tracker := Looks.Tracker.new()
	var has_looks: bool = battle.has_method(&"get_classic_shot_looks")
	var has_rays: bool = battle.has_method(&"get_classic_shot_rays")
	var has_anime_activity: bool = battle.has_method(&"get_classic_shot_activity") and (styles.values().any(func(look: Dictionary) -> bool: return look.native_anime_clock))
	for i in FRAMES:
		battle.step()
		var shots: PackedFloat32Array = battle.get_classic_shots()
		frames.append(shots)
		if has_anime_activity:
			var activity: PackedInt32Array = battle.get_classic_shot_activity()
			anime_activity.append(activity if activity.size() * Looks.SHOT_STRIDE == shots.size() else PackedInt32Array())
		looks.append(battle.get_classic_shot_looks() if has_looks else PackedFloat32Array())
		rays.append(battle.get_classic_shot_rays() if has_rays else PackedFloat32Array())
		_track(tracker, shots, i)
		var events: PackedFloat32Array = battle.get_events()
		var positions := PackedVector2Array()
		for k in range(0, events.size(), EVENT_STRIDE):
			if int(events[k]) == EVENT_HIT and int(events[k + 1]) == 0:
				total += 1
			elif int(events[k]) == EVENT_CLASSIC_FLASH:
				if positions.is_empty():
					positions = battle.get_positions()
				var unit := int(events[k + 1])
				var part := int(events[k + 4])
				if unit >= 0 and unit < positions.size() and styles.has(part):
					var style := style_of(part)
					if style.flash:
						var side: float = style.flash_size
						flashes.append({"frame": i, "pos": positions[unit], "size": Vector2(side, side), "part": part})
		hits.append(total)


# 弾ごとの経過・向きと、出た弾の揺れ・命中した相手への光を記録する（戦闘画面と同じ突き合わせ）。
func _track(tracker: RefCounted, shots: PackedFloat32Array, frame: int) -> void:
	var change: Dictionary = tracker.update(shots, 1.0 / TICK_RATE)
	var age := PackedFloat32Array()
	var heading := PackedVector2Array()
	for row: Dictionary in tracker.shots:
		age.append(row.age)
		heading.append(row.heading)
	ages.append(age)
	headings.append(heading)
	for row: int in change.spawned:
		var amount: float = style_of(int(shots[row * Looks.SHOT_STRIDE])).shake
		if amount > 0.0:
			shakes.append([frame, amount])


# 部品の番号の見た目（無い番号は絵の無い弾）。
func style_of(part: int) -> Dictionary:
	if not styles.has(part):
		styles[part] = Looks.style({})
	return styles[part]


# その刻みの画面の揺れの幅（px）。
func shake_at(frame: int) -> float:
	var rows: Array = []
	for row: Array in shakes:
		rows.append([float(row[0]) / TICK_RATE, row[1]])
	return Looks.shake_amount(rows, float(frame) / TICK_RATE)


# その刻みに見えている光（消えてから FLASH_SECONDS の間）。fade は 1（出たて）〜0。
func flashes_at(frame: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for flash: Dictionary in flashes:
		var t := float(frame - int(flash.frame)) / TICK_RATE
		if t >= 0.0 and t < Looks.FLASH_SECONDS:
			var row := flash.duplicate()
			row["fade"] = 1.0 - t / Looks.FLASH_SECONDS
			out.append(row)
	return out


# 部品の番号を画面に出す名前にする（同じ技の部品は部品名だけ）。
func part_label(number: int) -> String:
	if number < 0 or number >= names.size():
		return "?"
	var pieces := Classic.split_ref(names[number])
	return pieces[1] if pieces[0] == _skill_id else names[number]


# その刻みまでに出た弾の数（同じ刻みに見えている弾の数の最大）。
func most_shots() -> int:
	var most := 0
	for shots: PackedFloat32Array in frames:
		most = maxi(most, shots.size() / 8)
	return most
