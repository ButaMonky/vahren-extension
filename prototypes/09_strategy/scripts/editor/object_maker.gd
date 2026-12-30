# 「物を作る」タブ。素材ライブラリの世界ごとに、物（木・家・城壁など）の中身を作る・直す。
#   左：物の一覧（分類ごと・検索）と 新規・複製・削除
#   真ん中：下見（足元のマスと高さ、物の絵）
#   右：中身（名前・分類・絵・足元の点・足元の形・高さ・足場・通れるか・向き・体力・景観物・壊れた後・壊れる動き）と検査
#   下見の上の「通常・壊れかけ・燃える・壊れた」で、戦闘での姿（差し替え先・通れるか・高さ）を確かめる
#   下書きの変更は Ctrl+Z / Ctrl+Y（Ctrl+Shift+Z）で戻せる（文字の欄の中は欄の取り消し）
# 保存先は <素材ライブラリ>/<世界>/library.json の "objects"。同じ ID なら後の世界が勝つ（library.gd と同じ）。
# 地図のマスには描き込まない。保存すると地図の物の定義を読み直す。
extends VBoxContainer

const CombatSection := preload("res://scripts/editor/object_maker_combat.gd")
const Signs := preload("res://scripts/object_signs.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const Look := preload("res://scripts/object_look.gd")
const SpriteTools := preload("res://scripts/editor/object_maker_sprite.gd")
const Manage := preload("res://scripts/editor/object_maker_library.gd")
const ChildrenSection := preload("res://scripts/editor/object_maker_children.gd")
const LookSection := preload("res://scripts/editor/object_maker_look.gd")
const SheetTools := preload("res://scripts/editor/object_maker_sheet.gd")
const RenderCheck := preload("res://scripts/object_render_check.gd")
const ObjectEffects := preload("res://scripts/object_effects.gd")
const ObjectTrial := preload("res://scripts/editor/object_trial.gd")
const StatesSection := preload("res://scripts/editor/object_maker_states.gd")
const Library := preload("res://scripts/library.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const FrameClipEditor := preload("frame_clip_editor.gd")
const Structures := preload("res://scripts/structures.gd")
const BlockArt := preload("res://scripts/block_art.gd")
const DecalArt := preload("res://scripts/decal_art.gd")
const Check := preload("object_maker_check.gd")
const ObjectUnder := preload("res://scripts/object_under.gd")   # 下をくぐれる物（#49）
const UnitStats := preload("res://scripts/unit_stats.gd")
const Lights := preload("res://scripts/object_lights.gd")
const BulkImport := preload("object_bulk_import.gd")
const Audit := preload("object_library_audit.gd")
const GRID := 8

var editor
var root := Library.ROOT
var world := "共通"
var selected_id := ""
var draft: Dictionary = {}
var _original: Dictionary = {}
var _new := false
var _source_id := ""            # 複製した元（絵の下見に使う）
var _library: Dictionary = {}   # 開いている世界の library.json
var _worlds := OptionButton.new()
var _search := LineEdit.new()
var _tree := Tree.new()
var _form := VBoxContainer.new()
var _preview := ObjectPreview.new()
var _message := Label.new()
var _save := Button.new()
var _delete := ConfirmationDialog.new()
var _discard := ConfirmationDialog.new()
var _image_dialog := FileDialog.new()
var _link_dialog := FileDialog.new()
var _link_target := 0
var _next := Callable()
var _rebuilding := false
var _checks := VBoxContainer.new()
var _undo_button := Button.new()
var _redo_button := Button.new()
var _undo: Array = []           # 下書きの前の姿（古い順）
var _redo: Array = []
var _snapshot: Dictionary = {}  # 直前に確定した下書き（その場で書き換える欄があっても前の姿を残す）
var _last_key := ""
var _last_time := 0
var _clip_ids := {}             # コマ送り素材の ID（検査用。開くたびに読み直す）
var _state_textures := {}       # 状態ごとの下見の絵 [絵, 足元]
var _foot_fields: Array = []    # 足元の点の欄 [横, 縦]（ドラッグ中に値だけ合わせる）
var _attributes := {}           # 属性の一覧（耐性の欄。開いて最初に読む）
var _folder_dialog := FileDialog.new()
var _bulk_confirm := ConfirmationDialog.new()
var _bulk_plan: Array[Dictionary] = []
var _audit_window := AcceptDialog.new()
var _audit_tree := Tree.new()
var _audit_summary := Label.new()
var _report_dialog := FileDialog.new()
var _last_audit := {}
var _usage: Variant = null      # 物の ID → 使っている地図（開くたびに作り直す）
var states_section              # 状態ごとの姿と移り変わりの図（object_maker_states.gd）
var children_section            # 子の物とエフェクト（object_maker_children.gd）
var look_section                # 見た目の場面（カットエディターで作る。object_maker_look.gd）
var sheet_tools                 # 格子のシートを分けてコマ送りにする（object_maker_sheet.gd）
var _render_image: Array = [null, null]   # [下見の絵, その Image]（表示の検査用）
var sprite_tools                # 絵の道具（object_maker_sprite.gd）
var combat_section              # 戦いの欄と看板の文字（object_maker_combat.gd）
var visible_ids: Array = []     # 一覧に今出ている物（検索に当たった物）。まとめて変えるときの対象
var _bulk_edit := ConfirmationDialog.new()
var _recovery := ConfirmationDialog.new()
var _recovered := {}
var _last_autosave := 0
var _trial_dialog := ConfirmationDialog.new()
var trial_options := ObjectTrial.defaults()   # 試しの戦場の選び（開いている間は覚えておく）
var _trial_hint: Label   # 試しの戦場の、選んでいる物に合わせた案内（火をつけられない・下をくぐれる橋）


# 足元のマスと高さ、物の絵を斜めから見た形で描く。state の姿（差し替え先・壊れた絵・通れるか）で描く。
# 通常の姿のとき、絵をドラッグするか矢印キーで足元の点を動かせる。
# 見た目の場面の光の絵を、戦闘と同じく足し算で下見に重ねる
class GlowOverlay extends Node2D:
	var tex: Texture2D
	var rect := Rect2()

	func _init() -> void:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = mat

	func show_glow(t: Texture2D, r: Rect2) -> void:
		if t == tex and r == rect: return
		tex = t
		rect = r
		queue_redraw()

	func _draw() -> void:
		if tex != null: draw_texture_rect(tex, rect, false)


class ObjectPreview extends Control:
	var maker
	var state := "normal"
	const CELL := Vector2(32, 16)
	var Z := 3.0   # 下見の拡大（絵の道具の＋－で変える）
	var _sign_textures := {}   # 看板の絵の鍵 → 絵
	var _dragging := false
	var _rest := Vector2.ZERO
	var _glow_overlay := GlowOverlay.new()   # 光の絵を足し算で描く子

	func _init() -> void:
		focus_mode = Control.FOCUS_CLICK
		add_child(_glow_overlay)

	func origin() -> Vector2:
		return Vector2(size.x * 0.5, size.y * 0.35)

	func anchor_point(def: Dictionary) -> Vector2:
		var an: Array = def.get("anchor", [0.5, 0.5])
		var ax := float(an[0])
		var ay := float(an[1])
		return origin() + Vector2((ax - ay) * CELL.x * 0.5, (ax + ay) * CELL.y * 0.5) * Z

	func _draw() -> void:
		if maker == null or maker.draft.is_empty(): return
		var sp = maker.sprite_tools
		if sp.background == "checker":
			for y in range(0, int(size.y), 12):
				for x in range(0, int(size.x), 12):
					draw_rect(Rect2(x, y, 12, 12), sp.background_color(Vector2i(x, y)))
		else:
			draw_rect(Rect2(Vector2.ZERO, size), sp.background_color(Vector2i.ZERO))
		var view: Dictionary = maker.state_view(state)
		var def: Dictionary = view.def
		var cells: Array = def.get("cells", [[0, 0]])
		var filled := {}
		for c in cells: filled[Vector2i(int(c[0]), int(c[1]))] = true
		# 足場は青（数字は足場の高さ）、通れるは緑、通れないは赤。触れない物は灰色
		var colors := {"walk": Color("#5f8fc0"), "pass": Color("#7cb06a"), "block": Color("#b0584f")}
		var kinds: Dictionary = maker.Check.cell_kinds(def, view)
		var o := origin()
		var font := get_theme_default_font()
		for y in maker.GRID:
			for x in maker.GRID:
				var p := o + Vector2((x - y) * CELL.x * 0.5, (x + y) * CELL.y * 0.5) * Z
				var pts := PackedVector2Array([p, p + Vector2(CELL.x * 0.5, CELL.y * 0.5) * Z, p + Vector2(0, CELL.y) * Z, p + Vector2(-CELL.x * 0.5, CELL.y * 0.5) * Z])
				var at := Vector2i(x, y)
				var fill := Color("#3d4a3a")
				if filled.has(at):
					fill = Color("#5b6470") if def.get("ghost", false) else colors.get(kinds.get(at, ["pass", 0])[0], Color("#7cb06a"))
				draw_colored_polygon(pts, fill)
				pts.append(pts[0])
				draw_polyline(pts, Color(0, 0, 0, 0.35), 1.0)
				if filled.has(at) and not def.get("ghost", false) and kinds.get(at, ["", 0])[0] == "walk":
					draw_string(font, p + Vector2(-8, CELL.y * 0.5 * Z + 6), str(kinds[at][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		var anchor := anchor_point(def)
		var tex: Texture2D = view.texture
		if tex != null:
			var foot: Vector2 = view.foot
			draw_texture_rect(tex, Rect2(anchor - foot * Z, tex.get_size() * Z), false)
			# 見た目の場面の光の絵（加算のレイヤー）：戦闘と同じく足し算で重ねる
			var glow: Texture2D = maker.glow_texture() if view.state == "normal" else null
			_glow_overlay.show_glow(glow, Rect2(anchor - foot * Z, tex.get_size() * Z))
		else:
			_glow_overlay.show_glow(null, Rect2())
		# 看板の文字
		var sign_def: Dictionary = maker.Signs.sign_of(def, {"dir": maker.sprite_tools.dir})
		if not sign_def.is_empty() and not view.state in ["broken", "burnt"]:
			# 戦闘と同じ看板の絵を、同じ位置に描く（下見と戦闘の文字をそろえる）
			var sart: Array = maker.Signs.image_of(sign_def)
			var skey: String = maker.Signs.key_of(sign_def)
			if not _sign_textures.has(skey): _sign_textures[skey] = ImageTexture.create_from_image(sart[0])
			var stex: Texture2D = _sign_textures[skey]
			draw_texture_rect(stex, Rect2(anchor + ((sign_def.offset as Vector2) - (sart[1] as Vector2)) * Z, stex.get_size() * Z), false)
		# 兵の大きさの目安（隣のマスに、兵の背丈くらいの人の形）
		if sp.show_soldier:
			var sp_at := anchor + Vector2(CELL.x * 1.0, CELL.y * 1.0) * Z
			var body := Rect2(sp_at + Vector2(-5, -30) * Z, Vector2(10, 22) * Z)
			draw_rect(body, Color(0.24, 0.48, 0.88, 0.85))
			draw_circle(sp_at + Vector2(0, -34) * Z, 5.0 * Z, Color(0.95, 0.82, 0.68, 0.9))
			draw_line(sp_at + Vector2(-3, -8) * Z, sp_at + Vector2(-3, 0) * Z, Color(0.2, 0.2, 0.25), 2.0 * Z)
			draw_line(sp_at + Vector2(3, -8) * Z, sp_at + Vector2(3, 0) * Z, Color(0.2, 0.2, 0.25), 2.0 * Z)
		# 状態を並べて見る（下の帯に、通常・壊れかけ・燃える・壊れた・燃え尽きた の小さな絵）
		if sp.show_strip:
			var x0 := 12.0
			for st: String in maker.Check.STATES:
				var v: Dictionary = maker.state_view(st)
				var t: Texture2D = v.texture
				var box := Rect2(Vector2(x0, size.y - 120), Vector2(80, 80))
				draw_rect(box, Color(0, 0, 0, 0.35))
				if t != null:
					var k := minf(76.0 / t.get_width(), 76.0 / t.get_height())
					var sz := t.get_size() * minf(k, 2.0)
					draw_texture_rect(t, Rect2(box.position + (box.size - sz) * 0.5, sz), false)
				draw_string(font, box.position + Vector2(2, 94), maker.Check.STATE_NAMES[st], HORIZONTAL_ALIGNMENT_LEFT, 80, 12, Color("#d8dee4"))
				x0 += 88.0
		# 子の物（いつも出る子は濃く、条件つきの子は薄く）と粒の子の印。粒の子は戦闘と同じ粒を動かして見せる
		var fx_items: Array = []
		for item: Dictionary in maker.children_section.preview_items(state, CELL):
			if item.has("spec"): fx_items.append([anchor + (item.offset as Vector2) * Z, item.spec])
			var at: Vector2 = anchor + (item.offset as Vector2) * Z
			var tint := Color(1, 1, 1, 1.0 if item.when == "always" else 0.55)
			if item.has("texture"):
				var ct: Texture2D = item.texture
				draw_texture_rect(ct, Rect2(at - (item.foot as Vector2) * Z, ct.get_size() * Z), false, tint)
			else:
				var c: Color = {"smoke": Color("#9aa0a6"), "fire": Color("#ff9a40"), "steam": Color("#e8f0ff")}.get(item.effect, Color("#9aa0a6"))
				draw_circle(at, 5.0, Color(c.r, c.g, c.b, tint.a * 0.8))
				draw_string(font, at + Vector2(9, 4), {"smoke": "煙", "fire": "火", "steam": "湯気"}.get(item.effect, "煙"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		var fx_sig := hash([fx_items, Z])
		if fx_sig != _fx_sig:
			_fx_sig = fx_sig
			_sync_fx.call_deferred(fx_items)
		# 明かりのある物は、暗い戦場での照らし方を重ねて見せる（壊れた姿では消える）
		var light: Dictionary = maker.Lights.light_of(def)
		if not light.is_empty() and not view.hidden and not view.state in ["broken", "burnt"]:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.08, 0.45))
			var glow: Texture2D = maker.Lights.glow_texture()
			var px := float(light.radius) * CELL.x * Z
			var c: Color = light.color
			var a: float = float(light.strength)
			var center := anchor - Vector2(0, float(light.height) * Z)
			draw_texture_rect(glow, Rect2(center - Vector2(px, px * 0.6), Vector2(px * 2.0, px * 1.2)), false, Color(c.r, c.g, c.b, a * 0.8))
		if sp.show_render: _draw_render_check(def, view, anchor, font)
		# 足元の点（絵のこの点が置き位置に来る）
		draw_circle(anchor, 4.0, Color("#ffd75e"))
		draw_arc(anchor, 6.0, 0.0, TAU, 16, Color(0, 0, 0, 0.6), 1.5)
		var h := int(view.height)
		var how := "足場" if view.walkable else ("通れる" if view.passable else "通れない")
		if def.get("ghost", false): how = "触れない（見た目だけ）"
		var text := "%s：高さ %d（%d px）・%s・占めるマス %d" % [maker.Check.STATE_NAMES.get(state, ObjectStates.name_of(maker.draft, state)), h, h * 2, how, cells.size()]
		if view.hidden: text += "・壊れると消える（景観物）"
		elif view.id != maker.selected_id: text += "・「%s」に差し替え" % def.get("name", view.id)
		elif state == "burning" and not maker.draft.get("burnable", false): text += "・燃えない物（壊れかけと同じ）"
		elif state != "normal" and int(maker.draft.get("hp", 0)) <= 0: text += "・体力0なので変わらない"
		draw_string(font, Vector2(12, size.y - 16), text, HORIZONTAL_ALIGNMENT_LEFT, maxf(size.x - 24, 1), 18, Color("#d8dee4"))

	# 粒の子（煙・火・湯気）を、戦闘と同じ作り方の粒で下見に出す。置き位置と値が変わったときだけ作り直す
	var _fx_sig := 0
	var _fx_nodes: Array = []

	func _sync_fx(items: Array) -> void:
		for n in _fx_nodes:
			if is_instance_valid(n): n.queue_free()
		_fx_nodes.clear()
		for item: Array in items:
			var holder := Node2D.new()
			holder.position = item[0]
			holder.scale = Vector2(Z, Z)
			add_child(holder)
			maker.ObjectEffects.build(holder, Vector2.ZERO, maker.ObjectEffects.settings(item[1]), 0.5)
			_fx_nodes.append(holder)

	# 表示の検査を重ねる：戦闘の並べ方で、絵のどこがどう描かれるかを見せる（object_render_check.gd と同じ計算）
	#   水色の四角：絵の色のある範囲　赤の線：占めるマスの手前の角（ここより下に出た絵は地面に埋まる）
	#   橙の縦線：占めるマスの左右の端　青のひし形：固い物の前後の基準（奥の角）　白の十字：明かりの位置
	var _used_rects := {}   # 絵 → 色のある範囲

	func _draw_render_check(def: Dictionary, view: Dictionary, anchor: Vector2, font: Font) -> void:
		var g: Dictionary = maker.RenderCheck.geometry(def)
		var foot: Vector2 = view.foot
		var to_screen := func(p: Vector2) -> Vector2: return anchor + (p - foot) * Z
		var tex: Texture2D = view.texture
		if tex != null:
			if not _used_rects.has(tex):
				var img := tex.get_image()
				_used_rects[tex] = img.get_used_rect() if img != null else Rect2i()
			var used: Rect2i = _used_rects[tex]
			if used.has_area():
				var a: Vector2 = to_screen.call(Vector2(used.position))
				draw_rect(Rect2(a, Vector2(used.size) * Z), Color("#5ad1e6"), false, 1.5)
		var front_y: float = anchor.y + (float(g.front) - (g.foot as Vector2).y) * Z
		var lx: float = anchor.x + (float(g.left) - (g.foot as Vector2).x) * Z
		var rx: float = anchor.x + (float(g.right) - (g.foot as Vector2).x) * Z
		draw_line(Vector2(lx - 12, front_y), Vector2(rx + 12, front_y), Color("#ff5a5a"), 1.5)
		draw_line(Vector2(lx, front_y - 120 * Z), Vector2(lx, front_y), Color(1.0, 0.65, 0.2, 0.7), 1.0)
		draw_line(Vector2(rx, front_y - 120 * Z), Vector2(rx, front_y), Color(1.0, 0.65, 0.2, 0.7), 1.0)
		# 固い物は、占めるマスの奥の角を前後の基準にして先に描く（battle_view.gd の solid_box）
		var back := origin() + Vector2.ZERO
		var mn := Vector2i(1 << 20, 1 << 20)
		for c in def.get("cells", [[0, 0]]): mn = mn.min(Vector2i(int(c[0]), int(c[1])))
		if mn.x < 1 << 20:
			back = origin() + Vector2((mn.x - mn.y) * CELL.x * 0.5, (mn.x + mn.y) * CELL.y * 0.5) * Z
			var d := 5.0
			draw_colored_polygon(PackedVector2Array([back + Vector2(0, -d), back + Vector2(d, 0), back + Vector2(0, d), back + Vector2(-d, 0)]), Color("#4a7bd8"))
		var light: Dictionary = maker.Lights.light_of(def)
		if not light.is_empty():
			var lc := anchor - Vector2(0, float(light.height) * Z)
			draw_line(lc - Vector2(6, 0), lc + Vector2(6, 0), Color.WHITE, 2.0)
			draw_line(lc - Vector2(0, 6), lc + Vector2(0, 6), Color.WHITE, 2.0)
		var over: bool = float(g.margin) > maker.RenderCheck.MARGIN_LIMIT + 0.01
		draw_string(font, Vector2(12, 24), "遮蔽の余裕 %.1f（上限 %.0f）" % [float(g.margin), maker.RenderCheck.MARGIN_LIMIT], HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			Color("#ff8a80") if over else Color("#d8dee4"))

	func _gui_input(event: InputEvent) -> void:
		if maker == null: return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and maker.foot_editable():
				_dragging = true
				_rest = Vector2.ZERO
				grab_focus()
			elif not event.pressed and _dragging:
				_dragging = false
				maker.foot_drag_done()
			accept_event()
		elif event is InputEventMouseMotion and _dragging:
			# 絵がマウスについてくるよう、足元の点を逆向きに動かす（1px 単位で、端数は持ち越す）
			_rest -= event.relative / Z
			var whole := Vector2(int(_rest.x), int(_rest.y))
			if whole != Vector2.ZERO:
				_rest -= whole
				maker.move_foot(whole)
			accept_event()
		elif event is InputEventKey and event.pressed and maker.foot_editable():
			var arrows := {KEY_LEFT: Vector2(1, 0), KEY_RIGHT: Vector2(-1, 0), KEY_UP: Vector2(0, 1), KEY_DOWN: Vector2(0, -1)}
			if arrows.has(event.keycode):
				maker.move_foot(arrows[event.keycode] * (8 if event.shift_pressed else 1))
				maker.foot_drag_done()
				accept_event()


func setup(ed) -> void:
	editor = ed
	root = ed.get("object_library_root") if ed.get("object_library_root") != null else Library.ROOT
	name = "ObjectMaker"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(ed.make_label("素材の世界"))
	_worlds.name = "ObjectMakerWorld"
	bar.add_child(_worlds)
	_worlds.item_selected.connect(func(i): _leave(func(): _load_world(_worlds.get_item_text(i))))
	var bulk := Button.new()
	bulk.name = "ObjectMakerBulkImport"
	bulk.text = "フォルダから一括取り込み…"
	bulk.tooltip_text = "フォルダ（下のフォルダも）の PNG をまとめてこの世界の物にします。同じ名前の .json があれば定義の欄として重ねます"
	bulk.pressed.connect(func(): _folder_dialog.popup_centered_ratio(0.6))
	bar.add_child(bulk)
	var audit := Button.new()
	audit.name = "ObjectMakerAudit"
	audit.text = "全部を検査"
	audit.tooltip_text = "全部の世界の物を調べます（絵の不足・見切れ・足元の点・ID の重なり・参照切れ・使っていない物）"
	audit.pressed.connect(run_audit)
	bar.add_child(audit)
	var trial := Button.new()
	trial.name = "ObjectMakerTrial"
	trial.text = "試しの戦場で見る…"
	trial.tooltip_text = "編集中の物（保存前でも）を小さな戦場に置き、本物の戦闘画面で兵を歩かせ、壊し方・燃え方・夜の明かり・描く順・弓兵の撃ち合い・橋の上と下を確かめます"
	trial.pressed.connect(open_trial_dialog)
	bar.add_child(trial)
	_build_trial_dialog()
	_folder_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_folder_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_folder_dialog.title = "取り込むフォルダを選ぶ"
	_folder_dialog.dir_selected.connect(plan_bulk_import)
	add_child(_folder_dialog)
	_bulk_confirm.name = "ObjectMakerBulkConfirm"
	_bulk_confirm.title = "一括取り込み"
	_bulk_confirm.ok_button_text = "取り込む"
	_bulk_confirm.confirmed.connect(apply_bulk_import)
	add_child(_bulk_confirm)
	_audit_window.name = "ObjectMakerAuditWindow"
	_audit_window.title = "物の一括検査"
	_audit_window.ok_button_text = "閉じる"
	_audit_window.min_size = Vector2i(900, 560)
	var audit_box := VBoxContainer.new()
	_audit_window.add_child(audit_box)
	_audit_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	audit_box.add_child(_audit_summary)
	_audit_tree.name = "ObjectMakerAuditList"
	_audit_tree.columns = 4
	_audit_tree.hide_root = true
	_audit_tree.column_titles_visible = true
	for i in 4: _audit_tree.set_column_title(i, ["種類", "物", "世界", "内容"][i])
	_audit_tree.set_column_expand(3, true)
	_audit_tree.set_column_custom_minimum_width(1, 180)
	_audit_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_audit_tree.custom_minimum_size = Vector2(860, 440)
	_audit_tree.item_activated.connect(func():
		var it := _audit_tree.get_selected()
		if it != null and String(it.get_metadata(0)) != "":
			_audit_window.hide()
			_leave(func(): open_record(String(it.get_metadata(0)))))
	audit_box.add_child(_audit_tree)
	var save_report := Button.new()
	save_report.name = "ObjectMakerAuditSave"
	save_report.text = "報告を書き出す…"
	save_report.pressed.connect(func(): _report_dialog.popup_centered_ratio(0.6))
	audit_box.add_child(save_report)
	add_child(_audit_window)
	_report_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_report_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_report_dialog.filters = PackedStringArray(["*.md ; Markdown"])
	_report_dialog.current_file = "物の検査.md"
	_report_dialog.file_selected.connect(func(path: String):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(Audit.markdown(_last_audit))
			_message.text = "検査の報告を書き出しました：" + path)
	add_child(_report_dialog)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 240
	columns.add_child(list)
	_search.name = "ObjectMakerSearch"
	_search.placeholder_text = "名前・分類・ID・タグ（#木）・★で検索"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t): _rebuild_tree())
	list.add_child(_search)
	_tree.name = "ObjectMakerList"
	_tree.hide_root = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_selected.connect(_tree_chosen)
	list.add_child(_tree)
	var manage := HFlowContainer.new()
	list.add_child(manage)
	var fav := Button.new()
	fav.name = "ObjectMakerFavorite"
	fav.text = "★ お気に入り"
	fav.tooltip_text = "開いている物をお気に入りにする・外す（このパソコンだけに覚えます）"
	fav.pressed.connect(toggle_favorite)
	manage.add_child(fav)
	var bulk_edit := Button.new()
	bulk_edit.name = "ObjectMakerBulkEdit"
	bulk_edit.text = "見えている物をまとめて変える…"
	bulk_edit.tooltip_text = "一覧に出ている物（検索に当たった物）の分類・タグ・出どころ・ライセンスをまとめて変えます"
	bulk_edit.pressed.connect(func(): _bulk_edit.popup_centered(Vector2i(460, 260)))
	manage.add_child(bulk_edit)
	_build_bulk_edit()
	_recovery.name = "ObjectMakerRecovery"
	_recovery.title = "保存していない下書き"
	_recovery.ok_button_text = "下書きを戻す"
	_recovery.cancel_button_text = "捨てる"
	_recovery.confirmed.connect(restore_recovery)
	_recovery.canceled.connect(Manage.clear_recovery)
	add_child(_recovery)
	var actions := HFlowContainer.new()
	list.add_child(actions)
	for spec in [["新規", "New", new_object], ["複製", "Duplicate", duplicate_object], ["削除", "Delete", request_delete]]:
		var b := Button.new()
		b.name = "ObjectMaker" + spec[1]
		b.text = spec[0]
		b.pressed.connect(spec[2])
		actions.add_child(b)
	_undo_button.name = "ObjectMakerUndo"
	_undo_button.text = "元に戻す"
	_undo_button.tooltip_text = "下書きの変更を一つ戻します（Ctrl+Z）"
	_undo_button.pressed.connect(undo)
	actions.add_child(_undo_button)
	_redo_button.name = "ObjectMakerRedo"
	_redo_button.text = "やり直し"
	_redo_button.tooltip_text = "戻した変更をやり直します（Ctrl+Y）"
	_redo_button.pressed.connect(redo)
	actions.add_child(_redo_button)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(center)
	var states := HBoxContainer.new()
	states.add_child(ed.make_label("下見の状態"))
	var group := ButtonGroup.new()
	for st: String in Check.STATES:
		var sb := Button.new()
		sb.name = "ObjectMakerState_" + st
		sb.text = Check.STATE_NAMES[st]
		sb.toggle_mode = true
		sb.button_group = group
		sb.button_pressed = st == "normal"
		sb.tooltip_text = "戦闘で%sになったときの姿・通れるか・高さを下見します" % Check.STATE_NAMES[st]
		sb.pressed.connect(show_state.bind(st))
		states.add_child(sb)
	center.add_child(states)
	sprite_tools = SpriteTools.new(self)
	center.add_child(sprite_tools.toolbar())
	_preview.name = "ObjectMakerPreview"
	_preview.maker = self
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(420, 360)
	_preview.tooltip_text = "絵をドラッグするか、押してから矢印キー（Shift で 8px）で足元の点を動かせます"
	center.add_child(_preview)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 340
	columns.add_child(right)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_form.name = "ObjectMakerForm"
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_form)
	_checks.name = "ObjectMakerChecks"
	right.add_child(_checks)
	_save.name = "ObjectMakerSave"
	_save.text = "この世界に保存"
	_save.pressed.connect(save_current)
	right.add_child(_save)
	_message.name = "ObjectMakerMessage"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_message)
	_delete.name = "ObjectMakerDeleteConfirm"
	_delete.title = "物を削除"
	_delete.confirmed.connect(_delete_confirmed)
	add_child(_delete)
	_discard.title = "未保存の変更"
	_discard.dialog_text = "この下書きの変更を破棄しますか？"
	_discard.ok_button_text = "破棄して続ける"
	_discard.confirmed.connect(func():
		Manage.clear_recovery()
		var action := _next
		_next = Callable()
		_original = draft.duplicate(true)
		if action.is_valid(): action.call())
	add_child(_discard)
	_image_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_image_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_image_dialog.filters = PackedStringArray(["*.png ; PNG 画像"])
	_image_dialog.title = "物の絵を選ぶ"
	_image_dialog.file_selected.connect(import_image)
	add_child(_image_dialog)
	_link_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_link_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_link_dialog.filters = PackedStringArray(["*.png ; PNG 画像"])
	_link_dialog.title = "つながり方ごとの絵を選ぶ"
	_link_dialog.file_selected.connect(func(path: String): import_link_image(_link_target, path))
	add_child(_link_dialog)
	states_section = StatesSection.new(self)
	children_section = ChildrenSection.new(self)
	look_section = LookSection.new(self)
	sheet_tools = SheetTools.new(self)
	sheet_tools.build()
	combat_section = CombatSection.new(self)


# モードのタブから開く。前に開いていた世界と物を保つ。
func open() -> void:
	_usage = null
	if editor.get("object_library_root") != null: root = editor.object_library_root
	var names := Library.worlds(root)
	if names.is_empty(): names = ["共通"]
	_worlds.clear()
	for n in names: _worlds.add_item(n)
	if not names.has(world): world = names[0]
	_worlds.select(names.find(world))
	_load_world(world, selected_id)
	offer_recovery()


# パレットの右クリックなどから、その物を開く（定義している世界を探す）。
func open_record(id: String) -> void:
	var names := Library.worlds(root)
	names.reverse()
	for w in names:
		if Library.load_world(w, root).get("objects", {}).has(id):
			world = w
			break
	open()
	select_object(id)


func _load_world(value: String, preferred := "") -> void:
	world = value
	_library = Library.load_world(world, root)
	if _library.is_empty():
		_library = {"format": "vahren-library", "version": 1, "world": world, "objects": {}}
	if not _library.has("objects"): _library.objects = {}
	_rebuild_tree()
	var ids: Array = _library.objects.keys()
	if preferred != "" and ids.has(preferred): select_object(preferred)
	elif not ids.is_empty(): select_object(ids[0])
	else:
		draft = {}
		_reset_history()
		_show_record()


func objects() -> Dictionary:
	return _library.get("objects", {})


func _rebuild_tree() -> void:
	_rebuilding = true
	_tree.clear()
	var top := _tree.create_item()
	var query := _search.text.strip_edges()
	var groups := {}
	var favs := Manage.favorites(world)
	visible_ids.clear()
	# お気に入りと最近開いた物は、検索していないときだけ上にまとめて出す
	if query == "":
		for spec in [["★ お気に入り", favs], ["最近開いた物", Manage.recent(world)]]:
			var ids: Array = (spec[1] as Array).filter(func(i): return objects().has(i))
			if ids.is_empty(): continue
			var head := _tree.create_item(top)
			head.set_text(0, spec[0])
			head.set_selectable(0, false)
			for id: String in ids:
				var it := _tree.create_item(head)
				it.set_text(0, str(objects()[id].get("name", id)))
				it.set_metadata(0, id)
	for id: String in objects():
		var rec: Dictionary = objects()[id]
		var title := str(rec.get("name", id))
		var cat := str(rec.get("category", "その他"))
		if query != "" and not Manage.matches(rec, id, query, favs): continue
		visible_ids.append(id)
		if favs.has(id): title = "★ " + title
		if not groups.has(cat):
			var g := _tree.create_item(top)
			g.set_text(0, cat)
			g.set_selectable(0, false)
			groups[cat] = g
		var item := _tree.create_item(groups[cat])
		item.set_text(0, title)
		item.set_metadata(0, id)
		var icon: Texture2D = editor.object_icon(id) if editor.map != null and editor.map.object_defs.has(id) else null
		if icon != null:
			item.set_icon(0, icon)
			item.set_icon_max_width(0, 24)
		if id == selected_id: item.select(0)
	_rebuilding = false


func _tree_chosen() -> void:
	if _rebuilding: return
	var item := _tree.get_selected()
	if item == null or item.get_metadata(0) == null: return
	var id: String = item.get_metadata(0)
	if id == selected_id: return
	_leave(func(): select_object(id))


func select_object(id: String) -> void:
	if not objects().has(id): return
	selected_id = id
	_source_id = id
	_new = false
	draft = (objects()[id] as Dictionary).duplicate(true)
	_original = draft.duplicate(true)
	_reset_history()
	Manage.touch_recent(world, id)
	_show_record()
	_rebuild_tree()


func dirty() -> bool:
	return _new or draft != _original


func _leave(action: Callable) -> void:
	if not dirty():
		action.call()
		return
	_next = action
	_discard.popup_centered()


# 名前から重ならない ID を作る（英数字だけ。日本語の名前なら object_N）。
func auto_id(title: String) -> String:
	var base := ""
	for ch in title.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"): base += ch
		elif ch in [" ", "-", "_"] and not base.ends_with("_"): base += "_"
	base = base.strip_edges().trim_suffix("_")
	if base.is_empty(): base = "object"
	var used := {}
	for w in Library.worlds(root):
		for id in Library.load_world(w, root).get("objects", {}): used[id] = true
	if editor.map != null:
		for id in editor.map.object_defs: used[id] = true
	var id := base
	var n := 2
	while used.has(id):
		id = "%s_%d" % [base, n]
		n += 1
	return id


func new_object() -> void:
	_leave(func():
		_new = true
		_source_id = ""
		selected_id = auto_id("object")
		draft = {"name": "新しい物", "category": "その他", "cells": [[0, 0]], "passable": true, "height": 0}
		_original = {}
		_reset_history()
		_show_record())


func duplicate_object() -> void:
	if draft.is_empty(): return
	_leave(func():
		var copy := draft.duplicate(true)
		copy.name = str(copy.get("name", selected_id)) + "の複製"
		_new = true
		_source_id = selected_id
		selected_id = auto_id(selected_id)
		draft = copy
		_original = {}
		_reset_history()
		_show_record())


func request_delete() -> void:
	if _new or selected_id == "" or not objects().has(selected_id): return
	var used := 0
	if editor.map != null:
		for ob in editor.map.objects:
			if ob.id == selected_id: used += 1
	_delete.dialog_text = "世界「%s」から「%s」を削除しますか？" % [world, draft.get("name", selected_id)]
	if used > 0: _delete.dialog_text += "\nこの地図の %d か所で使っています（地図からも消えます）。" % used
	_delete.popup_centered()


func _delete_confirmed() -> void:
	if not _write_current(null): return
	_message.text = "「%s」を削除しました" % selected_id
	selected_id = ""
	draft = {}
	_original = {}
	_reset_history()
	_after_save()
	_load_world(world)


# 先に開いた台帳で上書きすると、コマ編集や複製が消える。最新の台帳の物一つだけを更新する。
func _write_current(value: Variant) -> bool:
	var dir := root.path_join(world)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		_message.text = "保存先を作れません"
		return false
	var path := dir.path_join("library.json")
	var current := _library.duplicate(true)
	if FileAccess.file_exists(path):
		current = Library.load_world(world, root)
		if current.is_empty() or not current.get("objects", {}) is Dictionary:
			_message.text = "素材台帳を読み直せません：" + path
			return false
	var group: Dictionary = current.get("objects", {})
	if value == null: group.erase(selected_id)
	else: group[selected_id] = value
	current.objects = group
	var text := JSON.stringify(current, "	", false) + "
"
	Manage.backup(path, world)
	var ok: bool = editor.files.write_text(path, text) if editor.get("files") != null else _write_plain(path, text)
	if ok:
		_library = current
		Manage.clear_recovery()
	else:
		_message.text = "保存できません：" + path
	return ok

func _write_plain(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_string(text)
	return true


func save_current() -> bool:
	if draft.is_empty(): return false
	for p in current_problems():
		if p.level == "error":
			_message.text = "保存できません：" + String(p.text)
			return false
	if not _write_current(draft.duplicate(true)): return false
	_new = false
	_original = draft.duplicate(true)
	_message.text = "世界「%s」に「%s」（%s）を保存しました" % [world, draft.name, selected_id]
	_after_save()
	_rebuild_tree()
	return true


# 地図で使う物の定義を読み直す（同じ素材ライブラリのときだけ）。
func _after_save() -> void:
	if root == Library.ROOT and editor.has_method("reload_library"):
		editor.reload_library()
		editor._icons.clear()
	if editor.get("_height_ui") != null:
		editor._height_ui.object_palette.sync_world(editor)


# 画像を取り込み、物の絵にする（世界のフォルダの objects/<ID>.png）。足元は絵の下の真ん中。
func import_image(source: String) -> bool:
	var img := TilesetRes.load_png(source) if source.begins_with("res://") else Image.load_from_file(source)
	if img == null:
		_message.text = "画像を読めません：" + source
		return false
	var dir := root.path_join(world).path_join("objects")
	DirAccess.make_dir_recursive_absolute(dir)
	var dest := dir.path_join(selected_id + ".png")
	if img.save_png(dest) != OK:
		_message.text = "画像を保存できません"
		return false
	draft.erase("atlas")
	draft.erase("block")
	draft.image = dest
	draft.foot = [img.get_width() / 2, img.get_height() - 2]
	_loaded_image = ImageTexture.create_from_image(img)
	_loaded_path = dest
	_changed("image")
	_show_record()
	return true


var _loaded_image: Texture2D
var _loaded_path := ""
var _glow_textures := {}   # 光の絵のパス → Texture2D


# 見た目の場面の光の絵（無ければ null）
func glow_texture() -> Texture2D:
	var look := Look.look_of(draft)
	if look.is_empty() or String(look.get("glow", "")) == "": return null
	var path := Look.resolve(root.path_join(world), String(look.glow))
	if not _glow_textures.has(path):
		var img := Image.load_from_file(path) if FileAccess.file_exists(path) else null
		_glow_textures[path] = ImageTexture.create_from_image(img) if img != null else null
	return _glow_textures[path]

# 下見の絵：取り込んだ絵 → 物の絵（地図の定義）→ 複製元の絵。
func preview_texture() -> Texture2D:
	var path := str(draft.get("image", ""))
	if path != "" and path == _loaded_path and _loaded_image != null: return _loaded_image
	if path != "" and FileAccess.file_exists(path):
		var img := TilesetRes.load_png(path)
		if img != null:
			_loaded_image = ImageTexture.create_from_image(img)
			_loaded_path = path
			return _loaded_image
	# 箱の物・建物は、編集中の中身（draft）から絵を作る（色や屋根を変えるとすぐ下見に出る）
	if draft.has("block"):
		var bkey := "draft|%s|%d|%s" % [selected_id, int(draft.get("height", 6)), str(draft.block)]
		if not _textures.has(bkey):
			var made: Array = BlockArt.make(draft, maxi(1, int(draft.get("height", 6))), 0)
			_textures[bkey] = ImageTexture.create_from_image(made[0])
			_block_feet[bkey] = made[1]
		block_foot = _block_feet.get(bkey, Vector2.ZERO)
		return _textures[bkey]
	if editor.map == null: return null
	for id in [selected_id, _source_id]:
		if id != "" and editor.map.object_defs.has(id):
			# 描画が終わるまで絵を手放さないよう、作った絵は取っておく。
			var key := "%s|%d" % [id, int(draft.get("height", -1))]
			if not _textures.has(key):
				var image: Image = editor.object_image(id, int(draft.get("height", -1)) if draft.has("block") else -1)
				_textures[key] = ImageTexture.create_from_image(image) if image != null else null
			if _textures[key] != null: return _textures[key]
	return null

var _textures := {}
var _block_feet := {}
var block_foot := Vector2.ZERO


func _put(key: String, value) -> void:
	draft[key] = value
	_changed(key)


# 欄を消して定義のままに戻す（無い欄は戦闘で初期値として読む）。
func _drop(key: String) -> void:
	draft.erase(key)
	_changed(key)


# 下書きが変わったとき：取り消しの履歴・下見・保存ボタン・検査を合わせる。
# 同じ欄を続けて動かした変更（横棒のドラッグなど）は一つの取り消しにまとめる。
func _changed(key := "") -> void:
	var now := Time.get_ticks_msec()
	if key.is_empty() or key != _last_key or now - _last_time > 800:
		_undo.append(_snapshot)
		if _undo.size() > 200: _undo.pop_front()
	_redo.clear()
	_snapshot = draft.duplicate(true)
	_last_key = key
	_last_time = now
	_after_change()


func _after_change() -> void:
	# 保存していない下書きを、落ちても戻せるように控える（続けての変更は 1 秒に 1 回）
	var now := Time.get_ticks_msec()
	if dirty() and now - _last_autosave > 1000:
		_last_autosave = now
		Manage.save_recovery(root, world, selected_id, draft, _new)
	_preview.queue_redraw()
	_save.text = "この世界に保存" + ("＊" if dirty() else "")
	_undo_button.disabled = _undo.is_empty()
	_redo_button.disabled = _redo.is_empty()
	_refresh_checks()


func _reset_history() -> void:
	_undo.clear()
	_redo.clear()
	_snapshot = draft.duplicate(true)
	_last_key = ""
	_state_textures.clear()


func undo() -> bool:
	if _undo.is_empty(): return false
	_redo.append(draft.duplicate(true))
	draft = _undo.pop_back()
	_snapshot = draft.duplicate(true)
	_last_key = ""
	_show_record()
	return true


func redo() -> bool:
	if _redo.is_empty(): return false
	_undo.append(draft.duplicate(true))
	draft = _redo.pop_back()
	_snapshot = draft.duplicate(true)
	_last_key = ""
	_show_record()
	return true


# 検査に使う定義：地図の定義に編集中の世界を重ね、選んでいる物は下書きにする。
func all_defs() -> Dictionary:
	var out := {}
	if editor.map != null: out.merge(editor.map.object_defs)
	out.merge(objects(), true)
	if not draft.is_empty() and not selected_id.is_empty(): out[selected_id] = draft
	return out


func current_problems() -> Array:
	var size := Vector2i.ZERO
	var img: Image = null
	if not draft.has("block") and not draft.get("decal", false):
		var tex := preview_texture()
		if tex != null:
			size = Vector2i(tex.get_size())
			# 絵の色のある範囲は、絵が変わったときだけ読み直す
			if _render_image[0] != tex: _render_image = [tex, tex.get_image()]
			img = _render_image[1]
	var list: Array = Check.problems(draft, selected_id, all_defs(), _clip_ids, size)
	list.append_array(RenderCheck.problems(draft, img))   # 戦闘の描き方で崩れそうな所（埋まる・はみ出す・遮蔽の余裕）
	return list


func _refresh_checks() -> void:
	for child in _checks.get_children():
		_checks.remove_child(child)
		child.queue_free()
	if draft.is_empty(): return
	var list := current_problems()
	var colors := {"error": Color("#ff8a80"), "warn": Color("#ffd166"), "info": Color("#9ecbff")}
	var marks := {"error": "［直す］", "warn": "［注意］", "info": "［案内］"}
	if list.is_empty():
		var ok := Label.new()
		ok.text = "検査：問題はありません"
		ok.add_theme_color_override("font_color", Color("#8edc9a"))
		_checks.add_child(ok)
		return
	for p in list:
		var l := Label.new()
		l.text = String(marks.get(p.level, "")) + String(p.text)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 300
		l.add_theme_color_override("font_color", colors.get(p.level, Color.WHITE))
		_checks.add_child(l)
		if p.has("how"):
			# 直し方（object_render_check.gd）。決まった値で直せるものは「直す」で一度に入れる（元に戻すで戻せる）
			var row := HBoxContainer.new()
			var how := Label.new()
			how.text = "　直し方：" + String(p.how)
			how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			how.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			how.custom_minimum_size.x = 220
			how.add_theme_color_override("font_color", Color("#c8d0dc"))
			row.add_child(how)
			if p.has("patch") or String(p.get("action", "")) == "trim":
				var fix := Button.new()
				fix.name = "ObjectMakerFix"
				fix.text = "直す"
				fix.pressed.connect(apply_fix.bind(p))
				row.add_child(fix)
			_checks.add_child(row)


# 検査の知らせの「直す」：patch の値を定義に入れる、または決まった操作（余白を切る）をする。
func apply_fix(p: Dictionary) -> void:
	if String(p.get("action", "")) == "trim":
		sprite_tools.trim_margins()
		return
	var values: Dictionary = p.get("patch", {})
	if values.is_empty(): return
	for key: String in values: draft[key] = (values[key] as Variant).duplicate(true) if values[key] is Dictionary or values[key] is Array else values[key]
	_changed("fix")   # 一度の元に戻すで戻る
	_show_record()
	_message.text = "直しました：" + String(p.get("how", ""))


# 下見の状態を切り替える（足元の点の欄は通常の姿のときだけ動かせる）。
func show_state(state: String) -> void:
	_preview.state = state
	_preview.queue_redraw()
	if states_section != null and states_section.editing != state:
		states_section.editing = state
		states_section._fill()


# 状態ごとの下見：Check.state_props に、絵と足元の点を足す。
func state_view(state: String) -> Dictionary:
	var view: Dictionary = Check.state_props(draft, selected_id, state, all_defs())
	view["texture"] = null
	view["foot"] = Vector2.ZERO
	if view.hidden: return view
	if view.id != selected_id:
		var key := "to|%s|%s" % [view.id, str(hash(view.def))]
		if not _state_textures.has(key):
			var art := _def_art(String(view.id), view.def)
			_state_textures[key] = [ImageTexture.create_from_image(art[0]) if art[0] != null and not (art[0] as Image).is_empty() else null, art[1]]
		view.texture = _state_textures[key][0]
		view.foot = _state_textures[key][1]
		return view
	if view.state in ["broken", "burnt"] and sprite_tools != null and sprite_tools.look != "":
		var seen_broken: Array = sprite_tools.look_texture(true)   # 見た目ごとの壊れた絵（冬の倒木など）
		if not seen_broken.is_empty():
			view.texture = seen_broken[0]
			view.foot = seen_broken[1]
			return view
	if view.state != "normal":
		var own: Array = states_section.texture(view.state)   # その状態に描いた絵
		if not own.is_empty():
			view.texture = own[0]
			view.foot = own[1]
			return view
	if view.state == "normal" and sprite_tools != null and sprite_tools.dir != 0:
		var de: Dictionary = ObjectStates.dir_extra(draft, sprite_tools.dir)
		if de.has("cells"):   # 向きで占めるマスが変わる物は、下見のマスも合わせる
			view.def = draft.duplicate()
			view.def["cells"] = de.cells
		var turned: Array = sprite_tools.dir_texture()   # 下見の向きの絵
		if not turned.is_empty():
			view.texture = turned[0]
			view.foot = turned[1]
			return view
	if view.state == "normal" and sprite_tools != null and sprite_tools.look != "":
		var seen: Array = sprite_tools.look_texture()   # 下見の見た目（季節・時間・天気）
		if not seen.is_empty():
			view.texture = seen[0]
			view.foot = seen[1]
			return view
	var tex := preview_texture()
	if tex == null: return view
	var foot := _draft_foot(tex)
	if view.state == "normal":
		view.texture = tex
		view.foot = foot
		return view
	var key := "%s|%s" % [view.state, str(draft.hash())]
	if not _state_textures.has(key):
		if _state_textures.size() > 48: _state_textures.clear()
		var base: Image = tex.get_image()
		if draft.has("block") and view.state in ["broken", "burnt"]:
			var made: Array = BlockArt.make(draft, maxi(1, int(view.height)), 0)
			base = made[0]
			foot = made[1]
		# 状態の絵は名前ごとに覚えられるので、下見だけの名前で作り、覚えた分はすぐ捨てる
		var d := draft.duplicate()
		d.name = "物を作る|" + key
		var art_state := "broken" if view.state == "burnt" else String(view.state)
		var res: Array = BlockArt.state_image(base, foot, art_state, d)
		BlockArt._cache.erase("st|%s|%s|%d|%d" % [d.name, art_state, base.get_width(), base.get_height()])
		_state_textures[key] = [ImageTexture.create_from_image(res[0]), res[1]]
	view.texture = _state_textures[key][0]
	view.foot = _state_textures[key][1]
	return view


# 別の物の通常の絵と足元の点（差し替え先の下見）。
func _def_art(id: String, def: Dictionary) -> Array:
	if def.has("block"):
		return BlockArt.make(def, maxi(1, int(def.get("height", 6))), 0)
	var img: Image = _transition_image(id) if objects().has(id) else null
	if img == null and editor.map != null and editor.map.object_defs.has(id):
		return [editor.object_image(id), editor.object_foot(id)]
	var f: Array = def.get("foot", [0, 0])
	return [img, Vector2(float(f[0]), float(f[1]))]


func _draft_foot(tex: Texture2D) -> Vector2:
	if draft.has("block"): return block_foot
	var foot: Array = draft.get("foot", [tex.get_width() * 0.5, tex.get_height()])
	return Vector2(float(foot[0]), float(foot[1]))


# 足元の点を直せる物か（取り込んだ絵・素材の絵。箱・建物・地面に描く物は絵の作りで決まる）。
func foot_editable() -> bool:
	return _preview.state == "normal" and _foot_capable()


func _foot_capable() -> bool:
	return not draft.is_empty() and not draft.has("block") and not draft.get("decal", false) and preview_texture() != null


func move_foot(delta: Vector2) -> void:
	var tex := preview_texture()
	if tex == null: return
	var f := _draft_foot(tex) + delta
	_put("foot", [int(f.x), int(f.y)])
	if _foot_fields.size() == 2 and is_instance_valid(_foot_fields[0]):
		_foot_fields[0].set_value_no_signal(f.x)
		_foot_fields[1].set_value_no_signal(f.y)


# ドラッグや矢印キーを終えたら、次の動きは別の取り消しにする。
func foot_drag_done() -> void:
	_last_key = ""


func _set_foot(axis: int, value: float) -> void:
	var tex := preview_texture()
	if tex == null: return
	var f := _draft_foot(tex)
	f[axis] = value
	_put("foot", [int(f.x), int(f.y)])


func _set_anchor_axis(axis: int, value: float) -> void:
	var an: Array = (draft.get("anchor", [0.5, 0.5]) as Array).duplicate()
	an[axis] = snappedf(value, 0.25)
	if is_equal_approx(float(an[0]), 0.5) and is_equal_approx(float(an[1]), 0.5): _drop("anchor")
	else: _put("anchor", an)


func _set_broken(key: String, value) -> void:
	var broken: Dictionary = (draft.get("broken", {}) as Dictionary).duplicate()
	broken[key] = value
	draft["broken"] = broken
	_put("broken", broken)


func _show_record() -> void:
	for child in _form.get_children():
		_form.remove_child(child)
		child.queue_free()
	_preview.queue_redraw()
	_foot_fields.clear()
	_clip_ids = _frame_sources()
	_save.disabled = draft.is_empty()
	_after_change()
	if draft.is_empty():
		_form.add_child(editor.make_note("左の一覧で物を選ぶか、「新規」で作ります。"))
		return
	_form.add_child(_heading("名前と分類"))
	_line("ObjectMakerName", "名前", str(draft.get("name", "")), func(t): _put("name", t))
	_line("ObjectMakerCategory", "分類", str(draft.get("category", "その他")), func(t): _put("category", t))
	_line("ObjectMakerTags", "タグ（読点かカンマで区切る）", "、".join(Manage.tags_of(draft)), func(t: String):
		var tags: Array = Array(t.replace("、", ",").split(",", false)).map(func(x): return String(x).strip_edges()).filter(func(x): return x != "")
		if tags.is_empty(): _drop("tags")
		else: _put("tags", tags))
	_line("ObjectMakerSource", "出どころ（作った人・元の素材）", str(draft.get("source", "")), func(t: String):
		if t.strip_edges() == "": _drop("source")
		else: _put("source", t.strip_edges()))
	_line("ObjectMakerLicense", "ライセンス（配ってよい条件）", str(draft.get("license", "")), func(t: String):
		if t.strip_edges() == "": _drop("license")
		else: _put("license", t.strip_edges()))
	_form.add_child(editor.make_note("ID：%s%s" % [selected_id, "（新しい物）" if _new else ""]))
	var used_in: Array = usage().get(selected_id, [])
	var where: Label = editor.make_note("使っている地図：" + ("なし" if used_in.is_empty() else "、".join(used_in.slice(0, 6).map(func(f): return String(f).get_file().get_basename())) + ("ほか %d" % (used_in.size() - 6) if used_in.size() > 6 else "")))
	where.name = "ObjectMakerUsage"
	where.tooltip_text = "\n".join(used_in)
	_form.add_child(where)
	_form.add_child(_heading("絵"))
	if draft.has("block") and (draft.block as Dictionary).has("building"):
		_building_fields()
	elif draft.has("block"):
		_form.add_child(editor.make_note("箱の物（高さに合わせて絵をその場で作る）です。上と側面の色を変えられます。"))
		var block: Dictionary = draft.block
		for spec in [["top", "上の色"], ["side", "側面の色"]]:
			var row := HBoxContainer.new()
			row.add_child(editor.make_label(spec[1]))
			var pick := ColorPickerButton.new()
			pick.name = "ObjectMakerBlock_" + spec[0]
			pick.custom_minimum_size = Vector2(80, 28)
			pick.color = Color.from_string(str(block.get(spec[0], "#999999")), Color.GRAY)
			pick.color_changed.connect(func(c: Color):
				var b: Dictionary = draft.block
				b[spec[0]] = "#" + c.to_html(false)
				_put("block", b))
			row.add_child(pick)
			_form.add_child(row)
	var import := Button.new()
	import.name = "ObjectMakerImportImage"
	import.text = "画像を取り込む…"
	import.tooltip_text = "PNG を選ぶと、この物の絵になります（足元は絵の下の真ん中）"
	import.pressed.connect(func(): _image_dialog.popup_centered_ratio(0.6))
	_form.add_child(import)
	var trim := Button.new()
	trim.name = "ObjectMakerTrim"
	trim.text = "余白を切る"
	trim.tooltip_text = "取り込んだ絵のまわりの透明な所を切り、足元の点を合わせます（絵のファイルを書き換えます）"
	trim.pressed.connect(func(): sprite_tools.trim_margins())
	_form.add_child(trim)
	_foot_section()
	sprite_tools.build_dirs(_form)
	sprite_tools.build_looks(_form)
	_form.add_child(_heading("足元の形（占めるマス）と足場"))
	_form.add_child(editor.make_note("押して切り替えます。左上のマスが置いた位置です。「押したマスを」で、マスごとに足場の高さ・通れない・通れるを決められます（城壁の上だけ歩ける、段々の階段など）。"))
	var tool_row := HBoxContainer.new()
	tool_row.add_child(editor.make_label("押したマスを"))
	var tool := OptionButton.new()
	tool.name = "ObjectMakerCellTool"
	for item in [["占める・外す", "cells"], ["足場にする（高さ）", "walk"], ["通れなくする", "block"], ["通れるようにする", "pass"], ["物全体と同じに戻す", "clear"]]:
		tool.add_item(item[0])
		tool.set_item_metadata(tool.item_count - 1, item[1])
	tool.select(maxi(0, ["cells", "walk", "block", "pass", "clear"].find(_cell_tool)))
	tool.item_selected.connect(func(i: int): _cell_tool = String(tool.get_item_metadata(i)))
	tool_row.add_child(tool)
	_form.add_child(tool_row)
	var walk_h := _number("ObjectMakerCellHeight", "足場の高さ", float(_cell_height), 0, 120, func(v): _cell_height = int(v))
	walk_h.tooltip_text = "「足場にする」で押したマスの、足元からの高さ（1 で 2px）"
	var grid := GridContainer.new()
	grid.name = "ObjectMakerCells"
	grid.columns = GRID
	var cells: Array = draft.get("cells", [[0, 0]])
	var on := {}
	for c in cells: on[Vector2i(int(c[0]), int(c[1]))] = true
	for y in GRID:
		for x in GRID:
			var b := Button.new()
			b.name = "Cell_%d_%d" % [x, y]
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(30, 26)
			b.button_pressed = on.has(Vector2i(x, y))
			var lit := StyleBoxFlat.new()
			lit.bg_color = Color("#7cb06a")
			lit.set_border_width_all(1)
			lit.border_color = Color("#cfe8c4")
			b.add_theme_stylebox_override("pressed", lit)
			b.add_theme_stylebox_override("hover_pressed", lit)
			if x == 0 and y == 0: b.tooltip_text = "置いた位置のマス"
			b.text = _cell_caption(Vector2i(x, y))
			b.toggled.connect(func(pressed: bool): _press_cell(b, Vector2i(x, y), pressed))
			b.button_down.connect(func(): _start_stroke(b))
			b.gui_input.connect(func(event: InputEvent): _drag_cells(b, event))
			grid.add_child(b)
	_form.add_child(grid)
	_cell_grid = grid
	_form.add_child(_heading("高さと通り方"))
	_number("ObjectMakerHeight", "高さ", float(draft.get("height", 0)), 0, 120, func(v): _put("height", int(v)))
	_check("ObjectMakerAdjustable", "置くときに高さを変えられる", bool(draft.get("adjustable", false)), func(b): _put("adjustable", b))
	_check("ObjectMakerWalkable", "上に乗れる（足場）", bool(draft.get("walkable", false)), func(b): _put("walkable", b))
	_check("ObjectMakerPassable", "通れる", bool(draft.get("passable", true)), func(b): _put("passable", b))
	_under_fields()
	_number("ObjectMakerMoveCost", "進む重さ（平地 10。0 で地形のまま）", float(draft.get("move_cost", 0)), 0, 200, func(v):
		if int(v) <= 0: _drop("move_cost")
		else: _put("move_cost", int(v))).tooltip_text = "茂み・瓦礫・浅い柵など、通れるけれど歩きにくい物。地形の重さと比べて重い方を使います（飛ぶユニットには効きません）"
	_choice("ObjectMakerPlaceOn", "置ける場所", [["どこでも", "any"], ["陸だけ（水の上には置けない）", "land"], ["水の上だけ（舟・桟橋など）", "water"]],
		String(draft.get("place_on", "any")), func(v: String):
			if v == "any": _drop("place_on")
			else: _put("place_on", v))
	_number("ObjectMakerMaxSlope", "置ける傾き（占めるマスの高さの差。99 で調べない）", float(draft.get("max_slope", 99)), 0, 99, func(v):
		if int(v) >= 99: _drop("max_slope")
		else: _put("max_slope", int(v)))
	_choice("ObjectMakerReveal", "後ろのユニットの見せ方", [["自動（木や飾りは網点で透かす）", "auto"], ["網点で透かす", "on"], ["透かさない", "off"]],
		"auto" if not draft.has("reveal") else ("on" if bool(draft.reveal) else "off"), func(v: String):
			if v == "auto": _drop("reveal")
			else: _put("reveal", v == "on"))
	_check("ObjectMakerBlocksShots", "弓・鉄砲・魔法の弾をさえぎる（壊れると止めない）", bool(draft.get("blocks_shots", false)), func(b):
		if b: _put("blocks_shots", true)
		else: _drop("blocks_shots"))
	_check("ObjectMakerDirectional", "向きがある", bool(draft.get("directional", false)), func(b):
		_put("directional", b)
		_show_record.call_deferred())
	_check("ObjectMakerOverlap", "ほかの物と同じマスに重ねて置ける", bool(draft.get("overlap", false)), func(b):
		if b: _put("overlap", true)
		else: draft.erase("overlap"); _put("name", draft.get("name", "")))
	_number("ObjectMakerLift", "浮かせる高さ（既定）", float(draft.get("lift", 0)), 0, 200, func(v):
		if int(v) <= 0: draft.erase("lift"); _put("name", draft.get("name", ""))
		else: _put("lift", int(v)))
	_check("ObjectMakerDecal", "地面に描く物（道路・文字など）", bool(draft.get("decal", false)), func(b):
		if b: _put("decal", true)
		else: draft.erase("decal"); _put("name", draft.get("name", "")))
	_check("ObjectMakerGhost", "触れない（見た目だけ。煙・湯気・光など。通り方・高さ・体力に効かない）", bool(draft.get("ghost", false)), func(b):
		if b: _put("ghost", true)
		else: _drop("ghost"))
	_check("ObjectMakerAbove", "ユニットや物より手前に描く（立ちのぼる煙など）", bool(draft.get("above", false)), func(b):
		if b: _put("above", true)
		else: _drop("above"))
	_light_fields()
	look_section.build(_form)
	_link_section()
	_form.add_child(_heading("体力（0 なら壊れない）"))
	_number("ObjectMakerHp", "体力", float(draft.get("hp", 0)), 0, 99999, func(v):
		if int(v) <= 0: _drop("hp")
		else: _put("hp", int(v)))
	_number("ObjectMakerArmor", "固さ", float(draft.get("armor", 0)), 0, 99, func(v): _put("armor", int(v)))
	_check("ObjectMakerBurnable", "燃える", bool(draft.get("burnable", false)), func(b): _put("burnable", b))
	_check("ObjectMakerScenery", "景観物（部隊は狙わない。範囲の攻撃と火で傷み、壊れると消える）", bool(draft.get("scenery", false)), func(b):
		if b: _put("scenery", true)
		else: _drop("scenery"))
	_check("ObjectMakerSiege", "攻める目標にする（城門など）", bool(draft.get("siege_target", false)), func(b): _put("siege_target", b))
	var gate_row := HBoxContainer.new()
	gate_row.add_child(editor.make_label("戦闘での門"))
	var gate := OptionButton.new()
	gate.name = "ObjectMakerGate"
	for item in [["門ではない", ""], ["閉じる（壊れるまで誰も通れない）", "closed"], ["味方だけ通れる", "own"]]:
		gate.add_item(item[0])
		gate.set_item_metadata(gate.item_count - 1, item[1])
	var current_gate := String(draft.get("gate", "closed" if bool(draft.get("closed_in_battle", false)) else ""))
	for i in gate.item_count:
		if String(gate.get_item_metadata(i)) == current_gate: gate.select(i)
	gate.item_selected.connect(func(i: int):
		draft.erase("closed_in_battle")
		var v := String(gate.get_item_metadata(i))
		if v == "": draft.erase("gate"); _put("name", draft.get("name", ""))
		else: _put("gate", v))
	gate_row.add_child(gate)
	_form.add_child(gate_row)
	_break_fields()
	combat_section.build(_form)
	_form.add_child(_heading("壊れた後"))
	var broken: Dictionary = draft.get("broken", {})
	_check("ObjectMakerBrokenPassable", "通れる", bool(broken.get("passable", true)), func(b): _set_broken("passable", b))
	_check("ObjectMakerBrokenWalkable", "上に乗れる", bool(broken.get("walkable", false)), func(b): _set_broken("walkable", b))
	_number("ObjectMakerBrokenHeight", "高さ", float(broken.get("height", 0)), 0, 120, func(v): _set_broken("height", int(v)))
	combat_section.rubble_field()   # 瓦礫の体力（#3117 の続き）
	var rubble_row := HBoxContainer.new()
	rubble_row.add_child(editor.make_label("瓦礫の色（燃えない物）"))
	var rubble := ColorPickerButton.new()
	rubble.name = "ObjectMakerRubbleColor"
	rubble.custom_minimum_size = Vector2(80, 28)
	rubble.color = Color.from_string(str(draft.get("rubble_color", "#8c8780")), Color("#8c8780"))
	rubble.color_changed.connect(func(c: Color):
		var html := "#" + c.to_html(false)
		if html == "#8c8780": _drop("rubble_color")
		else: _put("rubble_color", html))
	rubble_row.add_child(rubble)
	_form.add_child(rubble_row)
	var anim_row := HBoxContainer.new()
	anim_row.add_child(editor.make_label("壊れる動き"))
	var anims := OptionButton.new()
	anims.name = "ObjectMakerBreakAnim"
	anims.add_item("なし")
	var motion_sources := _clip_ids
	var anim_ids: Array = motion_sources.keys()
	anim_ids.sort()
	for id in anim_ids: anims.add_item(id)
	var current := str(draft.get("break_anim", ""))
	anims.select(maxi(0, anim_ids.find(current) + 1))
	anims.item_selected.connect(func(i):
		if i == 0: _drop("break_anim")
		else: _put("break_anim", anims.get_item_text(i)))
	anim_row.add_child(anims)
	var split := Button.new()
	split.name = "ObjectMakerSheetSplit"
	split.text = "シートを分ける…"
	split.tooltip_text = "格子に並んだスプライトシートを分けて、コマ送りの素材にします"
	split.pressed.connect(func(): sheet_tools.open())
	anim_row.add_child(split)
	_form.add_child(anim_row)
	_number("ObjectMakerFootprintChange", "占めるマスが変わるコマ（壊れる動きの何コマ目。0 ですぐ）", float(draft.get("footprint_change_index", 0)), 0, 999, func(v):
		if int(v) <= 0: _drop("footprint_change_index")
		else: _put("footprint_change_index", int(v)))
	_break_event_fields()
	_loop_fields(anim_ids, motion_sources)
	var mode_row := HBoxContainer.new()
	mode_row.add_child(editor.make_label("ふだんの動きの再生"))
	var mode := OptionButton.new()
	mode.name = "ObjectMakerAnimMode"
	for item in [["素材のまま", ""], ["繰り返す", "loop"], ["一回だけ", "once"], ["行って戻る", "pingpong"]]:
		mode.add_item(item[0])
		mode.set_item_metadata(mode.item_count - 1, item[1])
		if item[1] == String(draft.get("anim_mode", "")): mode.select(mode.item_count - 1)
	mode.item_selected.connect(func(i: int):
		var v := String(mode.get_item_metadata(i))
		if v == "": _drop("anim_mode")
		else: _put("anim_mode", v))
	mode_row.add_child(mode)
	_form.add_child(mode_row)
	_number("ObjectMakerAnimSpeed", "ふだんの動きの速さ（倍）", float(draft.get("anim_speed", 1.0)), 0.1, 8.0, func(v):
		if is_equal_approx(float(v), 1.0): _drop("anim_speed")
		else: _put("anim_speed", snappedf(float(v), 0.05)), 0.05)
	_transition_fields()
	states_section.build(_form)
	children_section.build(_form)
	_form.add_child(editor.make_note("コマ送りの絵は「素材」から取り込めます。Pixelorama からの書き出しにも対応しています。"))


# 絵を一覧に保持せず、割当に必要な名前付き区間と世界だけを控える。
func _frame_sources() -> Dictionary:
	var result := {}
	var clips := Library.load_anims()
	for id: String in clips:
		var clip: Dictionary = clips[id]
		result[id] = {"world": clip.world, "frames": int(clip.get("frames", 1)), "tags": clip.get("tags", {})}
	return result


# 物の ID → 使っている地図・ステージのファイル（リポジトリのデータを一度だけ調べる）。
func usage() -> Dictionary:
	if _usage == null:
		var found := {}
		var missing: Array[Dictionary] = []
		for dir: String in Audit.DATA_DIRS: Audit._scan_data(dir, found, missing, all_defs())
		_usage = found
	return _usage


# フォルダを選んだら、取り込みの計画を作って確かめる窓を出す。
func plan_bulk_import(folder: String) -> void:
	var entries := BulkImport.scan(folder)
	_bulk_plan = BulkImport.plan(entries, objects())
	var counts := {"new": 0, "update": 0, "skip": 0}
	var lines: Array[String] = []
	for p in _bulk_plan:
		counts[p.action] = int(counts[p.action]) + 1
		if lines.size() < 14:
			var label: String = {"new": "新しく", "update": "更新", "skip": "取り込まない"}[p.action]
			lines.append("%s：%s%s" % [label, p.id, ("（%s）" % p.reason) if p.action == "skip" else (("（見積もり：%s）" % "・".join(p.notes)) if not (p.notes as Array).is_empty() else "")])
	if _bulk_plan.size() > lines.size(): lines.append("ほか %d 件" % (_bulk_plan.size() - lines.size()))
	_bulk_confirm.dialog_text = "世界「%s」へ取り込みます。新しく %d・更新 %d・取り込まない %d。\n\n%s" % [world, counts.new, counts.update, counts.skip, "\n".join(lines)]
	_bulk_confirm.get_ok_button().disabled = counts.new + counts.update == 0
	_bulk_confirm.popup_centered()


func apply_bulk_import() -> Dictionary:
	var write := Callable()
	if editor.get("files") != null: write = editor.files.write_text
	Manage.backup(root.path_join(world).path_join("library.json"), world)
	var result := BulkImport.apply(_bulk_plan, root, world, write)
	_bulk_plan = []
	_message.text = "一括取り込み：新しく %d・更新 %d・取り込まない %d" % [result.added, result.updated, result.skipped]
	if not (result.errors as Array).is_empty(): _message.text += "\n" + "\n".join(result.errors)
	_library = Library.load_world(world, root)
	_usage = null
	_after_save()
	_rebuild_tree()
	if not (result.ids as Array).is_empty() and not dirty(): select_object(result.ids[0])
	return result


# 全部の世界の物を調べ、結果の窓を出す（行を2回押すとその物を開く）。
func toggle_favorite() -> bool:
	if selected_id == "": return false
	var on := Manage.toggle_favorite(world, selected_id)
	_message.text = "「%s」を%s" % [draft.get("name", selected_id), "お気に入りにしました" if on else "お気に入りから外しました"]
	_rebuild_tree()
	return on


func _build_bulk_edit() -> void:
	_bulk_edit.name = "ObjectMakerBulkEditDialog"
	_bulk_edit.title = "見えている物をまとめて変える"
	_bulk_edit.ok_button_text = "まとめて変える"
	var grid := GridContainer.new()
	grid.columns = 2
	for spec in [["category", "分類"], ["add_tag", "足すタグ"], ["remove_tag", "外すタグ"], ["source", "出どころ"], ["license", "ライセンス"]]:
		grid.add_child(editor.make_label(spec[1]))
		var e := LineEdit.new()
		e.name = "ObjectMakerBulkEdit_" + spec[0]
		e.placeholder_text = "空なら変えない"
		e.custom_minimum_size.x = 240
		grid.add_child(e)
	_bulk_edit.add_child(grid)
	_bulk_edit.confirmed.connect(func():
		var changes := {}
		for key in ["category", "add_tag", "remove_tag", "source", "license"]:
			var t := (_bulk_edit.find_child("ObjectMakerBulkEdit_" + key, true, false) as LineEdit).text.strip_edges()
			if t != "": changes[key] = t
		apply_bulk_edit(changes))
	add_child(_bulk_edit)


# 一覧に出ている物（visible_ids）の分類・タグ・出どころ・ライセンスを、台帳に 1 回で書く。変えた数
func apply_bulk_edit(changes: Dictionary, ids: Array = []) -> int:
	if changes.is_empty(): return 0
	var targets: Array = ids if not ids.is_empty() else visible_ids.duplicate()
	var path := root.path_join(world).path_join("library.json")
	var current := Library.load_world(world, root)
	if current.is_empty() or not current.get("objects") is Dictionary:
		_message.text = "素材台帳を読み直せません：" + path
		return 0
	var count := 0
	for id: String in targets:
		if not current.objects.has(id): continue
		var rec: Dictionary = current.objects[id]
		var before := rec.duplicate(true)
		if changes.has("category"): rec["category"] = changes.category
		if changes.has("source"): rec["source"] = changes.source
		if changes.has("license"): rec["license"] = changes.license
		var tags := Manage.tags_of(rec)
		if changes.has("add_tag") and not tags.has(changes.add_tag): tags.append(changes.add_tag)
		if changes.has("remove_tag"): tags.erase(changes.remove_tag)
		if tags.is_empty(): rec.erase("tags")
		else: rec["tags"] = tags
		if rec != before: count += 1
	if count == 0: return 0
	Manage.backup(path, world)
	var text := JSON.stringify(current, "	", false) + "\n"
	var ok: bool = editor.files.write_text(path, text) if editor.get("files") != null else _write_plain(path, text)
	if not ok:
		_message.text = "保存できません：" + path
		return 0
	_library = current
	# 開いている物を直していなければ、変えた内容を読み直す
	if selected_id != "" and not dirty() and objects().has(selected_id):
		draft = (objects()[selected_id] as Dictionary).duplicate(true)
		_original = draft.duplicate(true)
		_reset_history()
		_show_record()
	_message.text = "%d 個の物をまとめて変えました（前の台帳は控えに残しました）" % count
	_after_save()
	_rebuild_tree()
	return count


# 落ちる前の下書きがあれば、戻すか聞く
func offer_recovery() -> bool:
	_recovered = Manage.load_recovery(root)
	if _recovered.is_empty(): return false
	var w := String(_recovered.get("world", ""))
	if not Library.worlds(root).has(w):
		Manage.clear_recovery()
		return false
	var d: Dictionary = _recovered.draft
	_recovery.dialog_text = "世界「%s」の「%s」に、保存していない下書きがあります。戻しますか？" % [w, d.get("name", _recovered.id)]
	_recovery.popup_centered()
	return true


func restore_recovery() -> bool:
	if _recovered.is_empty(): return false
	var w := String(_recovered.world)
	var id := String(_recovered.id)
	if w != world:
		world = w
		_worlds.select(maxi(0, Library.worlds(root).find(w)))
		_load_world(w, id)
	if objects().has(id): select_object(id)
	else:
		selected_id = id
		_new = true
		_original = {}
	draft = (_recovered.draft as Dictionary).duplicate(true)
	_recovered = {}
	_show_record()
	_changed("recovery")
	_message.text = "保存していない下書きを戻しました。保存すると台帳に入ります"
	return true


func _build_trial_dialog() -> void:
	_trial_dialog.name = "ObjectMakerTrialDialog"
	_trial_dialog.title = "試しの戦場"
	_trial_dialog.ok_button_text = "戦闘画面で開く"
	var grid := GridContainer.new()
	grid.columns = 2
	for key: String in ["ground", "time", "season", "weather", "layout", "damage", "troops", "fire"]:
		grid.add_child(editor.make_label({"ground": "地面", "time": "時間", "season": "季節", "weather": "天気", "layout": "置き方", "damage": "壊す",
			"troops": "兵", "fire": "火"}[key]))
		var pick := OptionButton.new()
		pick.name = "ObjectMakerTrial_" + key
		for item in ObjectTrial.OPTIONS[key]:
			pick.add_item(item[0])
			pick.set_item_metadata(pick.item_count - 1, item[1])
			if item[1] == trial_options[key]: pick.select(pick.item_count - 1)
		pick.item_selected.connect(func(i: int): trial_options[key] = String(pick.get_item_metadata(i)))
		grid.add_child(pick)
	var box := VBoxContainer.new()
	box.add_child(grid)
	box.add_child(editor.make_note("兵が両側から物のまわりを通ります。戦闘画面では B キーで当たり（赤：通れない、青：足場、黄：進む重さ）と描く順の点を出し入れできます。\n"
		+ "弓兵：物をはさんで、その場から撃ちます（壁があっても撃つので、矢を止める物・物の体力・瓦礫の体力・物の後ろの守りを見られます）。"
		+ "物を狙うのは体力のある物だけで、無ければ撃ち合いになります。物の厚みが 4 マス以上だと矢が届きません。\n"
		+ "火：物に始めから火をつけます。「物と隣に」は隣にもう一つ置き、燃え移りを見ます（燃え移りの見込みが無い物は、試しの間だけ 100 にした写しを置きます）。"))
	_trial_hint = editor.make_note("")
	_trial_hint.name = "ObjectMakerTrialHint"
	_trial_hint.add_theme_color_override("font_color", Color("#ffd166"))
	box.add_child(_trial_hint)
	_trial_dialog.add_child(box)
	_trial_dialog.confirmed.connect(func(): start_trial(trial_options))
	add_child(_trial_dialog)


# 試しの戦場の窓を開く（選んでいる物に合わせて火の選びと案内を出し直す）
func open_trial_dialog() -> void:
	refresh_trial_dialog()
	_trial_dialog.popup_centered(Vector2i(520, 360))


# 火は燃える・体力のある物だけ選べる。下をくぐれる橋なら、橋の上と下を歩く部隊のことを知らせる
func refresh_trial_dialog() -> void:
	var fire := _trial_dialog.find_child("ObjectMakerTrial_fire", true, false) as OptionButton
	var burn := ObjectTrial.can_burn(draft)
	if fire != null: fire.disabled = not burn
	var notes: Array[String] = []
	if not burn:
		notes.append("火：この物は「燃える」か体力が無いので、火をつけられません（燃える・体力の欄を入れると選べます）。")
	if not ObjectTrial.under_cells(draft).is_empty():
		notes.append("下をくぐれる橋：兵が「歩く兵だけ」のとき、橋の上を渡る部隊と橋の下をくぐる部隊が行き来します地面は、橋の下に道（まわりが水なら浅瀬）、その両わきに入れない川になります）。")
	_trial_hint.text = "\n".join(notes)
	_trial_hint.visible = not notes.is_empty()


# 試しの戦場の地図（保存前の定義も入れる）
func trial_map(options: Dictionary) -> Dictionary:
	return ObjectTrial.build(selected_id, draft, options, all_defs(), root, world)


# 試しの戦場を別の窓の戦闘画面で開く（地図エディターの試験戦闘と同じ起動の仕方）
func start_trial(options: Dictionary) -> bool:
	if draft.is_empty() or selected_id == "":
		_message.text = "試す物を選んでください"
		return false
	if Check.has_error(current_problems()):
		_message.text = "検査のエラーを直してから試してください"
		return false
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	var path := "user://editor_preview_%s.json" % token
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_message.text = "試しの戦場の地図を作れませんでした"
		return false
	f.store_string(JSON.stringify(trial_map(options)))
	f.close()
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "res://scenes/main.tscn", "--", "editor_preview=" + token])
	if editor._launch_test_battle(args) < 0:
		DirAccess.remove_absolute(path)
		_message.text = "戦闘画面を起動できませんでした"
		return false
	_message.text = "「%s」を試しの戦場で開きました（B キーで当たりを出し入れ）" % String(draft.get("name", selected_id))
	return true


