# 地形の下書きを実物のタイルで8×8マスに敷き、斜面・段差と真上の色を見比べる。
# 下見専用の地図で戦闘と同じ移動・効果の計算を進め、編集中の地図には書き込まない。
extends VBoxContainer

const BattleMap := preload("../battle_map.gd")
const BattleSim := preload("../battle_sim.gd")
const DataLoader := preload("../data_loader.gd")
const EffectData := preload("../effect_data.gd")
const START := Vector2(1.5, 3.5)
const END := Vector2(6.5, 3.5)
const TILE_UV := [Vector2(0.5, 0), Vector2(1, 0.5), Vector2(0.5, 1), Vector2(0, 0.5)]
const SAMPLE_ID := "sample"
const SAFE_ID := "rest"

var editor
var terrain_id := ""
var definition := {}
var tile_texture: Texture2D
var cliff_texture: Texture2D
var lip_texture: Texture2D
var _variant_textures := {"top":[], "cliff":[]}
var _variants := preload("../terrain_variants.gd").new()
var unit_texture: Texture2D
var ground := Control.new()
var swatch := ColorRect.new()
var move_choice := OptionButton.new()
var play_button := Button.new()
var status := Label.new()
var playing := false
var travel := 0.0
var hp := 0.0
var passable := true
var active_effects := PackedStringArray()
var _sim: BattleSim
var _unit_position := START
var _goal := END
var _remainder := 0.0
var _move_id := "foot"
var _move_types := {}
var _scale := 1.0
var _origin := Vector2.ZERO


# 地図を挟んで両側の設定が見えるよう、下見の大きさは中央欄の寸法に合わせる。
func setup(ed) -> void:
	editor = ed
	name = "TerrainMakerPreview"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	ground.name = "TerrainPreviewGround"
	ground.custom_minimum_size = Vector2(200, 154)
	ground.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ground)
	ground.draw.connect(_draw_ground)
	ground.resized.connect(ground.queue_redraw)
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	add_child(row)
	var caption := Label.new()
	caption.text = "真上の色"
	row.add_child(caption)
	swatch.name = "TerrainPreviewSwatch"
	swatch.custom_minimum_size = Vector2(34, 26)
	row.add_child(swatch)
	move_choice.name = "TerrainPreviewUnit"
	move_choice.tooltip_text = "ユニットの動き方"
	_move_types = EffectData.move_types(DataLoader.load_json("res://data/move_types.json"))
	for id: String in _move_types:
		var data: Dictionary = _move_types[id]
		move_choice.add_item(String(data.get("name", id)))
		move_choice.set_item_metadata(move_choice.item_count - 1, id)
		if id == _move_id: move_choice.select(move_choice.item_count - 1)
	row.add_child(move_choice)
	move_choice.item_selected.connect(func(i: int):
		_move_id = move_choice.get_item_metadata(i)
		_reset_trial())
	play_button.name = "TerrainPreviewPlay"
	play_button.text = "再生"
	play_button.disabled = true
	row.add_child(play_button)
	play_button.pressed.connect(func(): set_playing(not playing))
	status.name = "TerrainPreviewStatus"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	var chip: Dictionary = editor.data.units.soldier.chip
	unit_texture = load(String(chip.image) % 0)
	visibility_changed.connect(func(): if not is_visible_in_tree(): set_playing(false))
	set_process(false)


# 選択中の地形や未保存の下書きが変わったとき、タイル画像と試走用の値を更新する。
func set_terrain(id: String, draft: Dictionary, tile: Image, cliff: Image = null, lip: Image = null,
		icons: Dictionary = {}, images: Dictionary = {}) -> void:
	terrain_id = id
	definition = draft.duplicate(true)
	swatch.color = Color.from_string(String(draft.get("color", "#808080")), Color.GRAY)
	tile_texture = ImageTexture.create_from_image(tile) if tile != null and not tile.is_empty() else null
	cliff_texture = ImageTexture.create_from_image(cliff) if cliff != null else null
	lip_texture = ImageTexture.create_from_image(lip) if lip != null else null
	_resolve_variants(icons, images)
	play_button.disabled = terrain_id.is_empty()
	_reset_trial()


