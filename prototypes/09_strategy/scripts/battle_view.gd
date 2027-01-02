# 戦闘の表示（クォータービュー・本当の傾斜）。計算（battle_sim）の状態を読んで描くだけ。
#
# 描く順番の考え方
#  - 地形はすべて背景としていちばん下に描く
#  - 同時に、地形の「深度の絵」（画面の各点に見えている地面の奥行き＝地図の x + y）を1枚作っておく
#  - 計算（battle_sim）の状態は、番号で引く配列（sim.pos[i] など）で読む（試作06：計算は C++）
#  - ユニット・足元の影・飾り・オブジェクト・体力バーは、C++ の SpriteBatcher（native/godot/sprite_batch.*）が
#    毎フレーム、画面に映っている物だけを集めて奥から手前へ並べ、MultiMesh（同じ四角をたくさん一度に描く仕組み）
#    のバッファに詰める。絵は全部1枚のアトラス（大きな画像）にまとめてあるので、1回の描画で全部描ける
#      ・1つ1つの違い（奥行き・陣営・光る・影）は四角の色に詰める（sprite_batch シェーダーが読み戻す）
#      ・画素ごとに深度の絵と比べ、地形の方が手前なら隠す（ユニットは薄い影絵で見せる）
#  - ユニットや飾りは、斜面の高さに沿って上下する
extends Node2D