func run_audit() -> Dictionary:
	_last_audit = Audit.run(root)
	_audit_tree.clear()
	var top := _audit_tree.create_item()
	var names := {"error": "直す", "warn": "注意", "info": "案内"}
	var colors := {"error": Color("#ff8a80"), "warn": Color("#ffd166"), "info": Color("#9ecbff")}
	var counts := {"error": 0, "warn": 0, "info": 0}
	for p: Dictionary in _last_audit.problems:
		counts[p.level] = int(counts.get(p.level, 0)) + 1
		var it := _audit_tree.create_item(top)
		it.set_text(0, names.get(p.level, p.level))
		it.set_custom_color(0, colors.get(p.level, Color.WHITE))
		it.set_text(1, String(p.id))
		it.set_metadata(0, String(p.id))
		it.set_text(2, String(p.world))
		it.set_text(3, String(p.text))
	_audit_summary.text = "物 %d 個・データ %d ファイルを調べました。直す所 %d・注意 %d・案内 %d。行を2回押すとその物を開きます。" % [
		_last_audit.objects, _last_audit.files, counts.error, counts.warn, counts.info]
	_usage = _last_audit.usage
	_audit_window.popup_centered()
	return _last_audit


# 明かり（定義の light）：暗い戦場で物のまわりを照らす。壊れると消える。
func _light_fields() -> void:
	_form.add_child(_heading("明かり（暗い戦場で照らす。壊れると消える）"))
	var light: Dictionary = draft.get("light", {}) if draft.get("light") is Dictionary else {}
	var on := not light.is_empty()
	_check("ObjectMakerLight", "明かりを付ける（街灯・松明・たき火など）", on, func(b: bool):
		if b: _put("light", {"radius": 3, "color": "#ffc870", "strength": 0.8})
		else: _drop("light")
		_show_record())
	if not on: return
	var norm := Lights.light_of(draft)
	_number("ObjectMakerLightRadius", "照らす半径（マス）", float(norm.radius), 0.5, 32, func(v): _set_light("radius", v), 0.5)
	_number("ObjectMakerLightStrength", "強さ（0〜1）", float(norm.strength), 0, 1, func(v): _set_light("strength", v), 0.05)
	_number("ObjectMakerLightFlicker", "ゆらぎ（0〜1。火は 0.3 くらい）", float(norm.flicker), 0, 1, func(v): _set_light("flicker", v), 0.05)
	_number("ObjectMakerLightHeight", "光の高さ（足元から px）", float(norm.height), -64, 512, func(v): _set_light("height", int(v)))
	var row := HBoxContainer.new()
	row.add_child(editor.make_label("光の色"))
	var pick := ColorPickerButton.new()
	pick.name = "ObjectMakerLightColor"
	pick.custom_minimum_size = Vector2(80, 28)
	pick.color = norm.color
	pick.color_changed.connect(func(c: Color): _set_light("color", "#" + c.to_html(false)))
	row.add_child(pick)
	_form.add_child(row)
	_check("ObjectMakerLightStoppable", "「止めている」の物では消す（消した街灯・閉めた店。地図で置いた物ごとに選ぶ）", bool(norm.off_when_stopped), func(b):
		_set_light("off_when_stopped", true if b else null))
	_form.add_child(editor.make_note("明かりは、マップギミックの「画面の暗さ」で戦場を暗くしたときに見えます。下見では暗くして表示します。"))


