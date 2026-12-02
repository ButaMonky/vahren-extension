# 物を散らすブラシと、物を消すブラシ。「物を置く」道具（tool_object.gd）のやり方の一つとして使う。
#   散らす：筆の中のマスに、密度の割合で物を置く。どのマスに置くかはマス座標と種で決まる（同じ種なら同じ配置）。
#           パレットの組を混ぜると、組の物から（同じく種で）選んで置く。間隔を空けると、近すぎる所には置かない。
#   消す：筆の中に足元がかかった物を取り除く（自動の物は「置かない印」を残して消す）。
extends RefCounted

var density := 0.25          # 1マスに置く割合（0〜1）
var seed := 1
var gap := 1                 # 同じ筆の中で、置いた物どうしを空けるマス数（0 = 空けない）
var mix_group := false       # パレットの組の物を混ぜる
var random_dir := true       # 向きのある物は向きもばらばらに
var grow := false            # 重ねるたびに増やす（筆を離すたびに種をずらす）
var scale_jitter := 0.0      # 大きさのばらつき（0 = そろえる。0.3 なら 0.7〜1.3 倍）
var random_flip := false     # ランダムに左右を裏返す（向きのない物だけ）
var erase_current_only := false

var _visited := {}
var _placed: Array[Vector2i] = []
var _strokes := 0


# 筆を押した時に、その筆で見たマスを空にする。
func begin() -> void:
	_visited.clear()
	_placed.clear()
	if grow: _strokes += 1


