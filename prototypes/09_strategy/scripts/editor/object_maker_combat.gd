extends RefCounted
# 「物を作る」の戦いの欄（材質・当たった音・当たると光る・揺れる・壊れる音・爆発・遮蔽・火の広がり）と看板の文字の欄。
#   材質は記録で、「材質に合わせる」を押すと燃えるか・固さを材質の目安にそろえる。
#   遮蔽（cover）は戦闘で効く（#3118。物の後ろ・中にいる兵への遠くからの攻撃を減らす。壊れると守らない）。
#   火の広がり（fire_spread）は燃え移りに効く（#3119）。
#   瓦礫の体力（broken の rubble_hp、#3117 の続き）は「壊れた後」の欄に出す（rubble_field）。

const Signs := preload("res://scripts/object_signs.gd")
const MATERIALS := [["決めない", ""], ["木", "wood"], ["石", "stone"], ["金属", "metal"], ["布", "cloth"], ["土", "earth"], ["ガラス", "glass"]]
const PRESETS := {"wood": {"burnable": true, "armor": 2}, "stone": {"burnable": false, "armor": 6}, "metal": {"burnable": false, "armor": 10},
	"cloth": {"burnable": true, "armor": 0}, "earth": {"burnable": false, "armor": 3}, "glass": {"burnable": false, "armor": 0}}

var maker


func _init(p_maker) -> void:
	maker = p_maker


func build(form: VBoxContainer) -> void:
	form.add_child(maker._heading("戦い（材質・音・爆発）"))
	var row := HBoxContainer.new()
	row.add_child(maker.editor.make_label("材質"))
	var pick := OptionButton.new()
	pick.name = "ObjectMakerMaterial"
	for item in MATERIALS:
		pick.add_item(item[0])
		pick.set_item_metadata(pick.item_count - 1, item[1])
		if item[1] == String(maker.draft.get("material", "")): pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i: int):
		var v := String(pick.get_item_metadata(i))
		if v == "": maker._drop("material")
		else: maker._put("material", v))
	row.add_child(pick)
	var apply := Button.new()
	apply.name = "ObjectMakerMaterialApply"
	apply.text = "材質に合わせる"
	apply.tooltip_text = "燃えるか・固さを、材質の目安（木は燃えて固さ 2、石は燃えず固さ 6 など）にそろえます"
	apply.pressed.connect(apply_material)
	row.add_child(apply)
	form.add_child(row)
	_text("ObjectMakerHitSound", "当たった音（音の ID）", "hit_sound")
	# 当たると光る（hit_flash：強さ %）・壊れかけで揺れる（hit_shake：幅 px。壊れかけ・燃えている間に当たると揺れる）
	maker._number("ObjectMakerHitFlash", "当たると光る強さ（%。0 で光らない）", float(maker.draft.get("hit_flash", 0)), 0, 100, func(v: float):
		if int(v) <= 0: maker._drop("hit_flash")
		else: maker._put("hit_flash", int(v)))
	maker._number("ObjectMakerHitShake", "壊れかけで当たると揺れる幅（px。0 で揺れない）", float(maker.draft.get("hit_shake", 0)), 0, 8, func(v: float):
		if int(v) <= 0: maker._drop("hit_shake")
		else: maker._put("hit_shake", int(v)))
	_text("ObjectMakerBreakSound", "壊れる音（音の ID。空なら大きさで決める）", "break_sound")
	var blast: Dictionary = maker.draft.get("break_blast", {}) if maker.draft.get("break_blast") is Dictionary else {}
	maker._number("ObjectMakerBlastRadius", "壊れたときの爆発の広さ（マス。0 で爆発しない）", float(blast.get("radius", 0)), 0, 12,
		func(v: float): _set_blast("radius", v), 0.5)
	maker._number("ObjectMakerBlastDamage", "爆発で与える体力", float(blast.get("damage", 0)), 0, 9999, func(v: float): _set_blast("damage", v))
	_text("ObjectMakerBlastSound", "爆発の音（音の ID。空なら崩れる音）", "blast_sound")
	maker._number("ObjectMakerCover", "遮蔽（後ろ・中の兵への遠くからの攻撃を減らす割合 %）", float(maker.draft.get("cover", 0)), 0, 100, func(v: float):
		if int(v) <= 0: maker._drop("cover")
		else: maker._put("cover", int(v)))
	maker._number("ObjectMakerFireSpread", "火の広がりやすさ（%、1秒ごとの燃え移り）", float(maker.draft.get("fire_spread", 0)), 0, 100, func(v: float):
		if int(v) <= 0: maker._drop("fire_spread")
		else: maker._put("fire_spread", int(v)))
	_sign_fields(form)


# 壊れた後の欄：瓦礫の体力（定義の broken.rubble_hp）。壊れた後も弾を止める瓦礫が、止めた弾で削れて通れるようになるまでの体力。0 で欄を消す
func rubble_field() -> void:
	var broken: Dictionary = maker.draft.get("broken", {}) if maker.draft.get("broken") is Dictionary else {}
	maker._number("ObjectMakerRubbleHp", "瓦礫の体力（弾を止める瓦礫が削れて通れるようになるまで。0 で削れない）",
		float(broken.get("rubble_hp", 0)), 0, 99999, set_rubble_hp)


func set_rubble_hp(v: float) -> void:
	var b: Dictionary = (maker.draft.get("broken", {}) as Dictionary).duplicate() if maker.draft.get("broken") is Dictionary else {}
	if int(v) <= 0: b.erase("rubble_hp")
	else: b["rubble_hp"] = int(v)
	if b.is_empty(): maker._drop("broken")
	else: maker._put("broken", b)