func _set_light(key: String, value: Variant) -> void:
	var light: Dictionary = (draft.get("light", {}) as Dictionary).duplicate() if draft.get("light") is Dictionary else {}
	if value == null: light.erase(key)
	else: light[key] = value
	_put("light", light)


# 壊れ方：壊れかけ・燃え始めの体力の割合、燃える速さ、壊れたときの合図、魔守り・属性への耐性。
# 決まった値と同じなら欄を消す（無い欄は戦闘で決まった値として読む）。
func _break_fields() -> void:
	_form.add_child(_heading("壊れ方"))
	_percent_field("ObjectMakerDamagedAt", "壊れかけになる体力（%）", "damaged_at", Structures.DAMAGED)
	_percent_field("ObjectMakerBurningAt", "燃え始める体力（%・燃える物）", "burning_at", Structures.BURNING)
	_number("ObjectMakerBurnRate", "燃えて毎秒減る体力（%・景観物。0 なら 8〜12%）", float(draft.get("burn_rate", 0)), 0, 100, func(v):
		if v <= 0: _drop("burn_rate")
		else: _put("burn_rate", v), 0.5)
	_line("ObjectMakerBreakSignal", "壊れたときの合図", str(draft.get("break_signal", "")), func(t: String):
		if t.strip_edges().is_empty(): _drop("break_signal")
		else: _put("break_signal", t.strip_edges()))
	_form.add_child(editor.make_note("合図は章の条件（戦闘の結果の合図）で受け取れます。マップギミックの「結果の合図」と同じ名前の決まりです。"))
	_number("ObjectMakerMagdef", "魔守り（新方式の戦闘）", float(draft.get("magdef", 0)), 0, 999, func(v):
		if v <= 0: _drop("magdef")
		else: _put("magdef", int(v)))
	_form.add_child(editor.make_note("属性への耐性（0 致死 ／ 5 普通 ／ 10 無効。新方式の戦闘で効く）"))
	var saved: Variant = draft.get("consti", {})
	var stored: Dictionary = saved if saved is Dictionary else {}
	var names := {}
	if _attributes.is_empty(): _attributes = UnitStats.load_attributes()
	var attributes := _attributes
	for id: Variant in attributes:
		var entry: Variant = attributes[id]
		names[String(id)] = String(entry.get("name", id)) if entry is Dictionary else String(id)
	var by_name := {}
	for id: String in names: by_name[names[id]] = id
	for key: Variant in stored:
		if key is String and not names.has(key) and not by_name.has(key): names[key] = key
	var grid := GridContainer.new()
	grid.name = "ObjectMakerConsti"
	grid.columns = 4
	for id: String in names:
		var key := id
		if not stored.has(id) and stored.has(names[id]): key = names[id]
		var label: Label = editor.make_label(names[id])
		label.tooltip_text = id
		grid.add_child(label)
		var spin := SpinBox.new()
		spin.name = "ObjectMakerConsti_" + id.validate_node_name()
		spin.min_value = 0
		spin.max_value = UnitStats.CONSTI_MAX
		spin.step = 1
		var value: Variant = stored.get(key)
		spin.value = float(value) if (value is int or value is float) else float(UnitStats.CONSTI_DEFAULT)
		spin.value_changed.connect(_set_consti.bind(key))
		grid.add_child(spin)
	_form.add_child(grid)