# 編集中の地図と同じ種・選出方法で、8×8の上面と崖面を下書きから組み立てる。
func _resolve_variants(icons: Dictionary, images: Dictionary) -> void:
	_variants.setup({terrain_id:definition})
	var seed_value: int = editor.map.visual_seed if editor.map != null else 0
	var faces := {}
	for face: String in ["top", "cliff"]:
		var resolved: Array = _variant_textures[face]
		resolved.clear()
		if definition.get(face + "_variants", []).is_empty(): continue
		for y in 8:
			for x in 8:
				var id: String = _variants.choose(terrain_id, Vector2i(x,y), face, seed_value, "")
				if face == "top":
					resolved.append(icons.get(id, tile_texture))
				else:
					if not faces.has(id):
						var img: Image = images.get(id)
						faces[id] = ImageTexture.create_from_image(preload("../tileset.gd").face_pattern(img, false)) if img != null else cliff_texture
					resolved.append(faces[id])


# ユニットは常に一体を表示し、再生を押すたびに同じ場所から試せる。
func set_playing(on: bool) -> void:
	playing = on and not terrain_id.is_empty()
	if playing: _start_trial()
	else: _sim = null
	set_process(playing)
	play_button.text = "停止" if playing else "再生"
	_refresh_status()


# 試走中の変更は新しい定義で即時にやり直し、停止中は出発点を表示する。
func _reset_trial() -> void:
	_unit_position = START
	hp = float(editor.data.units.soldier.hp)
	travel = 0.0
	active_effects.clear()
	set_playing(playing)


# 斜面は列ごとに上がり、奥の4行は手前より6段高い台地になる。
func _elevation(x: float, back: bool) -> float:
	return maxf(0, x - 1.0) + (6.0 if back else 0.0)


# 戦闘の勝敗で試走が止まらないよう、下見の外に動かない相手を隔離して置く。
func _start_trial() -> void:
	var raw := BattleMap.blank_dict(32, 8)
	raw.terrain_palette.g = SAMPLE_ID
	var terrains := {SAMPLE_ID: definition, SAFE_ID: {"passable": true, "move_cost": 10}}
	var map := BattleMap.new()
	map.setup(raw, terrains, editor.data.rules, {})
	for y in 8:
		for x in 32:
			var i := map.idx(Vector2i(x, y))
			if x >= 8: map.terrain[i] = SAFE_ID
			else: map.heights[i] = roundi(_elevation(x + 0.5, y < 4))
	var runner: Dictionary = editor.data.units.soldier.duplicate(true)
	runner.move = _move_id
	var marker: Dictionary = runner.duplicate(true)
	marker.speed = 0.0
	marker.atk = 0.0
	var stage := {"squads":[
		{"team":0,"leader":"runner","x":START.x,"y":START.y,"facing":[1,0],"troops":[]},
		{"team":1,"leader":"marker","x":31.5,"y":7.5,"facing":[1,0],"troops":[],"hold":true}]}
	_sim = BattleSim.new()
	_sim.auto_teams = [false, false]
	_sim.setup(map, stage, {"runner":runner,"marker":marker}, editor.data.rules, 1, [], editor.data.effects, _move_types)
	passable = _move_id == "fly" or bool(_sim.move_cell(_sim.move_defs[_move_id], map.idx(Vector2i(START)))[0])
	_unit_position = START
	_goal = END
	hp = _sim.hp[0]
	travel = 0.0
	_remainder = 0.0
	active_effects.clear()
	if passable: _sim.order_move(0, _goal)


# 実時間を戦闘の刻みに変換する。操作試験も同じ経路で進められる。
func advance(seconds: float) -> void:
	if not playing or _sim == null: return
	_remainder += maxf(seconds, 0.0)
	while _remainder + 0.000001 >= _sim.dt and _sim.alive[0]:
		_remainder -= _sim.dt
		_sim.step()
		var pos: Vector2 = _sim.pos[0]
		travel += pos.distance_to(_unit_position)
		_unit_position = pos
		if passable and pos.distance_to(_goal) < 0.5:
			_goal = START if _goal == END else END
			_sim.order_move(0, _goal)
	hp = _sim.hp[0]
	active_effects.clear()
	var effects: PackedInt32Array = _sim.native.get_unit_effects(0)
	for i in range(0, effects.size(), 3):
		active_effects.append(_sim.effect_ids[effects[i]])
	if not _sim.alive[0]: set_playing(false)
	else: _refresh_status()