func _text(node_name: String, caption: String, key: String) -> void:
	maker._line(node_name, caption, String(maker.draft.get(key, "")), func(t: String):
		if t.strip_edges() == "": maker._drop(key)
		else: maker._put(key, t.strip_edges()))


func _set_blast(key: String, v: float) -> void:
	var b: Dictionary = (maker.draft.get("break_blast", {}) as Dictionary).duplicate() if maker.draft.get("break_blast") is Dictionary else {}
	b[key] = v if key == "radius" else int(v)
	if float(b.get("radius", 0)) <= 0.0 and float(b.get("damage", 0)) <= 0.0: maker._drop("break_blast")
	else: maker._put("break_blast", b)


func apply_material() -> bool:
	var m := String(maker.draft.get("material", ""))
	if not PRESETS.has(m):
		maker._message.text = "先に材質を選んでください"
		return false
	for k in PRESETS[m]: maker.draft[k] = PRESETS[m][k]
	maker._changed("material_preset")
	maker._show_record()
	maker._message.text = "材質に合わせて、燃えるか・固さをそろえました"
	return true


func _sign_fields(form: VBoxContainer) -> void:
	form.add_child(maker._heading("看板の文字"))
	form.add_child(maker.editor.make_note("看板・表札・のれんなどの文字です。足元の点からのずれ（画素、上がマイナス）に描き、物より手前に出ます。改行は \\n で書けます。"))
	var s: Dictionary = maker.draft.get("sign", {}) if maker.draft.get("sign") is Dictionary else {}
	maker._line("ObjectMakerSignText", "文字", String(s.get("text", "")).replace("\n", "\\n"), func(t: String): set_sign("text", t.replace("\\n", "\n")))
	var row := HBoxContainer.new()
	row.add_child(maker.editor.make_label("色"))
	var color := ColorPickerButton.new()
	color.name = "ObjectMakerSignColor"
	color.custom_minimum_size = Vector2(64, 26)
	color.color = Color.from_string(String(s.get("color", "#ffffff")), Color.WHITE)
	color.color_changed.connect(func(c: Color): set_sign("color", "#" + c.to_html(false)))
	row.add_child(color)
	var outline := CheckBox.new()
	outline.name = "ObjectMakerSignOutline"
	outline.text = "ふち取り"
	outline.button_pressed = bool(s.get("outline", true))
	outline.toggled.connect(func(on: bool): set_sign("outline", null if on else false))
	row.add_child(outline)
	form.add_child(row)
	maker._number("ObjectMakerSignSize", "文字の大きさ（画素）", float(s.get("size", Signs.DEFAULT_SIZE)), 6, 64, func(v: float): set_sign("size", int(v)))
	var off: Array = s.get("offset", [0, -24]) if s.get("offset") is Array else [0, -24]
	maker._number("ObjectMakerSignX", "文字のずれ（横）", float(off[0]), -200, 200, func(v: float): _set_offset(0, v))
	maker._number("ObjectMakerSignY", "文字のずれ（縦）", float(off[1]), -300, 100, func(v: float): _set_offset(1, v))
	maker._check("ObjectMakerSignVertical", "縦書き", bool(s.get("vertical", false)), func(on: bool): set_sign("vertical", true if on else null))
	maker._number("ObjectMakerSignAngle", "傾き（度）", float(s.get("angle", 0)), -90, 90, func(v: float): set_sign("angle", null if is_zero_approx(v) else int(v)))
	if bool(maker.draft.get("directional", false)):
		form.add_child(maker.editor.make_note("向きがある物は、下見の向き（上の帯）ごとに文字のずれを変えられます。向き 0 は上のずれです。"))
		var d := str(maker.sprite_tools.dir)
		var dirs: Dictionary = s.get("dir_offsets", {}) if s.get("dir_offsets") is Dictionary else {}
		var doff: Array = dirs.get(d, off) if dirs.get(d) is Array else off
		maker._number("ObjectMakerSignDirX", "下見の向きのずれ（横）", float(doff[0]), -200, 200, func(v: float): _set_dir_offset(0, v))
		maker._number("ObjectMakerSignDirY", "下見の向きのずれ（縦）", float(doff[1]), -300, 100, func(v: float): _set_dir_offset(1, v))


func set_sign(key: String, value: Variant) -> void:
	var s: Dictionary = (maker.draft.get("sign", {}) as Dictionary).duplicate() if maker.draft.get("sign") is Dictionary else {}
	if value == null or (key == "text" and String(value).strip_edges() == ""): s.erase(key)
	else: s[key] = value
	if not s.has("text"): maker._drop("sign")
	else: maker._put("sign", s)


func _set_dir_offset(axis: int, v: float) -> void:
	var d := str(maker.sprite_tools.dir)
	if d == "0":
		_set_offset(axis, v)
		return
	var s: Dictionary = maker.draft.get("sign", {}) if maker.draft.get("sign") is Dictionary else {}
	var dirs: Dictionary = (s.get("dir_offsets", {}) as Dictionary).duplicate(true) if s.get("dir_offsets") is Dictionary else {}
	var base: Array = s.get("offset", [0, -24]) if s.get("offset") is Array else [0, -24]
	var off: Array = (dirs.get(d, base) as Array).duplicate()
	off[axis] = int(v)
	dirs[d] = off
	set_sign("dir_offsets", dirs)


func _set_offset(axis: int, v: float) -> void:
	var s: Dictionary = maker.draft.get("sign", {}) if maker.draft.get("sign") is Dictionary else {}
	var off: Array = (s.get("offset", [0, -24]) as Array).duplicate() if s.get("offset") is Array else [0, -24]
	off[axis] = int(v)
	set_sign("offset", off)