# 壊れる動きのコマに付ける音・エフェクト（定義の break_events）
func _break_event_fields() -> void:
	var box := VBoxContainer.new()
	box.name = "ObjectMakerBreakEvents"
	var events: Array = (draft.get("break_events", []) as Array).duplicate(true) if draft.get("break_events") is Array else []
	for i in events.size():
		var e: Dictionary = events[i]
		var row := HBoxContainer.new()
		row.name = "BreakEvent_%d" % i
		row.add_child(editor.make_label("コマ"))
		var frame := SpinBox.new()
		frame.name = "Frame"
		frame.min_value = 0
		frame.max_value = 999
		frame.value = int(e.get("frame", 0))
		frame.value_changed.connect(func(v: float): set_break_event(i, "frame", int(v)))
		row.add_child(frame)
		row.add_child(editor.make_label("音"))
		var sound := LineEdit.new()
		sound.name = "Sound"
		sound.custom_minimum_size.x = 110
		sound.text = String(e.get("sound", ""))
		sound.text_changed.connect(func(t: String): set_break_event(i, "sound", t.strip_edges() if t.strip_edges() != "" else null))
		row.add_child(sound)
		var fx := OptionButton.new()
		fx.name = "Effect"
		for item in [["エフェクトなし", ""], ["煙", "smoke"], ["火と煙", "fire"]]:
			fx.add_item(item[0])
			fx.set_item_metadata(fx.item_count - 1, item[1])
			if item[1] == String(e.get("effect", "")): fx.select(fx.item_count - 1)
		fx.item_selected.connect(func(k: int):
			var v := String(fx.get_item_metadata(k))
			set_break_event(i, "effect", v if v != "" else null))
		row.add_child(fx)
		var remove := Button.new()
		remove.name = "Remove"
		remove.text = "消す"
		remove.pressed.connect(func():
			var list: Array = (draft.get("break_events", []) as Array).duplicate(true)
			list.remove_at(i)
			if list.is_empty(): _drop("break_events")
			else: _put("break_events", list)
			_show_record())
		row.add_child(remove)
		box.add_child(row)
	var add := Button.new()
	add.name = "ObjectMakerBreakEventAdd"
	add.text = "壊れる動きのコマに音・エフェクトを足す"
	add.pressed.connect(func():
		var list: Array = (draft.get("break_events", []) as Array).duplicate(true) if draft.get("break_events") is Array else []
		list.append({"frame": 1, "effect": "smoke"})
		_put("break_events", list)
		_show_record())
	box.add_child(add)
	_form.add_child(box)


