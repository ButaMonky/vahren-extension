# #1650 設定値だけでなく、編集下見に出た画素を確認する。
# 反対側の背景と、編集下見ではない共有描画（ゲーム内の再生と同じ Canvas）も同じ座標で比較する。
# 色調補正は下見と再生で同じ処理（cutscene_object_filter_chain.gd）なので、共有描画にも同じ色が出る。
extends "res://tests/editor_issue_1645_band_menu.gd"

const Playback := preload("res://scripts/strategy/cutscene_canvas.gd")
const VALUE := "StoryPropertyValue_attached_0_filter_00_01"
const POINTS := [Vector2(827,627), Vector2(1093,627), Vector2(560,627), Vector2(1360,627)]
# 素材 RGBA=(208,96,48,128)、帯 opacity=.5。下地は (16,32,48) と (232,208,192)。
# 合成の期待値は直線補正式で別途手計算し、実装の色関数・キャッシュを使わない。
const BASE := [Color8(16,32,48),Color8(232,208,192)]
const EXPECTED := {
	100: [Color8(64,48,48),Color8(226,180,156)],
	75: [Color8(51,42,45),Color8(213,174,153)],
	50: [Color8(38,36,42),Color8(200,168,150)],
	0: [Color8(12,24,36),Color8(174,156,144)],
	125: [Color8(76,54,51),Color8(238,186,159)],
	200: [Color8(76,72,60),Color8(238,204,168)],
}
const EFFECTS_MENU := "オブジェクトにフィルタ効果を追加"
const DRAW_TOLERANCE := 2
const ALPHA_TOLERANCE := 0.025
var host: Board
var other: Playback
var surface: SubViewport
var edit_document: Dictionary
var saved_snapshot: Dictionary


# 半透明の四角形が左右の暗い背景・明るい背景にまたがる。
func _square(id: String, layer: int, x: float, side: float, color: String, opacity: float) -> Dictionary:
	return {"id":id,"kind":Board.Cuts.FRAME_CLIP,"layer":layer,"start":0.0,"end":4.0,
		"figure":{"type":"四角形","rounded":false},
		"properties":{"x":x,"y":540.0,"scale":1.0,"figure_size":side,"color":color,"opacity":opacity}}


# 実際の下見の位置・倍率から読み、枠や中央の操作ハンドルを避ける。
func _probe(canvas: Playback, label: String, brightness: int) -> void:
	_probe_colors(canvas, label, EXPECTED[brightness])


func _probe_colors(canvas: Playback, label: String, expected_pair: Array) -> void:
	var viewport := canvas.get_viewport()
	var pixels := viewport.get_texture().get_image()
	var logical_size := Vector2(viewport.get_visible_rect().size)
	if pixels == null or pixels.is_empty() or logical_size.x <= 0.0 or logical_size.y <= 0.0:
		_check(false,label+" 描画なしまたは座標なし")
		return
	var ratio := Vector2(pixels.get_size()) / logical_size
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var measured: Array[Color] = []
	var positions: Array[Vector2i] = []
	for i in POINTS.size():
		var target: Vector2 = POINTS[i]
		var pos := Vector2i(((transform * target) * ratio).round())
		if not Rect2i(Vector2i.ZERO,pixels.get_size()).has_point(pos) or pos in positions:
			_check(false, "%s 読取位置不正 点%d=%s 論理=%s 画像=%s" % [label,i,pos,logical_size,pixels.get_size()])
			return
		positions.append(pos)
		measured.append(pixels.get_pixelv(pos))
	print(label," logical=",logical_size," image=",pixels.get_size()," probes=",positions," rgba=",measured)
	for i in measured.size():
		var got: Color = measured[i]
		var expected: Color = expected_pair[i] if i < 2 else BASE[i-2]
		_check(absi(got.r8-expected.r8)<=DRAW_TOLERANCE and absi(got.g8-expected.g8)<=DRAW_TOLERANCE \
			and absi(got.b8-expected.b8)<=DRAW_TOLERANCE and got.a8==255,
			"%s 点%d 実測=%s 期待=%s" % [label,i,got.to_html(),expected.to_html()])
	# 2 背景の赤成分差で、各数値の結果から「素材α×帯opacity」を独立に測る。
	var outer_delta := measured[3].r8 - measured[2].r8
	_check(outer_delta > 200, label+" 暗明の対照差")
	if outer_delta > 200:
		var effective_alpha := 1.0 - (measured[1].r8-measured[0].r8) / float(outer_delta)
		print(label," effective_alpha=",effective_alpha)
		_check(absf(effective_alpha-0.25098)<=ALPHA_TOLERANCE, label+" 実効αは約0.251")


# 編集側には seek を足さない。別描画は参照の違う同内容を固定時刻で一度描くだけ（同じ明るさになる）。
func _observe(label: String, expected: Dictionary, brightness: int, pos: int, total: int) -> void:
	var other_document: Dictionary = host.shot.duplicate(true)
	other.present(other_document)
	other.seek(1.0)
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	await _settle()
	_check(is_same(host.shot,edit_document) and host.shot == expected and Board.Cuts.validate(host.shot).is_empty(),
		label+" 同一作品の指定項目以外を変更しない")
	_check(other_document == expected and other.shot == expected and other.seconds == 1.0,label+" 共有描画の文書と時刻")
	var history := host.get_edit_history()
	_check(history.position == pos and history.labels.size() == total,label+" 履歴位置と長さ")
	_check(host._saved_model == saved_snapshot and host._last_model == expected \
		and host.is_edit_dirty() == (expected != saved_snapshot),label+" 元の基準と編集中の保存状態")
	_check(host.selected == 2 and host.time == 1.0 and host._canvas.seconds == 1.0 \
		and not host._playing and host._canvas._playing.is_empty() and other._playing.is_empty(),
		label+" 帯の選択・時刻・停止状態")
	_probe(host._canvas, label+" 編集",brightness)
	_probe(other,label+" 共有",brightness)


