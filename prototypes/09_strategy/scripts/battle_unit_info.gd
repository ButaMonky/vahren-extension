# 一時停止中に、マウスを重ねたユニットの情報を出す小さな窓（簡易版）。
#   名前・陣営・体力・魔力・能力・技・掛かっている状態異常を出す。戦闘の計算には触らない（見るだけ）。
#   main.gd が一時停止中だけ update_hover() を呼ぶ。動いている間は隠す。
extends PanelContainer

# 能力の欄 → 表に出す名前（あるものだけ出す）。
const STATS := [["atk", "攻撃"], ["def", "防御"], ["magic", "魔力"], ["magdef", "魔防"], ["dext", "技量"],
	["move", "移動"], ["speed", "速さ"], ["hprec", "体力回復"], ["mprec", "魔力回復"]]
# 新方式の状態異常（C++ の VtStatusKind の 0〜6 の順）。
const STATUS_NAMES := ["毒", "麻痺", "沈黙", "混乱", "幻覚", "石化", "恐怖"]
const TEAM_NAMES := ["味方", "敵", "第三勢力"]
const PICK_PX := 28.0   # 足元からこの距離（画面の px）以内のユニットを拾う

var label := Label.new()
var unit := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.1, 0.88)
	style.border_color = Color(0.7, 0.75, 0.9, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 15)
	add_child(label)


func set_font(font: Font) -> void:
	label.add_theme_font_override("font", font)


func hide_info() -> void:
	visible = false
	unit = -1


# マウスの下（画面の座標）にいるユニットを探して出す。to_screen はユニット番号 → 画面の位置。
func update_hover(sim: Object, mouse: Vector2, to_screen: Callable) -> void:
	var best := -1
	var best_d := PICK_PX
	for i in sim.pos.size():
		if sim.alive[i] == 0:
			continue
		var d: float = (to_screen.call(i) as Vector2).distance_to(mouse)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		hide_info()
		return
	unit = best
	label.text = info_text(sim, best)
	visible = true
	reset_size()
	var screen := get_viewport_rect().size if is_inside_tree() else Vector2(1e9, 1e9)
	var at := mouse + Vector2(18, 18)
	if at.x + size.x > screen.x:
		at.x = mouse.x - size.x - 12
	if at.y + size.y > screen.y:
		at.y = maxf(0.0, screen.y - size.y)
	position = at


# 簡易表示と詳細表示で同じ現在値・最大値を使う。最大0でも技で貯めた分を隠さない（#2328）。
static func visible_mp(sim: Object, i: int) -> Array:
	if i < 0 or not sim.native.has_method(&"get_vt_mp"):
		return []
	var mp: PackedFloat32Array = sim.native.get_vt_mp()
	var at := i * 2
	if mp.size() < at + 2 or (mp[at] == 0.0 and mp[at + 1] == 0.0):
		return []
	return [mp[at], mp[at + 1]]


# 出す文（試験でも使う）。
static func info_text(sim: Object, i: int) -> String:
	var def: Dictionary = sim.types[sim.utype[i]]
	var lines := PackedStringArray()
	var team: int = sim.team[i]
	lines.append("%s　（%s）" % [String(def.get("name", "?")), TEAM_NAMES[team] if team >= 0 and team < TEAM_NAMES.size() else str(team)])
	lines.append("体力 %d / %d" % [roundi(sim.hp[i]), roundi(sim.max_hp[i])])
	var mp := visible_mp(sim, i)
	if not mp.is_empty():
		lines.append("魔力 %d / %d" % [roundi(mp[0]), roundi(mp[1])])
	var stats := PackedStringArray()
	for row: Array in STATS:
		var v: Variant = def.get(row[0])
		if v is int or v is float:
			stats.append("%s %s" % [row[1], _number(float(v))])
	if not stats.is_empty():
		lines.append("　".join(stats))
	var skill := _skill_name(sim, i)
	if not skill.is_empty():
		lines.append("技：" + skill)
	if sim.has_method(&"learned_skills"):
		var learned: Array = sim.learned_skills(i).map(func(row: Dictionary) -> String: return row.name)
		if not learned.is_empty():
			lines.append("覚えた技：" + "、".join(PackedStringArray(learned)))
	if sim.native.has_method(&"get_vt_status"):
		var st: PackedFloat32Array = sim.native.get_vt_status()
		var on := PackedStringArray()
		for k in STATUS_NAMES.size():
			var at := i * STATUS_NAMES.size() + k
			if at < st.size() and st[at] < 0.0:
				on.append(STATUS_NAMES[k])
		if not on.is_empty():
			lines.append("状態：" + "・".join(on))
	return "\n".join(lines)


static func _skill_name(sim: Object, i: int) -> String:
	# 人材の型は [兵種ID, 技ID] を覚えている（battle_unit_skills.gd の forms）。名前は技の一覧から引く。
	var form: Variant = sim.unit_skills.forms.get(int(sim.utype[i]))
	if not form is Array or form.size() < 2 or String(form[1]).is_empty():
		return ""
	var skill: Variant = sim.skill_display(String(form[1])) if sim.has_method(&"skill_display") else null
	return String(skill) if skill != null else String(form[1])


static func _number(v: float) -> String:
	return str(roundi(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v