func set_break_event(index: int, key: String, value: Variant) -> void:
	var list: Array = (draft.get("break_events", []) as Array).duplicate(true) if draft.get("break_events") is Array else []
	if index < 0 or index >= list.size(): return
	var e: Dictionary = list[index]
	if value == null: e.erase(key)
	else: e[key] = value
	list[index] = e
	_put("break_events", list)


func _percent_field(node_name: String, caption: String, key: String, fallback: float) -> void:
	var current := roundf(float(draft.get(key, fallback * 100.0)))
	_number(node_name, caption, current, 0, 100, func(v):
		if is_equal_approx(v, roundf(fallback * 100.0)): _drop(key)
		else: _put(key, int(v)))


func _set_consti(value: float, key: String) -> void:
	var saved: Variant = draft.get("consti", {})
	var table: Dictionary = (saved as Dictionary).duplicate() if saved is Dictionary else {}
	if roundi(value) == UnitStats.CONSTI_DEFAULT: table.erase(key)
	else: table[key] = clampi(roundi(value), 0, UnitStats.CONSTI_MAX)
	if table.is_empty(): _drop("consti")
	else: _put("consti", table)


# 同じ素材を開く場所と、物ごとの再生区間を並べて置く。
func _loop_fields(ids: Array, sources: Dictionary) -> void:
	var controls := HBoxContainer.new()
	controls.add_child(editor.make_label("ふだんの動き"))
	var loops := OptionButton.new()
	loops.name = "ObjectMakerLoopAnim"
	loops.add_item("なし（止まった絵）")
	for id: String in ids: loops.add_item(id)
	loops.select(maxi(0, ids.find(String(draft.get("anim", ""))) + 1))
	controls.add_child(loops)
	var edit: Button = editor._button("コマを編集…", _open_loop_clip.bind(sources))
	edit.name = "ObjectMakerFrameClipEdit"
	edit.disabled = loops.selected == 0
	controls.add_child(edit)
	_form.add_child(controls)

	var row := HBoxContainer.new()
	row.add_child(editor.make_label("繰り返す区間"))
	var tags := OptionButton.new()
	tags.name = "ObjectMakerLoopTag"
	_fill_loop_tags(tags, sources)
	row.add_child(tags)
	_form.add_child(row)
	tags.item_selected.connect(func(i: int) -> void:
		var tag: String = tags.get_item_metadata(i)
		if tag.is_empty():
			draft.erase("anim_tag")
			_put("name", draft.get("name", ""))
		else: _put("anim_tag", tag))
	loops.item_selected.connect(func(i: int) -> void:
		draft.erase("anim_tag")
		if i == 0:
			draft.erase("anim")
			_put("name", draft.get("name", ""))
		else: _put("anim", loops.get_item_text(i))
		_fill_loop_tags(tags, sources)
		edit.disabled = i == 0)