# 画面が開いて再生中のときだけ戦闘時計を進める。
func _process(delta: float) -> void:
	advance(delta)


# 停止理由、体力、現在実際にかかっている効果を確認できるようにする。
func _refresh_status() -> void:
	var parts := PackedStringArray()
	if not terrain_id.is_empty():
		parts.append("体力 %d / %d" % [ceili(hp), int(editor.data.units.soldier.hp)])
		if playing and not passable: parts.append("通行不可")
		for id: String in active_effects:
			parts.append(String(editor.data.effects[id].get("name", id)))
	status.text = "　".join(parts)
	ground.queue_redraw()


# セルの角とユニットを同じ斜め投影で中央に置く。
func _project(x: float, y: float, elevation: float) -> Vector2:
	return _origin + Vector2((x-y)*16.0, (x+y)*8.0-elevation*2.0) * _scale


# 坂には同じタイルの四隅を高さに合わせて貼り、崖には段差分の側面を描く。
func _draw_ground() -> void:
	if terrain_id.is_empty(): return
	_scale = maxf(0.1, minf((ground.size.x-16)/256.0, (ground.size.y-16)/178.0))
	_origin = ground.size * 0.5 - Vector2(0, 49) * _scale
	for z in 15:
		for y in range(maxi(0, z-7), mini(7, z)+1):
			_draw_cell(z-y, y)
	if unit_texture != null:
		var foot := _project(_unit_position.x, _unit_position.y, _elevation(_unit_position.x, _unit_position.y < 4))
		var chip: Dictionary = editor.data.units.soldier.chip
		var offset := Vector2(float(chip.foot_x), float(chip.foot_y)) * _scale
		ground.draw_texture_rect(unit_texture, Rect2(foot-offset, unit_texture.get_size()*_scale), false)


# タイル画像は全結合のひし形を使い、前面と段差の見える面だけに影を描く。
func _draw_cell(x: int, y: int) -> void:
	var back := y < 4
	var a := _project(x, y, _elevation(x, back))
	var b := _project(x+1, y, _elevation(x+1, back))
	var c := _project(x+1, y+1, _elevation(x+1, back))
	var d := _project(x, y+1, _elevation(x, back))
	var base: Color = swatch.color
	var i := y * 8 + x
	var top: Texture2D = tile_texture if _variant_textures.top.is_empty() else _variant_textures.top[i]
	var cliff: Texture2D = cliff_texture if _variant_textures.cliff.is_empty() else _variant_textures.cliff[i]
	if x == 7:
		var e := _project(x+1, y+1, -3)
		var f := _project(x+1, y, -3)
		_draw_face(b, c, e, f, 0.62, cliff)
	if y == 3 or y == 7:
		var below := _elevation(x+1, false) if y == 3 else -3.0
		var below_left := _elevation(x, false) if y == 3 else -3.0
		var e := _project(x+1, y+1, below)
		var f := _project(x, y+1, below_left)
		_draw_face(d, c, e, f, 0.82, cliff)
	var points := PackedVector2Array([a,b,c,d])
	if top == null: ground.draw_colored_polygon(points, base)
	else: ground.draw_colored_polygon(points, Color.WHITE, PackedVector2Array(TILE_UV), top)


# 同じ崖の絵と縁の帯を、下見の段差にも高さに合わせて貼る。
func _draw_face(a: Vector2, b: Vector2, c: Vector2, d: Vector2, light: float, texture: Texture2D) -> void:
	var points := PackedVector2Array([a,b,c,d])
	var tint := Color(light, light, light)
	var uv := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	ground.draw_colored_polygon(points, tint, uv, texture)
	if lip_texture == null: return
	points[2].y = minf(c.y, b.y + 4 * _scale)
	points[3].y = minf(d.y, a.y + 4 * _scale)
	ground.draw_colored_polygon(points, tint, uv, lip_texture)