# マス座標と種から 0〜1 の値を作る（辞書の順番などに左右されない）。
static func roll(c: Vector2i, s: int, salt := 0) -> float:
	var h: int = (c.x * 73856093) ^ (c.y * 19349663) ^ (s * 83492791) ^ (salt * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(posmod(h, 1000003)) / 1000003.0


func _ids(tool) -> Array:
	if mix_group:
		var group: Array = tool.editor._height_ui.object_palette.ids()
		if not group.is_empty(): return group
	return [tool.current] if tool.current != "" else []


func _far_enough(c: Vector2i) -> bool:
	if gap <= 0: return true
	for p in _placed:
		if maxi(absi(p.x - c.x), absi(p.y - c.y)) <= gap: return false
	return true


func apply(tool, cells: Array[Vector2i]) -> void:
	var ed = tool.editor
	var ids := _ids(tool)
	if ids.is_empty(): return
	var s := seed + _strokes * 7919
	var by_choice := {}
	for c in cells:
		if _visited.has(c) or not ed.map.in_bounds(c): continue
		_visited[c] = true
		if roll(c, s) >= density: continue
		if not _far_enough(c): continue
		var id: String = ids[int(roll(c, s, 1) * ids.size()) % ids.size()]
		var def: Dictionary = ed.map.object_defs.get(id, {})
		if def.is_empty(): continue
		var direction: int = tool.dir
		if random_dir and bool(def.get("directional", false)):
			direction = int(roll(c, s, 2) * 4) % 4
		var key := "%s|%d" % [id, direction]
		if not by_choice.has(key): by_choice[key] = {"id": id, "dir": direction, "sites": [] as Array[Vector2i]}
		by_choice[key].sites.append(c)
		_placed.append(c)
	var first_new: int = ed.map.objects.size()
	for key in by_choice:
		var choice: Dictionary = by_choice[key]
		ed.place_object_line(choice.id, choice.sites, -1, choice.dir)
	# 置けた物に、大きさのばらつきをつける（場所ごとに決まる）
	for k in range(first_new, ed.map.objects.size()):
		var ob: Dictionary = ed.map.objects[k]
		if scale_jitter > 0.0:
			var f := 1.0 + (roll(Vector2i(ob.x, ob.y), s, 3) * 2.0 - 1.0) * scale_jitter
			if not is_equal_approx(f, 1.0): ob["scale"] = snappedf(f, 0.05)
		if random_flip and roll(Vector2i(ob.x, ob.y), s, 4) < 0.5:
			ob["flip"] = true


# 筆の中に足元がかかった物を取り除く。上に積まれた物から順に消す。
func erase(tool, cells: Array[Vector2i]) -> void:
	var ed = tool.editor
	var inside := {}
	for c in cells:
		if ed.map.in_bounds(c) and ed.selection_weight(c) >= 0.5: inside[c] = true
	if inside.is_empty(): return
	var changed: Array[Vector2i] = []
	for k in range(ed.map.objects.size() - 1, -1, -1):
		var ob: Dictionary = ed.map.objects[k]
		if erase_current_only and ob.id != tool.current: continue
		var parts: Array[Vector2i] = ed.map.object_cells(ob)
		var hit := false
		var allowed := true
		for part in parts:
			if inside.has(part): hit = true
			if ed.selection_weight(part) < 0.5: allowed = false
		if hit and allowed:
			ed.map.objects.remove_at(k)
			changed.append_array(parts)
	if not changed.is_empty(): ed._after_objects(changed)
	# 自動の物（地形が置いた木など）は、足元のマスごとに消して「置かない印」を残す。
	if ed.map.show_auto_objects:
		for c in inside:
			var origin: int = ed.map.auto_source_at(c)
			if origin < 0: continue
			var ob: Dictionary = ed.map.auto_object_at(origin)
			if erase_current_only and ob.get("id", "") != tool.current: continue
			ed.remove_object_at(c)


func build_options(tool, box: VBoxContainer) -> void:
	var ed = tool.editor
	box.add_child(ed.make_note("筆でなぞった所に物を散らします。[ ] で筆の大きさ。置く物はパレットで選びます。"))
	box.add_child(_slider(ed, "ScatterDensity", "密度", density * 100.0, 1, 100, "%", func(v): density = v / 100.0))
	box.add_child(_slider(ed, "ScatterGap", "間隔", gap, 0, 16, "マス", func(v): gap = int(v)))
	var row := HBoxContainer.new()
	row.add_child(_slider(ed, "ScatterSeed", "種", seed, 1, 99999, "", func(v): seed = int(v)))
	var dice := Button.new()
	dice.text = "さいころ"
	dice.tooltip_text = "種を変えて、散らばり方を変える"
	dice.pressed.connect(func() -> void:
		seed = 1 + int(roll(Vector2i(seed, _strokes), Time.get_ticks_msec()) * 99998)
		ed._select_tool(ed.tool_i))
	row.add_child(dice)
	box.add_child(row)
	box.add_child(_check("ScatterMix", "パレットの組の物を混ぜる", mix_group, func(on): mix_group = on))
	box.add_child(_check("ScatterRandomDir", "向きもばらばらにする", random_dir, func(on): random_dir = on))
	box.add_child(_check("ScatterGrow", "重ねるたびに増やす", grow, func(on): grow = on))
	box.add_child(_check("ScatterFlip", "ランダムに左右を裏返す", random_flip, func(on): random_flip = on))
	var jr := HBoxContainer.new()
	jr.add_child(ed.make_label("大きさのばらつき"))
	var jit = preload("number_slider.gd").new()
	jit.name = "ScatterScaleJitter"
	jit.min_value = 0.0
	jit.max_value = 0.5
	jit.step = 0.05
	jit.value = scale_jitter
	jit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jit.value_changed.connect(func(v: float) -> void: scale_jitter = v)
	jr.add_child(jit)
	box.add_child(jr)


func build_erase_options(tool, box: VBoxContainer) -> void:
	var ed = tool.editor
	box.add_child(ed.make_note("筆でなぞった所の物を消します。[ ] で筆の大きさ。自動の物は「置かない印」を残して消えます。"))
	box.add_child(_check("EraseCurrentOnly", "パレットで選んだ物だけ消す", erase_current_only, func(on): erase_current_only = on))


func _slider(ed, node_name: String, caption: String, value: float, lo: float, hi: float, suffix: String, on_change: Callable) -> Control:
	var slider = preload("number_slider.gd").new()
	slider.name = node_name
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 1
	slider.value = value
	if slider.get("label") != null: slider.label = caption
	slider.suffix = suffix
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(on_change)
	if slider.get("label") != null: return slider
	var row := HBoxContainer.new()
	row.add_child(ed.make_label(caption))
	row.add_child(slider)
	return row


func _check(node_name: String, caption: String, on: bool, on_change: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.name = node_name
	check.text = caption
	check.button_pressed = on
	check.toggled.connect(on_change)
	return check