func _fill_loop_tags(choices: OptionButton, sources: Dictionary) -> void:
	choices.clear()
	choices.add_item("全コマ")
	choices.set_item_metadata(0, "")
	choices.select(0)
	var source: Dictionary = sources.get(draft.get("anim", ""), {})
	var tags: Variant = source.get("tags", {})
	if tags is Dictionary:
		var keys: Array = tags.keys()
		keys.sort()
		for tag: String in keys:
			if not FrameClipEditor.valid_range(tags[tag], source.get("frames", 0)): continue
			var index := choices.item_count
			choices.add_item(tag)
			choices.set_item_metadata(index, tag)
			if draft.get("anim_tag") == tag: choices.select(index)
	choices.disabled = choices.item_count <= 1


func _open_loop_clip(sources: Dictionary) -> void:
	var id := String(draft.get("anim", ""))
	if not sources.has(id): return
	var shelf = editor.tools[editor._tool_numbers.tool_assets]
	shelf.open_frame_clip(sources[id].world, id, _frame_clip_saved)


# 複製した場合は、作業中の物だけを新しい素材へ差し替える。
func _frame_clip_saved(id: String) -> void:
	if id != draft.get("anim", ""):
		_put("anim", id)
	_show_record()

# つながる物：同じ「仲間」の物が隣にあると、つながり方（単独・端・まっすぐ・角・T字・十字）で絵が変わる
const LINK_DIR_NAMES := ["東", "南", "西", "北"]