const SignLayer := preload("res://scripts/object_signs.gd")
const ObjectChildren := preload("res://scripts/object_children.gd")
const ObjectEffects := preload("res://scripts/object_effects.gd")
const CollisionLayer := preload("res://scripts/object_collision_layer.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const SlopeRenderer := preload("res://scripts/slope_renderer.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const BlockArt := preload("res://scripts/block_art.gd")
const ChromaKey := preload("res://scripts/chroma_key.gd")
const RigBattleView := preload("res://scripts/rig_battle_view.gd")
const DecalArt := preload("res://scripts/decal_art.gd")
const StatusVisual := preload("res://scripts/status_visual.gd")
const SkillParticles := preload("res://scripts/battle_skill_particles.gd")
const ClassicLooks := preload("res://scripts/classic_shot_looks.gd")
const ObjectDepth := preload("res://shaders/object_depth.gdshader")
const ObjectUnder := preload("res://scripts/object_under.gd")

const DepthWrite := preload("res://shaders/depth_write.gdshader")
const SpriteBatch := preload("res://shaders/sprite_batch.gdshader")
const WaterfallDepth := preload("res://shaders/waterfall_depth.gdshader")
const ZoneDepth := preload("res://shaders/zone_depth.gdshader")

const TEAM_COLORS := [Color("#3d7be0"), Color("#d8453b")]
const TEAM_DARK := [Color("#1d3f7a"), Color("#7a1f1a")]

var sim = null
var ts: TilesetRes
var renderer: SlopeRenderer
var off := Vector2.ZERO          # 地図(0,0,高さ0)の画面上の位置
var show_grid := false
var anim_time := 0.0

const Glint = preload("res://scripts/glint_effect.gd")
var _glints: Glint
const Festival = preload("res://scripts/festival_fireworks.gd")
var _festival: Festival


# 光は通常絵の明るい面だけに載せ、反射・影の入力画像には加えない。
func _glint_index(ob: Dictionary, style: int) -> void:
	if ob.get("state", "") not in ["", "normal"] or sim.map.hidden_in_editor(ob): return
	var key := ob_key(ob)
	var image: Image = _obj_img.get(key, ob.def.get("_img"))
	if image == null or not _obj_slot.has(key): return
	var p := _object_render_anchor(ob)
	var h := renderer.ground_at(p.x, p.y) + float(ob.base) + float(sim.map.object_lift(ob))
	_glints.register_item(world(p.x, p.y, h) - batcher_foot(key, ob.def), image, style)


const LeafFall = preload("res://scripts/leaf_fall.gd")
var _leaves: LeafFall
var _leaf_bins := {}
var _leaf_extent := Vector2.ZERO
const LEAF_BIN := 256.0


func _leaf_index(ob: Dictionary, kind: int) -> void:
	if ob.get("state", "") not in ["", "normal"] or sim.map.hidden_in_editor(ob): return
	var key := ob_key(ob)
	var image: Image = _obj_img.get(key, ob.def.get("_img"))
	if image == null or not _obj_slot.has(key): return
	var p := _object_render_anchor(ob)
	var h: float = renderer.ground_at(p.x, p.y) + float(ob.base) + float(sim.map.object_lift(ob))
	var at := world(p.x, p.y, h) - batcher_foot(key, ob.def)
	var size := Vector2(image.get_size())
	var cell := Vector2i((at / LEAF_BIN).floor())
	if not _leaf_bins.has(cell): _leaf_bins[cell] = []
	_leaf_bins[cell].append([ob, Rect2(at, size), kind, ob.id])
	_leaf_extent = _leaf_extent.max(size)


func _leaf_update(delta: float) -> void:
	if _leaves == null: return
	_leaves.begin_batch()
	_leaves.advance(delta, _effect_wind)
	if not _leaf_bins.is_empty():
		var area := cull_rect
		if area.size.x > 100000.0 or area.size.y > 100000.0:
			area = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
		# 強風時は画面外の樹冠からも花びらが届く。
		area = area.grow_individual(128.0, 12.0, 128.0, 12.0)
		var lo := Vector2i(((area.position - _leaf_extent) / LEAF_BIN).floor())
		var hi := Vector2i((area.end / LEAF_BIN).floor())
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var bucket = _leaf_bins.get(Vector2i(x,y))
				if bucket == null: continue
				for entry: Array in bucket:
					var rect: Rect2 = entry[1]
					if not rect.intersects(area): continue
					var ob: Dictionary = entry[0]
					if ob.get("state","") not in ["", "normal"] or ob.id != entry[3]: continue
					if sim.map.hidden_in_editor(ob): continue
					_leaves.register_tree(rect.position, rect.size, entry[2])
	_leaves.end_batch()


var step := 8
var batcher                                     # SpriteBatcher（C++）
var _sprite_mm: MultiMesh
var _reflections
var _reflection_uv := PackedVector4Array()
var _reflection_feet := PackedVector2Array()
var _sprites: MultiMeshInstance2D
var _bar_mm: MultiMesh
var _atlas: ImageTexture
var _rig_view := RigBattleView.new()
var _sel_layer: SelectionLayer
var cull_rect := Rect2(-1e9, -1e9, 2e9, 2e9)   # 画面に映っている範囲（main が毎フレーム入れる）
var selected := {}                              # 選んでいる部隊の id → true（main が入れる）
var sprite_ms := 0.0                            # 測定用：描く物を集めて詰めるのにかかった時間
var _grid_layer: GridLayer
var collision_layer   # 当たりの見える化（object_collision_layer.gd。B キー）
var sign_layer        # 看板の文字（object_signs.gd）
var show_collision := false
var _hp_layer: HpLayer
var darkness := 0.0                         # 画面の暗さ（マップギミックの screen。物の明かりの強さに使う）
var object_lights                           # 物の明かり（object_lights.gd）。明かりのある物がある地図だけ作る
var _status_layer: StatusLayer
var _status_visuals_mask := 0
var _stone_textured := false   # 石化を石の絵に差し替えて描いているか（そうなら灰色の重ね描きは出さない）
var _status_visuals_for := -1   # _status_visuals を作った時の効果の数（変わったら作り直す）
var _status_visuals := {}   # 効果のビットの番号 → 見た目の種類名（"visual" を持つ効果だけ）。setup で作る
var _homing_layer: HomingLayer
var _piercing_layer: StraightBoltLayer
var _classic_layer: ClassicShotLayer
var _beam_layer: InstantBeamLayer
var _beam_particles: SkillParticles
var _projectile_particles: SkillParticles
var _projectile_particle_launches := false
var _ricochet_layer: StraightBoltLayer
var _chain_layer: ChainBoltLayer
var _volley_layer: VolleyLayer
var _muzzle_layer: MuzzleLayer
var _heal_layer: HealLayer
var _line_layer: LineLayer   # 台詞（#1805）
var _area_burst_layer: AreaBurstLayer
var _area_burst_particles: SkillParticles
var _area_particle_pulses := false
var _ground_field_layer: GroundFieldLayer
var _ground_skill_particles: SkillParticles
var _summon_skill_particles: SkillParticles
var _fixed_strike_particles: SkillParticles
var _summon_render_map := -1
var _zone_layer: ZoneLayer
const TerrainAmbient := preload("terrain_ambient.gd")
var ambient_cells := TerrainAmbient.Cells.new()
const ClimateTypes := preload("res://scripts/weather_catalog.gd")
var _weather_art
var _weather_floor := 0
var _ambient: Node2D
var show_zones := false     # 影響範囲と効果の印は、プレイ中は見せない（[Z] で確認用に出す）
var effect_defs := {}        # 効果の定義（effects.json）。main が setup の前に入れる
var _depth_vp: SubViewport
var _bg_vp: SubViewport
var depth_tex: Texture2D
const FULL_SURFACE_LIMIT := 4096
const SURFACE_ALIGN := 256
const SURFACE_PAD := 192.0
var windowed_terrain := false
var restrict_object_atlas := false
var _terrain_windowed := false
var _terrain_window := Rect2()
var _bg_display: Sprite2D
var _bg_draw_revision := 0
var _depth_draw_revision := 0
var _bg_full: Node2D                 # 最初に地形を全部描く係（描き終わったら隠す）
var _depth_full: Node2D
var _bg_patch: PatchClip             # 地形が変わった所だけ描き直す係
var _depth_patch: PatchClip
var _break_depth := Rect2()
var _patch_rect := Rect2()           # このフレームに描き直す四角（背景の絵の座標）
var _pending_cells := {}             # まだ描き直していない、変わったマス
var _falls_root: Node2D
var _fall_nodes: Array = []
var _kind_of: Array[int] = []
var _deco_slot := {}
var _obj_slot := {}
var _scenery_version := 0
var _scenery_meshes := {}
var _scenery_state_dirty := false
var patch_ms := 0.0                  # 測定用：地形の描き直しの準備にかかった時間（最後の1回）
var patch_count := 0
var last_info := ""
var patch_draw_ms := 0.0             # 測定用：描き直す四角のマスを描く命令を作る時間（色か深度の片方、最後の1回）
var minimap = null                   # main が入れる（地形が変わったら一部を塗り直す）
var headroom := 24                   # 地形が途中で高くなっても背景の絵からはみ出さないよう、上に空けておく高さ


class BgNode extends Node2D:
	var view
	func _draw() -> void:
		view.draw_surface(self, false)


# 深度の絵を描く（画面には出ない SubViewport の中で、背景と同じ位置に描く）
class DepthNode extends Node2D:
	var view
	func _draw() -> void:
		view.draw_surface(self, true)


# 固い物の形を深度の絵に書く係（rect が空なら全部、そうでなければ四角に重なる物だけ）
class ObjDepthDrawer extends Node2D:
	var view
	var rect := Rect2()
	func _draw() -> void:
		view.draw_object_depth(self, rect)


# 地形の一部を描き直す係。四角の中だけを、いったん透明に消してから、そこに重なるマスを奥から順に描き直す。
# 背景の絵（SubViewport）は「前の中身を消さない」設定にしてあるので、四角の外はそのまま残る
const PATCH_CLEAR := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
void fragment() { COLOR = vec4(0.0); }
"""


class PatchClip extends Control:
	var drawer: PatchDrawer
	var obj: ObjDepthDrawer
	func make(p_view, depth: bool) -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var clear := ColorRect.new()
		clear.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sh := Shader.new()
		sh.code = PATCH_CLEAR
		var m := ShaderMaterial.new()
		m.shader = sh
		clear.material = m
		clear.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(clear)
		drawer = PatchDrawer.new()
		drawer.view = p_view
		drawer.depth = depth
		drawer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		if depth:
			var dm := ShaderMaterial.new()
			dm.shader = DepthWrite
			drawer.material = dm
		add_child(drawer)
		if depth:
			obj = ObjDepthDrawer.new()
			obj.view = p_view
			var om := ShaderMaterial.new()
			om.shader = ObjectDepth
			obj.material = om
			add_child(obj)
	func show_rect(r: Rect2, surface_origin: Vector2) -> void:
		position = r.position - surface_origin
		size = r.size
		drawer.position = -r.position
		drawer.rect = r
		drawer.queue_redraw()
		if obj != null:
			obj.position = -r.position
			obj.rect = r
			obj.queue_redraw()
		visible = true


class PatchDrawer extends Node2D:
	var view
	var depth := false
	var rect := Rect2()
	func _draw() -> void:
		var t0 := Time.get_ticks_usec()
		view.draw_patch(self, rect, depth)
		view.patch_draw_ms = (Time.get_ticks_usec() - t0) / 1000.0


class WaterfallNode extends Node2D:
	var view
	var info := {}
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var q: PackedVector2Array = info["pts"]
		var pts := PackedVector2Array()
		for p in q:
			pts.append(p - position)
		var sh: float = info["shade"]
		var cols: Array = info["colors"]
		var top: Color = (cols[0] as Color).darkened(1.0 - sh)
		var bot: Color = (cols[1] as Color).darkened(1.0 - sh)
		draw_polygon(pts, PackedColorArray([top, top, bot, bot]))
		var t: float = view.anim_time
		for i in 6:
			var u := (float(i) + 0.5) / 6.0
			var a := pts[0].lerp(pts[1], u)
			var b := pts[3].lerp(pts[2], u)
			var k := fmod(t * 1.6 + i * 0.37, 1.0)
			draw_line(a.lerp(b, k), a.lerp(b, minf(1.0, k + 0.35)), Color(0.92, 0.98, 1.0, 0.8), 1.0)
		var foot := (pts[2] + pts[3]) * 0.5
		for i in 3:
			var aa: float = t * 6.0 + i * 2.1
			draw_circle(foot + Vector2(sin(aa) * 4.0, cos(aa * 1.3) * 1.0), 2.0 - i * 0.4, Color(0.9, 0.98, 1.0, 0.8))


# 影響範囲（効果のかかる場所）を地面に沿って塗る。手前の地形に隠れる所は塗らない（zone_depth シェーダー）
class ZoneLayer extends Node2D:
	var view
	func _draw() -> void:
		var r = view.renderer
		var m = view.sim.map
		var verts := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
		for z in m.zones:
			var col: Color = view.effect_color(String(z["effect"]))
			var cells: Array = z["cells"]
			var inside := {}
			for c in cells:
				inside[c] = true
			for c in cells:
				var hs: PackedFloat32Array = r.corners_of(c)
				var pts := PackedVector2Array()
				var uvs := PackedVector2Array()
				for k in 4:
					var v: Vector2i = c + verts[k]
					pts.append(view.world(v.x, v.y, hs[k]))
					uvs.append(Vector2(v.x + v.y + r.DEPTH_BIAS, 0))
				var fill := Color(col, 0.22)
				draw_polygon(pts, PackedColorArray([fill, fill, fill, fill]), uvs)
				var sides := [[0, 1, Vector2i(0, -1)], [1, 2, Vector2i(1, 0)], [2, 3, Vector2i(0, 1)], [3, 0, Vector2i(-1, 0)]]
				for sd in sides:
					if inside.has(c + sd[2]):
						continue
					var a: Vector2 = pts[sd[0]]
					var b: Vector2 = pts[sd[1]]
					var edge := Color(col, 0.9)
					draw_polygon(PackedVector2Array([a, b, b + Vector2(0, -1.5), a + Vector2(0, -1.5)]),
						PackedColorArray([edge, edge, edge, edge]), PackedVector2Array([uvs[sd[0]], uvs[sd[1]], uvs[sd[1]], uvs[sd[0]]]))


# 選んだ部隊の印（足元の輪・隊長の旗・行き先への線）。地面の上、ユニットの下に描く
class SelectionLayer extends Node2D:
	var view
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		view.draw_selection(self)


# 状態異常の見た目（麻痺・石化など。scripts/status_visual.gd）。効果の定義に "visual" があるものだけ、いつでも出す
class StatusLayer extends Node2D:
	var view
	func _draw() -> void:
		view.draw_status_visuals(self)


# 確認用（[Z] のとき）：ユニットにかかっている効果を色の点で出す。体力バーは C++ の SpriteBatcher が描く
class HpLayer extends Node2D:
	var view
	func _draw() -> void:
		if not view.show_zones:
			return
		var cull: Rect2 = view.cull_rect
		var sim = view.sim
		for i in sim.n:
			if sim.alive[i] == 0 or sim.eff[i] == 0:
				continue
			if cull.has_point(view.foot_of(i)):
				view.draw_effects(self, i)


# 戦闘の計算から現在位置だけを受け取り、地図の位置に発光する弾を描く。
class HomingLayer extends Node2D:
	var view
	var positions := PackedVector2Array()
	var children := PackedByteArray()
	var show_children := false

	func refresh() -> void:
		var next: PackedVector2Array = view.sim.native.get_homing_shots()
		if not next.is_empty() or not positions.is_empty():
			positions = next
			if show_children:
				children = view.sim.native.get_homing_shot_children()
			queue_redraw()

	func _draw() -> void:
		for index in positions.size():
			var p := positions[index]
			var height: float = view.renderer.ground_at(p.x, p.y)
			var point: Vector2 = view.world(p.x, p.y, height) - Vector2(0, 9)
			if view.cull_rect.has_point(point):
				var child: bool = index < children.size() and children[index] != 0
				draw_circle(point, 4.5 if child else 6.0, Color("#f7bc6b66") if child else Color(0.24, 0.87, 1.0, 0.35), true, -1, true)
				draw_circle(point, 2.5 if child else 3.0, Color("#ffd482") if child else Color("#b9fff2"), true, -1, true)


# 方向を持つ弾の位置を読み、地図上で進行方向が分かる短い弾を描く。
class StraightBoltLayer extends Node2D:
	var view
	var method: StringName
	var colors: PackedColorArray
	var stride := 4        # 1発の数の個数（先頭4つが位置と向き。原作式の技は8）
	var bolts := PackedFloat32Array()

	func refresh() -> void:
		var next: PackedFloat32Array = view.sim.native.call(method)
		if not next.is_empty() or not bolts.is_empty():
			bolts = next
			queue_redraw()

	func _draw() -> void:
		var o := 1 if stride == 8 else 0   # 原作式の技は先頭に部品の番号があるので1つずらす
		for i in range(0, bolts.size(), stride):
			var x := bolts[i + o]
			var y := bolts[i + o + 1]
			var height: float = view.renderer.ground_at(x, y)
			var tip: Vector2 = view.world(x, y, height) - Vector2(0, 9)
			if not view.cull_rect.grow(18).has_point(tip):
				continue
			var foot: Vector2 = view.world(x - bolts[i + o + 2] * 0.55, y - bolts[i + o + 3] * 0.55, height)
			var tail := foot - Vector2(0, 9)
			draw_line(tail, tip, colors[0], 7.0, true)
			draw_line(tail, tip, colors[1], 2.5, true)
			draw_circle(tip, 2.5, colors[2], true, -1, true)


# 原作式の技の弾（#1689、CLASSIC-SKILL.md §3 段階4「見た目」）。部品の絵（image）を、コマ送り（anime）・色（color）・
# 回転（rotate・d360）・根元と先の透明度（alpha_butt・alpha_tip）付きで描く。絵の無い弾・読めない絵は今までの光の線。
# 高さ（投げる・落ちる弾の浮き）・不透明度・向きは C++ の値（get_classic_shot_looks・get_classic_shots）をそのまま使う。
# bright は加算（光を足す描き方）、ground はユニットの下に描く。消えた所の光（flash・flash_image）と画面の揺れ（shake）も出す。
# 描く順の違うものは別々の子（ClassicShotPass）が描く：ふつう・加算・地面・地面の加算・原作の画像加算。
class ClassicShotLayer extends Node2D:
	const BASE_LIFT := 9.0      # 地面から少し上（今までの光の線と同じ高さ）に描く。ground の弾は地面に置く
	const SHADOW_FROM := 4.0    # これより高く浮いた弾には地面に影を描く（px）
	const LINE_COLORS := [Color(0.93, 0.83, 0.42, 0.45), Color("#fff0b0"), Color("#fffbe6")]
	var view
	var shots := PackedFloat32Array()   # get_classic_shots（8つ組）
	var _drop_landings := ClassicLooks.DropLandingTracker.new()
	var looks := PackedFloat32Array()   # get_classic_shot_looks（4つ組）
	var rays := PackedFloat32Array()    # get_classic_shot_rays（8つ組）
	var tracker := ClassicLooks.Tracker.new()
	var hitbox_axes: Dictionary = {}
	var _decorative_frames: Dictionary = {}
	var _decorative_parts := PackedInt32Array()
	var _ru_laser_parts := {}
	var _decorative_queried := false
	var support_icons: Array = []
	var flashes: Array[Dictionary] = []   # {"pos": マス, "size": px, "style", "born": 秒}
	var shake := ClassicLooks.Shake.new() # 画面の揺れ（原作のコマで進める）
	var _shake_frame := -1                # 揺れを進めた所（原作のコマ）
	var shake_offset := Vector2.ZERO      # 今の揺れ（カメラに足した分）
	var now := 0.0                        # 戦闘の時刻（秒）
	var passes: Array[Node2D] = []        # 0 ふつう 1 加算 2 地面 3 地面の加算 4 原作の画像加算
	var _visual_mask := PackedByteArray()
	var _density := preload("res://scripts/dense_battle_fx.gd").new()
	var _styles := {}
	# 空の見た目は同じ更新中だけ共有。後から入る定義を次の更新で再確認する。
	var _pending_styles := {}
	var _look_names := {}
	var _look_index_size := -1
	var _look_source := {}
	var _anime_activity := PackedInt32Array()
	var _last_tick := -1
	var _cam_written := Vector2.ZERO      # 前にカメラに書いた offset
	var _cam_shake := Vector2.ZERO        # そのうちの揺れの分

	func _ready() -> void:
		_group_shots()   # 生成時点で弾を持つ下見にも対応
		for k in 5:
			var pass_node := ClassicShotPass.new()
			pass_node.layer = self
			pass_node.ground = k == 2 or k == 3
			pass_node.texture_add = k == 4
			if pass_node.texture_add:
				pass_node.material = ClassicLooks.Blend.material()
			pass_node.bright = k % 2 == 1
			if pass_node.bright:
				pass_node.material = ClassicLooks.additive_material()
			if pass_node.ground:
				pass_node.z_as_relative = false
				pass_node.z_index = -1   # 背景（-1）の後に足すので、背景の上・ユニット（0）の下
			if (k == 0 or k == 4) and ClassDB.class_has_method("TerrainNative", "begin_gpu_images"):
				pass_node.gpu_images = true
				pass_node.material = preload("res://scripts/shot_gpu.gd").material(k == 4)
			passes.append(pass_node)
			add_child(pass_node)

	# 部品の番号 → 見た目（style）。部品の欄は、戦闘が登録した「技ID#部品名」→ 番号の表から引く。
	# 表に無い番号（同じ技を2人目が持ったとき・Lua の shot{...} で作った部品）は絵の無い弾（光の線）。
	func style_of(part: int) -> Dictionary:
		if _styles.has(part):
			return _styles[part]
		if _pending_styles.has(part): return _pending_styles[part]
		var fields := _part_fields(part)
		var look := ClassicLooks.style(fields)
		if fields.get("stone_cloud_owner") is String:
			look["stone_cloud_owner"] = fields.stone_cloud_owner
		if not fields.is_empty():
			_density.register(part,fields,look)
			_styles[part] = look   # 欄が分かったものだけ覚える（途中保存の後など、あとで分かる番号を光の線のまま固めない）
		else:
			_pending_styles[part] = look
		return look

	func _part_fields(part: int) -> Dictionary:
		var direct: Variant = view.sim.get("classic_part_looks")   # 番号 → 欄の表があれば使う（無ければ下の引き方）
		if direct is Array and part >= 0 and part < (direct as Array).size() and direct[part] is Dictionary:
			return direct[part]
		if part > 65535:
			var extra: Variant = view.sim.get("classic_extra_looks")
			if extra is Dictionary and extra.has(part): return extra[part]
		var index: Variant = view.sim.get("_classic_ref_index")
		var skills: Variant = view.sim.get("_classic_skills")
		if not index is Dictionary or not skills is Dictionary:
			return {}
		if _look_index_size != index.size() or not is_same(_look_source,index):
			_look_index_size = index.size()
			_look_source = index
			_look_names.clear()
			for key: String in index:
				var number := int(index[key])
				if not _look_names.has(number): _look_names[number] = []
				_look_names[number].append(key)
		for name: String in _look_names.get(part,[]):
			var at := name.find("#")   # 「技ID#部品名」
			var skill: Variant = skills.get(name.left(at)) if at > 0 else null
			var piece := name.substr(at + 1)
			if skill is Dictionary and skill.get("parts") is Dictionary and skill.parts.get(piece) is Dictionary:
				return skill.parts[piece]
		return {}

	# Apply only chip-center offset to the current shot, never reproject the owner's XY.
	func _stone_cloud_offset(owner: int, expected_owner: String) -> Vector2:
		var sim = view.sim
		if sim == null or owner < 0 or owner >= sim.utype.size():
			return Vector2.ZERO
		var ti: int = sim.utype[owner]
		if ti < 0 or ti >= sim.types.size() or ti >= sim.type_ids.size() or sim.type_ids[ti] != expected_owner:
			return Vector2.ZERO
		var chip: Dictionary = sim.types[ti].get("chip", {})
		if (String(chip.get("image", "")).get_file() != "htn_%d.png" or chip.get("w") != 32
				or chip.get("h") != 32 or chip.get("foot_x") != 16 or chip.get("foot_y") != 30):
			return Vector2.ZERO
		var draw_h: Variant = chip.get("draw_h", 0)
		var draw_w: Variant = chip.get("draw_w", 0)
		if draw_h != 0 or draw_w != 0:
			return Vector2.ZERO
		return Vector2(float(chip.w) * 0.5 - float(chip.foot_x), float(chip.h) * 0.5 - float(chip.foot_y) + BASE_LIFT)

	func refresh() -> void:
		var sim = view.sim
		var tick: int = sim.tick
		var map_generation: Variant = sim.get("map_switches")
		var changed_source: bool = not is_same(_collapse_sim, sim) or map_generation != _collapse_map_generation
		if tick < _last_tick or changed_source:
			_styles.clear()
			_density.clear()
			_look_index_size = -1
			_collapse_history.clear()
			_collapsed_rows.clear()
		_collapse_sim = sim
		_collapse_map_generation = map_generation
		var had_flashes := not flashes.is_empty()
		var replaced_at_same_tick := tick == _last_tick and changed_source
		if tick == _last_tick and not replaced_at_same_tick:
			_apply_shake(false)   # 刻みが進まない間（一時停止など）は揺れを動かさない
			return
		var rate := float(sim.rate())
		_pending_styles.clear()
		var snapshot: Array = sim.native.get_classic_visual_frame() if sim.native.has_method(&"get_classic_visual_frame") else []
		_visual_mask = snapshot[5] if not snapshot.is_empty() else PackedByteArray()
		var next: PackedFloat32Array = snapshot[0] if not snapshot.is_empty() else sim.native.get_classic_shots()
		hitbox_axes = sim.native.get_classic_hitbox_axes() if not next.is_empty() and sim.native.has_method("get_classic_hitbox_axes") else {}
		var quiet := _last_tick < 0 or tick < _last_tick or replaced_at_same_tick   # 始め・巻き戻しでは光と揺れを出さない
		var fresh_after_switch := _last_tick < 0 and map_generation is int and int(map_generation) > 0   # #2724（下の命中の光）
		if tick < _last_tick or replaced_at_same_tick:
			tracker.reset()
			flashes.clear()
			support_icons.clear()
			shake = ClassicLooks.Shake.new()
			_shake_frame = -1
		var elapsed := 0.0 if quiet else float(tick - _last_tick) / rate
		var ids: PackedInt32Array = snapshot[3] if not snapshot.is_empty() else sim.native.get_classic_shot_ids() if sim.native.has_method(&"get_classic_shot_ids") else PackedInt32Array()
		var change := tracker.update(next, elapsed, ids)
		looks = snapshot[1] if not snapshot.is_empty() else sim.native.get_classic_shot_looks() if sim.native.has_method(&"get_classic_shot_looks") else PackedFloat32Array()
		var anime_parts: Variant = sim.get("classic_native_anime_parts")
		_anime_activity = PackedInt32Array()
		if anime_parts is Dictionary and not anime_parts.is_empty() and sim.native.has_method(&"get_classic_shot_activity"):
			var activity: PackedInt32Array = snapshot[4] if not snapshot.is_empty() else sim.native.get_classic_shot_activity()
			if activity.size() * ClassicLooks.SHOT_STRIDE == next.size():
				_anime_activity = activity
		var landing_parts: Variant = sim.get("classic_drop_landing_parts")
		var landings: Array[int] = []
		if landing_parts is Dictionary and not landing_parts.is_empty():
			landings = _drop_landings.update(next, looks, ids, func(part: int) -> bool: return landing_parts.has(part), quiet or changed_source)
		else:
			_drop_landings.reset()
		_last_tick = tick
		now = float(tick) / rate
		if not quiet:
			var shaking: Array[int] = []
			for row: int in change.spawned:
				if not landing_parts is Dictionary or not landing_parts.has(int(next[row * ClassicLooks.SHOT_STRIDE])):
					shaking.append(row)
			shaking.append_array(landings)
			for row in shaking:
				var look := style_of(int(next[row * ClassicLooks.SHOT_STRIDE]))
				var frames := int(look.shake)
				if frames > 0 and _shake_visible(next, row):
					shake.start(frames, randf(), ClassicLooks.shake_power_of(look))
		# 地図の切替で作り直したばかりの表示（#2724）：前の地図の命中の光は出さないが、切替の後に新しい地図で
		#   当たった命中（地図の世代が今と同じ）は1回だけ出す。巻き戻しでは今までどおり何も出さない。
		if not quiet or fresh_after_switch:
			# 当たった相手の所の光（#1983、原作 0x551177 → 0x576F10）。当たらずに消えた弾は光らない。
			for hit: Array in sim.classic_hit_flashes:
				if quiet and (hit.size() < 3 or hit[2] != map_generation):
					continue
				var unit := int(hit[0])
				var part := int(hit[1])
				var look := style_of(part)
				if look.flash and unit >= 0 and unit < sim.pos.size():
					var side: float = look.get("flash_size", 32.0)
					var record := {"pos": sim.pos[unit], "size": Vector2(side, side), "style": look, "born": now}
					# #2229: original imported Devour's actual nine-frame hit art only.
					if _devour_attached_flash(sim, part, look):
						record["attached_unit"] = unit
					_append_hit_flash(record)
		sim.classic_hit_flashes.clear()
		flashes = flashes.filter(func(f: Dictionary) -> bool:
			return now - float(f.born) < _flash_life(f) and _flash_target_valid(f, sim))
		var frame := int(now * ClassicLooks.original_fps)
		if _shake_frame >= 0 and frame > _shake_frame:
			shake.advance(frame - _shake_frame)
		_shake_frame = frame
		var had := not shots.is_empty() or not support_icons.is_empty()
		# 原作0x4E13F0。着弾時の位置を記録し、以後は兵が動いても追いかけない。
		if not sim.support_icons.is_empty():
			support_icons.append_array(sim.support_icons)
			sim.support_icons.clear()
		if not support_icons.is_empty():
			support_icons = support_icons.filter(func(icon: Dictionary) -> bool:
				return (tick - int(icon.tick)) * ClassicLooks.original_fps / rate < 65.0)
		shots = next
		rays = snapshot[2] if not snapshot.is_empty() else sim.native.get_classic_shot_rays() if sim.native.has_method(&"get_classic_shot_rays") else PackedFloat32Array()
		_group_shots(ids)
		_density.compact(_rows,shots,looks,view,_anime_activity)
		_decorative_queried = false
		if not _decorative_frames.is_empty():
			_decorative_frames.clear()
		if had or not support_icons.is_empty() or not shots.is_empty() or had_flashes or not flashes.is_empty() or quiet:
			for pass_node in passes:
				pass_node.queue_redraw()
		_apply_shake(true)

	# 画面の揺れ：カメラの offset に足す。ほかの揺れ（天気の雷など）が今の刻みに書いた値は残し、その上に足す。
	func _apply_shake(moved: bool) -> void:
		if moved or shake.remaining <= 0:
			shake_offset = shake.offset(ClassicLooks.shake_scale)
		var cam: Camera2D = get_viewport().get_camera_2d() if is_inside_tree() else null
		if cam == null or (shake_offset == Vector2.ZERO and _cam_shake == Vector2.ZERO):
			return
		var base := cam.offset
		if base.is_equal_approx(_cam_written):
			base -= _cam_shake
		cam.offset = base + shake_offset
		_cam_written = cam.offset
		_cam_shake = shake_offset

	# image = @@ の弾の絵：撃った人の兵種の絵（チップ。陣営の色の絵）。読めなければ null。
	var _caster_textures := {}
	func _caster_texture(unit: int) -> Texture2D:
		var sim = view.sim
		if unit < 0 or unit >= sim.utype.size():
			return null
		var chip: Dictionary = sim.types[sim.utype[unit]].get("chip", {})
		if not chip.has("image"):
			return null
		var path := String(chip.image).replace("%d", str(clampi(int(sim.team[unit]), 0, 1)))
		if not _caster_textures.has(path):
			var image: Image = TilesetRes.load_png(path)
			_caster_textures[path] = ImageTexture.create_from_image(image) if image != null and not image.is_empty() else null
		return _caster_textures[path]

	# 弾の出た所が、画面を内側へ SHAKE_SCREEN_MARGIN 縮めた枠の中か（原作は外の弾では揺らさない）。
	func _shake_visible(rows: PackedFloat32Array, row: int) -> bool:
		var k := row * ClassicLooks.SHOT_STRIDE
		var at: Vector2 = view.world(rows[k + 1], rows[k + 2], view.renderer.ground_at(rows[k + 1], rows[k + 2]))
		var inner: Rect2 = view.cull_rect.grow(-ClassicLooks.SHAKE_SCREEN_MARGIN)
		# 画面がとても小さい（縮めると無くなる）ときは、画面の中なら揺らす。
		if inner.size.x <= 0.0 or inner.size.y <= 0.0:
			return view.cull_rect.has_point(at)
		return inner.has_point(at)

	func _exit_tree() -> void:
		var cam: Camera2D = get_viewport().get_camera_2d() if get_viewport() != null else null
		if cam != null and _cam_shake != Vector2.ZERO and cam.offset.is_equal_approx(_cam_written):
			cam.offset -= _cam_shake
		_cam_shake = Vector2.ZERO

	# 弾 i の地面の上の点（画面）と、地面の高さ。
	func _foot(i: int) -> Array:
		var k := i * ClassicLooks.SHOT_STRIDE
		var height: float = view.renderer.ground_at(shots[k + 1], shots[k + 2])
		return [view.world(shots[k + 1], shots[k + 2], height), height]

	# マスの向きを画面の向きにする。
	func _screen_heading(x: float, y: float, height: float, heading: Vector2) -> Vector2:
		if heading.length_squared() < 1e-10:
			return Vector2.ZERO
		var d := heading.normalized() * 0.25
		return (view.world(x + d.x, y + d.y, height) - view.world(x, y, height)).normalized()

	# 鞭や固定長の光線の長さは戦場の距離。中心だけを投影して元の長さのまま描くと、
	# 伸びた分だけ根元が撃ち手の背後に出る。毎コマ現在の支点と先端を同じ縮尺で結ぶ。
	func _stretch_vector(heading: Vector2, length_px: float) -> Vector2:
		var d := heading.normalized() * (length_px / ClassicLooks.PX_PER_TILE)
		return view.world(d.x, d.y, 0.0) - view.world(0.0, 0.0, 0.0)

	# 通常・加算・地面・地面加算・画像加算。連射時にも全弾の分類は更新ごとに一度だけ。
	# 順序を保ち、影だけは本体とは別に地面に登録。完全透明でも射線・判定・命中光は残す。
	var _rows := [[], [], [], [], []]
	# Only initially zero, reversible axes are stateful. Keep no disappeared shot IDs.
	var _collapse_sim: Variant
	var _collapse_map_generation: Variant
	var _collapse_history := {} # native ID -> Vector3i(part, owner, positive-axis bits)
	var _collapsed_rows := {}

	func _group_shots(ids := PackedInt32Array()) -> void:
		_decorative_parts.clear()
		var marked: Variant = view.sim.get("classic_ru_laser_render_parts") if view != null and view.sim != null else null
		_ru_laser_parts = marked if marked is Dictionary else {}
		for rows: Array in _rows:
			rows.clear()
		var previous := _collapse_history
		_collapse_history = {}
		_collapsed_rows.clear()
		var count := shots.size() / ClassicLooks.SHOT_STRIDE
		var track := ids.size() == count
		for i in count:
			var k := i * ClassicLooks.SHOT_STRIDE
			var part := int(shots[k])
			var look := style_of(part)
			if track and (look.collapse_width == 2 or look.collapse_height == 2):
				var owner := int(shots[k + 7])
				var id := ids[i]
				var stamp: Vector3i = previous.get(id, Vector3i(part, owner, 0))
				var bits := stamp.z if stamp.x == part and stamp.y == owner else 0
				if look.collapse_width == 2 and shots[k + 5] > 0.0:
					bits |= 1
				if look.collapse_height == 2 and shots[k + 6] > 0.0:
					bits |= 2
				if bits != 0:
					_collapse_history[id] = Vector3i(part, owner, bits)
				if ((bits & 1) != 0 and shots[k + 5] <= 0.0) or ((bits & 2) != 0 and shots[k + 6] <= 0.0):
					_collapsed_rows[i] = true
			if looks.size() >= (i + 1) * 4 and looks[i * 4 + 1] <= 0.0:
				continue
			if (look.decorative_dimensions or look.omochi_draw_size or _ru_laser_parts.has(part)) and not _decorative_parts.has(part):
				_decorative_parts.append(part)
			var layer := 2 if look.ground_layer else 0
			if look.texture_add:
				layer = 4 if ClassicLooks.texture(look.image) != null else 1
			elif look.bright:
				layer += 1
			_rows[layer].append(i)
			if layer != 2 and not look.ground and ClassicLooks.shadow and looks.size() >= (i + 1) * 4 and looks[i * 4] > SHADOW_FROM:
				_rows[2].append(i)

	func _query_decorative_frames() -> void:
		# No Native pass for scenes without an actually drawn marked sprite.
		if not _decorative_queried:
			_decorative_queried = true
			if not _decorative_parts.is_empty():
				var native: Object = view.sim.native
				if native.has_method(&"get_classic_visual_frames"):
					_decorative_frames = native.get_classic_visual_frames(_decorative_parts)
	func _decorative_size(row: int, size: Vector2) -> Vector2:
		_query_decorative_frames()
		return ClassicLooks.decorative_dimensions(size, int(_decorative_frames[row])) if _decorative_frames.has(row) else size

	func _omochi_render_size(row: int, size: Vector2) -> Vector2:
		_query_decorative_frames()
		var active: Variant = _decorative_frames.get(row)
		return ClassicLooks.omochi_dimensions(size, active) if active is int and active >= 0 else size


	# RUの光線の表示幅だけを、原作と同じ活動フレーム番号から求める。
	func _ru_laser_render_size(row: int, size: Vector2) -> Vector2:
		_query_decorative_frames()
		var active: Variant = _decorative_frames.get(row)
		if not active is int or active < 0:
			return size
		return Vector2(clampi(floori(float(active) / 3.0), 0, 6), size.y)

	func draw_pass(canvas: CanvasItem, ground: bool, bright: bool, texture_add := false) -> void:
		var layer := 4 if texture_add else (2 if ground else 0) + int(bright)
		var gradients := preload("res://scripts/classic_visual.gd").new()
		# 影の層には円などの命令が混在するため、通常画像の並べ替えをしない。
		var renderer = view.renderer.get("native") if layer != 2 else null
		if renderer != null and renderer.has_method(&"draw_image_run"):
			gradients.image_server = renderer
		var rows = _rows[layer]
		var first_shadow := 0
		if layer == 2 and ClassicLooks.shadow and rows.size() >= 16:
			var server = view.renderer.get("native")
			if server != null and server.has_method(&"draw_shadow_run"):
				first_shadow = server.draw_shadow_run(canvas.get_canvas_item(), PackedInt32Array(rows), shots, looks, _styles, view.off,
					Vector3(view.renderer._hw, view.renderer._hh, view.renderer._px), view.cull_rect, SHADOW_FROM)
		for index in range(first_shadow, rows.size()):
			var i: int = rows[index]
			var k := i * ClassicLooks.SHOT_STRIDE
			var look := style_of(int(shots[k]))
			var foot_height := _foot(i)
			var foot: Vector2 = foot_height[0]
			var z := looks[i * 4] if looks.size() >= (i + 1) * 4 else 0.0
			var alpha := clampf(looks[i * 4 + 1] / 255.0, 0.0, 1.0) if looks.size() >= (i + 1) * 4 else 1.0
			var movetype := int(looks[i * 4 + 2]) if looks.size() >= (i + 1) * 4 else 0
			var drop_degree := looks[i * 4 + 3] if looks.size() >= (i + 1) * 4 else 0.0
			# 画面の外の弾は省く。戦場全体を覆うほど大きな弾は、中心が画面の外でも絵が画面に掛かるので、
			# 弾の大きさの半分だけ広げて調べる。
			var reach := maxf(absf(shots[k + 5]), absf(shots[k + 6])) * 0.5
			if not view.cull_rect.grow(48.0 + z + reach + look.ring_radius).has_point(foot):
				continue
			var batch: bool = layer != 2 and i < _visual_mask.size() and _visual_mask[i] != 0 and look.alpha_butt != look.alpha_tip
			var ordinary: bool = gradients.image_server != null and look.alpha_butt == look.alpha_tip
			if not batch:
				gradients.flush(canvas)
			if not ordinary:
				gradients.flush_images(canvas)
			# 浮いた弾の影は地面の層に描く（ユニットの下）
			if ground and not bright and not look.ground and z > SHADOW_FROM and ClassicLooks.shadow:
				canvas.draw_set_transform(foot, 0.0, Vector2(1.0, 0.5))
				canvas.draw_circle(Vector2.ZERO, clampf(maxf(shots[k + 5], shots[k + 6]) * 0.4, 3.0, 24.0), Color(0, 0, 0, 0.28 * alpha))
				canvas.draw_set_transform(Vector2.ZERO)
			if layer == 2 and (not look.ground_layer or look.bright):
				continue  # この層では影だけ
			if look.get("skip_numbered_body", false):
				continue
			var base := foot - Vector2(0.0, 0.0 if look.ground else BASE_LIFT)
			var center := base + ClassicLooks.lift(z, movetype, drop_degree)
			if not look.ground and look.has("stone_cloud_owner"):
				center += _stone_cloud_offset(int(shots[k + 7]), look.stone_cloud_owner)
			var heading := Vector2(shots[k + 3], shots[k + 4])
			if look.wave_face:
				heading = tracker.heading_of(i, heading)
			var screen_heading := _screen_heading(shots[k + 1], shots[k + 2], foot_height[1], heading)
			if movetype == ClassicLooks.MOVETYPE_DROP and z > 0.0:
				screen_heading = ClassicLooks.fall_heading(drop_degree)
			elif ClassicLooks.thrown(movetype) and heading.length_squared() > 1e-10:
				# 投げる弾は弧に沿って向きを変える（4つ目は上がり方）。地面の原作 1px ＝ 1/32 マス。
				var d := heading.normalized() / 32.0
				var ground_px: Vector2 = view.world(shots[k + 1] + d.x, shots[k + 2] + d.y, foot_height[1]) - view.world(shots[k + 1], shots[k + 2], foot_height[1])
				screen_heading = ClassicLooks.throw_heading(ground_px, drop_degree)
			var age: float = tracker.age_of(i)
			var color := Color(look.color, alpha)
			var tex := _caster_texture(int(shots[k + 7])) if look.caster_image else ClassicLooks.texture(look.image)
			if tex != null:
				var activity := _anime_activity[i] if i < _anime_activity.size() else -1
				var region := ClassicLooks.frame_rect(look, tex.get_size(), age, activity, z if looks.size() >= (i + 1) * ClassicLooks.LOOK_STRIDE else -1.0)
				var size := Vector2(shots[k + 5], shots[k + 6])
				if _ru_laser_parts.has(int(shots[k])):
					size = _ru_laser_render_size(i, size)
					if size.x == 0.0:
						continue
				elif look.omochi_draw_size:
					size = _omochi_render_size(i, size)
				elif look.decorative_dimensions:
					size = _decorative_size(i, size)
				var use_hude_width_floor: bool = look.hude_ground_width and size.y > 0.0
				if use_hude_width_floor:
					size.x = maxf(size.x, 4.0)
				if ClassicLooks.hide_zero_size_body(look, size):
					continue
				if look.ring_radius > 0.0:
					# 座標は術者チップの矩形中央から取る。飛行時も投影済みの足元が基準。
					# 前後関係は通常弾のまま。戦場上で接触する部品の位置には触れない。
					var owner := int(shots[k + 7])
					if owner >= 0 and owner < view.sim.pos.size():
						var offset: Vector2 = Vector2(shots[k + 1], shots[k + 2]) - view.sim.pos[owner]
						var chip: Dictionary = view.sim.types[view.sim.utype[owner]].chip
						if not offset.is_zero_approx():
							center = ClassicLooks.ring_center(view.foot_of(owner), chip, offset, look.ring_radius)
							screen_heading = heading.rotated(PI * 0.25)
				elif look.stretch_from_owner and movetype == 0:
					# 高さ0は伸び始め・縮み切った状態。元画像の寸法で一瞬復活させない。
					if size.y <= 0.0:
						continue
					var owner := int(shots[k + 7])
					if owner >= 0 and owner < view.sim.pos.size() and heading.length_squared() > 1e-10:
						var span := _stretch_vector(heading, size.y)
						var origin: Vector2 = view.foot_of(owner) if look.ground else view.body_center(owner)
						center = origin + span * 0.5
						size.y = span.length()
				if _collapsed_rows.has(i) or (shots[k + 5] <= 0.0 and look.collapse_width == 1 and not use_hude_width_floor) \
						or (shots[k + 6] <= 0.0 and look.collapse_height == 1):
					continue
				if size.x <= 0.0 or size.y <= 0.0:
					size = region.size
				var hitbox_axis := Vector2.ZERO
				if hitbox_axes.has(i):
					hitbox_axis = _screen_heading(shots[k + 1], shots[k + 2], foot_height[1], hitbox_axes[i])
				var mirror_x := bool(look.get("caster_mirror_uv", false)) and ClassicLooks.caster_mirror_for_heading(heading)
				var angle := ClassicLooks.angle(look, screen_heading, age, hitbox_axis)
				if ordinary:
					gradients.image(canvas, tex, region, center, size, angle, color, look, mirror_x)
				elif batch:
					gradients.append(canvas, tex, region, center, size, angle, color, look, mirror_x)
				else:
					ClassicLooks.draw_image(canvas, tex, region, center, size, angle, color, look, mirror_x)
			elif ClassicLooks.blank_style == "line":
				gradients.flush_images(canvas)
				gradients.flush(canvas)
				var tail := center - screen_heading * 10.0
				canvas.draw_line(tail, center, LINE_COLORS[0] * color, 7.0, true)
				canvas.draw_line(tail, center, LINE_COLORS[1] * color, 2.5, true)
				canvas.draw_circle(center, 2.5, LINE_COLORS[2] * color, true, -1, true)
		gradients.flush_images(canvas)
		gradients.flush(canvas)
		if not ground and not bright and not texture_add:
			_draw_rays(canvas)
			_draw_support_icons(canvas)
		if not ground and bright:
			_draw_flashes(canvas)

	# 64コマ、1コマにつき2px上昇して不透明度を3ずつ下げる（研究 §44.5）。
	func _draw_support_icons(canvas: CanvasItem) -> void:
		for icon: Dictionary in support_icons:
			var tex := ClassicLooks.texture(icon.image)
			if tex == null: continue
			var p: Vector2 = icon.pos
			var age := int((now - float(icon.tick) / float(view.sim.rate())) * ClassicLooks.original_fps)
			var center: Vector2 = view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y))
			center.y -= BASE_LIFT + 2 * age
			canvas.draw_texture(tex, center - tex.get_size() * 0.5, Color(1, 1, 1, (255 - 3 * age) / 255.0))

	# 射線（ray、§2.11）：色があり、force_ray か撃った人が人の操作する側のとき、出た所から弾まで線を引く。
	func _draw_rays(canvas: CanvasItem) -> void:
		var count := mini(shots.size() / ClassicLooks.SHOT_STRIDE, rays.size() / ClassicLooks.RAY_STRIDE)
		for i in count:
			var r := i * ClassicLooks.RAY_STRIDE
			if rays[r] < 0.5:
				continue
			var owner := int(shots[i * ClassicLooks.SHOT_STRIDE + 7])
			if rays[r + 7] < 0.5 and not _human_side(owner):
				continue
			var sx := rays[r + 1]
			var sy := rays[r + 2]
			var start: Vector2 = view.world(sx, sy, view.renderer.ground_at(sx, sy)) - Vector2(0.0, BASE_LIFT)
			var end: Vector2 = _foot(i)[0] - Vector2(0.0, BASE_LIFT)
			var part := int(shots[i * ClassicLooks.SHOT_STRIDE])
			var tint := Color8(int(rays[r + 4]), int(rays[r + 5]), int(rays[r + 6]), int(rays[r + 3]))
			ClassicLooks.draw_ray(canvas, start, end, tint, 1.5, true, style_of(part).get("vt_ray_gradient", false))

	func _human_side(unit: int) -> bool:
		var sim = view.sim
		if unit < 0 or unit >= sim.team.size():
			return false
		var side := int(sim.team[unit])
		return side >= 0 and side < sim.auto_teams.size() and not bool(sim.auto_teams[side])

	# 消えた所の光（flash・flash_image）。加算で、時間とともに薄くする。
	func _append_hit_flash(record: Dictionary) -> void:
		flashes.append(record)
		if not record.has("attached_unit"):
			return
		# 既存のDevour互換判定を通った命中光だけ、対象ごとに最新8件を残す。
		var unit: int = record.attached_unit
		var kept := 0
		for i in range(flashes.size() - 1, -1, -1):
			if flashes[i].get("attached_unit", -1) == unit:
				kept += 1
				if kept > 8:
					flashes.remove_at(i)


	static func _devour_attached_flash(sim: Variant, part: int, look: Dictionary) -> bool:
		return sim.classic_devour_flash_parts.has(part) \
			and look.get("flash_size", 0.0) == 32.0 and look.get("flash_anime", 0) == 9 \
			and String(look.get("flash_image", "")).get_file() == "pipochi_9.png" \
			and ClassicLooks.texture(look.flash_image) != null

	static func _flash_frame_seconds(flash: Dictionary) -> float:
		return 6.0 / ClassicLooks.original_fps if flash.has("attached_unit") else ClassicLooks.flash_frame_seconds()

	static func _flash_life(flash: Dictionary) -> float:
		return 9.0 * _flash_frame_seconds(flash) if flash.has("attached_unit") else ClassicLooks.flash_life(flash.style)

	static func _flash_target_valid(flash: Dictionary, sim: Variant) -> bool:
		# The original death cleanup unlinks all of the unit's attached hit flashes.
		if not flash.has("attached_unit"):
			return true
		var unit: int = flash.attached_unit
		return unit >= 0 and unit < sim.pos.size() and sim.alive[unit] != 0


	static func _flash_position(flash: Dictionary, sim: Variant) -> Vector2:
		var unit: int = flash.get("attached_unit", -1)
		if unit >= 0 and unit < sim.pos.size() and sim.alive[unit] != 0:
			return sim.pos[unit]
		return flash.pos

	func _draw_flashes(canvas: CanvasItem) -> void:
		for flash: Dictionary in flashes:
			var p := _flash_position(flash, view.sim)
			var point: Vector2 = view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y)) - Vector2(0.0, BASE_LIFT)
			if not view.cull_rect.grow(64.0).has_point(point):
				continue
			var look: Dictionary = flash.style
			var age := now - float(flash.born)
			var fade := 1.0 - age / _flash_life(flash)
			var tint := Color(look.get("flash_color", look.color), clampf(fade, 0.0, 1.0) * float(look.get("flash_alpha", 1.0)))
			var tex := ClassicLooks.texture(look.flash_image)
			if tex != null:
				# 原作（0x4DFBB0）：(flash+1)×16 px の四角に、flash_anime 枚のコマを順に出す（#1942）。
				var count: int = look.get("flash_anime", 1)
				var width := tex.get_width() / float(count)
				var frame := mini(floori(age / _flash_frame_seconds(flash)), count - 1)
				var side: float = look.get("flash_size", 32.0)
				tint.a = float(look.get("flash_alpha", 1.0))
				canvas.draw_texture_rect_region(tex, Rect2(point - Vector2(side, side) * 0.5, Vector2(side, side)),
					Rect2(width * frame, 0.0, width, tex.get_height()), tint)
			else:
				var radius := clampf(maxf(flash.size.x, flash.size.y) * 0.6, 6.0, 48.0)
				canvas.draw_circle(point, radius, Color(tint, tint.a * 0.35), true, -1, true)
				canvas.draw_circle(point, radius * 0.5, Color(tint, tint.a * 0.7), true, -1, true)


# ClassicShotLayer の1つの描き方（ふつう・加算・地面・地面の加算・原作の画像加算）。描く中身は ClassicShotLayer が持つ。
class ClassicShotPass extends Node2D:
	var gpu_images := false
	var layer
	var ground := false
	var bright := false
	var texture_add := false

	func _draw() -> void:
		if layer != null:
			var native = layer.view.renderer.get("native") if gpu_images else null
			if native != null:
				native.begin_gpu_images(get_canvas_item(), true)
			layer.draw_pass(self, ground, bright, texture_add)
			if native != null:
				native.begin_gpu_images(get_canvas_item(), false)


# 同じ刻みで届いた発射点・終点・幅を地図へ投影して、短い残光を描く。
class InstantBeamLayer extends Node2D:
	const LIFE := 0.14
	const END_STEPS := 10
	var view
	var flashes: Array[Dictionary] = []
	var _last_tick := -1

	# 描画より速く戦闘が進んでも、各刻みの光線を受け取る。
	func on_step() -> PackedFloat32Array:
		var tick: int = view.sim.tick
		if _last_tick == tick:
			return PackedFloat32Array()
		_last_tick = tick
		var raw: PackedFloat32Array = view.sim.native.get_instant_beams()
		for i in range(0, raw.size(), 6):
			flashes.append({"start": Vector2(raw[i + 1], raw[i + 2]), "end": Vector2(raw[i + 3], raw[i + 4]),
				"width": raw[i + 5], "left": LIFE})
		if not raw.is_empty():
			queue_redraw()
		return raw

	# 判定後の残光だけを時間で消す。
	func advance(delta: float) -> void:
		if flashes.is_empty():
			return
		for i in range(flashes.size() - 1, -1, -1):
			flashes[i].left -= minf(delta, LIFE * 0.5)
			if flashes[i].left <= 0.0:
				flashes.remove_at(i)
		queue_redraw()

	# 地形の高低があっても、光線の軸は発射点の高さを保つ。
	func _draw() -> void:
		for flash: Dictionary in flashes:
			var start: Vector2 = flash.start
			var end: Vector2 = flash.end
			var heading := (end - start).normalized()
			var height := _ground_at_start(start)
			var start_screen := _point(start, height)
			var end_screen := _point(end, height)
			var radius := float(flash.width) * 0.5
			var boundary := PackedVector2Array()
			for cap in 2:
				var center := end if cap == 0 else start
				for j in range(END_STEPS + 1):
					var angle := PI * (float(cap) + float(j) / END_STEPS - 0.5)
					boundary.append(_point(center + heading.rotated(angle) * radius, height))
			var opacity := float(flash.left) / LIFE
			draw_colored_polygon(boundary, Color(0.26, 0.82, 1.0, opacity * 0.62))
			draw_line(start_screen, end_screen, Color(0.83, 0.99, 1.0, opacity), 2.0, true)
			draw_circle(start_screen, 3.0, Color(0.83, 0.99, 1.0, opacity), true, -1.0, true)

	func launch_point(start: Vector2) -> Vector2:
		return _point(start, _ground_at_start(start))

	func _ground_at_start(start: Vector2) -> float:
		return view.renderer.ground_at(
			clampf(start.x, 0.0, float(view.sim.map.width) - 0.01),
			clampf(start.y, 0.0, float(view.sim.map.height) - 0.01))

	# 直進弾の表示と同じ高さだけ発射点から持ち上げる。
	func _point(point: Vector2, height: float) -> Vector2:
		return view.world(point.x, point.y, height) - Vector2(0, 9)


# 次の標的の方を向く連鎖弾を、他の方向付きの弾と同じ形で描く。
class ChainBoltLayer extends StraightBoltLayer:
	var shots := PackedFloat32Array()

	func refresh() -> void:
		var next: PackedFloat32Array = view.sim.native.call(method)
		if next.is_empty() and shots.is_empty():
			return
		shots = next
		var positions: PackedVector2Array = view.sim.pos
		bolts.resize(int(shots.size() / 6.0) * 4)
		var at := 0
		for i in range(0, shots.size(), 6):
			var target := int(shots[i + 1])
			var point := Vector2(shots[i + 2], shots[i + 3])
			var heading := (positions[target] - point).normalized() if target >= 0 and target < positions.size() else Vector2.ZERO
			bolts[at] = point.x
			bolts[at + 1] = point.y
			bolts[at + 2] = heading.x
			bolts[at + 3] = heading.y
			at += 4
		queue_redraw()


# 硬直と残りの発射数を使う技だけ、使用者の足元に小さく表示する。
class VolleyLayer extends Node2D:
	const STRIDE := 6
	var view
	var volleys := PackedInt32Array()
	var _tick := -1

	# 判定の読み取りは刻みごと。印の座標は描画時のユニットに合わせる。
	func refresh() -> void:
		var tick: int = view.sim.tick
		var was_active := not volleys.is_empty()
		if _tick != tick:
			_tick = tick
			volleys = view.sim.native.get_projectile_volleys()
		if was_active or not volleys.is_empty():
			queue_redraw()

	func _draw() -> void:
		for i in range(0, volleys.size(), STRIDE):
			var source := volleys[i]
			if source < 0 or source >= view.sim.n or view.sim.alive[source] == 0:
				continue
			var at: Vector2 = view.foot_of(source) + Vector2(0, 7)
			if not view.cull_rect.has_point(at):
				continue
			var remaining := volleys[i + 4]
			var width := maxf(10.0, remaining * 5.0 + 3.0)
			draw_rect(Rect2(at - Vector2(width * 0.5, 3.5), Vector2(width, 7)), Color("#201b19"))
			if remaining == 0:
				draw_line(at - Vector2(3, 0), at + Vector2(3, 0), Color("#a8bfd0"), 2.0)
			else:
				var left := at.x - (remaining - 1) * 2.5
				for shot in remaining:
					draw_circle(Vector2(left + shot * 5.0, at.y), 1.6, Color("#ffc27d"), true, -1.0, true)


# 発射した刻みに受け取り、描画フレームの骨と元の発射座標を合わせる。
class MuzzleLayer extends Node2D:
	const FLASH_TICKS := 6
	const STRIDE := 6
	const COLORS := [Color("#aaf7ee"), Color("#ffe5ac"), Color("#a7f6c9"), Color("#b5daff")]
	var view
	var flashes: Array[Dictionary] = []
	var _pending: Array[Dictionary] = []
	var _tick := -1

	# 1フレームに戦闘が複数刻み進んでも、途中で発射した分も拾う。
	func on_step(raw: PackedFloat32Array) -> void:
		var tick: int = view.sim.tick
		if _tick == tick:
			return
		_tick = tick
		var profiles := SkillParticles.cast_profiles(view.sim, &"get_projectile_launch_cast_profiles", not raw.is_empty())
		for i in range(0, raw.size(), STRIDE):
			var source := int(raw[i])
			if source < 0 or source >= view.sim.n:
				continue
			var type: Dictionary = view.sim.types[SkillParticles.cast_type(profiles, i / STRIDE, view.sim.utype[source])]
			var muzzle: Variant = type.get("projectile_muzzle")
			if not muzzle is Dictionary:
				continue
			var bone: Variant = muzzle.get("bone")
			var offset_x: Variant = muzzle.get("offset_x")
			var offset_y: Variant = muzzle.get("offset_y")
			if not bone is String or bone.strip_edges().is_empty() or not _finite_number(offset_x) or not _finite_number(offset_y):
				continue
			var tile := Vector2(raw[i + 2], raw[i + 3])
			var heading := Vector2(raw[i + 4], raw[i + 5])
			_pending.append({"source": source, "kind": int(raw[i + 1]), "direction": heading, "muzzle": muzzle,
				"ground_point": view.project_foot(tile, source), "expires": tick + FLASH_TICKS})
		if not flashes.is_empty() or not _pending.is_empty():
			queue_redraw()

	# 粒子専用に届く行もあるため、骨付きの通知と同じ入力条件を確かめる。
	func _finite_number(value: Variant) -> bool:
		return (value is int or value is float) and is_finite(float(value))

	# 本体の姿勢を更新してから、同じ時刻の骨に光を置く。置いた光は発射地点に残る。
	func attach_new() -> void:
		while not flashes.is_empty() and flashes[0].expires <= view.sim.tick:
			flashes.pop_front()
		for flash: Dictionary in _pending:
			if flash.expires <= view.sim.tick:
				continue
			var source: int = flash.source
			var muzzle: Dictionary = flash.muzzle
			var offset: Variant = view._rig_view.muzzle_offset(view.sim, source, flash.direction, muzzle)
			flash.facing = RigBattleView.pose_facing(flash.direction)
			flash.found_bone = offset is Vector2
			flash.bone_point = flash.ground_point + (offset if flash.found_bone else Vector2(0, -9))
			flashes.append(flash)
		_pending.clear()

	func _draw() -> void:
		for flash: Dictionary in flashes:
			var at: Vector2 = flash.bone_point
			if not view.cull_rect.grow(12.0).has_point(at):
				continue
			var alpha := clampf(float(flash.expires - view.sim.tick) / FLASH_TICKS, 0.0, 1.0)
			var heading: Vector2 = flash.direction
			var ray := Vector2(heading.x - heading.y, (heading.x + heading.y) * 0.5).normalized()
			var ink: Color = COLORS[flash.kind]
			ink.a = alpha
			draw_circle(at, 5.5, Color(ink, alpha * 0.32), true, -1.0, true)
			draw_line(at, at + ray * 8.0, ink, 2.0, true)
			draw_circle(at, 2.4, Color(1, 1, 1, alpha), true, -1.0, true)


# 回復した味方を短く光らせ、増えた体力だけを表示する。
class HealLayer extends Node2D:
	const LIFE := 0.42
	var view
	var flashes := {}

	func on_step() -> void:
		var changes: PackedFloat32Array = view.sim.native.get_heal_events()
		for i in range(0, changes.size(), 3):
			var target := int(changes[i + 1])
			var amount := changes[i + 2] + float(flashes.get(target, {}).get("amount", 0.0))
			flashes[target] = {"amount": amount, "left": LIFE}
		if not changes.is_empty():
			queue_redraw()

	func advance(delta: float) -> void:
		if flashes.is_empty():
			return
		for target: int in flashes.keys():
			var flash: Dictionary = flashes[target]
			flash.left = float(flash.left) - delta
			if flash.left <= 0.0:
				flashes.erase(target)
		queue_redraw()

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		for target: int in flashes:
			if target >= view.sim.n or view.sim.alive[target] == 0:
				continue
			var foot: Vector2 = view.foot_of(target)
			if not view.cull_rect.grow(24).has_point(foot):
				continue
			var flash: Dictionary = flashes[target]
			var progress := 1.0 - float(flash.left) / LIFE
			var ink := Color(0.65, 1.0, 0.62, 1.0 - 0.72 * progress)
			draw_circle(foot, lerpf(5.0, 12.0, progress), ink, false, 2.0, true)
			var text := "+%s" % String.num(float(flash.amount), 1)
			var origin: Vector2 = view.body_center(target) - Vector2(10, 10 + progress * 10)
			draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color("#173623"))
			draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)


# 台詞の窓（#1805・#1818）：原作の BattleMsg に合わせる（研究リポジトリ REF_SIMPLE_BATTLE_ENGINE §23）。
# 話すユニットの所に、顔の絵 96×96（端をぼかす）とその右に文字を出し、ユニットについていく（#1858）。窓の地は透明。
#   原作の置き方（0x404170）は「親の矩形の横の中央・下の端」。作者が見つけた原作の動画では顔がユニットの上に出るので、
#   親の矩形をユニットとみなし、窓の横の中央をユニットの足元に、窓の下の端を足元に合わせる。ほかのユニットより前に描く。
#   大きさは画面の px のまま（拡大しても変えない）。倒れたユニットは最後にいた所に出す。
# 中央から 16 コマで大きくなり、frames コマ出て、32 コマで小さく薄くなって消える。窓は最大 24 個で、同じ人の窓は使い直す。
# 1 コマ＝1/60 秒（仮。原作で戦闘の 1 コマか描く 1 回かは未確認）。
class LineLayer extends Node2D:
	const FPS := 60.0
	const GROW := 16
	const CLOSE := 32
	const MAX := 24
	const WIDTH := 380
	const HEIGHT := 96
	const FACE := 96
	const TEXT_X := 104
	const TEXT_Y := 16
	const SIZE := 16
	var view
	var windows: Array = []   # [{unit, text, face: Texture2D, frames, age}]  古い順
	var _faces := {}

	func add(unit: int, text: String, face_path: String, frames: int, face_key: Variant = null) -> void:
		if text.is_empty():
			return
		var face := _face(face_path, face_key)
		var line_rules: Dictionary = view.sim.rules if view != null and view.sim != null else {}
		var fallback: Variant = line_rules.get("classic_line_face_fallback")
		if face == null and fallback is String and not fallback.is_empty() and fallback != face_path:
			face = _face(fallback, face_key)
		for w: Dictionary in windows:
			if int(w.unit) == unit:
				windows.erase(w)
				break
		if windows.size() >= MAX:
			windows.remove_at(0)
		windows.append({"unit": unit, "text": text, "face": face, "frames": maxi(1, frames), "age": 0.0, "at": _unit_screen(unit, Vector2.ZERO)})
		queue_redraw()

	# ユニットの足元の画面の位置。倒れていれば前の位置のまま。
	func _unit_screen(unit: int, fallback: Vector2) -> Vector2:
		if view == null or view.sim == null or unit < 0 or unit >= view.sim.n:
			return fallback
		if fallback != Vector2.ZERO and view.sim.alive[unit] == 0:
			return fallback
		return view.get_global_transform_with_canvas() * Vector2(view.foot_of(unit))

	func advance(delta: float) -> void:
		if windows.is_empty():
			return
		for i in range(windows.size() - 1, -1, -1):
			var w: Dictionary = windows[i]
			w.age = float(w.age) + delta * FPS
			if (float(w.age) >= float(w.frames) + GROW * 2 and view != null and view.sim != null
					and is_same(view.sim.rules.get("classic_line_death_outro"), true)
					and not _classic_death_outro(int(w.unit))):
				w["classic_outro_expired"] = true
			if float(w.age) >= float(w.frames) + GROW + CLOSE:
				windows.remove_at(i)
		queue_redraw()

	# 顔の絵（res:// か、作者の PC の絵のパス）。丸く端をぼかした 96×96 にする（原作 0x403290）。読めなければ null。
	# key（face_colorkey、#2020）があれば、縮める前にその色を透明にする（chroma_key.gd）。
	func _face(path: String, key: Variant = null) -> Texture2D:
		if path.is_empty():
			return null
		var color: Variant = ChromaKey.parse(key)
		var cache_key := path if color == null else "%s|%s" % [path, (color as Color).to_html(false)]
		if _faces.has(cache_key):
			return _faces[cache_key]
		var image := Image.load_from_file(ProjectSettings.globalize_path(path)) if FileAccess.file_exists(path) else null
		var texture: Texture2D = null
		if image != null and not image.is_empty():
			image.convert(Image.FORMAT_RGBA8)
			if color != null:
				ChromaKey.apply(image, color)
			image.resize(FACE, FACE, Image.INTERPOLATE_BILINEAR)
			var r := FACE * 0.5
			for y in FACE:
				for x in FACE:
					var c := image.get_pixel(x, y)
					var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
					# 原作：中心からの距離で、外側の 2 割を 0 まで薄くする（(1 − 距離/半径) / 0.2 を 0〜1 に）。
					c.a *= clampf((1.0 - d / r) / 0.2, 0.0, 1.0)
					image.set_pixel(x, y, c)
			texture = ImageTexture.create_from_image(image)
		_faces[cache_key] = texture
		return texture

	func _classic_death_outro(unit: int) -> bool:
		return (view != null and view.sim != null and
			is_same(view.sim.rules.get("classic_line_death_outro"), true)
			and unit >= 0 and unit < view.sim.n and view.sim.alive[unit] == 0 and view.sim.hp[unit] <= 0.0)

	func _draw() -> void:
		if windows.is_empty():
			return
		var font := ThemeDB.fallback_font
		for i in windows.size():
			var w: Dictionary = windows[i]
			if is_same(w.get("classic_outro_expired"), true):
				continue
			var age := float(w.age)
			var frames := float(w.frames)
			var scale := 1.0
			var alpha := 1.0
			if age < GROW:
				scale = (floorf(age) + 1.0) / GROW
			elif _classic_death_outro(int(w.unit)):
				alpha = clampf((383.0 + 8.0 * (frames - age)) / 255.0, 0.0, 1.0)
			elif age > frames + GROW:
				var over := age - frames - GROW
				scale = maxf(0.0, 1.0 - over / GROW)
				alpha = clampf((383.0 - over * 8.0) / 255.0, 0.0, 1.0)
			w.at = _unit_screen(int(w.unit), w.at)
			var center: Vector2 = w.at - Vector2(0.0, HEIGHT * 0.5)
			if scale <= 0.0:
				continue
			draw_set_transform(center, 0.0, Vector2(scale, scale))
			var origin := Vector2(-WIDTH * 0.5, -HEIGHT * 0.5)
			if w.face != null:
				draw_texture_rect(w.face, Rect2(origin, Vector2(FACE, FACE)), false, Color(1, 1, 1, alpha))
			var rows: PackedStringArray = String(w.text).split("\n")
			for r in rows.size():
				var at := origin + Vector2(TEXT_X, TEXT_Y + SIZE + (SIZE + 4) * r)
				draw_string_outline(font, at, rows[r], HORIZONTAL_ALIGNMENT_LEFT, WIDTH - TEXT_X, SIZE, 4, Color(0, 0, 0, 0.85 * alpha))
				draw_string(font, at, rows[r], HORIZONTAL_ALIGNMENT_LEFT, WIDTH - TEXT_X, SIZE, Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# 台詞を出す（main.gd が {"type": "line"} の知らせで呼ぶ。#1805・#1818）。
func show_line(unit: int, text: String, face := "", frames := 50, face_key: Variant = null) -> void:
	if _line_layer == null:
		var screen_layer := CanvasLayer.new()
		screen_layer.layer = 5
		add_child(screen_layer)
		_line_layer = LineLayer.new()
		_line_layer.view = self
		screen_layer.add_child(_line_layer)
	_line_layer.add(unit, text, face, frames, face_key)


# 戦闘中の判定円を実際の地表へ投影する。
class GroundRingLayer extends Node2D:
	const SEGMENTS := 32
	var view

	# 円の各点を地表の高さに合わせる。
	func _draw_ring(center: Vector2, radius: float, color: Color, width: float) -> void:
		var ring := PackedVector2Array()
		ring.resize(SEGMENTS + 1)
		for j in SEGMENTS:
			ring[j] = _ground(center + Vector2.from_angle(TAU * float(j) / SEGMENTS) * radius)
		ring[SEGMENTS] = ring[0]
		draw_polyline(ring, Color(0.16, 0.08, 0.05, 0.9), width + 2.0, true)
		draw_polyline(ring, color, width, true)
		draw_circle(_ground(center), 3.0, Color("#ffead2"), true, -1.0, true)

	func _ground(point: Vector2) -> Vector2:
		var x := clampf(point.x, 0.0, float(view.sim.map.width) - 0.01)
		var y := clampf(point.y, 0.0, float(view.sim.map.height) - 0.01)
		var height: float = view.renderer.ground_at(x, y)
		return view.world(point.x, point.y, height)


# 範囲技の位置を地面に表示し、連続技の発動ごとに円を短く光らせる。
class AreaBurstLayer extends GroundRingLayer:
	const FLASH_TICKS := 4
	var marks := PackedFloat32Array()
	var show_arcs := false
	var arcs := PackedVector3Array()
	var _tick := -1
	var _flashes: Array[Vector4] = []

	# 描画の間に戦闘が複数の刻みを進んでも、途中の発動を受け取る。
	func on_step() -> void:
		var tick: int = view.sim.tick
		var changed := false
		while not _flashes.is_empty() and _flashes[0].w <= tick:
			_flashes.pop_front()
			changed = true
		var impacts: PackedFloat32Array = view.sim.native.get_area_impacts() if view.sim.area_pulses_enabled \
			else view.sim.native.get_homing_impact_splashes()
		for i in range(0, impacts.size(), 4):
			_flashes.append(Vector4(impacts[i], impacts[i + 1], impacts[i + 2], tick + FLASH_TICKS))
		if changed or not impacts.is_empty():
			queue_redraw()

	func refresh() -> void:
		var tick: int = view.sim.tick
		if _tick == tick:
			return
		_tick = tick
		var next: PackedFloat32Array = view.sim.native.get_area_bursts()
		var shape_changed := next.size() != marks.size()
		if not shape_changed:
			for i in range(0, next.size(), 5):
				if next[i + 1] != marks[i + 1] or next[i + 2] != marks[i + 2] or next[i + 3] != marks[i + 3]:
					shape_changed = true
					break
		marks = next
		if show_arcs:
			var positions: PackedVector3Array = view.sim.native.get_arc_shots()
			shape_changed = shape_changed or positions != arcs
			arcs = positions
		if shape_changed:
			queue_redraw()

	# 地面の描き直しが円の範囲に触れたときだけ、円の高さを取り直す。
	func ground_changed(cells: Rect2i) -> void:
		if not is_visible_in_tree():
			return
		var changed := Rect2(cells)
		for flash: Vector4 in _flashes:
			var extent := Vector2.ONE * flash.z
			if changed.intersects(Rect2(Vector2(flash.x, flash.y) - extent, extent * 2.0), true):
				queue_redraw()
				return
		for i in range(0, marks.size(), 5):
			var center := Vector2(marks[i + 1], marks[i + 2])
			var extent := Vector2.ONE * marks[i + 3]
			if changed.intersects(Rect2(center - extent, extent * 2.0), true):
				queue_redraw()
				return

	func _draw() -> void:
		for i in range(0, marks.size(), 5):
			_draw_ring(Vector2(marks[i + 1], marks[i + 2]), marks[i + 3], Color("#ffc17c"), 2.0)
		for flash: Vector4 in _flashes:
			_draw_ring(Vector2(flash.x, flash.y), flash.z, Color("#fff1a0"), 3.0)
		for shot: Vector3 in arcs:
			var point: Vector2 = view.world(shot.x, shot.y, shot.z)
			draw_circle(point, 6.0, Color("#3c2a20"), true, -1.0, true)
			draw_circle(point, 4.0, Color("#fff1a0"), true, -1.0, true)

# 設置技が残っている場所を示す。経過時間だけでは円を描き直さない。
class GroundFieldLayer extends GroundRingLayer:
	const STRIDE := 7
	var fields := PackedFloat32Array()
	var _tick := -1

	# 出現・消滅で円を更新し、経過時間も最新の値を保持する。
	func refresh() -> void:
		var tick: int = view.sim.tick
		if _tick == tick:
			return
		_tick = tick
		var next: PackedFloat32Array = view.sim.native.get_ground_fields()
		var changed := next.size() != fields.size()
		if not changed:
			for i in range(0, next.size(), STRIDE):
				if next[i + 1] != fields[i + 1] or next[i + 2] != fields[i + 2] or next[i + 3] != fields[i + 3]:
					changed = true
					break
		fields = next
		if changed:
			queue_redraw()

	# 円と重なる地形が変わったときは高度を取り直す。
	func ground_changed(cells: Rect2i) -> void:
		var changed := Rect2(cells)
		for i in range(0, fields.size(), STRIDE):
			var center := Vector2(fields[i + 1], fields[i + 2])
			var radius := Vector2.ONE * fields[i + 3]
			if changed.intersects(Rect2(center - radius, radius * 2.0), true):
				queue_redraw()
				return

	func _draw() -> void:
		for i in range(0, fields.size(), STRIDE):
			var center := Vector2(fields[i + 1], fields[i + 2])
			_draw_ring(center, fields[i + 3], Color("#9aebce"), 2.0)


class GridLayer extends Node2D:
	var view
	func _draw() -> void:
		var m = view.sim.map
		for y in m.height:
			for x in m.width:
				var hs: PackedFloat32Array = view.renderer.corners_of(Vector2i(x, y))
				var pts := PackedVector2Array([
					view.world(x, y, hs[0]), view.world(x + 1, y, hs[1]), view.world(x + 1, y + 1, hs[2]), view.world(x, y + 1, hs[3]), view.world(x, y, hs[0])])
				draw_polyline(pts, Color(0, 0, 0, 0.2), 1.0)


func setup(p_sim, p_ts: TilesetRes) -> void:
	var previous_summons: SkillParticles
	if _summon_skill_particles != null and sim == p_sim and _summon_render_map != p_sim.map_switches:
		previous_summons = _summon_skill_particles
	_break_plays.clear()
	_fires.clear()
	sim = p_sim
	# 戦闘の途中で型が足されたら、絵を読み足す（BATTLE-SUMMON-SKILLS §8、段階 S1）。
	if sim.has_signal(&"types_added") and not sim.types_added.is_connected(_on_types_added):
		sim.types_added.connect(_on_types_added)
	ts = p_ts
	ambient_cells.setup(sim.map)
	ts.apply_terrain_definitions(sim.map.terrain_defs)
	step = ts.step_px
	for ch in get_children():
		ch.queue_free()
	_homing_layer = null
	_piercing_layer = null
	_classic_layer = null
	_beam_layer = null
	_beam_particles = null
	_projectile_particles = null
	_projectile_particle_launches = false
	_ricochet_layer = null
	_chain_layer = null
	_volley_layer = null
	_muzzle_layer = null
	_heal_layer = null
	_line_layer = null
	_area_burst_layer = null
	_area_burst_particles = null
	_area_particle_pulses = false
	_ground_field_layer = null
	_ground_skill_particles = null
	_summon_skill_particles = null
	_fixed_strike_particles = null
	_sprites = null
	_pending_cells.clear()
	_break_depth = Rect2()
	_patch_rect = Rect2()
	renderer = SlopeRenderer.new()
	var R: int = renderer.ring
	var maxh := 0
	_weather_floor = 255
	for v in sim.map.heights:
		_weather_floor = mini(_weather_floor,v)
		maxh = maxi(maxh, v)
	off = Vector2((sim.map.height + 2 * R) * ts.tile_w / 2, 2 * R * ts.tile_h / 2 + (maxh + headroom) * step + 16)
	var bg_size := _bg_size(R)
	_terrain_windowed = windowed_terrain and maxi(bg_size.x, bg_size.y) > FULL_SURFACE_LIMIT
	_last_focus = Vector2.INF
	_surface_tiles = [{}, {}]
	_recent_tiles = [{}, {}]
	_terrain_window = Rect2() if _terrain_windowed else Rect2(Vector2.ZERO, Vector2(bg_size))
	renderer.windowed_chunks = _terrain_windowed
	renderer.surface_height_ceiling = maxh
	renderer.setup(sim.map, ts, int(sim.rules["max_step"]))
	ClassicLooks.configure(sim.rules)   # 大きく広げた弾の絵の拡大のしかた（#2053）
	renderer.collect_waterfalls(off)
	# 背景は地形や表示範囲が変わったときだけ描き、カメラからは画像として参照する。
	if _terrain_windowed:
		# Main が最初の描画前にカメラ位置と拡大率を渡す。
		bg_size = Vector2i(4, 4)
	_bg_vp = SubViewport.new()
	_bg_vp.size = bg_size
	_bg_vp.transparent_bg = true
	_bg_vp.disable_3d = true
	_bg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_bg_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE   # 2回目からは前の絵を消さない（一部だけ描き直す）
	var bg := BgNode.new()
	bg.view = self
	bg.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_bg_vp.add_child(bg)
	_bg_full = bg
	_bg_patch = PatchClip.new()
	_bg_patch.make(self, false)
	_bg_patch.visible = false
	_bg_vp.add_child(_bg_patch)
	add_child(_bg_vp)
	_bg_display = Sprite2D.new()
	_bg_display.texture = _bg_vp.get_texture()
	_bg_display.centered = false
	_bg_display.z_index = -1
	if _terrain_windowed:
		var ground_material := ShaderMaterial.new()
		ground_material.shader = preload("res://shaders/terrain_window_sample.gdshader")
		_bg_display.material = ground_material
	add_child(_bg_display)
	_make_depth(bg_size)
	_make_reveal(R)
	_ambient = TerrainAmbient.new()
	_ambient.position = off
	add_child(_ambient)
	_weather_art = null
	if ClassDB.class_exists("WeatherField") and sim.n>0 and sim.get("field_light")!=null:
		_weather_art = preload("res://scripts/ex_atmosphere.gd").new()
		add_child(_weather_art)
		_weather_art.setup(self)
	_leaf_bins.clear()
	_leaves = LeafFall.new()
	_leaves.z_index = 1
	add_child(_leaves)
	_glints = Glint.new()
	_glints.z_index = 1
	add_child(_glints)
	_festival = null
	if sim.map.name == "河川敷の花火大会・双葉川大橋" and sim.map.objects.any(Festival.is_site):
		_festival = Festival.new()
		_festival.z_index = 2
		add_child(_festival)
	_falls_root = Node2D.new()
	add_child(_falls_root)
	_fall_nodes.clear()
	for w in renderer.waterfalls:
		_add_fall(w)
	_zone_layer = ZoneLayer.new()
	_zone_layer.view = self
	_zone_layer.visible = show_zones
	var zmat := ShaderMaterial.new()
	zmat.shader = ZoneDepth
	zmat.set_shader_parameter("depth_tex", depth_tex)
	_zone_layer.material = zmat
	add_child(_zone_layer)
	_sel_layer = SelectionLayer.new()
	_sel_layer.view = self
	add_child(_sel_layer)
	_build_batch()
	if _reflections == null:
		_reflections = preload("surface_reflections.gd").new()
		add_child(_reflections)
		_reflections.setup(self)
	_reflections.dirty = true
	_watch_auto_objects()
	_grid_layer = GridLayer.new()
	_grid_layer.view = self
	_grid_layer.z_index = 2
	_grid_layer.visible = show_grid
	add_child(_grid_layer)
	collision_layer = CollisionLayer.new()
	collision_layer.name = "ObjectCollisionLayer"
	collision_layer.view = self
	collision_layer.z_index = 2
	collision_layer.visible = show_collision
	add_child(collision_layer)
	sign_layer = SignLayer.new()
	sign_layer.name = "ObjectSignLayer"
	sign_layer.view = self
	sign_layer.z_index = 2
	add_child(sign_layer)
	_hp_layer = HpLayer.new()
	_hp_layer.view = self
	_hp_layer.z_index = 3
	add_child(_hp_layer)
	_status_layer = StatusLayer.new()
	_status_layer.view = self
	_status_layer.z_index = 3
	add_child(_status_layer)
	if sim.types.any(func(type: Dictionary) -> bool: return type.has("homing_shot")) and sim.native.has_method("get_homing_shots"):
		_homing_layer = HomingLayer.new()
		_homing_layer.show_children = sim.native.has_method("get_homing_shot_children") and sim.types.any(
			func(type: Dictionary) -> bool: return type.has("homing_child") or type.has("homing_children") or type.has("homing_terminal_children"))
		_homing_layer.view = self
		_homing_layer.z_index = 3
		add_child(_homing_layer)
	_piercing_layer = _add_straight_bolts("piercing_shot", &"get_piercing_shots",
		[Color(0.86, 0.48, 0.19, 0.42), Color("#ffe6ae"), Color("#fff2cd")])
	if sim.native.has_method("get_instant_beams") and sim.types.any(func(type: Dictionary) -> bool: return type.has("instant_beam")):
		_beam_layer = InstantBeamLayer.new()
		_beam_layer.view = self
		_beam_layer.z_index = 3
		add_child(_beam_layer)
		if sim.types.any(func(type: Dictionary) -> bool: return type.has("instant_beam") and type.get("beam_particles") is Dictionary and not type.beam_particles.is_empty()):
			_beam_particles = SkillParticles.new()
			_beam_particles.configure(self, _beam_layer.launch_point)
			_beam_particles.z_index = 4
			add_child(_beam_particles)
	_ricochet_layer = _add_straight_bolts("ricochet_shot", &"get_ricochet_shots",
		[Color(0.39, 0.82, 0.64, 0.42), Color("#a0efd3"), Color("#dbffeb")])
	_chain_layer = _add_straight_bolts("chain_shot", &"get_chain_shots",
		[Color(0.42, 0.64, 0.97, 0.52), Color("#9cdfff"), Color("#dfedff")]) as ChainBoltLayer
	# 原作式の技（#1493 段階2・#1689 見た目）：部品の絵で描く（絵の無い弾は向きの分かる光の線）。
	if sim.classic_enabled and sim.native.has_method("get_classic_shots"):
		_classic_layer = ClassicShotLayer.new()
		_classic_layer.view = self
		_classic_layer.z_index = 3
		add_child(_classic_layer)
	if sim.native.has_method("get_heal_events") and (sim.classic_enabled or sim.types.any(func(type: Dictionary) -> bool: return type.has("ally_heal"))):
		_heal_layer = HealLayer.new()
		_heal_layer.view = self
		_heal_layer.z_index = 3
		add_child(_heal_layer)
	if (sim.homing_splash_enabled or sim.types.any(func(type: Dictionary) -> bool: return type.has("area_burst"))) \
			and sim.native.has_method("get_area_bursts"):
		_area_burst_layer = AreaBurstLayer.new()
		_area_burst_layer.view = self
		_area_burst_layer.show_arcs = sim.native.has_method("get_arc_shots") and sim.types.any(
			func(type: Dictionary) -> bool: return type.get("area_burst", {}).has("arc_height"))
		_area_burst_layer.z_index = 3
		add_child(_area_burst_layer)
		if sim.types.any(func(type: Dictionary) -> bool: return type.has("area_burst") and type.get("area_burst_particles") is Dictionary and not type.area_burst_particles.is_empty()):
			_area_burst_particles = SkillParticles.new()
			_area_burst_particles.configure(self, _area_burst_layer._ground, SkillParticles.Mode.AREA)
			_area_burst_particles.z_index = 4
			add_child(_area_burst_particles)
			if _area_burst_particles.wants_start_notifications():
				_area_particle_pulses = sim.native.has_method("get_area_burst_pulses")
				if not _area_particle_pulses:
					push_warning("範囲技の発動に粒子を表示するには、戦闘用ライブラリの再ビルドが必要です。")
	if sim.native.has_method("get_ground_fields") and sim.types.any(
			func(type: Dictionary) -> bool: return type.has("ground_field") or type.has("impact_field") or type.has("range_end_field") or type.has("flight_field") or type.has("field_options") or type.has("homing_chain_metadata")):
		_ground_field_layer = GroundFieldLayer.new()
		_ground_field_layer.view = self
		_ground_field_layer.z_index = 3
		add_child(_ground_field_layer)
		if sim.types.any(func(type: Dictionary) -> bool:
			var hit: Variant = type.get("ground_particles")
			var expiry: Variant = type.get("range_end_particles")
			var flight: Variant = type.get("flight_particles")
			return (hit is Dictionary and not hit.is_empty()) or (expiry is Dictionary and not expiry.is_empty()) \
				or (flight is Dictionary and not flight.is_empty()) or type.has("field_options") or type.has("homing_chain_metadata")):
			_ground_skill_particles = SkillParticles.new()
			_ground_skill_particles.configure(self, _ground_field_layer._ground, SkillParticles.Mode.GROUND)
			_ground_skill_particles.z_index = 4
			add_child(_ground_skill_particles)
	if sim.native.has_method("get_summon_casts") and sim.native.has_method("get_summon_sources") and sim.types.any(
			func(type: Dictionary) -> bool: return type.has("summon_wave") and type.get("summon_particles") is Dictionary and not type.summon_particles.is_empty()):
		_summon_render_map = sim.map_switches
		_summon_skill_particles = SkillParticles.new()
		_summon_skill_particles.configure(self, project_foot, SkillParticles.Mode.SUMMON)
		_summon_skill_particles.z_index = 4
		add_child(_summon_skill_particles)
		if previous_summons != null:
			previous_summons.hide()
			_summon_skill_particles.restore_summons_after_map_switch(previous_summons)
	if sim.native.has_method("get_fixed_strikes") and sim.types.any(
			func(type: Dictionary) -> bool: return type.has("fixed_strike") and type.get("fixed_strike_particles") is Dictionary and not type.fixed_strike_particles.is_empty()):
		_fixed_strike_particles = SkillParticles.new()
		_fixed_strike_particles.configure(self, foot_of, SkillParticles.Mode.STRIKE)
		_fixed_strike_particles.z_index = 4
		add_child(_fixed_strike_particles)
	if sim.native.has_method("get_projectile_volleys") and sim.types.any(
			func(type: Dictionary) -> bool: return type.has("projectile_volley")):
		_volley_layer = VolleyLayer.new()
		_volley_layer.view = self
		_volley_layer.z_index = 3
		add_child(_volley_layer)
	if sim.native.has_method("get_projectile_launches") and sim.types.any(
			func(type: Dictionary) -> bool: return type.has("projectile_muzzle")):
		_muzzle_layer = MuzzleLayer.new()
		_muzzle_layer.view = self
		_muzzle_layer.z_index = 3
		add_child(_muzzle_layer)
	if sim.types.any(func(type: Dictionary) -> bool: return type.get("projectile_particles") is Dictionary and not type.projectile_particles.is_empty()):
		_projectile_particles = SkillParticles.new()
		_projectile_particles.configure(self, project_foot, SkillParticles.Mode.PROJECTILE)
		_projectile_particles.z_index = 4
		add_child(_projectile_particles)
		if _projectile_particles.wants_start_notifications():
			_projectile_particle_launches = sim.native.has_method("supports_projectile_particle_launches")
			if not _projectile_particle_launches:
				push_warning("弾の発射に粒子を表示するには、戦闘用ライブラリの再ビルドが必要です。")


# 出撃部隊が使う弾の描画だけを追加する。
func _add_straight_bolts(kind: String, method: StringName, colors: PackedColorArray) -> StraightBoltLayer:
	if not sim.native.has_method(method) or not sim.types.any(func(type: Dictionary) -> bool: return type.has(kind)):
		return null
	var layer: StraightBoltLayer = ChainBoltLayer.new() if kind == "chain_shot" else StraightBoltLayer.new()
	layer.view = self
	layer.method = method
	layer.colors = colors
	layer.z_index = 3
	add_child(layer)
	return layer


# 深度の絵を作る。背景と同じ大きさの、画面に出ない絵に一度だけ描く
func _bg_size(R: int) -> Vector2i:
	var m = sim.map
	var diag: int = m.width + m.height + 4 * R
	return Vector2i(diag * ts.tile_w / 2 + 4, int(off.y) + diag * ts.tile_h / 2 + 32)


func _make_depth(size: Vector2i) -> void:
	_depth_vp = SubViewport.new()
	_depth_vp.size = size
	_depth_vp.transparent_bg = true
	_depth_vp.disable_3d = true
	_depth_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_depth_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	var dn := DepthNode.new()
	dn.view = self
	var mat := ShaderMaterial.new()
	mat.shader = DepthWrite
	dn.material = mat
	_depth_vp.add_child(dn)
	_depth_full = dn
	var od := ObjDepthDrawer.new()
	od.view = self
	var odm := ShaderMaterial.new()
	odm.shader = ObjectDepth
	od.material = odm
	dn.add_child(od)
	_depth_patch = PatchClip.new()
	_depth_patch.make(self, true)
	_depth_patch.visible = false
	_depth_vp.add_child(_depth_patch)
	add_child(_depth_vp)
	depth_tex = _depth_vp.get_texture()


# 色と奥行きを同じ世界座標の整数位置に置く。パンで余白を越えるまで絵を使い回す。
var _last_focus := Vector2.INF
var _last_pan := Vector2.ZERO


func _update_terrain_window(rebuild_statics := false) -> void:
	if not _terrain_windowed:
		if rebuild_statics: _add_statics()
		return
	var area := cull_rect
	if area.size.x > 100000.0 or area.size.y > 100000.0:
		area = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var motion := area.get_center() - _last_focus if _last_focus.is_finite() else Vector2.ZERO
	var continuous := motion.dot(_last_pan) > 0.0 and motion.length() <= SURFACE_PAD
	_last_pan = motion
	_last_focus = area.get_center()
	if _terrain_window.encloses(area):
		if rebuild_statics: _add_statics()
		if continuous and _terrain_window.get_area() <= 6291456.0:
			_prefetch_strip(area, motion)
		return
	# 横長の画面では横方向の短い往復を一窓に収める。大きな縮小表示では追加確保しない。
	var size := (area.grow(SURFACE_PAD).size / SURFACE_ALIGN).ceil() * SURFACE_ALIGN
	if size.x * size.y <= 5242880.0 and area.size.x > area.size.y:
		size.x = maxf(size.x, ceilf((area.size.x + minf(area.size.x * 0.375, 768.0)) / SURFACE_ALIGN) * SURFACE_ALIGN)
	var origin := (area.get_center() - size * 0.5).floor()
	if continuous and _terrain_window.size == size:
		# 通常の窓では越えた軸だけ進める。広視野の窓では、次の境界を
		# 越えるまでにもう一方も尽きる場合、同じ更新で両方の余白を確保する。
		var slack := size - area.size
		var horizon := 0.0
		if _terrain_window.get_area() > 8388608.0:
			horizon = INF
			for axis in 2:
				if motion[axis] != 0.0:
					horizon = minf(horizon, maxf(0.0, slack[axis]-64.0) / absf(motion[axis]))
		for axis in 2:
			var back := area.position[axis] - _terrain_window.position[axis]
			var ahead := _terrain_window.end[axis] - area.end[axis]
			var next := (ahead if motion[axis]>0.0 else back)
			if back >= 0.0 and ahead >= 0.0 and next >= absf(motion[axis]) * horizon:
				origin[axis] = _terrain_window.position[axis]
			else:
				var lead := (size[axis] - area.size[axis]) * 0.5 - 64.0
				var step_pixels := size[axis] / 4.0
				var snapped := _terrain_window.position[axis] + signf(motion[axis]) * step_pixels
				if lead > 0 and snapped <= area.position[axis] and snapped + size[axis] >= area.end[axis]:
					origin[axis] = snapped
				else:
					origin[axis] += signf(motion[axis]) * floorf(lead)
	var first_window := not _terrain_window.has_area()
	_terrain_window = Rect2(origin, size)
	renderer.prepare_surface(_terrain_window, off)
	# 一括登録した地図では、描画先の選別はバッチ側に任せる。地形変更・破壊・状態変更時は従来通り再登録。
	if rebuild_statics or first_window or not renderer.fixed_decos:
		_add_statics(not rebuild_statics)
	_bg_display.position = origin
	_bg_full.position = -origin
	_depth_full.position = -origin
	(_depth_full.get_child(0) as ObjDepthDrawer).rect = _terrain_window
	var pixels := Vector2i(size)
	if _bg_vp.size != pixels:
		_bg_vp.size = pixels
		_depth_vp.size = pixels
	for consumer in [_sprites, _zone_layer]:
		if is_instance_valid(consumer):
			(consumer.material as ShaderMaterial).set_shader_parameter("depth_origin", origin)
	for fall in _fall_nodes:
		(fall.material as ShaderMaterial).set_shader_parameter("depth_origin", origin)
	_ambient.set_depth_origin(origin)
	_depth_patch.visible = false
	_depth_full.visible = true
	_depth_draw_revision += 1
	_depth_full.queue_redraw()
	_depth_full.get_child(0).queue_redraw()
	_depth_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_depth_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_redraw_surface()


# 窓を動かしても重なった部分の三角形を再送しない。色と深度を同じ整数境界で区切る。
# 物の深度はこの層に含めず、従来どおり ObjDepthDrawer が後から合成する。
class TerrainTile extends RefCounted:
	var clip := RenderingServer.canvas_item_create()
	var mesh := RenderingServer.canvas_item_create()
	var revision := -1
	var epoch := -1

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			RenderingServer.free_rid(mesh)
			RenderingServer.free_rid(clip)


var _surface_tiles := [{}, {}]
var _recent_tiles := [{}, {}]


# 進行方向で最初に余白が尽きる辺を選ぶ。窓の外に毎フレーム最大一組だけ用意する。
func _prefetch_strip(area: Rect2, motion: Vector2) -> void:
	var margin := _terrain_window.end - area.end
	var next := INF
	var axis := -1
	for i in 2:
		if motion[i] == 0.0: continue
		if motion[i] < 0.0: margin[i] = area.position[i] - _terrain_window.position[i]
		var frames := margin[i] / absf(motion[i])
		if frames < next:
			next = frames
			axis = i
	if axis < 0 or next > 12.0: return
	var size := _terrain_window.size / 4.0
	if size[axis] > _terrain_window.size[axis] - area.size[axis]: return
	for j in 4:
		var cell := Vector2.ZERO
		cell[axis] = 4.0 if motion[axis] > 0.0 else -1.0
		cell[1 - axis] = j
		var rect := Rect2(_terrain_window.position + size * cell, size)
		var tile: TerrainTile = _surface_tiles[0].get(rect)
		if tile != null and tile.revision == renderer.surface_revision: continue
		if renderer.ready_for_tile(rect, off):
			_prepare_tile(_bg_full, false, rect)
			_prepare_tile(_depth_full, true, rect)
		return


func _draw_window_tiles(canvas: CanvasItem, depth: bool) -> void:
	var tiles: Dictionary = _surface_tiles[int(depth)]
	var size := _terrain_window.size / 4.0
	for key: Rect2 in tiles.keys():
		if key.size != size or not _terrain_window.encloses(key) or (key.position - _terrain_window.position).posmodv(size) != Vector2.ZERO:
			var old: TerrainTile = tiles[key]
			tiles.erase(key)
			# 元の窓に戻った時に、直近2窓分までの命令を再利用。解放した素材は参照しない。
			if key.get_area() <= 393216.0:
				var recent: Dictionary = _recent_tiles[int(depth)]
				RenderingServer.canvas_item_set_visible(old.clip, false)
				recent[key] = old
	for y in 4:
		for x in 4:
			_prepare_tile(canvas, depth, Rect2(_terrain_window.position + Vector2(x, y) * size, size))
	# 戻り先を取り出す前に古い順で捨てると、復帰したい区画まで消える。
	var history: Dictionary = _recent_tiles[int(depth)]
	while history.size() > 32: history.erase(history.keys()[0])


func _prepare_tile(canvas: CanvasItem, depth: bool, rect: Rect2) -> void:
	var tiles: Dictionary = _surface_tiles[int(depth)]
	var tile: TerrainTile = tiles.get(rect)
	var recent: Dictionary = _recent_tiles[int(depth)]
	if tile == null and recent.has(rect):
		var saved: TerrainTile = recent[rect]
		recent.erase(rect)
		if depth or renderer.textures_valid(rect, off, saved.epoch):
			tile = saved
			tiles[rect] = tile
			RenderingServer.canvas_item_set_visible(tile.clip, true)
	if tile == null:
		tile = TerrainTile.new()
		tiles[rect] = tile
		RenderingServer.canvas_item_set_parent(tile.clip, canvas.get_canvas_item())
		RenderingServer.canvas_item_set_z_index(tile.clip, -1)
		RenderingServer.canvas_item_set_clip(tile.clip, true)
		RenderingServer.canvas_item_set_custom_rect(tile.clip, true, rect)
		RenderingServer.canvas_item_set_parent(tile.mesh, tile.clip)
		RenderingServer.canvas_item_set_default_texture_repeat(tile.mesh, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
		if depth: RenderingServer.canvas_item_set_material(tile.mesh, canvas.material.get_rid())
	if tile.revision == renderer.surface_revision: return
	tile.revision = renderer.surface_revision
	tile.epoch = renderer.texture_epoch
	RenderingServer.canvas_item_clear(tile.mesh)
	renderer.native.draw_rect(tile.mesh, rect, off, depth)


func draw_surface(canvas: CanvasItem, depth: bool) -> void:
	if canvas != (_depth_full if depth else _bg_full):
		return
	if _terrain_windowed:
		if not _terrain_window.has_area():
			return
		_draw_window_tiles(canvas, depth)
	else:
		renderer.draw_all(canvas, off, depth)
	if DisplayServer.get_name() == "headless":
		return
	# ノードが描画命令を出したコマで更新する。前の地図の描画完了は新しい地図へ作用させない。
	var viewport := _depth_vp if depth else _bg_vp
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var revision := _depth_draw_revision if depth else _bg_draw_revision
	var finish := _finish_surface_draw.bind(canvas.get_instance_id(), depth, revision)
	if not RenderingServer.frame_post_draw.is_connected(finish):
		RenderingServer.frame_post_draw.connect(finish, CONNECT_ONE_SHOT)


func _finish_surface_draw(id: int, depth: bool, revision: int) -> void:
	var node := _depth_full if depth else _bg_full
	var current := _depth_draw_revision if depth else _bg_draw_revision
	if is_instance_valid(node) and node.get_instance_id() == id and revision == current:
		node.visible = false


# ---- まとめて描く仕組みの準備 ----
# 1) 絵を全部1枚のアトラスに詰める（兵種×陣営のチップ・足元の影・飾り・オブジェクト）
# 2) C++ の SpriteBatcher に「どの絵がアトラスのどこか」と、動かない物（飾り・オブジェクト）の位置を教える
# 3) MultiMesh を2つ作る（絵の四角用・体力バー用）
# エディターで外周だけを広げた直後は、登録済みの絵とその番号を引き継げる。
var _inherited_types: Variant = null

func inherit_batch_assets(previous) -> void:
	if previous.batcher == null or previous._atlas == null: return
	batcher = previous.batcher
	_inherited_types = previous.sim.type_ids
	_atlas = previous._atlas
	_reflection_uv = previous._reflection_uv
	_reflection_feet = previous._reflection_feet
	_deco_slot = previous._deco_slot
	_obj_slot = previous._obj_slot
	_kind_of = previous._kind_of
	_obj_foot = previous._obj_foot
	_obj_img = previous._obj_img
	_break_clips = previous._break_clips
	_loop_clips = previous._loop_clips.duplicate()
	_rig_view.inherit_atlas(previous._rig_view)

var _bridge_rail := preload("res://scripts/bridge_rail.gd").new()


func _build_batch() -> void:
	_bridge_rail.clear()
	_build_batch_sprites()
	_sync_object_lights()


# 明かり（または見た目の場面の光の絵）のある物があれば明かりの係を作り、地図の物に合わせて作り直す。
func _sync_object_lights() -> void:
	if object_lights == null:
		var any := false
		for def: Variant in sim.map.object_defs.values():
			if def is Dictionary and (def.has("light") or def.has("_glow_img") or def.has("_glow_variants") or def.has("hit_flash")):   # 明かり・見た目の場面の光の絵・当たると光る
				any = true
				break
		if not any: return
		object_lights = preload("object_lights.gd").new()
		object_lights.setup(self)
	object_lights.rebuild()


func _build_batch_sprites() -> void:
	var reuse: bool = _inherited_types != null and (sim.types.is_empty() or _inherited_types == sim.type_ids) and batch_has_all_objects()
	_inherited_types = null
	if not reuse:
		batcher = ClassDB.instantiate("SpriteBatcher")
	batcher.set_battle(sim.native)
	_rig_view.reset(sim)
	batcher.set_projection(off, ts.tile_w / 2.0, ts.tile_h / 2.0, float(step), renderer.DEPTH_BIAS)
	var ground := ground_corners(Rect2i(0, 0, sim.map.width, sim.map.height))
	if ground.is_empty():
		push_error("足場の初期化に必要な地図と高さの配列が一致しません")
		return
	batcher.set_ground(sim.map.width, sim.map.height, ground)
	if not reuse:
		_build_atlas()
	_prepare_auto_objects()
	_add_statics()
	# MultiMesh（絵の四角）
	_sprite_mm = _make_multimesh(0)
	if _sprites != null and is_instance_valid(_sprites):
		_sprites.multimesh = _sprite_mm
		_sprites.texture = _atlas
		_bar_mm.instance_count = 0
		return
	var smi := MultiMeshInstance2D.new()
	_sprites = smi
	smi.multimesh = _sprite_mm
	smi.texture = _atlas
	var smat := ShaderMaterial.new()
	smat.shader = SpriteBatch
	smat.set_shader_parameter("depth_tex", depth_tex)
	smat.set_shader_parameter("depth_origin", _terrain_window.position)
	smat.set_shader_parameter("ghost0", TEAM_COLORS[0].lightened(0.5))
	smat.set_shader_parameter("ghost1", TEAM_COLORS[1].lightened(0.5))
	if _rv_dist_v != null:
		smat.set_shader_parameter("reveal_tex", _rv_dist_v.get_texture())
		smat.set_shader_parameter("noise_tex", BlueNoise)
		smat.set_shader_parameter("reveal_on", reveal_enabled)
		_apply_reveal_config(smat)
	smi.material = smat
	add_child(smi)
	# MultiMesh（体力バー）：絵なしで、四角の色をそのまま塗る
	_bar_mm = _make_multimesh(0)
	var bmi := MultiMeshInstance2D.new()
	bmi.multimesh = _bar_mm
	bmi.z_index = 3
	add_child(bmi)


# 置かれた物の形に応じて一枚だけ素材を登録する。
func _register_object_art(ob: Dictionary, slots: Dictionary, images: Array) -> void:
	if ob.def.get("decal", false): return   # 地面に描く物は地形の模様に混ぜる
	var key := ob_key(ob)
	if slots.has(key): return
	var art := _ob_art(ob)
	_obj_foot[key] = art[1]
	_obj_img[key] = art[0]
	slots[key] = images.size()
	images.append(art)


# 地図の配置変更を描画に伝える。地形の変化だけで戦場の物を作り直さない。
func _watch_auto_objects() -> void:
	if not sim.map.auto_objects_changed.is_connected(_sync_auto_region):
		sim.map.auto_objects_changed.connect(_sync_auto_region)


# 素材を組み直した場合は、種類番号も新しいアトラスの番号に合わせる。
func _prepare_auto_objects() -> void:
	batcher.clear_scenery()
	_sync_auto_region(Rect2i(0, 0, sim.map.width, sim.map.height))
	refresh_auto_objects()


# 変更されたマスだけをネイティブの描画一覧に移す。
func _sync_auto_region(region: Rect2i) -> void:
	if batcher == null: return
	var placement = sim.map.auto_placement
	if placement == null: return
	var slots := PackedInt32Array()
	for id: String in placement.type_ids():
		var slot := -1
		if sim.map.object_defs.has(id):
			var def: Dictionary = sim.map.object_defs[id]
			var key := obj_key(id, def, int(def.get("height", 0)), 0)
			if _obj_slot.has(key): slot = _kind_of[_obj_slot[key]]
		slots.append(slot)
	batcher.set_scenery_region(region, sim.map.width, placement.instance_types(), placement.positions(), placement.transforms(), slots)
	_scenery_version += 1


# 通常の物は表示したまま、自動の物の表示だけを切り替える。
func refresh_auto_objects() -> void:
	if batcher != null: batcher.set_scenery_visible(sim.map.show_auto_objects)
	_scenery_version += 1


# 別のカメラから同じ地図を見るときに、投影ごとの四角形の並びを共有する。
func projected_scenery(top: bool, top_cell: int, height_revision: int) -> MultiMesh:
	var cached: Dictionary = _scenery_meshes.get(top, {})
	var signature := Vector2i(_scenery_version, 0 if top else height_revision)
	if cached.get("signature") != signature:
		var mm: MultiMesh = cached.get("mesh")
		if mm == null: mm = _make_multimesh(0)
		var buffer: PackedFloat32Array = batcher.scenery_buffer(top, top_cell, sim.map.heights)
		var count := buffer.size() / 16
		if mm.instance_count != count: mm.instance_count = count
		if count > 0: mm.buffer = buffer
		mm.visible_instance_count = count
		cached = {"signature":signature, "mesh":mm}
		_scenery_meshes[top] = cached
	return cached.mesh


# 実戦では置いた物と台本が差し替える物から、燃焼・破損の行き先をたどる。
func _atlas_object_definitions() -> Dictionary:
	var definitions: Dictionary = sim.map.object_defs
	if not restrict_object_atlas:
		return definitions
	var pending: Array[String] = sim.gimmicks.object_change_art_targets()
	for ob: Dictionary in sim.map.objects:
		pending.append(String(ob.id))
		if ob.has("_initial_id"):
			pending.append(String(ob._initial_id))
		for spec: Dictionary in ObjectChildren.specs(ob.def):
			if spec.has("id"): pending.append(String(spec.id))
	if sim.map.auto_placement != null:
		pending.append_array(Array(sim.map.auto_placement.type_ids()))
	var required := {}
	while not pending.is_empty():
		var id: String = pending.pop_back()
		if required.has(id) or not definitions.has(id):
			continue
		required[id] = true
		var transitions: Variant = definitions[id].get("transitions")
		if transitions is Dictionary:
			for target: Variant in transitions.values():
				if target is String:
					pending.append(target)
	var result := {}
	for id: String in definitions:
		if required.has(id):
			result[id] = definitions[id]
	return result


# まとめ絵の横幅と高さの上限（多くのグラフィックで使える大きさ、#1849）。
const ATLAS_MIN := 1024
const ATLAS_MAX := 16384


# まとめ絵の横幅（#1849）。絵の面積の合計から正方形に近い 2 のべき乗を選ぶ（1024〜16384）。
#   以前は 1024 に決めていたので、絵が多いと高さが上限を超え、ユニットが白い四角になった。
#   絵が少なければ今までどおり 1024。棚に詰めると隙間ができるので、面積は 1.3 倍で見る。
static func atlas_width(sizes: Array) -> int:
	var area := 0.0
	var widest := 0
	for size: Vector2i in sizes:
		area += float((size.x + 1) * (size.y + 1))
		widest = maxi(widest, size.x + 2)
	var aw := ATLAS_MIN
	while aw < ATLAS_MAX and (aw < widest or area * 1.3 > float(aw) * float(aw)):
		aw *= 2
	return aw


# ユニットの絵を描く大きさ（x, y）と、その大きさでの足元の点（z, w）。
# 兵種の chip に draw_w・draw_h（原作の dat の w・h）があればその大きさ、無ければ絵の大きさのまま。
# 当たりの大きさや選択の枠（chip の w・h）は変えない。描く大きさだけの決まり（#2524）。
static func unit_draw_geometry(chip: Dictionary, pixels: Vector2, foot: Vector2) -> Vector4:
	var draw := pixels
	var width: Variant = chip.get("draw_w", 0)
	var height: Variant = chip.get("draw_h", 0)
	if (width is float or width is int) and is_finite(float(width)) and float(width) > 0.0:
		draw.x = float(width)
	if (height is float or height is int) and is_finite(float(height)) and float(height) > 0.0:
		draw.y = float(height)
	# 足元の点も同じ割合で動かす（絵の中の同じ場所が地面に付く）。
	var scaled_foot := foot * (draw / pixels) if pixels.x > 0.0 and pixels.y > 0.0 else foot
	return Vector4(draw.x, draw.y, scaled_foot.x, scaled_foot.y)


const STONE_DEFAULT := "stone_unit.png"
const STONE_DIR := "res://data/local/status/"


# 石化の絵を読む。無ければ null（その場合は status_visual.gd の灰色の重ね描きで代用する）。
func _load_stone_image(file_name: String) -> Image:
	var path := STONE_DIR + file_name.get_file()
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


func _build_atlas() -> void:
	# 詰める絵の一覧：[画像, 足元の点]
	var images: Array = []
	var object_defs := _atlas_object_definitions()
	var unit_slot := PackedInt32Array()          # 兵種 × 2 + 陣営 → images の番号
	# 同じ絵・同じ足元の兵種（技だけ違う型、戦闘の途中で足した型など）は1枚を使い回す。
	# 型の数だけ同じ絵を詰めるとアトラスが大きくなりすぎ、絵の板が作れず灰色の四角になる。
	var unit_image_slot := {}
	for ti in sim.types.size():
		var chip: Dictionary = sim.types[ti]["chip"]
		for tm in 2:
			if chip.has("image"):
				var path := String(chip["image"]).replace("%d", str(tm))
				var foot := Vector2(float(chip["foot_x"]), float(chip["foot_y"]))
				var key := "%s|%s|%s" % [path, foot.x, foot.y]
				if not unit_image_slot.has(key):
					unit_image_slot[key] = images.size()
					images.append([TilesetRes.load_png(path), foot])
				unit_slot.append(int(unit_image_slot[key]))
			else:
				unit_slot.append(-1)
	var rig_slots := _rig_view.append_atlas_images(sim, images)
	# 石化の絵（原作どおり、石になった体を石の絵に差し替える）。画像は公開リポジトリに入れず、PC 側の
	#   data/local/status/ に置く（.gitignore 済み）。兵種に "stoned_unit"（ファイル名）があればそれ、無ければ stone_unit.png。
	var stone_slot := {}   # ファイル名 → images の番号（無ければ入れない）
	if batcher.has_method(&"set_stone_kinds"):
		for ti in sim.types.size():
			var name := String(sim.types[ti]["chip"].get("stoned_unit", STONE_DEFAULT))
			if not stone_slot.has(name) and not name.is_empty():
				var img := _load_stone_image(name)
				if img != null:
					stone_slot[name] = images.size()
					images.append([img, Vector2(img.get_width() * 0.5, img.get_height())])
	var shadow_slot := images.size()
	var simg := Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 32:
			var d := Vector2((x + 0.5 - 16) / 16.0, (y + 0.5 - 8) / 8.0).length()
			simg.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - d) * 3.0, 0.0, 1.0)))
	images.append([simg, Vector2(16, 8)])
	var deco_slot := _deco_slot
	deco_slot.clear()
	for id in ts.decos:
		deco_slot[id] = images.size()
		images.append([ts.decos[id]["image"], ts.decos[id]["foot"]])
	var obj_slot := _obj_slot
	obj_slot.clear()
	# 同じ物やアニメのIDが地図によって別の絵を指すことがある。
	_obj_tex.clear()
	_obj_img = {}
	_obj_foot = {}
	_loop_sig.clear()
	_break_clips.clear()
	var break_ids := {}
	for def: Dictionary in object_defs.values():
		var clip_id := String(def.get("break_anim", ""))
		if not clip_id.is_empty():
			break_ids[clip_id] = true
	# 差し替え前の定義が消えた後も、再生中の破壊コマを保持する。
	for play: Dictionary in _break_plays:
		break_ids[play.clip_id] = true
	for clip_id: String in break_ids:
		var clip := preload("map_anim_clip.gd").get_clip(clip_id)
		if clip.is_empty(): continue
		_break_clips[clip_id] = clip
		for frame in clip.images.size():
			var key := _break_key(clip_id,frame)
			var frame_foot: Vector2 = preload("map_anim_clip.gd").foot_of(clip, frame)   # コマごとのずれ
			obj_slot[key] = images.size()
			_obj_foot[key] = frame_foot
			_obj_img[key] = clip.images[frame]
			images.append([clip.images[frame],frame_foot])
	# ループする物（旗・火など：定義の anim）のコマも入れておく
	_loop_clips.clear()
	var loop_ids: Array[String] = []
	for def: Dictionary in object_defs.values():
		for a in ObjectStates.anim_ids(def):   # ふだん・状態・向きの動き
			if not a in loop_ids: loop_ids.append(a)
	for loop_id in loop_ids:
		var lclip: Dictionary
		if sim.map.object_loop_clips.has(loop_id):
			lclip = preload("map_anim_clip.gd").from_art(sim.map.object_loop_clips[loop_id])
		else:
			lclip = preload("map_anim_clip.gd").get_clip(loop_id)
		if lclip.is_empty(): continue
		_loop_clips[loop_id] = lclip
		for frame in lclip.images.size():
			var key := _loop_key(loop_id, frame)
			obj_slot[key] = images.size()
			_obj_foot[key] = preload("map_anim_clip.gd").foot_of(lclip, frame)
			_obj_img[key] = lclip.images[frame]
			images.append([lclip.images[frame], preload("map_anim_clip.gd").foot_of(lclip, frame)])
	# 置ける物はすべてアトラスに入れておく（エディターで後から置けるように）。
	# 箱の物（城壁など）は、地図に置かれている高さ・向きの分だけ絵を作る
	for id in object_defs:
		var def = object_defs[id]
		if typeof(def) != TYPE_DICTIONARY or def.has("block") or def.get("decal", false):
			continue
		var key := obj_key(id, def, -1, 0)
		if def.has("_img"):
			obj_slot[key] = images.size()
			images.append([def["_img"], Vector2(def["foot"][0], def["foot"][1])])
		elif def.has("image"):
			obj_slot[key] = images.size()
			var img := TilesetRes.load_png(String(def["image"]))
			_obj_img[key] = img
			images.append([img, Vector2(def["foot"][0], def["foot"][1])])
	# 自動配置で選ばれる箱は標準の高さ・向きの素材も用意する。
	for id: String in object_defs:
		var def: Dictionary = object_defs[id]
		if not def.has("block"): continue
		var ob := {"id":id, "def":def, "h":-1, "dir":0}
		_register_object_art(ob, obj_slot, images)
	for ob in sim.map.objects:
		_register_object_art(ob, obj_slot, images)
	for child in sim.map.child_objects:
		_register_object_art(child, obj_slot, images)
	# 看板の文字（object_signs.gd）：文字と見た目ごとに一枚の絵。物と同じ並べ方で描き、手前の物に隠れる
	for ob in sim.map.objects:
		var s: Dictionary = SignLayer.sign_of(ob.def, ob)
		if s.is_empty(): continue
		var skey := SignLayer.key_of(s)
		if obj_slot.has(skey): continue
		var art: Array = SignLayer.image_of(s)
		obj_slot[skey] = images.size()
		images.append([art[0], art[1]])
	# 棚に並べるように詰める（横幅は atlas_width で決める、高さは足りるだけ）
	var aw := atlas_width(images.map(func(e: Array) -> Vector2i: return (e[0] as Image).get_size()))
	var x0 := 1
	var y0 := 1
	var row_h := 0
	var places: Array[Vector2i] = []
	for e in images:
		var im: Image = e[0]
		if x0 + im.get_width() + 1 > aw:
			x0 = 1
			y0 += row_h + 1
			row_h = 0
		places.append(Vector2i(x0, y0))
		x0 += im.get_width() + 1
		row_h = maxi(row_h, im.get_height())
	var ah := y0 + row_h + 1
	if ah > ATLAS_MAX:
		push_warning("ユニット・物の絵が多すぎて、まとめ絵の高さ %d px が上限 %d px を超えました。絵が出ないことがあります。" % [ah, ATLAS_MAX])
	var atlas_img := Image.create_empty(aw, ah, false, Image.FORMAT_RGBA8)
	atlas_img.fill(Color(0, 0, 0, 0))
	var kind_of := _kind_of
	_reflection_uv = PackedVector4Array()
	_reflection_feet = PackedVector2Array()
	kind_of.clear()
	for k in images.size():
		var im: Image = images[k][0]
		im.convert(Image.FORMAT_RGBA8)
		atlas_img.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), places[k])
		var uv := Rect2(Vector2(places[k]) / Vector2(aw, ah), Vector2(im.get_size()) / Vector2(aw, ah))
		_reflection_uv.append(Vector4(uv.position.x, uv.position.y, uv.size.x, uv.size.y))
		_reflection_feet.append(images[k][1])
		kind_of.append(batcher.add_kind(uv, Vector2(im.get_size()), images[k][1]))
	_atlas = ImageTexture.create_from_image(atlas_img)
	var uk := PackedInt32Array()
	var sized_kinds := {}   # [絵の番号, 描く大きさと足元] → 大きさを変えた絵の種類（同じものは使い回す）
	for i in unit_slot.size():
		var slot := unit_slot[i]
		if slot < 0:
			uk.append(-1)
			continue
		# 原作の w・h（描く大きさ）があれば、絵をその大きさに伸び縮みして描く。i は 兵種×2＋陣営。
		var pixels := Vector2((images[slot][0] as Image).get_size())
		var g := unit_draw_geometry(sim.types[i >> 1]["chip"], pixels, images[slot][1])
		var draw_size := Vector2(g.x, g.y)
		if draw_size == pixels:
			uk.append(kind_of[slot])
			continue
		var key := [slot, g]
		if not sized_kinds.has(key):
			var uv := Rect2(Vector2(places[slot]) / Vector2(aw, ah), pixels / Vector2(aw, ah))
			sized_kinds[key] = batcher.add_kind(uv, draw_size, Vector2(g.z, g.w))
		uk.append(sized_kinds[key])
	batcher.set_unit_kinds(uk)
	if not stone_slot.is_empty():
		var sk := PackedInt32Array()
		var stone_sized := {}
		for i in unit_slot.size():
			var name := String(sim.types[i >> 1]["chip"].get("stoned_unit", STONE_DEFAULT))
			if unit_slot[i] < 0 or not stone_slot.has(name):
				sk.append(-1)
				continue
			# 石の絵は、体の大きさ（絵の描く大きさ）いっぱいに伸ばす。足元は体と同じ。
			var g := unit_draw_geometry(sim.types[i >> 1]["chip"], Vector2((images[unit_slot[i]][0] as Image).get_size()), images[unit_slot[i]][1])
			var key := [name, g]
			if not stone_sized.has(key):
				var simg_size := Vector2((images[stone_slot[name]][0] as Image).get_size())
				var uv := Rect2(Vector2(places[stone_slot[name]]) / Vector2(aw, ah), simg_size / Vector2(aw, ah))
				stone_sized[key] = batcher.add_kind(uv, Vector2(g.x, g.y), Vector2(g.z, g.w))
			sk.append(stone_sized[key])
		batcher.set_stone_kinds(sk)
		_stone_textured = true
	_rig_view.set_atlas_kinds(rig_slots, kind_of, batcher, places, Vector2(aw, ah))
	batcher.set_shadow_kind(kind_of[shadow_slot])


# 動かない物（飾り・オブジェクト）を SpriteBatcher に登録する。地形が変わったら全部入れ直す
# 編集画面では従来の物の並びを保ち、回した組み物は実際の絵の支点を使う。
func object_depth_order(ob: Dictionary) -> float:
	if ob.has("prefab_pose"):
		var point: Vector2 = sim.map.object_plane_anchor(ob)
		return point.x + point.y
	return float(ob.x + ob.y + ob.dx + ob.dy)


func _object_render_anchor(ob: Dictionary) -> Vector2:
	if ob.has("prefab_pose"):
		return sim.map.object_plane_anchor(ob)
	var anchor: Array = ob.def.get("anchor", [0.5, 0.5])
	return Vector2(float(ob.x) + float(anchor[0]) + float(ob.dx), float(ob.y) + float(anchor[1]) + float(ob.dy))


# 広い一枚絵の歩行床は、手前の画像基準点で比較すると上の兵まで隠す。
# 実際の占有マスの奥端を、描画順と遮蔽判定に共通で使う。単独マスは従来どおり。
func _deck_depth(ob: Dictionary, props: Dictionary, anchor_depth: float) -> float:
	if not props.get("walkable", false) or props.get("above", false) or sim.map.object_lift(ob) > 0:
		return anchor_depth
	# 通常の足場では座標配列の生成を省く。変形・欠損・向き別の足場は地図側で解決する。
	if not ob.has("prefab_pose") and not ob.has("holes231") and not props.has("dirs") and not props.has("states"):
		var offsets: Array = props.get("cells", [])
		if offsets.size() < 2: return anchor_depth
		var first := 1 << 30
		for c in offsets:
			first = mini(first, int(c[0]) + int(c[1]))
		return minf(anchor_depth, float(ob.x + ob.y + first))
	var cells: Array[Vector2i] = sim.map.object_cells(ob)
	if cells.size() < 2: return anchor_depth
	var back := anchor_depth
	for cell in cells:
		back = minf(back, float(cell.x + cell.y))
	return back


# 橋下がある地図の足場でだけ、同じ描画中の全兵の層を一度取得。
var _has_under_deck := false
var _foot_layers := PackedByteArray()
var _foot_tick := -1

# コマ送りがある物の登録位置。全登録のたびに作り直し、地図や子が変われば使わない。
var _frame_rows := []
# 同じ advance 内の画像照合から部分更新までの一時表。親の後ろに子を並べる。
# 未照合の瓦礫などは -1 のままにして、必要な時だけ従来の絵を調べる。
var _frame_slots := PackedInt32Array()
var _frame_owner = null
var _frame_generation = null
var _frame_sizes := Vector4i.ZERO
var _frame_ready := false

# 絵だけが進む場合は順番・足場・遮蔽の奥行きを維持し、コマ固有の足元で左上を計算する。
func _patch_frames() -> bool:
	if not _frame_ready or _frame_rows.is_empty() or not is_same(batcher, _frame_owner): return false
	if not is_same(sim.map.decal_at, _frame_generation) or not sim.map.editor_hidden.is_empty(): return false
	if _terrain_windowed and not _terrain_window.encloses(cull_rect): return false
	if _frame_sizes != Vector4i(sim.map.objects.size(), sim.map.child_objects.size(), _break_plays.size(), batcher.static_count()): return false
	var pairs := PackedInt32Array()
	var positions := PackedVector2Array()
	var slots := PackedInt32Array()
	for entry: Array in _frame_rows:
		var ob: Dictionary = entry[1]
		if not is_same(ob.def, entry[2]) or ob.get("state","") != entry[3] or ob.get("_shake_dx",0.0) != 0.0: return false
		var key := ob_key(ob)
		if not _obj_slot.has(key) or not (key.begins_with("@anim/") or key.begins_with("@break/")): return false
		var slot: int = _obj_slot[key]
		slots.append(slot)
		if slot == entry[4]: continue
		pairs.append(entry[0])
		pairs.append(_kind_of[slot])
		var pivot: Vector2 = entry[5]
		positions.append(pivot - batcher_foot(key, ob.def))
	if pairs.is_empty(): return false
	if not batcher.patch_static_frames(_frame_sizes.w, pairs, positions): return false
	for i in _frame_rows.size():
		_frame_rows[i][4] = slots[i]
	_send_no_reveal(_frame_slots)
	return true


func _add_statics(pan_only := false) -> void:
	_frame_rows.clear()
	_frame_ready = batcher.has_method(&"patch_static_frames") and batcher.has_method(&"static_count") and sim.map.editor_hidden.is_empty()
	_frame_owner = batcher
	_frame_generation = sim.map.decal_at
	_has_under_deck = false
	_foot_tick = -1
	_glints.begin_batch()
	if _festival != null: _festival.sites.clear()
	_leaf_bins.clear()
	_leaf_extent = Vector2.ZERO
	_has_looks = -1
	_look_sig = _current_look_sig()   # この絵の選び方で描いた
	batcher.clear_statics()
	var walk: PackedByteArray = sim.map.obj_walk
	var stride: int = sim.map.width
	for d: Dictionary in renderer.decos:
		var p: Vector2 = d["pos"]
		var at: Vector2
		if _terrain_windowed:
			# 地面の角と素材が同じ飾りは、窓が移るたびに投影し直さない。
			if not d.has("screen_rect"):
				var info: Dictionary = ts.decos[d["id"]]
				var top_left: Vector2 = world(p.x, p.y, renderer.ground_at(p.x, p.y)) - info["foot"]
				d["screen_rect"] = Rect2(top_left, Vector2(info.image.get_size()))
			var rect: Rect2 = d["screen_rect"]
			if not renderer.fixed_decos and not _terrain_window.intersects(rect):
				continue
			at = rect.position
		else:
			at = world(p.x, p.y, renderer.ground_at(p.x, p.y)) - ts.decos[d["id"]]["foot"]
		# 地面の自動装飾を、先に描かれる橋板の上に生やさない。
		# 散布点は地図内のセルの内側。ループ内で毎回マップを引き直さない。
		if walk[floori(p.y) * stride + floori(p.x)] != 0:
			continue
		batcher.add_static(_kind_of[_deco_slot[d["id"]]], at, p.x + p.y, 0.3)
	var under_mark: bool = batcher.has_method("set_last_static_under")
	for ob in sim.map.objects:
		if ob.def.get("decal", false): continue
		if sim.map.hidden_in_editor(ob): continue   # エディターで隠している種類
		var leaf_id := String(ob.id)
		if _festival != null:
			if Festival.placeholder(leaf_id): continue
			if Festival.launcher(leaf_id) and not sim.map.hidden_in_editor(ob):
				var origin := _object_render_anchor(ob)
				var level := renderer.ground_at(origin.x, origin.y) + float(ob.base) + float(sim.map.object_lift(ob))
				_festival.register_site(ob, world(origin.x, origin.y, level) - Vector2(0, float(ob.def.get("height", 8))))
		if LeafFall.old_overlay(leaf_id): continue
		var leaf_kind := LeafFall.species(leaf_id)
		if leaf_kind != 0: _leaf_index(ob, leaf_kind)
		var glint := Glint.style_for(leaf_id, ob.def)
		if glint != 0: _glint_index(ob, glint)
		var def: Dictionary = ob["def"]
		var key := ob_key(ob)
		if not _obj_slot.has(key):
			continue   # まだアトラスに無い（エディターで置いたばかり）。rebuild_batch() で入る
		var anchor: Array = def.get("anchor", [0.5, 0.5])
		var p := _object_render_anchor(ob)
		var foot: Vector2 = batcher_foot(key, def)
		# 物の上に置いた物は、下の物の上の面に立つ。浮かせた物はさらに上
		var lift := float(sim.map.object_lift(ob))
		var pivot := world(p.x, p.y, renderer.ground_at(p.x, p.y) + float(ob["base"]) + lift)
		var at := pivot - foot
		at.x += float(ob.get("_shake_dx", 0.0))   # 当たって揺れている間のずれ（hit_shake）
		# 足元の手前の角まで隠れないよう、占めるマスの広さぶん余裕をとる
		var mx := 0
		var my := 0
		for c in def.get("cells", [[0, 0]]):
			mx = maxi(mx, int(c[0]))
			my = maxi(my, int(c[1]))
		var margin: float = (mx + 1 - float(anchor[0])) + (my + 1 - float(anchor[1])) + 0.05
		var depth := p.x + p.y
		if ob.has("prefab_pose"):
			var front := depth
			for cell: Vector2i in sim.map.object_cells(ob):
				front = maxf(front, float(cell.x + cell.y + 2))
			margin = front - depth + 0.05
		if lift > 0.0:
			margin += 0.6   # 浮いた物は、下の物やユニットより少し手前に描く
		if sim.map.has_footing(def):
			# 足場の物は少し先に描く（上に乗ったユニット・物が、物の後に描かれるように）
			depth -= 0.9
			margin += 0.9
		if bool(def.get("above", false)):
			# ユニットや物より手前に描く物（立ちのぼる煙・湯気など。定義の above）。奥行きは画素ごとに 0〜255 で比べるので、
			# 絵の届く範囲（縦 30 マス分）だけ手前に置き、最大を超えないようにする
			depth = minf(depth + 30.0, 254.0)
			margin = 0.05
		if (def.get("scenery", false) and ob.get("state", "") == "broken") or ObjectStates.rubble_gone(ob): continue   # 削れて無くなった瓦礫も
		var scale_factor := float(ob.get("scale", 1.0))
		var angle := float(ob.get("angle", 0.0))
		# 下を通れる板（#49）は深度の絵に手前の角 x1 + y1 まで書くので、自分の絵がその値に隠れないよう、
		# 隠れる比べの奥行きを上げる（余裕は C++ で 4 までに切られる）。描く順は今までの奥行きのまま
		var under := under_mark and ObjectUnder.has_under_cell(sim.map, ob)
		var cells_rect := _cells_rect(ob) if under else Rect2i()
		var hide_depth := maxf(depth, float(cells_rect.end.x + cells_rect.end.y) - minf(margin, 4.0)) if under else depth
		if _frame_ready and (key.begins_with("@anim/") or key.begins_with("@break/")):
			if scale_factor != 1.0 or angle != 0.0 or leaf_kind != 0 or glint != 0 or ob.get("_shake_dx",0.0) != 0.0:
				_frame_ready = false
			else:
				_frame_rows.append([batcher.static_count(), ob, def, ob.get("state",""), _obj_slot[key], pivot])
		if scale_factor == 1.0 and angle == 0.0:
			batcher.add_static(_kind_of[_obj_slot[key]], at, hide_depth, margin)
		else:
			batcher.add_transformed_static(_kind_of[_obj_slot[key]], at + foot, hide_depth, margin, scale_factor, angle)
		if hide_depth != depth and batcher.has_method("set_last_static_order"):
			batcher.set_last_static_order(depth)
		# 固い物（家・岩など）は奥の角の順番で先に描き、ユニットや木との前後は画素ごとの奥行きで決める
		var box := solid_box(ob)
		if box.z >= 0.0 and batcher.has_method("set_last_static_order"):
			batcher.set_last_static_order(box.x + box.y - 0.6)
		var deck_depth := p.x + p.y
		if def.get("walkable", false) or def.has("states"):
			deck_depth = _deck_depth(ob, sim.map.obj_props(ob), deck_depth)
		if deck_depth < p.x + p.y and batcher.has_method("set_last_static_order"):
			batcher.set_last_static_order(minf(depth, deck_depth - 0.1))
		# 下を通れる橋の板（#49）：印を付けると、橋の下の兵より手前の板の所だけが影絵になる（sprite_batch.cpp の sort_under）。
		# 深度の絵には draw_object_depth が画素ごとの奥行きで書く。いちばん手前は占めるマスの手前の角 x1 + y1
		if under:
			_has_under_deck = true
			batcher.set_last_static_under(cells_rect, float(cells_rect.end.x + cells_rect.end.y))
		_add_sign_static(ob, p, depth, margin)
	_glints.end_batch()
	_add_child_statics()
	if _frame_ready:
		_frame_sizes = Vector4i(sim.map.objects.size(), sim.map.child_objects.size(), _break_plays.size(), batcher.static_count())
	# clear_statics は種類別の遮蔽設定を消さない。カメラだけなら全定義の再走査は不要。
	if not pan_only:
		_send_no_reveal()


# 看板の文字：物のすぐ後に、物と同じ奥行きで描く（奥の家の看板は手前の家に隠れる）。壊れた物には出さない
func _add_sign_static(ob: Dictionary, p: Vector2, depth: float, margin: float) -> void:
	if not ob.def.has("sign") or ObjectStates.art_state(ob) in ["broken", "burnt"]: return
	var s: Dictionary = SignLayer.sign_of(ob.def, ob)
	if s.is_empty(): return
	var skey := SignLayer.key_of(s)
	if not _obj_slot.has(skey): return
	var center: Vector2 = SignLayer.image_of(s)[1]
	var at := world(p.x, p.y, renderer.ground_at(p.x, p.y) + float(ob["base"]) + float(sim.map.object_lift(ob))) + (s.offset as Vector2) - center
	batcher.add_static(_kind_of[_obj_slot[skey]], at, depth + 0.01, margin)


# 物に付けた子の物（object_children.gd）：親のすぐ手前の奥行きで描く。出す条件（夜だけ・壊れた後など）に合う子だけ
var _children_night := false


func _add_child_statics() -> void:
	_children_night = darkness >= ObjectChildren.NIGHT
	for child: Dictionary in sim.map.child_objects:
		if not ObjectChildren.visible(child, darkness): continue
		var key := ob_key(child)
		if not _obj_slot.has(key): continue
		var parent: Dictionary = child._parent
		var pp := _object_render_anchor(parent)
		var p := _object_render_anchor(child)
		var foot: Vector2 = batcher_foot(key, child.def)
		var pivot := world(p.x, p.y, renderer.ground_at(pp.x, pp.y) + float(parent.get("base", 0)) + float(sim.map.object_lift(child)))
		var at := pivot - foot
		if _frame_ready and key.begins_with("@anim/"):
			_frame_rows.append([batcher.static_count(), child, child.def, child.get("state",""), _obj_slot[key], pivot])
		var depth := pp.x + pp.y + 0.02
		var margin := 0.6
		for c in parent.def.get("cells", [[0, 0]]): margin = maxf(margin, float(int(c[0]) + int(c[1])) + 1.2)
		if bool(child.def.get("above", false)):
			depth = minf(depth + 30.0, 254.0)
			margin = 0.05
		batcher.add_static(_kind_of[_obj_slot[key]], at, depth, margin)


# 物の季節・時間・天気の見た目（定義の looks）。今の天気・暗さ・季節で選ぶ
func look_for(def: Dictionary) -> String:
	var kind := String(sim.weather.kind) if sim.get("weather") != null else ""
	var season := String(sim.season) if sim.get("season") != null else ""
	return ObjectStates.look_of(def, kind, darkness >= ObjectChildren.NIGHT, season, darkness >= ObjectStates.EVENING)


var _look_sig := ""
var _has_looks := -1   # 見た目を持つ物があるか（-1 はまだ調べていない）


# 天気・暗さ・季節が変わって、見た目を持つ物の絵を選び直すときだけ true
func _looks_changed() -> bool:
	if _has_looks < 0:
		_has_looks = 0
		for ob in sim.map.objects:
			if ob.def.has("looks"):
				_has_looks = 1
				break
	if _has_looks == 0: return false
	return _current_look_sig() != _look_sig


func _current_look_sig() -> String:
	return "%s|%s|%s|%s" % [sim.weather.kind if sim.get("weather") != null else "", darkness >= ObjectChildren.NIGHT, darkness >= ObjectStates.EVENING, sim.season if sim.get("season") != null else ""]


# 子の粒（煙・火）を、出す条件に合わせて出し入れする。
# 子の辞書は親を指し、親は子を持つ（輪になる）ので、辞書の鍵にはできない。粒は子の辞書の "_fx" に持たせる
var _child_fx: Array = []   # 粒を持っている子の一覧


func _sync_child_effects() -> void:
	if sim.map.child_effects.is_empty() and _child_fx.is_empty(): return
	for child: Dictionary in sim.map.child_effects:
		var on := ObjectChildren.visible(child, darkness)
		if on and not child.has("_fx"):
			child["_fx"] = _make_child_fx(child)
			_child_fx.append(child)
		if child.has("_fx"):
			for n in child._fx:
				if is_instance_valid(n): (n as GPUParticles2D).emitting = on
	var kept: Array = []
	for child: Dictionary in _child_fx:
		if sim.map.child_effects.any(func(c: Dictionary) -> bool: return is_same(c, child)):
			kept.append(child)
			continue
		for n in child.get("_fx", []):
			if is_instance_valid(n): n.queue_free()
		child.erase("_fx")
	_child_fx = kept


# 物の爆発（定義の break_blast）：一瞬の火と煙。0.6 秒で火を止め、煙が消えたら片づける
func blast(center: Vector2, radius: float) -> void:
	var probe := {"def": {"cells": [[0, 0]]}, "x": center.x - 0.5, "y": center.y - 0.5, "dx": 0.0, "dy": 0.0, "base": 0}
	for _k in clampi(roundi(radius), 1, 4):
		var made := _make_fire(probe)
		for n in made:
			var pt := n as GPUParticles2D
			pt.amount = int(pt.amount * 2)
			pt.one_shot = true
			pt.explosiveness = 0.85
		get_tree().create_timer(3.5).timeout.connect(func() -> void:
			for n in made:
				if is_instance_valid(n): n.queue_free())


func _make_child_fx(child: Dictionary) -> Array:
	var parent: Dictionary = child._parent
	var p := Vector2(float(child.x) + 0.5 + float(child.dx), float(child.y) + 0.5 + float(child.dy))   # 親の置き位置＋ずれ
	var at := world(p.x, p.y, renderer.ground_at(p.x, p.y) + float(parent.get("base", 0)) + float(child.lift))
	# 煙・火・湯気の大きさ・上る速さ・風などは object_effects.gd。並べた物が一斉に揺れないよう、始まりを置き位置でずらす
	return ObjectEffects.build(self, at, ObjectEffects.settings(child._spec), ObjectEffects.phase_of(p.x, p.y))


# 物の占めるマスの四角（x・y の最小から最大まで）
func _cells_rect(ob: Dictionary) -> Rect2i:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for c in sim.map.object_cells(ob):
		lo = lo.min(c)
		hi = hi.max(c)
	if lo.x > hi.x: return Rect2i(int(ob.x), int(ob.y), 1, 1)
	return Rect2i(lo, hi - lo + Vector2i.ONE)


# 固い物（通れず、足場でもなく、浮かせていない物）の足元の四角 (x0, y0, x1, y1)。当てはまらなければ z が -1。
# 広い建物は「真ん中の奥行き」1つでは前後を決められない（横長の建物の手前の角にいるユニットが隠れる、など）。
# そこで深度の絵には、画面の縦の列ごとに建物の手前の面の奥行きを書き、ユニットや木は画素ごとに比べる。
func solid_box(ob: Dictionary) -> Vector4:
	var def: Dictionary = ob["def"]
	if def.get("decal", false) or def.get("ghost", false) or sim.map.object_lift(ob) > 0: return Vector4(0, 0, -1, -1)
	var props: Dictionary = sim.map.obj_props(ob)
	if bool(props.get("passable", true)) or bool(props.get("walkable", false)): return Vector4(0, 0, -1, -1)
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for c in sim.map.object_cells(ob):
		lo = lo.min(c)
		hi = hi.max(c)
	return Vector4(lo.x, lo.y, hi.x + 1, hi.y + 1)

# ---- 木・飾りの後ろのユニットを見せる（網点で抜く） ----
# 1) 戦闘の絵の MultiMesh をもう一度、ユニットだけ「目印の絵」に描く（何体いても1枚）
# 2) 目印の絵から、いちばん近いユニットまでの距離を求める（横と縦の2回）
# 3) 木・飾りを描くとき、その距離で「全部抜く／網点で抜く／残す」を決める
# 目印の絵は、画面に映っている範囲だけを reveal_scale 画素ごとに1画素で作る。
# 設定は data/battle/reveal.json。夜戦や霧では set_reveal_enabled や reveal_teams で絞る。
# 物の定義に "reveal": false と書いた物（湯気・ユニットに重ねて描く物など）と、固い物（影絵で見せる物）は抜かない。
const RevealMask := preload("res://shaders/reveal_mask.gdshader")
const RevealDist := preload("res://shaders/reveal_dist.gdshader")
const BlueNoise := preload("res://assets/blue_noise_64.png")
const REVEAL_PATTERNS := {"blue_noise": 0, "bayer2": 1, "bayer4": 2, "bayer8": 3}
var reveal_enabled := false                # 木の後ろのユニットを見せる仕組みを使うか（reveal.json の enabled）
var reveal_teams: Array = [0, 1]           # まわりの木を抜く陣営（霧の中の敵は抜かない、などに使う）
var reveal_config := {}
var _rv_mask: SubViewport                  # ユニットだけを描いた目印の絵
var _rv_root: Node2D
var _rv_units: MultiMeshInstance2D
var _rv_dist_h: SubViewport                # 横の距離
var _rv_dist_v: SubViewport                # 縦も合わせた距離（木を描くときに見る）
var _rv_rect_h: ColorRect
var _rv_rect_v: ColorRect
var _rv_scale := 2.0


func _rv_viewport() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(4, 4)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(vp)
	return vp


func _rv_pass(src: SubViewport, horizontal: bool) -> Array:
	var vp := _rv_viewport()
	var rect := ColorRect.new()
	rect.size = Vector2(4, 4)
	var m := ShaderMaterial.new()
	m.shader = RevealDist
	m.set_shader_parameter("src", src.get_texture())
	m.set_shader_parameter("horizontal", horizontal)
	rect.material = m
	vp.add_child(rect)
	return [vp, rect]


func _make_reveal(_R: int) -> void:
	reveal_config = {"enabled": false, "mode": "cutout", "opacity": 0.3, "pattern": "blue_noise", "steps": 0, "inner": 3, "edge": 14, "stretch_y": 0.8, "teams": [0, 1]}
	var f := FileAccess.open("res://data/battle/reveal.json", FileAccess.READ)
	if f != null:
		var d = JSON.parse_string(f.get_as_text())
		if typeof(d) == TYPE_DICTIONARY: reveal_config.merge(d, true)
	reveal_teams = reveal_config.get("teams", [0, 1])
	reveal_enabled = bool(reveal_config.get("enabled", false))
	_rv_mask = _rv_viewport()
	_rv_root = Node2D.new()
	_rv_mask.add_child(_rv_root)
	_rv_units = MultiMeshInstance2D.new()
	var mm := ShaderMaterial.new()
	mm.shader = RevealMask
	_rv_units.material = mm
	_rv_root.add_child(_rv_units)
	var h := _rv_pass(_rv_mask, true)
	_rv_dist_h = h[0]
	_rv_rect_h = h[1]
	var v := _rv_pass(_rv_dist_h, false)
	_rv_dist_v = v[0]
	_rv_rect_v = v[1]


func _apply_reveal_config(m: ShaderMaterial) -> void:
	m.set_shader_parameter("reveal_inner", float(reveal_config.get("inner", 3)))
	m.set_shader_parameter("reveal_edge", maxf(1.0, float(reveal_config.get("edge", 14))))
	m.set_shader_parameter("reveal_pattern", int(REVEAL_PATTERNS.get(String(reveal_config.get("pattern", "blue_noise")), 0)))
	m.set_shader_parameter("reveal_steps", int(reveal_config.get("steps", 0)))
	m.set_shader_parameter("reveal_mode", 0 if String(reveal_config.get("mode", "cutout")) == "dither" else 1)
	m.set_shader_parameter("reveal_opacity", clampf(float(reveal_config.get("opacity", 0.3)), 0.0, 1.0))


# 網点の設定を変える（pattern・steps・inner・edge・stretch_y。reveal.json と同じ名前）
func set_reveal_config(cfg: Dictionary) -> void:
	reveal_config.merge(cfg, true)
	if _sprites != null and _sprites.material != null: _apply_reveal_config(_sprites.material)


# 毎フレーム：目印の絵を、画面に映っている範囲に合わせる
func _update_reveal() -> void:
	if _rv_mask == null or not reveal_enabled or _sprite_mm == null: return
	var area := cull_rect
	var full := _terrain_window if _terrain_window.has_area() else area
	if area.size.x > full.size.x * 2.0 or area.size.x <= 0.0: area = full
	_rv_scale = maxf(2.0, ceilf(area.size.x / 640.0))
	var size := Vector2i(ceili(area.size.x / _rv_scale), ceili(area.size.y / _rv_scale)).clamp(Vector2i(4, 4), Vector2i(2048, 2048))
	for pair in [[_rv_mask, null], [_rv_dist_h, _rv_rect_h], [_rv_dist_v, _rv_rect_v]]:
		if pair[0].size != size: pair[0].size = size
		if pair[1] != null and pair[1].size != Vector2(size): pair[1].size = Vector2(size)
	_rv_root.scale = Vector2.ONE / _rv_scale
	_rv_root.position = -area.position / _rv_scale
	if _rv_units.multimesh != _sprite_mm: _rv_units.multimesh = _sprite_mm
	if _rv_units.texture != _atlas: _rv_units.texture = _atlas
	var team_mask := 0
	for t in reveal_teams: team_mask |= 1 << int(t)
	(_rv_units.material as ShaderMaterial).set_shader_parameter("team_mask", team_mask)
	var reach := ceili((float(reveal_config.get("inner", 3)) + float(reveal_config.get("edge", 14))) / _rv_scale) + 1
	for r in [_rv_rect_h, _rv_rect_v]:
		var m: ShaderMaterial = r.material
		m.set_shader_parameter("reach", reach)
		m.set_shader_parameter("stretch_y", float(reveal_config.get("stretch_y", 0.8)))
	if _sprites != null and _sprites.material != null:
		var sm: ShaderMaterial = _sprites.material
		sm.set_shader_parameter("reveal_origin", area.position)
		sm.set_shader_parameter("reveal_scale", _rv_scale)


# 網点で抜く仕組みを入れる・切る（夜戦・霧などで、仕組みごと止めたいとき）
func set_reveal_enabled(on: bool) -> void:
	reveal_enabled = on
	if _sprites != null and _sprites.material != null:
		(_sprites.material as ShaderMaterial).set_shader_parameter("reveal_on", on)


# 抜ける物すべてを一時的に薄くする（0〜1。キーを押している間など）
func set_fade_all(amount: float) -> void:
	if _sprites != null and _sprites.material != null:
		(_sprites.material as ShaderMaterial).set_shader_parameter("fade_all", clampf(amount, 0.0, 1.0))


# 物の定義で抜かないことにした物か（固い物は影絵で見せるので抜かない）
# 定義に "reveal" があればそれに従う。無ければ、城壁・建物・門・体力のある物・通れない物・足場は抜かない
func keeps_shape(ob: Dictionary) -> bool:
	var def: Dictionary = ob["def"]
	if def.has("reveal"): return not bool(def["reveal"])
	if def.get("ghost", false): return true   # 触れない物（煙など）は抜かない
	if def.has("block") or def.has("gate") or def.has("hp"): return true
	var props: Dictionary = sim.map.obj_props(ob)
	return not bool(props.get("passable", true)) or bool(props.get("walkable", false))


# 網点で抜かない絵の種類を C++ に教える
func _send_no_reveal(checked := PackedInt32Array()) -> void:
	if batcher == null or not batcher.has_method("set_no_reveal_kinds"): return
	var keep := PackedInt32Array()
	# 地面の小さな飾り（草など）は、ユニットを隠さないので抜かない
	for id in _deco_slot:
		var dk: int = _kind_of[_deco_slot[id]]
		if not keep.has(dk): keep.append(dk)
	var index := -1
	var shared: bool = not checked.is_empty() and checked.size() == sim.map.objects.size() + sim.map.child_objects.size()
	for ob in sim.map.objects:
		index += 1
		if ob.def.get("decal", false) or not keeps_shape(ob): continue
		var slot: int = checked[index] if shared else -1
		if slot < 0: slot = _obj_slot.get(ob_key(ob),-1)
		if slot >= 0 and not keep.has(_kind_of[slot]): keep.append(_kind_of[slot])
	for child in sim.map.child_objects:   # 子の物は網点で抜かない（親と一緒に見せる）
		index += 1
		var slot: int = checked[index] if shared else -1
		if slot < 0: slot = _obj_slot.get(ob_key(child),-1)
		if slot >= 0 and not keep.has(_kind_of[slot]): keep.append(_kind_of[slot])
	for id in sim.map.object_defs:
		var def = sim.map.object_defs[id]
		if typeof(def) != TYPE_DICTIONARY or not keeps_shape({"id": id, "def": def, "h": -1, "dir": 0, "state": ""}): continue
		var key := obj_key(id, def, -1, 0)
		if _obj_slot.has(key) and not keep.has(_kind_of[_obj_slot[key]]): keep.append(_kind_of[_obj_slot[key]])
	batcher.set_no_reveal_kinds(keep)


# アトラスの中の物の絵を探すための名前（箱の物は高さと向きも、傷んだ物は状態も含める）
func obj_key(id: String, def: Dictionary, h: int, dir: int, state := "", link := -1) -> String:
	var k := ("%s|%d|%d" % [id, h, dir]) if def.has("block") else id
	if not def.has("block") and posmod(dir, 4) != 0 and not ObjectStates.dir_extra(def, dir).is_empty():
		k += "|D%d" % posmod(dir, 4)   # 向きごとの絵
	# つながる物は、隣の仲間の向き（link）ごとに絵が違う
	if link >= 0 and def.has("connect") and (def.has("block") or def.has("_link_img")):
		k += "|L%d" % link
	if state != "" and state != "normal":
		k += "|" + state
	return k


# 破壊コマの登録名。足元と奥行きの並べ方は通常の物と共通。
func _break_key(clip_id: String, frame: int) -> String:
	return "@break/%s/%d" % [clip_id,frame]


func object_loop_active(ob: Dictionary) -> bool:
	if _festival != null and Festival.placeholder(str(ob.get("id", ""))): return false
	var leaf_id := String(ob.get("id", ""))
	if LeafFall.old_overlay(leaf_id): return false
	if leaf_id.begins_with("tr171_maple171_") and LeafFall.species(leaf_id) == 2 and _loop_id(ob) == "maple_fall_" + leaf_id: return false
	if _loop_clips.is_empty() or ob.def.get("decal", false): return false
	return _loop_clips.has(_loop_id(ob))


# 置いた物の今の姿の動き（状態・向きの動きがあればそれ。ObjectStates.anim_for）
func _loop_id(ob: Dictionary) -> String:
	return ObjectStates.anim_for(ob.def, ObjectStates.art_state(ob), int(ob.get("dir", 0)))


# ループする物の、いま見せるコマ（物ごとに少しずらして、そろって揺れないようにする）
func _loop_frame(ob: Dictionary) -> int:
	var clip: Dictionary = _loop_clips[_loop_id(ob)]
	var phase := float((int(ob.x) * 7 + int(ob.y) * 13) % 17) * 0.137
	# 物の定義の再生の仕方（anim_mode：loop・once・pingpong。無ければ素材の mode）と速さ（anim_speed）
	var speed := clampf(float(ob.def.get("anim_speed", 1.0)), 0.05, 8.0)
	var mode := String(ob.def.get("anim_mode", clip.get("mode", "loop")))
	return preload("map_anim_clip.gd").frame_at(clip, (anim_time + phase) * speed, true, String(ob.def.get("anim_tag", "")), mode)


func _loop_key(clip_id: String, frame: int) -> String:
	return "@anim/%s/%d" % [clip_id, frame]


# 再生の追加・終了とイベント通知が済んだ後、登録と地形窓の更新中だけ参照する。
# 同じ座標の別物や同じ物の複数再生は、元の順番と is_same で区別する。
var _break_at := {}
var _empty_plays := []

func _index_break_plays() -> void:
	if _break_plays.size() < 12: return
	for play: Dictionary in _break_plays:
		var ob: Dictionary = play.ob
		var cell := Vector2(ob.get("x",0),ob.get("y",0))
		_break_at.get_or_add(cell,[]).append(play)


func _break_candidates(ob: Dictionary) -> Array:
	if _break_at.is_empty(): return _break_plays
	return _break_at.get(Vector2(ob.get("x",0),ob.get("y",0)),_empty_plays)


func ob_key(ob: Dictionary) -> String:
	if ob.has("_initial_id"):
		for play in _break_candidates(ob):
			if is_same(play.ob, ob): return _break_key(play.clip_id, play.frame)
	if ob.get("state", "") == "broken" and ob.def.has("break_anim"):
		for play in _break_candidates(ob):   # 壊れる動きの途中は、壊れた姿の動きより先
			if is_same(play.ob, ob) and _break_clips.has(String(ob.def.break_anim)): return _break_key(String(ob.def.break_anim), play.frame)
	if ob.has("x") and object_loop_active(ob):
		return _loop_key(_loop_id(ob), _loop_frame(ob))
	if ob.get("state","") == "broken" and ob.def.has("break_anim"):
		var clip_id := String(ob.def.break_anim)
		if _break_clips.has(clip_id):
			for play in _break_candidates(ob):
				if is_same(play.ob,ob): return _break_key(clip_id,play.frame)
			return _break_key(clip_id,_break_clips[clip_id].frames.size()-1)
	var k := obj_key(String(ob["id"]), ob["def"], sim.map.object_height(ob), int(ob["dir"]), "" if not ob.has("state") else ObjectStates.view_state(ob), int(ob.get("link", -1)))
	if ob.def.has("looks"):
		var look := look_for(ob.def)
		if look != "": k += "|K" + look   # 季節・時間・天気の見た目
	return k + "|F" if flipped(ob) else k


# 左右に裏返して描く物か（置いた物の flip。向きのある物・つながる物・コマ送りの物は裏返さない）
static func flipped(ob: Dictionary) -> bool:
	if not bool(ob.get("flip", false)): return false
	var def: Dictionary = ob["def"]
	return not (def.has("anim") or def.has("break_anim") or def.has("connect") or bool(def.get("directional", false)) or bool(def.get("decal", false)))


# 物の絵（状態つき）を作る：[絵, 足元]。裏返す物は、絵と足元を左右反対にする
func _ob_art(ob: Dictionary) -> Array:
	var art := _ob_art_plain(ob)
	if not flipped(ob) or art[0] == null: return art
	var img: Image = (art[0] as Image).duplicate()
	img.flip_x()
	var foot: Vector2 = art[1]
	return [img, Vector2(img.get_width() - foot.x, foot.y)]


func _ob_art_plain(ob: Dictionary) -> Array:
	var def: Dictionary = ob["def"]
	if def.get("decal", false):
		return DecalArt.preview(def, int(ob.get("link", 0)), int(ob.get("dir", 0)))
	var base: Array
	if def.has("block"):
		base = BlockArt.make(def, maxi(1, sim.map.object_height(ob)), int(ob["dir"]), int(ob.get("link", -1)) if def.has("connect") else -1)
	elif not ObjectStates.dir_art(def, int(ob.get("dir", 0))).is_empty():
		base = ObjectStates.dir_art(def, int(ob.get("dir", 0)))
	elif def.has("looks") and not ObjectStates.look_art(def, look_for(def)).is_empty():
		base = ObjectStates.look_art(def, look_for(def))
	elif def.has("_link_img") and def["_link_img"].has(int(ob.get("link", -1))):
		base = [def["_link_img"][int(ob["link"])], Vector2(def["foot"][0], def["foot"][1])]
	elif def.has("_img"):
		base = [def["_img"], Vector2(def["foot"][0], def["foot"][1])]
	elif def.has("image"):
		base = [TilesetRes.load_png(String(def["image"])), Vector2(def["foot"][0], def["foot"][1])]
	else:
		# 欠落は開いた時の案内に出す。画像だけがなくても物の定義は残す。
		base = [Image.create_empty(1, 1, false, Image.FORMAT_RGBA8), Vector2.ZERO]
	var st := ObjectStates.view_state(ob)
	if st == "normal":
		return base
	if st == "cleared": return ObjectStates.cleared_art(def, bool(ob.get("_burnt", false)))   # 削りきった瓦礫の絵
	if def.has("looks"):
		var seasonal := ObjectStates.look_state_art(def, look_for(def), st)   # 冬の倒木など、見た目ごとの壊れた絵
		if not seasonal.is_empty(): return seasonal
	var own := ObjectStates.art(def, st)   # 定義の states に描いた状態の絵
	if not own.is_empty(): return own
	return BlockArt.state_image(base[0], base[1], "broken" if st == "burnt" else st, def)


# 素材の足元を基準に、固定済みの物も配置時と同じ大きさ・向きで編集画面に描く。
func draw_projected_object(canvas: CanvasItem, ob: Dictionary, point: Vector2, zoom: float, top_cell := 0, tint := Color.WHITE) -> void:
	var def: Dictionary = ob["def"]
	if def.get("scenery", false) and ob.get("state", "") == "broken": return
	var key := ob_key(ob)
	if not _obj_tex.has(key):
		var image: Image = _obj_img.get(key)
		if image == null:
			var use_art := (ob.has("prefab_pose") and flipped(ob)) or def.has("_link_img") or def.has("block") or not def.has("_img")
			image = _ob_art(ob)[0] if use_art else def["_img"]
		if image == null: return
		_obj_tex[key] = ImageTexture.create_from_image(image)
	var tex: Texture2D = _obj_tex[key]
	var foot := batcher_foot(key, def)
	if top_cell > 0:
		zoom *= float(top_cell) / maxi(tex.get_width(), tex.get_height())
		foot = tex.get_size() * 0.5
	canvas.draw_set_transform(point, deg_to_rad(float(ob.get("angle", 0))), Vector2.ONE * zoom * float(ob.get("scale", 1)))
	canvas.draw_texture(tex, -foot, tint)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


var _obj_foot := {}
var _obj_img := {}
var _obj_tex := {}
var _break_clips := {}               # 破壊連番のID → 登録済みの絵
var _loop_clips := {}                # ループする物の連番のID → 登録済みの絵
var _loop_sig := PackedInt32Array()  # ループする物の、前に描いたコマ（変わったら描き直す）
var _break_plays: Array[Dictionary] = []   # この戦場で再生中の物だけを覚える
var _fire_art := preload("res://scripts/fire_smoke.gd").new()
var _effect_wind := 0.0
var _base_wind := 0.0
var _fires := {}                     # 燃えている物の番号 → 火と煙の粒子


# 物の状態が変わった（傷・燃える・壊れた）：絵を差し替え、深度の絵も描き直し、火と煙を出す
func on_object_state(ob: Dictionary, st: String, previous_def: Dictionary = {}) -> void:
	if _weather_art != null: _weather_art.climate.rebuild = true
	var source: Dictionary = ob.def if previous_def.is_empty() else previous_def
	var clip_id := String(source.get("break_anim", ""))
	if st == "broken" and _break_clips.has(clip_id):
		_break_plays.append({"ob":ob, "clip":_break_clips[clip_id], "clip_id":clip_id, "frame":0, "elapsed":0.0, "events": source.get("break_events", [])})
		_break_frame_events(_break_plays.back(), -1, 0)
	if ob["def"].get("scenery", false):
		# 同じ刻みに多数の木が燃えても、アトラス・描画一覧の更新は一回にまとめる。
		_scenery_state_dirty = true
	elif not batch_has_all_objects():
		rebuild_batch()
	else:
		_add_statics()
	if not ob["def"].get("scenery", false): terrain_changed(sim.map.object_cells(ob))
	if collision_layer != null: collision_layer.object_changed()
	if sign_layer != null: sign_layer.queue_redraw()
	var id := "%s:%d:%d" % [ob.get("_initial_id", ob.id), int(ob.x), int(ob.y)]
	_update_fire(id, ob, st)


# 出火の登録と消火を同じキーで扱う。再燃時に古い粒子だけが消えるようにする。
func _update_fire(id: String, ob: Dictionary, st: String) -> void:
	if st == "burning":
		if not _fires.has(id):
			_fires[id] = _make_fire(ob)
	elif _fires.has(id):
		var pair: Array = _fires[id]
		_fires.erase(id)
		(pair[0] as GPUParticles2D).emitting = false
		if st != "broken":
			(pair[1] as GPUParticles2D).emitting = false
		get_tree().create_timer(8.0 if st == "broken" else 2.7).timeout.connect(_release_fire.bind(pair))


func _release_fire(pair: Array) -> void:
	for particle in pair:
		if is_instance_valid(particle):
			particle.queue_free()


# 風のない地図では0。右向きが正、強風は絶対値1。
func set_effect_wind(value: float) -> void:
	_base_wind = clampf(value, -1.0, 1.0)
	_sync_effect_wind()


# 嵐の強さを共通の横風にする。方向指定がなければ右向き。
func _sync_effect_wind() -> void:
	var value := _base_wind
	if sim != null and sim.get("weather") != null and ClimateTypes.WIND.has(sim.weather.kind):
		value = (-1.0 if value < 0 else 1.0) * maxf(absf(value), clampf(sim.weather.strength, 0.0, 1.0)*float(ClimateTypes.WIND[sim.weather.kind]))
	if not is_equal_approx(value, _effect_wind):
		_effect_wind = value
		_fire_art.set_wind(value)


# 当たった物：光る（定義の hit_flash。明かりの層に物の絵を足し算で重ねる）・揺れる（hit_shake。壊れかけ・燃えている間だけ）
#   揺れは物の絵を左右にずらして描き直す。揺れている物がある間だけ、動かない物を入れ直す
const SHAKE_TIME := 0.25
var _shakes: Array = []   # [置いた物, 残りの秒, 幅 px]（物の辞書は中身が変わるので、鍵にせず並べる）


func on_object_hit(ob: Dictionary) -> void:
	var def: Dictionary = ob.def
	if def.has("hit_flash") and object_lights != null:
		object_lights.flash(ob, clampf(float(def.hit_flash) / 100.0, 0.0, 1.0))
	var amp := clampf(float(def.get("hit_shake", 0)), 0.0, 8.0)
	if amp <= 0.0 or not String(ob.get("state", "normal")) in ["damaged", "burning"]: return
	for row: Array in _shakes:
		if is_same(row[0], ob):
			row[1] = SHAKE_TIME
			return
	_shakes.append([ob, SHAKE_TIME, amp])


# 揺れを進める。揺れのずれが変わった刻みは true（動かない物を入れ直す）
func _advance_shakes(delta: float) -> bool:
	if _shakes.is_empty(): return false
	var changed := false
	for i in range(_shakes.size() - 1, -1, -1):
		var row: Array = _shakes[i]
		var ob: Dictionary = row[0]
		row[1] = float(row[1]) - delta
		var dx := 0.0
		if float(row[1]) > 0.0 and String(ob.get("state", "")) != "broken":
			dx = roundf(sin(float(row[1]) * 70.0) * float(row[2]) * float(row[1]) / SHAKE_TIME)
		else:
			_shakes.remove_at(i)
		if float(ob.get("_shake_dx", 0.0)) != dx:
			changed = true
			if dx == 0.0: ob.erase("_shake_dx")
			else: ob["_shake_dx"] = dx
	return changed


# イベント・Lua で「止めている」「子を出さない」が変わった（#3120）：子の物の絵を描き直す。
#   明かりと子の粒（煙・火）は毎コマ印を読むので、ここでは何もしない
func on_object_flags(_ob: Dictionary) -> void:
	if sim.map.child_objects.is_empty(): return
	if not batch_has_all_objects(): rebuild_batch()
	else: _add_statics()


func _make_fire(ob: Dictionary) -> Array:
	var def: Dictionary = ob["def"]
	var p := _object_render_anchor(ob)
	var foot := world(p.x, p.y, renderer.ground_at(p.x, p.y) + float(ob["base"]))
	var size := float(def.get("cells", [[0, 0]]).size())
	var pair := _fire_art.create_pair(foot, size, _fire_art.style_for(def, str(ob.get("id", ""))))
	for particle in pair:
		add_child(particle)
	return pair


# 下を通れる橋の板（#49）を深度の絵に書くときの値（object_depth.gdshader の「板」の書き方）。
# 画素ごとに、そこに見える板の上の面の地図の x + y を書く（手前の横の面の所はその面の奥行き）。
# 橋の下の兵は、兵より手前の板の所だけが影絵になる（横や奥の板の所はふつうの色）。
# 返り値の色：R・G = 手前の角の下位8ビット、B・A = 上の面の高さの段と上位ビット。書けない大きさなら null（今までの平らな奥行き）
func _under_deck_depth_color(ob: Dictionary, p: Vector2) -> Variant:
	var r := _cells_rect(ob)
	var x1 := r.end.x
	var y1 := r.end.y
	var top := 0
	var has_walk := false
	for e: Array in sim.map.object_footprint(ob):
		if String(e[1]) == "walk":
			top = int(e[2]) if not has_walk else maxi(top, int(e[2]))
			has_walk = true
	if not has_walk: top = sim.map.object_height(ob)
	return _deck_plane_color(x1, y1, renderer.ground_at(p.x, p.y) + float(ob["base"]) + float(top), 128)


# 「板」の書き方の色（mode 128）と「マス」の書き方の色（mode 0）。手前の角 x1・y1 と上の面の高さ。書けない大きさなら null
func _deck_plane_color(x1: int, y1: int, height: float, mode: int) -> Variant:
	var steps := roundi(height * float(step) / (ts.tile_h / 2.0) * 8.0)   # 上の面の x + y のずれ（c）の 8 倍
	if x1 < 0 or y1 < 0 or x1 >= 1024 or y1 >= 1024 or steps < 0 or steps >= 1024:
		return null
	var hi := mode + (x1 >> 8) + ((y1 >> 8) << 2) + ((steps >> 7) << 4)
	return Color((x1 & 255) / 255.0, (y1 & 255) / 255.0, (steps & 127) / 255.0, hi / 255.0)


# マスごとに足場の高さが違う下を通れる板（反り橋など）：マスごとの [「マス」の書き方の色, 書く所（絵の中の四角）]、奥のマスから順。
# 物を「板」の書き方（いちばん高い上の面）で書いたあとに重ねて書き、低いマスの所を本当の上の面の奥行きに直す。
# 上の面がどこも同じ高さなら空（今までどおり物ごとに1回だけ書く）。書けない大きさのマスがあっても空（今までの値のまま）
func _under_deck_cells(ob: Dictionary, p: Vector2, at: Vector2, size: Vector2) -> Array:
	var foot: Array = sim.map.object_footprint(ob)
	var top := -1
	var flat := true
	for e: Array in foot:
		if String(e[1]) != "walk": continue
		if top >= 0 and int(e[2]) != top: flat = false
		top = maxi(top, int(e[2]))
	if flat: return []
	var base := renderer.ground_at(p.x, p.y) + float(ob["base"])
	var out: Array = []
	for e: Array in foot:
		var c: Vector2i = e[0]
		var h := base + float(int(e[2]) if String(e[1]) == "walk" else top)   # 足場でないマスは今までどおりいちばん高い上の面
		var col: Variant = _deck_plane_color(c.x + 1, c.y + 1, h, 0)
		if col == null: return []
		# マスの柱（上の面と、その下の手前の面）が画面に出る所：横はマスの幅、縦は上の面の奥の角から絵の下まで（1画素の余裕）
		var back := world(c.x, c.y, h) - at
		var x0 := clampf(floorf(back.x - ts.tile_w / 2.0) - 1.0, 0.0, size.x)
		var x1 := clampf(ceilf(back.x + ts.tile_w / 2.0) + 1.0, 0.0, size.x)
		var y0 := clampf(floorf(back.y) - 1.0, 0.0, size.y)
		if x1 > x0 and size.y > y0:
			out.append([c.x + c.y, col, Rect2(x0, y0, x1 - x0, size.y - y0)])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


# 同じ深度で順序が変わらないことを確認した版だけ、比較をまとめて行う。
func _ordered_depth_items(items: Array, terrain) -> Array:
	if items.size() >= 64 and terrain != null and terrain.has_method(&"ordered_depth_items") and Engine.get_version_info().hex == 0x040702:
		var ordered: Array = terrain.ordered_depth_items(items)
		if ordered.size() == items.size():
			return ordered
	items.sort_custom(func(a, b): return a[0] < b[0])
	return items


# 1回の遮蔽描画の間だけ、状態・向きで絵が変わらない固形物の情報を共有する。
# 先頭の物と同じIDでも定義が別なら作り直す。橋や連番の処理は個別に行う。
func _shared_depth_art(ob: Dictionary) -> Array:
	var d: Dictionary = ob.def
	if d.has("block") or d.has("dirs") or d.has("connect") or d.has("anim") or d.has("looks") or d.has("under"): return []
	if d.get("decal", false) or d.get("ghost", false) or d.get("walkable", false) or d.get("passable", true): return []
	var cells: Array = d.get("cells", [[0, 0]])
	if cells.is_empty(): return []
	if object_loop_active(ob): return []
	var key := ob_key(ob)
	var img: Image = _obj_img.get(key)
	if img == null: img = d.get("_img")
	if img == null: return []
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := -lo
	for c in cells:
		var offset := Vector2i(int(c[0]), int(c[1]))
		if offset.x <= -524288 or offset.x >= 524288 or offset.y <= -524288 or offset.y >= 524288: return []
		lo = lo.min(offset)
		hi = hi.max(offset)
	return [key, img, batcher_foot(key, d), Vector2(img.get_size()), Vector4(lo.x, lo.y, hi.x + 1, hi.y + 1)]


# 画面内に入る物を地図の順で収集。削除だけでも同深度の順序は変わり得るので毎回整列する。
func _collect_depth_items(rect: Rect2, share: bool) -> Array:
	var items: Array = []
	var common := {}
	for ob: Dictionary in sim.map.objects:
		if share and not ob.has("prefab_pose") and not ob.has("_initial_id") and not ob.get("rubble_cleared", false) \
				and ob.get("state", "") in ["", "normal"] and not ob.get("flip", false) and sim.map.object_lift(ob) == 0 \
				and int(ob.x) > -524288 and int(ob.x) < 524288 and int(ob.y) > -524288 and int(ob.y) < 524288:
			var entry: Array = common.get(ob.id, [])
			if entry.is_empty() or not is_same(entry[0], ob.def):
				entry = [ob.def, _shared_depth_art(ob)]
				common[ob.id] = entry
			var art: Array = entry[1]
			if not art.is_empty():
				var anchor := _object_render_anchor(ob)
				var point: Vector2 = world(anchor.x, anchor.y, renderer.ground_at(anchor.x, anchor.y) + float(ob.base)) - art[2]
				if not rect.has_area() or rect.intersects(Rect2(point, art[3])):
					var x := int(ob.x)
					var y := int(ob.y)
					var box: Vector4 = art[4] + Vector4(x, y, x, y)
					items.append([anchor.x + anchor.y, art[0], art[1], point, box, ob, null, []])
				continue
		var props: Dictionary = sim.map.obj_props(ob)
		if (bool(props.get("passable", true)) and not bool(props.get("walkable", false))) or ObjectStates.rubble_gone(ob):
			continue
		var key := ob_key(ob)
		var img: Image = _obj_img.get(key)
		if img == null:
			var def: Dictionary = ob["def"]
			if def.has("_img") and not def.has("block") and String(ob.get("state", "")) in ["", "normal"]:
				img = def["_img"]
			else:
				continue
		var p := _object_render_anchor(ob)
		var at := world(p.x, p.y, renderer.ground_at(p.x, p.y) + float(ob["base"]) + float(sim.map.object_lift(ob))) - batcher_foot(key, ob["def"])
		var r := Rect2(at, Vector2(img.get_size()))
		if rect.has_area() and not rect.intersects(r):
			continue
		# 下を通れる板（下の面のあるマスがある物。橋下の描画順と同じ判定、#3174）だけ画素ごとの奥行きで書く
		var plane: Variant = _under_deck_depth_color(ob, p) if ObjectUnder.has_under_cell(sim.map, ob) else null
		var cells: Array = _under_deck_cells(ob, p, at, r.size) if plane != null else []
		items.append([_deck_depth(ob, props, p.x + p.y), key, img, at, solid_box(ob), ob, plane, cells])
	return items


# 固い物（通れない物・足場の物）の形を、深度の絵に書く。奥の物から順に、物の土台の奥行きで塗る
func draw_object_depth(canvas: CanvasItem, rect: Rect2) -> void:
	var items := _collect_depth_items(rect, sim.map.objects.size() >= 64)
	items = _ordered_depth_items(items, renderer.native)
	var dm := canvas.material as ShaderMaterial
	if dm != null:
		dm.set_shader_parameter("off", off - _terrain_window.position)
		dm.set_shader_parameter("hw", ts.tile_w / 2.0)
		dm.set_shader_parameter("hh", ts.tile_h / 2.0)
		dm.set_shader_parameter("bias", renderer.DEPTH_BIAS)
	for it in items:
		var key: String = it[1]
		if not _obj_tex.has(key):
			_obj_tex[key] = ImageTexture.create_from_image(it[2])
		var box: Vector4 = it[4]
		if it[6] != null:
			canvas.draw_texture(_obj_tex[key], it[3], it[6])   # 下を通れる橋の板：画素ごとの奥行き
			for cell: Array in it[7]:   # 反り橋など：マスごとの本当の上の面の高さで重ねて書く
				var src: Rect2 = cell[2]
				canvas.draw_texture_rect_region(_obj_tex[key], Rect2(it[3] + src.position, src.size), src, cell[1])
			_bridge_rail.draw(canvas, it[2], it[3], it[5])   # 手前の欄干（#3171）は板より手前の奥行きで上に書く
		elif box.z >= 0.0 and box.w >= 0.0:
			# 手前の面の角。RとGに各座標の下位8ビット、Bに上位各3ビット。
			var x := int(box.z)
			var y := int(box.w)
			var high := 128 + (x >> 8) + ((y >> 8) << 3)
			canvas.draw_texture(_obj_tex[key], it[3], Color((x & 255) / 255.0, (y & 255) / 255.0, high / 255.0))
		else:
			var d: float = it[0] + renderer.DEPTH_BIAS
			var whole := floori(d)
			canvas.draw_texture(_obj_tex[key], it[3], Color((whole & 255) / 255.0, d - whole, 1.0 - (whole >> 8) / 255.0))
			_bridge_rail.draw(canvas, it[2], it[3], it[5])
func batcher_foot(key: String, def: Dictionary) -> Vector2:
	if _obj_foot.has(key):
		return _obj_foot[key]
	return Vector2(def.get("foot", [0, 0])[0], def.get("foot", [0, 0])[1])


# 物の絵がアトラスにそろっているか（エディターで新しい高さの城壁を置いたときなど）
func batch_has_all_objects() -> bool:
	var share := not _frame_slots.is_empty()
	var index: int = sim.map.objects.size()
	for child in sim.map.child_objects:
		var slot: int = _obj_slot.get(ob_key(child),-1)
		if slot < 0: return false
		if share: _frame_slots[index] = slot
		index += 1
	index = -1
	for ob in sim.map.objects:
		index += 1
		if ob.def.get("decal", false): continue
		if (ob["def"].get("scenery", false) and ob.get("state", "") == "broken") or ObjectStates.rubble_gone(ob): continue
		var slot: int = _obj_slot.get(ob_key(ob),-1)
		if slot < 0: return false
		if share: _frame_slots[index] = slot
		if ob.def.has("sign"):
			var s: Dictionary = SignLayer.sign_of(ob.def, ob)
			if not s.is_empty() and not _obj_slot.has(SignLayer.key_of(s)): return false
	return true


# アトラスを作り直す（物の絵が足りないとき）
func rebuild_batch() -> void:
	_build_batch()


# ユニットの足元の高さ：地形の角の高さ。ただし足場の物の上は、物の上の面（平ら）
func ground_corners(r: Rect2i) -> PackedFloat32Array:
	var m = sim.map
	if not r.has_area() or not Rect2i(0, 0, m.width, m.height).encloses(r):
		return PackedFloat32Array()
	# 旧DLLでも同じマス順で地面と足場を重ねる。
	if renderer.native.has_method(&"walk_corners_rect"):
		return renderer.native.walk_corners_rect(r, Vector2i(m.width, m.height), m.heights, m.obj_add)
	if m.heights.size() != m.width * m.height or m.obj_add.size() != m.heights.size():
		return PackedFloat32Array()
	var c: PackedFloat32Array = renderer.native.corners_rect(r)
	if _terrain_windowed and r.get_area() >= 4096 and m.obj_add.count(0) == m.obj_add.size():
		return c
	var k := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i: int = y * m.width + x
			if m.obj_add[i] > 0:
				var top := float(m.surface_at(i))
				for j in 4:
					c[k + j] = top
			k += 4
	return c


func _make_multimesh(count: int) -> MultiMesh:
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	# 見える範囲の計算を省く（画面外の物はもともと C++ が入れない）
	mm.custom_aabb = AABB(Vector3(-1e6, -1e6, -1), Vector3(2e6, 2e6, 2))
	return mm


func draw_selection(node: Node2D) -> void:
	if selected.is_empty():
		return
	for sid in selected:
		if sim.squad_alive[sid] == 0:
			continue
		var col: Color = Color(1.0, 0.95, 0.4)
		for id in sim.squad_members[sid]:
			if sim.alive[id] == 0:
				continue
			var p: Vector2 = sim.pos[id]
			var g := world(p.x, p.y, renderer.ground_at(p.x, p.y))
			_ring(node, g, sim.radius[id] * ts.tile_w * 0.75, sim.radius[id] * ts.tile_h * 0.75, Color(col, 0.85))
		var lf := foot_of(sim.squad_leader[sid])
		# 行き先への線（1 = 移動、2 = 攻撃）
		var order: int = sim.squad_order[sid]
		if order == 1 or order == 2:
			var gpos: Vector2 = sim.squad_goal[sid]
			var gw := world(gpos.x, gpos.y, renderer.ground_at(gpos.x, gpos.y))
			var lc := Color(0.4, 1.0, 0.4, 0.8) if order == 1 else Color(1.0, 0.4, 0.3, 0.8)
			node.draw_dashed_line(lf, gw, lc, 1.0, 4.0)
			_ring(node, gw, 6, 3, lc)


func _ring(node: Node2D, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		var a := TAU * i / 16.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	node.draw_polyline(pts, col, 1.0)


# 地図の位置（マス単位）と高さ → 画面（背景画像の中）の位置
func world(cx: float, cy: float, h: float) -> Vector2:
	return renderer.proj(cx, cy, h) + off


# 移動命令は最前面の地形を使い、地形の外では従来どおり地図端に寄せられる座標を返す。
func command_ground_at(wp: Vector2) -> Vector2:
	var visible_ground := renderer.visible_ground(wp - off)
	return visible_ground if visible_ground.is_finite() else screen_to_map(wp)


# カメラと編集画面は、地面の高さを見ながら繰り返す従来の座標変換を使う。
func screen_to_map(wp: Vector2) -> Vector2:
	var h := 0.0
	var p := Vector2.ZERO
	for i in 6:
		var rel := wp - off + Vector2(0, h * step)
		var a := rel.x / (ts.tile_w / 2.0)       # x - y
		var b := rel.y / (ts.tile_h / 2.0)       # x + y
		p = Vector2((a + b) * 0.5, (b - a) * 0.5)
		var c := Vector2(clampf(p.x, 0.0, sim.map.width - 0.01), clampf(p.y, 0.0, sim.map.height - 0.01))
		h = renderer.ground_at(c.x, c.y)
	return p


func map_center() -> Vector2:
	return world(sim.map.width * 0.5, sim.map.height * 0.5, 0)


func set_zones(v: bool) -> void:
	show_zones = v
	if _zone_layer:
		_zone_layer.visible = v


func effect_color(id: String) -> Color:
	var d: Dictionary = effect_defs.get(id, {})
	return Color(String(d.get("color", "#ffffff")))


func set_collision(v: bool) -> void:
	show_collision = v
	if collision_layer != null:
		collision_layer.visible = v
		collision_layer.queue_redraw()


func set_grid(v: bool) -> void:
	show_grid = v
	if _grid_layer:
		_grid_layer.visible = v
		_grid_layer.queue_redraw()


# 計算の1刻みのあとに呼ぶ。当たったユニットを光らせ、攻撃の線を出す（C++ の SpriteBatcher が出来事を直接読む）
# ---------- 地形が途中で変わったとき ----------
func _add_fall(w: Dictionary) -> void:
	var n := WaterfallNode.new()
	n.view = self
	n.info = w
	var q: PackedVector2Array = w["pts"]
	var mat := ShaderMaterial.new()
	mat.shader = WaterfallDepth
	mat.set_shader_parameter("depth_tex", depth_tex)
	mat.set_shader_parameter("depth_origin", _terrain_window.position)
	mat.set_shader_parameter("edge", Vector4(q[0].x, w["da"], q[1].x, w["db"]))
	n.material = mat
	_falls_root.add_child(n)
	_fall_nodes.append(n)


# 変わったマスを受け取る（何刻みぶんかたまってから、1フレームに1回まとめて描き直す）
func terrain_changed(cells: Array) -> void:
	ambient_cells.changed(cells)
	if _weather_art != null and not cells.is_empty(): _weather_art.climate.rebuild = true
	for c in cells:
		if sim.map.in_bounds(c): _weather_floor = mini(_weather_floor,sim.map.heights[sim.map.idx(c)])
		_pending_cells[c] = true


# 表示の切り替え時は、奥行きを変えずに背景の色だけを一度描き直す。
func set_blend_enabled(enabled: bool) -> void:
	if renderer == null: return
	renderer.set_blend_enabled(enabled)
	_redraw_surface()


# 表示専用の種・固定の変更を、戦闘の地図や部隊を作り直さずに描き直す。
func refresh_tile_variants(rect: Rect2i) -> void:
	if renderer == null: return
	renderer.refresh_tile_variants(rect)
	_redraw_surface()


# 地面の色と絵に変化があったときだけ、背景を再描画する。
func _redraw_surface() -> void:
	if not is_instance_valid(_bg_full): return
	_bg_patch.visible = false
	_bg_full.visible = true
	_bg_draw_revision += 1
	_bg_full.queue_redraw()
	_bg_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_bg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


# 右端と下端のマスも含む外接矩形を作る。
func _cell_bounds(cells:Array) -> Rect2i:
	var low:Vector2i=cells[0]
	var high:=low
	for c:Vector2i in cells:
		low=low.min(c)
		high=high.max(c)
	return Rect2i(low,high-low+Vector2i.ONE)


# 同時に地形そのものも変わったときは、深度側の切り抜きを一つにまとめる。
func _flush_break_depth(terrain := Rect2()) -> void:
	var area := _break_depth
	_break_depth = Rect2()
	if terrain.has_area(): area = area.merge(terrain) if area.has_area() else terrain
	if _terrain_windowed: area = area.intersection(_terrain_window)
	if area.has_area():
		_depth_patch.show_rect(area, _terrain_window.position)
		_depth_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


# 同じコマで描画窓が移る場合は、確定した窓での静物登録を呼び出し元に依頼する。
func _apply_terrain_changes(defer_registration := false) -> bool:
	if _pending_cells.is_empty():
		if _break_depth.has_area(): _flush_break_depth()
		return false
	var t0 := Time.get_ticks_usec()
	# 変わったマスを「つながったかたまり」ごとに分け、1フレームには1かたまりだけ描き直す。
	# 離れた2か所（川と丘など）を1つの大きな四角で描き直さないように。残りは次のフレームに回す
	var keys: Array = _pending_cells.keys()
	var b:=_cell_bounds(keys)
	var cells:Array
	if b.get_area()==keys.size():
		# 高さの下見は隙間のない矩形で届く。連結しているので各マスの近傍探索は不要。
		cells=keys
		_pending_cells.clear()
	else:
		keys.sort()
		cells=[keys[0]]
		_pending_cells.erase(keys[0])
		var qi:=0
		while qi<cells.size():
			var c:Vector2i=cells[qi]
			qi+=1
			for dy in range(-2,3):
				for dx in range(-2,3):
					var n:=c+Vector2i(dx,dy)
					if _pending_cells.has(n):
						_pending_cells.erase(n)
						cells.append(n)
		b=_cell_bounds(cells)
	var all := Rect2i(0, 0, sim.map.width, sim.map.height)
	var before := renderer.screen_rect(b.grow(2).intersection(all), off)
	var tq := Time.get_ticks_usec()
	var r2 := renderer.update_cells(cells)
	if _reflections != null: _reflections.changed(cells)
	if _terrain_windowed and _terrain_window.has_area():
		# 新しい高台が窓に届くと、これまでより遠くの色素材が必要になる。
		renderer.prepare_surface(_terrain_window, off)
	var t_upd := (Time.get_ticks_usec() - tq) / 1000.0
	if _area_burst_layer != null:
		_area_burst_layer.ground_changed(r2)
	if _ground_field_layer != null:
		_ground_field_layer.ground_changed(r2)
	var after := renderer.screen_rect(r2, off)
	var scr := before.merge(after).grow(2)
	_patch_rect = scr if not _patch_rect.has_area() else _patch_rect.merge(scr)
	# 滝：範囲の中のものを作り直す
	var keep: Array = []
	for n in _fall_nodes:
		var w: Dictionary = n.info
		if r2.has_point(Vector2i(w["x"], w["y"])):
			n.queue_free()
		else:
			keep.append(n)
	_fall_nodes = keep
	for w in renderer.collect_waterfalls_rect(off, r2):
		_add_fall(w)
	# ユニットの足元の高さ（C++ 側が持っている角の高さ）
	var corners: PackedFloat32Array = ground_corners(r2)
	if not corners.is_empty():
		batcher.set_ground_rect(r2.position.x, r2.position.y, r2.size.x, r2.size.y, corners)
	elif r2.has_area():
		push_error("足場の更新範囲と地図の寸法が一致しません")
	var object_track_changed: bool = restrict_object_atlas and sim.gimmicks.object_track_changed
	if object_track_changed:
		sim.gimmicks.object_track_changed = false
	var register_in_window := false
	if object_track_changed and not batch_has_all_objects():
		# 台本で箱に変わったとき、設置時の高さ・向きに合う絵を作る。
		rebuild_batch()
	elif defer_registration and _terrain_windowed and not renderer.fixed_decos and not _terrain_window.encloses(cull_rect):
		register_in_window = true
	else:
		_add_statics()
	if minimap != null:
		minimap.update_cells(r2)
	if show_grid:
		_grid_layer.queue_redraw()
	if sign_layer != null: sign_layer.queue_redraw()
	# 背景と深度の絵の、変わった四角だけを描き直す
	var visible_patch := _patch_rect.intersection(_terrain_window) if _terrain_windowed else _patch_rect
	if visible_patch.has_area():
		_bg_patch.show_rect(visible_patch, _terrain_window.position)
		_bg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_flush_break_depth(visible_patch)
	_patch_rect = Rect2()
	patch_ms = (Time.get_ticks_usec() - t0) / 1000.0
	patch_count += 1
	last_info = "マス %d 範囲 %s 地形の作り直し %.1f ms 四角 %s" % [cells.size(), r2, t_upd, _bg_patch.size]
	return register_in_window


# 四角 rect（背景の絵の座標）に重なるマスだけを、全体を描くときと同じ順番（外周 → 地図、奥から手前）で描く（C++）
func draw_patch(canvas: CanvasItem, rect: Rect2, depth: bool) -> void:
	renderer.draw_rect(canvas, rect, off, depth)


func on_unit_awakening(unit: int) -> void:
	_rig_view.unit_transformed(self, unit)


# 足した型の絵（兵種の絵とモーションの部品）をアトラスへ入れ直す。開始時に無かった技の種類の弾・粒子の層は作らない。
func _on_types_added(_first: int, _count: int) -> void:
	if batcher != null and sim != null:
		rebuild_batch()


func on_step() -> void:
	batcher.consume_events()
	_rig_view.on_step(sim)
	if _beam_layer != null:
		var beams := _beam_layer.on_step()
		if _beam_particles != null:
			_beam_particles.on_step(beams)
	if _area_burst_layer != null and (sim.area_pulses_enabled or sim.homing_splash_enabled):
		_area_burst_layer.on_step()
	if _area_burst_particles != null:
		var pulses := PackedFloat32Array()
		if _area_particle_pulses:
			pulses = sim.native.get_area_burst_pulses()
		_area_burst_particles.on_step(pulses)
	if _heal_layer != null:
		_heal_layer.on_step()
	if _muzzle_layer != null or _projectile_particles != null:
		var launches := PackedFloat32Array()
		if _muzzle_layer != null or _projectile_particle_launches:
			launches = sim.native.get_projectile_launches()
		if _muzzle_layer != null:
			_muzzle_layer.on_step(launches)
		if _projectile_particles != null:
			_projectile_particles.on_step(launches if _projectile_particle_launches else PackedFloat32Array())
	if _ground_skill_particles != null:
		var fields := PackedFloat32Array()
		if _ground_skill_particles.wants_start_notifications():
			_ground_field_layer.refresh()
			fields = _ground_field_layer.fields
		var channels := PackedByteArray()
		if not fields.is_empty() and _ground_skill_particles.has_derived_starts():
			if sim.native.has_method(&"get_ground_field_channels"):
				channels = sim.native.get_ground_field_channels()
			else:
				channels = sim.native.get_ground_field_range_ends()
		var option_slots := PackedInt32Array()
		if not fields.is_empty() and _ground_skill_particles.has_derived_starts() and sim.native.has_method(&"get_ground_field_slots"):
			option_slots = sim.native.get_ground_field_slots()
		var chain_slots := PackedInt32Array()
		if not fields.is_empty() and _ground_skill_particles.has_chain_presets():
			chain_slots = sim.native.get_ground_field_chain_slots()
		_ground_skill_particles.on_step(fields, channels, option_slots, chain_slots)
	if _summon_skill_particles != null:
		var casts := PackedFloat32Array()
		if _summon_skill_particles.wants_start_notifications():
			casts = sim.native.get_summon_casts()
		_summon_skill_particles.on_step(casts)
	if _fixed_strike_particles != null:
		var strikes := PackedFloat32Array()
		if _fixed_strike_particles.wants_start_notifications():
			strikes = sim.native.get_fixed_strikes()
		_fixed_strike_particles.on_step(strikes)


# コマが切り替わった時だけ、物を既存の奥行き順に並べ直す。最終コマは再生終了後も ob_key が選ぶ。
# 地面の変更は破壊通知側で処理する。途中の絵は draw_object_depth と同じ画像範囲だけを更新。
func _mark_break_depth(ob: Dictionary) -> void:
	var key := ob_key(ob)
	var image: Image = _obj_img.get(key)
	if image == null and not ob.def.has("block") and String(ob.get("state","")) in ["","normal"]:
		image = ob.def.get("_img")
	if image == null or image.is_empty(): return
	var p := _object_render_anchor(ob)
	var at := world(p.x,p.y,renderer.ground_at(p.x,p.y)+float(ob.base)+float(sim.map.object_lift(ob))) - batcher_foot(key,ob.def)
	var bounds := Rect2(at.floor(),Vector2(image.get_size())+Vector2.ONE).grow(2)
	# 左右の画面外で同時に壊れても、間の画面全域を更新しない。移動後の新しい窓は別途全描画。
	if _terrain_windowed:
		bounds = bounds.intersection(_terrain_window)
		if not bounds.has_area(): return
	_break_depth = _break_depth.merge(bounds) if _break_depth.has_area() else bounds


func _advance_breaks(delta: float) -> bool:
	var changed := false
	for i in range(_break_plays.size()-1,-1,-1):
		var play: Dictionary = _break_plays[i]
		play.elapsed += delta
		var last: int = play.clip.frames.size()-1
		var frame := mini(floori(play.elapsed*play.clip.fps),last)
		var redraw := false
		if frame != play.frame or frame == last:
			var props: Dictionary = sim.map.obj_props(play.ob)
			redraw = not props.get("passable",true) or props.get("walkable",false)
			if redraw: _mark_break_depth(play.ob)
		if frame != play.frame:
			_break_frame_events(play, play.frame, frame)
			play.frame = frame
			changed = true
		if frame == last:
			_break_plays.remove_at(i)
			changed = true
		if redraw: _mark_break_depth(play.ob)
	return changed


# 壊れる動きのコマに付けた音・エフェクト（定義の break_events [{"frame", "sound", "effect"}]）。from より後〜to までのコマのものを出す
func _break_frame_events(play: Dictionary, from: int, to: int) -> void:
	var events: Variant = play.get("events")
	if not events is Array: return
	for e: Variant in events:
		if not e is Dictionary: continue
		var f := int(e.get("frame", -1))
		if f <= from or f > to: continue
		if String(e.get("sound", "")) != "" and get_node_or_null("/root/Audio") != null:
			get_node("/root/Audio").se(String(e.sound))
		if String(e.get("effect", "")) in ["smoke", "fire"]:
			var p := _object_render_anchor(play.ob)
			var probe := {"def": {"cells": [[0, 0]]}, "x": p.x - 0.5, "y": p.y - 0.5, "dx": 0.0, "dy": 0.0, "base": float(play.ob.get("base", 0))}
			var made := _make_fire(probe)
			if String(e.effect) == "smoke": (made[0] as Node).queue_free()
			for n in made:
				if is_instance_valid(n): (n as GPUParticles2D).one_shot = true
			get_tree().create_timer(3.0).timeout.connect(func() -> void:
				for n in made:
					if is_instance_valid(n): n.queue_free())


# ループする物のコマが変わったか（変わった刻みだけ、動かない物を入れ直す）
func _advance_loops() -> bool:
	if _loop_clips.is_empty(): return false
	var sig := PackedInt32Array()
	# 通常向きの静止物には状態別・向き別の連番探索が不要。壊れた物と子の飾りは従来通り。
	var blank := _loop_clips.has("")
	for ob: Dictionary in sim.map.objects:
		if not blank and not ob.def.has("anim") and int(ob.get("dir",0)) == 0:
			var state := String(ob.get("state",""))
			if state == "" or state == "normal": continue
		if object_loop_active(ob):
			sig.append(_loop_frame(ob))
	for child: Dictionary in sim.map.child_objects:   # 子の物（風車の羽・旗など）も動かす
		if object_loop_active(child):
			sig.append(_loop_frame(child))
	if sig == _loop_sig: return false
	_loop_sig = sig
	return true


func advance(delta: float) -> void:
	var children_changed: bool = not sim.map.child_objects.is_empty() and (darkness >= ObjectChildren.NIGHT) != _children_night
	children_changed = _looks_changed() or children_changed
	var rebuild_statics := false
	var shaken := _advance_shakes(delta)
	if _advance_breaks(delta) or _advance_loops() or _scenery_state_dirty or children_changed or shaken:
		_index_break_plays()
		var frames_only := not _scenery_state_dirty and not children_changed and not shaken
		_scenery_state_dirty = false
		if frames_only and _pending_cells.is_empty() and _frame_ready and not _frame_rows.is_empty() and (not _terrain_windowed or _terrain_window.encloses(cull_rect)):
			_frame_slots.resize(sim.map.objects.size()+sim.map.child_objects.size())
			_frame_slots.fill(-1)
		if not batch_has_all_objects(): rebuild_batch()
		# 地形の更新でも静物を再登録する。移動時は新しい描画窓だけに登録する。
		elif _pending_cells.is_empty(): rebuild_statics = not frames_only or not _patch_frames()
		_frame_slots.clear()
	if _apply_terrain_changes(true): rebuild_statics = true
	_update_terrain_window(rebuild_statics)
	_break_at.clear()
	_sync_effect_wind()
	_leaf_update(delta)
	_glints.advance(delta)
	if _festival != null:
		_festival.area = cull_rect
		_festival.advance(0.0 if get_parent() != null and get_parent().get("paused") == true else delta, _effect_wind)
	_ambient.sync(self,0,get_viewport_rect(),false,depth_tex)
	if _weather_art != null: _weather_art.sync(delta)
	anim_time += delta
	if object_lights != null: object_lights.update_lights(darkness, anim_time)
	_sync_child_effects()
	_hp_layer.queue_redraw()
	if _status_layer != null:
		_status_layer.queue_redraw()
	if _homing_layer != null:
		_homing_layer.refresh()
	if _piercing_layer != null:
		_piercing_layer.refresh()
	if _classic_layer != null:
		_classic_layer.refresh()
	if _beam_layer != null:
		_beam_layer.advance(delta)
	if _beam_particles != null:
		_beam_particles.advance(delta)
	if _projectile_particles != null:
		_projectile_particles.advance(delta)
	if _ground_skill_particles != null:
		_ground_skill_particles.advance(delta)
	if _summon_skill_particles != null:
		_summon_skill_particles.advance(delta)
	if _fixed_strike_particles != null:
		_fixed_strike_particles.advance(delta)
	if _area_burst_particles != null:
		_area_burst_particles.advance(delta)
	if _ricochet_layer != null:
		_ricochet_layer.refresh()
	if _chain_layer != null:
		_chain_layer.refresh()
	if _volley_layer != null:
		_volley_layer.refresh()
	if _heal_layer != null:
		_heal_layer.advance(delta)
	if _line_layer != null:
		_line_layer.advance(delta)
	if _area_burst_layer != null:
		_area_burst_layer.refresh()
	if _ground_field_layer != null:
		_ground_field_layer.refresh()
	# 描く物を C++ で集めて、MultiMesh に詰める
	var sel := PackedInt32Array()
	for sid in selected:
		sel.append(sid)
	batcher.set_selected(sel)
	batcher.set_all_bars(show_zones)
	var t0 := Time.get_ticks_usec()
	# 本体は描画時に確保した最大件数ぶんを毎回送る。物を消した後も同じ大きさで受け取る。
	_rig_view.update(self, delta)
	if _muzzle_layer != null:
		_muzzle_layer.attach_new()
	var sprite_count: int = batcher.capacity()
	var bar_count: int = batcher.bar_capacity()
	if _sprite_mm.instance_count < sprite_count:
		_sprite_mm.instance_count = sprite_count
	if _bar_mm.instance_count < bar_count:
		_bar_mm.instance_count = bar_count
	batcher.update(cull_rect, delta, _sprite_mm.get_rid(), _bar_mm.get_rid())
	if _reflections != null: _reflections.sync(delta)
	_update_reveal()
	sprite_ms = sprite_ms * 0.9 + (Time.get_ticks_usec() - t0) / 1000.0 * 0.1


# ユニット i の足元の画面上の位置（飛ぶユニットは少し浮かせる）
func foot_of(i: int) -> Vector2:
	return project_foot(sim.pos[i], i)


# 発射済みの演出も、発射地点からユニットと同じ高さで投影する。
func project_foot(p: Vector2, i: int) -> Vector2:
	var lift := 14.0 if sim.fly[i] == 1 else 0.0
	# 兵本体の ground_corners と同じ床に選択印・状態表示を置く。
	var cell := Vector2i(floori(p.x), floori(p.y))
	var m = sim.map
	if m.in_bounds(cell):
		var at: int = m.idx(cell)
		if at < m.obj_add.size() and m.obj_add[at] > 0:
			if _has_under_deck:
				if _foot_tick != sim.tick or _foot_layers.size() != sim.pos.size():
					_foot_layers = sim.native.get_unit_layers()
					_foot_tick = sim.tick
				if i < _foot_layers.size() and _foot_layers[i] == 2:
					return world(p.x, p.y, m.heights[at]) - Vector2(0, lift)
			return world(p.x, p.y, m.surface_at(at)) - Vector2(0, lift)
	return world(p.x, p.y, renderer.ground_at(p.x, p.y)) - Vector2(0, lift)


func body_center(i: int) -> Vector2:
	var chip: Dictionary = sim.types[sim.utype[i]]["chip"]
	return foot_of(i) - Vector2(0, float(chip["h"]) * 0.45)


# 状態異常の見た目を、画面の中のユニットぶん描く。効果に "visual" が無い戦闘では、すぐ戻る。
func draw_status_visuals(node: Node2D) -> void:
	if _status_visuals_for != sim.effect_names.size():
		_status_visuals_for = sim.effect_names.size()
		_status_visuals.clear()
		for b in sim.effect_names.size():
			var kind := String(effect_defs.get(sim.effect_names[b], {}).get("visual", ""))
			if kind == "stone" and _stone_textured:
				continue   # 石の絵に差し替えて描くので、重ね描きは要らない
			if not kind.is_empty() and StatusVisual.has_kind(kind):
				_status_visuals[b] = kind
		_status_visuals_mask = 0
		for b: int in _status_visuals:
			_status_visuals_mask |= 1 << b
	if _status_visuals_mask == 0:
		return
	var cull: Rect2 = cull_rect
	for i in sim.n:
		if sim.alive[i] == 0 or (sim.eff[i] & _status_visuals_mask) == 0:
			continue
		var foot := foot_of(i)
		if not cull.has_point(foot):
			continue
		var chip: Dictionary = sim.types[sim.utype[i]]["chip"]
		var h := float(chip.get("h", 24))
		var w := float(chip.get("w", 16))
		var f := foot - node.position
		var c := {"foot": f, "body": f - Vector2(0, h * 0.45), "head": f - Vector2(0, h + 2.0), "w": w, "h": h,
			"t": anim_time, "seed": fposmod(float(i) * 0.6180339, 1.0), "color": Color.WHITE}
		for b: int in _status_visuals:
			if sim.eff[i] & (1 << b):
				c["color"] = effect_color(String(sim.effect_names[b]))
				StatusVisual.draw(node, _status_visuals[b], c)


func draw_effects(node: Node2D, i: int) -> void:
	var chip: Dictionary = sim.types[sim.utype[i]]["chip"]
	var foot := foot_of(i) - node.position
	var tl := foot - Vector2(float(chip.get("foot_x", 0)), float(chip.get("foot_y", 0)))
	var bits: int = sim.eff[i]
	var names: Array = []
	for b in sim.effect_names.size():
		if bits & (1 << b):
			names.append(sim.effect_names[b])
	for k in names.size():
		var p := Vector2(foot.x - (names.size() - 1) * 2.5 + k * 5.0, tl.y - 8)
		node.draw_circle(p, 2.2, Color(0, 0, 0, 0.7))
		node.draw_circle(p, 1.6, effect_color(String(names[k])))