# 帯の右クリック、実際の数値欄、効果見出しを順に操作する。
func _exercise() -> void:
	var baseline_failures := failed
	host.edit_shot({"duration":4.0,"layer_order":"free","tracks":[
		_square("dark",1,480,960,"#102030ff",1),
		_square("light",2,1440,960,"#e8d0c0ff",1),
		_square("test",3,960,600,"#d0603080",0.5)]})
	host.select_track(2)
	host.seek(1.0)
	await _settle()
	var popup := await _open(host,2)
	if popup == null or _index(popup,EFFECTS_MENU) < 0:
		_check(false,"帯メニューにフィルタ項目なし")
		return
	var filters := _sub(popup,EFFECTS_MENU)
	if filters == null or _index(filters,"色調整") < 0:
		_check(false,"色調整の分類なし")
		return
	var color_effects := _sub(filters,"色調整")
	if color_effects == null or _index(color_effects,"色調補正") < 0 or _disabled(color_effects,"色調補正"):
		_check(false,"色調補正を選べない")
		return
	_choose(color_effects,"色調補正")
	popup.hide()
	await _settle()
	var number := host._fields.find_child(VALUE,true,false) as SpinBox
	var header := host._fields.find_child("StoryEffectHeading_attached_0",true,false)
	if number == null or header == null or not number.is_visible_in_tree() or number.value != 100.0:
		_check(false,"設定欄の初期値")
		return
	var effects: Array = host._current().get("attached_effects", [])
	if effects.size() != 1:
		_check(false,"帯に効果を1件だけ付ける")
		return
	# 保存済みを論理上再現。ファイルへの書き出しはしない。
	host.mark_edit_saved(false)
	edit_document = host.shot
	saved_snapshot = host.shot.duplicate(true)
	var before := saved_snapshot.duplicate(true)
	var pos: int = host.get_edit_history().position
	await _observe("100",before,100,pos,pos)
	if failed != baseline_failures:
		print("100 と対照が不成立。効果の RED として扱わない。")
		return
	var dark := before.duplicate(true)
	dark.tracks[2].attached_effects[0].properties.filter_00_01 = 75.0
	number.value = 75.0
	await _observe("75",dark,75,pos+1,pos+1)
	var disabled := dark.duplicate(true)
	disabled.tracks[2].attached_effects[0].enabled = false
	header = host._fields.find_child("StoryEffectHeading_attached_0",true,false)
	var toggle := header.get_node_or_null("StoryHeadingVisible") as Button if header != null else null
	if toggle == null:
		_check(false,"見出しボタン")
		return
	toggle.pressed.emit()
	await _observe("無効",disabled,100,pos+2,pos+2)
	_check(host.undo_edit(),"無効を戻す")
	await _observe("無効の取消",dark,75,pos+1,pos+2)
	_check(host.undo_edit(),"明るさを戻す")
	await _observe("明るさの取消",before,100,pos,pos+2)
	# 履歴は別の辞書に静止したまま、戻す前後の値を保つ。
	if host._history.size() != pos+2:
		_check(false, "2操作の履歴がない")
		return
	_check(host._history[pos].before == before and host._history[pos].after == dark \
		and host._history[pos+1].before == dark and host._history[pos+1].after == disabled,
		"2操作の変更前後の履歴スナップショット")
	# 形が同じなら数値変更のたびに SVG を画像化し直さない。
	var count: int = host._canvas._figure_renderer._cache.size()
	var pixels: int = host._canvas._figure_renderer._pixels
	for v: int in [50,0,125,200]:
		var next := before.duplicate(true)
		next.tracks[2].attached_effects[0].properties.filter_00_01 = float(v)
		number = host._fields.find_child(VALUE,true,false) as SpinBox
		if number == null:
			_check(false,"取消後の設定欄")
			return
		number.value = float(v)
		pos += 1
		await _observe(str(v),next,v,pos,pos)
	_check(host._canvas._figure_renderer._cache.size()==count and host._canvas._figure_renderer._pixels==pixels,
		"明るさの連続変更で保持画像を増やさない")


# 画面あり、2解像度でテストする。
func _run() -> void:
	if DisplayServer.get_name()=="headless":
		print("実描画が必要")
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface = SubViewport.new()
	surface.size = Vector2i(480,270)
	surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(surface)
	other = Playback.new()
	other.size = Vector2(surface.size)
	surface.add_child(other)
	var sizes := {}
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var logical := root.get_visible_rect().size
		var physical := root.get_texture().get_size()
		sizes[[logical,physical]] = true
		print("要求解像度 ",extent," 実窓 ",root.size," 論理 ",logical," 画像 ",physical,
			" DPI ",DisplayServer.screen_get_dpi(root.current_screen))
		var beforehand := failed
		await _exercise()
		print("この解像度の失敗 ",failed-beforehand)
	_check(sizes.size()==2,"異なる2つの描画サイズ")
	host.free()
	surface.free()
	print("編集下見の明るさ 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