func _link_section() -> void:
	_form.add_child(_heading("つながる（城壁・柵など）"))
	_line("ObjectMakerConnect", "仲間の名前", str(draft.get("connect", "")), func(t: String):
		if t.strip_edges() == "": draft.erase("connect"); _put("cells", draft.get("cells", [[0, 0]]))
		else: _put("connect", t.strip_edges()))
	if draft.has("block"):
		_form.add_child(editor.make_note("同じ仲間の物を隣に置くと、つながった辺の胸壁が消え、1本の壁に見えます（箱の物は自動）。"))
		return
	_form.add_child(editor.make_note("同じ仲間の物が隣にあるとき、つながり方ごとの絵に替えます。押して PNG を選びます。足元は元の絵と同じ。無い形は元の絵のままです。"))
	var grid := GridContainer.new()
	grid.name = "ObjectMakerLinks"
	grid.columns = 4
	var links: Dictionary = draft.get("links", {})
	for mask in range(1, 16):
		var b := Button.new()
		b.name = "ObjectMakerLink_%d" % mask
		b.custom_minimum_size = Vector2(76, 26)
		b.text = link_caption(mask)
		b.tooltip_text = "%s：隣の仲間が %s にあるとき" % [BattleMapRef.link_shape(mask), link_dirs(mask)]
		if links.has(str(mask)):
			var lit := StyleBoxFlat.new()
			lit.bg_color = Color("#4f7a44")
			b.add_theme_stylebox_override("normal", lit)
			b.text += " ✓"
		b.pressed.connect(func(): _link_target = mask; _link_dialog.popup_centered_ratio(0.6))
		grid.add_child(b)
	_form.add_child(grid)


const BattleMapRef := preload("res://scripts/battle_map.gd")

static func link_dirs(mask: int) -> String:
	var out := ""
	for k in 4:
		if mask & (1 << k): out += LINK_DIR_NAMES[k]
	return out


static func link_caption(mask: int) -> String:
	return "%s %s" % [BattleMapRef.link_shape(mask), link_dirs(mask)]


# つながり方ごとの絵を取り込む（世界のフォルダの objects/<ID>_L<つながり>.png）
func import_link_image(mask: int, source: String) -> bool:
	var img := TilesetRes.load_png(source) if source.begins_with("res://") else Image.load_from_file(source)
	if img == null or mask <= 0 or mask > 15:
		_message.text = "画像を読めません：" + source
		return false
	var dir := root.path_join(world).path_join("objects")
	DirAccess.make_dir_recursive_absolute(dir)
	var file := "%s_L%d.png" % [selected_id, mask]
	if img.save_png(dir.path_join(file)) != OK:
		_message.text = "画像を保存できません"
		return false
	var links: Dictionary = draft.get("links", {})
	links[str(mask)] = "objects/" + file
	_put("links", links)
	_message.text = "「%s」の絵を取り込みました" % link_caption(mask)
	_show_record()
	return true


# 同じ世界の別素材を、被弾や破壊で差し替える設定と下見。
func _transition_fields() -> void:
	_form.add_child(_heading("条件を満たしたときに別の物へ変える"))
	var conditions: Label = editor.make_note("体力が最大の%d%%未満で壊れかけ、燃える物は%d%%未満で燃え始めます。景観の物は着火でも燃え始めます。体力が0になると壊れます。" % [roundi(Structures.damaged_ratio(draft) * 100), roundi(Structures.burning_ratio(draft) * 100)])
	conditions.name = "ObjectMakerTransitionConditions"
	_form.add_child(conditions)
	var materials: Array = objects().keys()
	materials.sort()
	var transitions: Dictionary = draft.get("transitions", {})
	for option in [["damaged", "壊れかけ"], ["burning", "燃え始め"], ["broken", "壊れたとき"]]:
		var state: String = option[0]
		var row := HBoxContainer.new()
		row.add_child(editor.make_label(option[1]))
		var choice := OptionButton.new()
		choice.name = "ObjectMakerTransition_" + state
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.clip_text = true
		choice.add_item("従来の状態変化（差し替えなし）")
		choice.set_item_metadata(0, "")
		for id: String in materials:
			if id == selected_id:
				continue
			var def: Dictionary = objects()[id]
			choice.add_item("%s（%s）" % [def.get("name", id), id])
			choice.set_item_metadata(choice.item_count - 1, id)
			if transitions.get(state) == id:
				choice.select(choice.item_count - 1)
		var current := String(transitions.get(state, ""))
		if not current.is_empty() and choice.selected == 0:
			var target: Dictionary = editor.map.object_defs.get(current, {}) if editor.map != null else {}
			var caption := "参照先が見つかりません（%s）" % current
			if current == selected_id:
				caption = "同じ物への差し替えはできません（%s）" % current
			elif not target.is_empty():
				caption = "%s（%s）" % [target.get("name", current), current]
			choice.add_item(caption)
			choice.set_item_metadata(choice.item_count - 1, current)
			choice.select(choice.item_count - 1)
		var art := TextureRect.new()
		art.name = "ObjectMakerTransitionArt_" + state
		art.custom_minimum_size = Vector2(64, 48)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_update_transition_art(choice, art)
		choice.item_selected.connect(func(index: int):
			_choose_transition(index, choice, state)
			_update_transition_art(choice, art))
		row.add_child(choice)
		row.add_child(art)
		_form.add_child(row)


# 選んだ定義の通常の絵。編集中の世界で読み、別世界を指す既存の設定は地図の定義も見る。
func _update_transition_art(choice: OptionButton, art: TextureRect) -> void:
	var id := String(choice.get_item_metadata(choice.selected))
	var image := _transition_image(id)
	art.texture = ImageTexture.create_from_image(image) if image != null and not image.is_empty() else null
	choice.tooltip_text = choice.text


func _transition_image(id: String) -> Image:
	if id.is_empty() or id == selected_id: return null
	if not objects().has(id):
		return editor.object_image(id) if editor.map != null and editor.map.object_defs.has(id) else null
	var def: Dictionary = objects()[id].duplicate()
	if def.has("block"):
		return BlockArt.make(def, int(def.get("height", 6)), 0)[0]
	var folder := root.path_join(world)
	var image: Image
	var region = def.get("atlas", [])
	if region is Array and region.size() == 4 and _library.has("atlas"):
		var atlas := folder.path_join(String(_library.atlas))
		if FileAccess.file_exists(atlas):
			image = TilesetRes.load_png(atlas).get_region(Rect2i(int(region[0]), int(region[1]), int(region[2]), int(region[3])))
	elif def.has("image"):
		var path := String(def.image)
		if not path.begins_with("res://") and not path.is_absolute_path(): path = folder.path_join(path)
		if FileAccess.file_exists(path): image = TilesetRes.load_png(path)
	if def.get("decal", false) and (def.has("paint") or image != null):
		if image != null: def["_img"] = image
		return DecalArt.preview(def, 0, 0)[0]
	return image


func _choose_transition(index: int, choice: OptionButton, state: String) -> void:
	var next: String = choice.get_item_metadata(index)
	var transitions: Dictionary = draft.get("transitions", {}).duplicate()
	if next.is_empty():
		transitions.erase(state)
	else:
		transitions[state] = next
	if transitions.is_empty():
		draft.erase("transitions")
		_put("name", draft.get("name", ""))
	else:
		_put("transitions", transitions)


# 建物（その場で絵を作る）：色・屋根の形・1階の高さ・ドア・日よけ・煙突・屋上
func _building_fields() -> void:
	_form.add_child(editor.make_note("建物の絵をその場で作ります。壁の高さは「高さ」、階の数は 高さ ÷ 1階の高さ です。"))
	var bd: Dictionary = (draft.block as Dictionary).building
	var set_b := func(k: String, v) -> void:
		var blk: Dictionary = draft.block
		var bb: Dictionary = blk.building
		if v == null: bb.erase(k)
		else: bb[k] = v
		blk.building = bb
		_put("block", blk)
		_textures.clear()
	for spec in [["wall", "壁", "#e4d8c0"], ["roof", "屋根", "#c4503c"], ["window", "窓", "#4f6f9c"], ["trim", "ドア・縁", "#7a5a3c"]]:
		var row := HBoxContainer.new()
		row.add_child(editor.make_label(spec[1]))
		var pick := ColorPickerButton.new()
		pick.name = "ObjectMakerBuilding_" + spec[0]
		pick.custom_minimum_size = Vector2(80, 28)
		pick.color = Color.from_string(str(bd.get(spec[0], spec[2])), Color.GRAY)
		pick.color_changed.connect(func(c: Color): set_b.call(spec[0], "#" + c.to_html(false)))
		row.add_child(pick)
		_form.add_child(row)
	var kind_row := HBoxContainer.new()
	kind_row.add_child(editor.make_label("屋根の形"))
	var kinds := OptionButton.new()
	kinds.name = "ObjectMakerRoofKind"
	var kind_ids := ["gable", "hip", "flat"]
	for k in ["切妻（三角）", "寄棟（四方に傾く）", "平ら（ビル）"]: kinds.add_item(k)
	kinds.select(maxi(0, kind_ids.find(str(bd.get("roof_kind", "gable")))))
	kinds.item_selected.connect(func(i): set_b.call("roof_kind", kind_ids[i]))
	kind_row.add_child(kinds)
	_form.add_child(kind_row)
	_number("ObjectMakerFloorH", "1階の高さ", float(bd.get("floor_h", 7)), 4, 20, func(v): set_b.call("floor_h", int(v)))
	_check("ObjectMakerDoor", "ドア", bool(bd.get("door", true)), func(on): set_b.call("door", on))
	_check("ObjectMakerChimney", "煙突", bool(bd.get("chimney", false)), func(on): set_b.call("chimney", on if on else null))
	_check("ObjectMakerRooftop", "屋上の機械（平らな屋根）", bool(bd.get("rooftop", false)), func(on): set_b.call("rooftop", on if on else null))
	_check("ObjectMakerAwning", "日よけ", bd.has("awning"), func(on): set_b.call("awning", "#3f8a5a" if on else null))


var _cell_tool := "cells"   # 足元の形のマスを押したときにすること
var _cell_grid: GridContainer
var _stroke_on := true      # なぞって塗るとき：占める（true）か外す（false）か。最初に押したマスで決まる
var _stroke := {}           # なぞっている間に塗ったマス


# 押したマスから、なぞる一筆を始める
func _start_stroke(b: Button) -> void:
	_stroke = {b: true}
	_stroke_on = not b.button_pressed


# 押したままなぞると、通ったマスにも同じことをする（押したボタンが動きを受け取るので、位置から下のマスを探す）
func _drag_cells(from: Button, event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or not (motion.button_mask & MOUSE_BUTTON_MASK_LEFT): return
	paint_at(from.get_global_transform() * motion.position)


# 画面の位置 at にあるマスを、今の一筆で塗る（試験からも呼ぶ）
func paint_at(at: Vector2) -> void:
	if _cell_grid == null or not is_instance_valid(_cell_grid): return
	for b: Button in _cell_grid.get_children():
		if _stroke.has(b) or not b.get_global_rect().has_point(at): continue
		_stroke[b] = true
		var parts := String(b.name).split("_")
		var c := Vector2i(int(parts[1]), int(parts[2]))
		if _cell_tool == "cells":
			if b.button_pressed != _stroke_on: b.button_pressed = _stroke_on
		else:
			b.set_pressed_no_signal(true)
			_press_cell(b, c, true)
		return
var _cell_height := 6


# マスの文字：足場は高さ、通れないは ×、通れるは ○（マスごとの決めがあるマスだけ）。
func _cell_caption(c: Vector2i) -> String:
	var footing: Variant = draft.get("footing", {})
	if not footing is Dictionary: return ""
	var v: Variant = footing.get("%d,%d" % [c.x, c.y])
	if v is String: return "×" if v == "block" else ("○" if v == "pass" else "")
	if v is int or v is float: return str(int(v))
	return ""


func _press_cell(b: Button, c: Vector2i, pressed: bool) -> void:
	if _cell_tool == "cells":
		_toggle_cell(c, pressed)
		if not pressed: _set_footing(c, null)
		b.text = _cell_caption(c)
		return
	# 足場・通れない・通れるは、押したマスを占めるマスにも入れる（外さない）
	if not pressed: b.set_pressed_no_signal(true)
	if not Check.has_cell(draft.get("cells", []), c.x, c.y): _toggle_cell(c, true)
	match _cell_tool:
		"walk": _set_footing(c, _cell_height)
		"block", "pass": _set_footing(c, _cell_tool)
		_: _set_footing(c, null)
	b.text = _cell_caption(c)


func _set_footing(c: Vector2i, value: Variant) -> void:
	var saved: Variant = draft.get("footing", {})
	var table: Dictionary = (saved as Dictionary).duplicate() if saved is Dictionary else {}
	var key := "%d,%d" % [c.x, c.y]
	if value == null:
		if not table.has(key): return
		table.erase(key)
	else: table[key] = value
	if table.is_empty(): _drop("footing")
	else: _put("footing", table)


func _toggle_cell(c: Vector2i, pressed: bool) -> void:
	var cells: Array = draft.get("cells", [])
	var found := -1
	for i in cells.size():
		if int(cells[i][0]) == c.x and int(cells[i][1]) == c.y: found = i
	if pressed and found < 0: cells.append([c.x, c.y])
	elif not pressed and found >= 0: cells.remove_at(found)
	cells.sort_custom(func(a, b): return a[1] < b[1] or (a[1] == b[1] and a[0] < b[0]))
	_put("cells", cells)


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#8edcc9"))
	return l


func _line(node_name: String, caption: String, value: String, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(editor.make_label(caption))
	var edit := LineEdit.new()
	edit.name = node_name
	edit.text = value
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_changed.connect(on_change)
	row.add_child(edit)
	_form.add_child(row)


# 橋の上と下（#49）：上に乗れる物の下を、別の兵がくぐれるか（定義の under）。くぐれるときだけ下のすき間の高さを出す
func _under_fields() -> void:
	var under: Variant = draft.get("under")
	var on: bool = under != null and not (under is bool and under == false)
	_check("ObjectMakerUnder", "下をくぐれる（橋の上と下を別の兵が同時に通れる）", on, func(b):
		if b: _put("under", {"clearance": ObjectUnder.DEFAULT_CLEARANCE})
		else: _drop("under")
		_show_record.call_deferred())
	if not on: return
	var clearance := ObjectUnder.clearance_of(under)
	var row := _number("ObjectMakerUnderClearance", "下のすき間（足場がこれより低いマスはくぐれない。1 で 2px）", float(clearance), 0, 120, func(v):
		_put("under", {"clearance": int(v)}))
	row.tooltip_text = "足場の高さがこの値以上のマスだけ、下を兵が通れます（橋の端の坂などは通れません）。下の地形が歩けない（深い川など）ならくぐれません"


func _number(node_name: String, caption: String, value: float, lo: float, hi: float, on_change: Callable, step := 1.0) -> Range:
	var row := HBoxContainer.new()
	row.add_child(editor.make_label(caption))
	var slider = preload("number_slider.gd").new()
	slider.name = node_name
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(on_change)
	row.add_child(slider)
	_form.add_child(row)
	return slider


# 足元の点（絵のどの点を置き位置に合わせるか）と、置き位置（足元の点が来るマスの中の位置）。
func _foot_section() -> void:
	var an: Array = draft.get("anchor", [0.5, 0.5])
	if _foot_capable():
		_form.add_child(_heading("足元の点（絵のこの点が置き位置に来る）"))
		_form.add_child(editor.make_note("下見の絵をドラッグするか、下見を押して矢印キーで動かせます。黄色の点が置き位置です。"))
		var f := _draft_foot(preview_texture())
		_foot_fields = [
			_number("ObjectMakerFootX", "絵の横（px）", f.x, -512, 4096, func(v): _set_foot(0, v)),
			_number("ObjectMakerFootY", "絵の縦（px）", f.y, -512, 4096, func(v): _set_foot(1, v))]
	elif not draft.has("block") and not draft.get("decal", false):
		_form.add_child(editor.make_note("絵を取り込むと、足元の点を直せます。"))
	_form.add_child(editor.make_note("置き位置（マス単位。0.5 なら左上のマスの真ん中。大きい物は占めるマスの真ん中に）"))
	_number("ObjectMakerAnchorX", "置き位置の右下がり", float(an[0]), -1, GRID, func(v): _set_anchor_axis(0, v), 0.25)
	_number("ObjectMakerAnchorY", "置き位置の左下がり", float(an[1]), -1, GRID, func(v): _set_anchor_axis(1, v), 0.25)


func _choice(node_name: String, caption: String, items: Array, current: String, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(editor.make_label(caption))
	var pick := OptionButton.new()
	pick.name = node_name
	for item in items:
		pick.add_item(item[0])
		pick.set_item_metadata(pick.item_count - 1, item[1])
		if item[1] == current: pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i: int): on_change.call(String(pick.get_item_metadata(i))))
	row.add_child(pick)
	_form.add_child(row)


func _check(node_name: String, caption: String, on: bool, on_change: Callable) -> void:
	var c := CheckBox.new()
	c.name = node_name
	c.text = caption
	c.button_pressed = on
	c.toggled.connect(on_change)
	_form.add_child(c)
