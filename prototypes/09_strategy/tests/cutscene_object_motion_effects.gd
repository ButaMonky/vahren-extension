# 物に付けた動きの効果（AviUtl2）を確かめる。採時の物の値（位置・回転・拡大率・縦横比・透明度）と、
# 再生用と編集下見の Canvas の両方の実際の画素。物は 0〜2 秒に出ている。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Chain := preload("res://scripts/strategy/cutscene_object_filter_chain.gd")
const Moves := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")

# 100×100 の4色の絵。x=960, y=590（絵の中央）に置くので x 910〜1010、y 540〜640。
const RED := Color(0.8, 0.2, 0.2)
const GREEN := Color(0.2, 0.8, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const WHITE := Color(0.9, 0.9, 0.9)
const TL := Vector2(935, 565)
const BR := Vector2(985, 615)
const FAR := Vector2(1300, 900)
const DIAGONAL := 2202.9071
const TOLERANCE := 3

var passed := 0
var failed := 0
var folder := ""
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://object-motion-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 50, 50), RED)
	image.fill_rect(Rect2i(50, 0, 50, 50), GREEN)
	image.fill_rect(Rect2i(0, 50, 50, 50), BLUE)
	image.fill_rect(Rect2i(50, 50, 50, 50), WHITE)
	image.save_png(folder.path_join("quarters.png"))
	_poses()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show(_shot([]))
		background = (await _read([FAR]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _shot(effects: Array) -> Dictionary:
	var track := {"id": "picture", "kind": "portrait", "start": 0.0, "end": 2.0,
		"source": folder.path_join("quarters.png"), "properties": {"x": 960.0, "y": 590.0, "scale": 1.0}}
	if not effects.is_empty():
		track.attached_effects = effects
	return {"duration": 2.0, "tracks": [track]}


# その時刻の物の値（採時の結果）。
func _pose(effect: Variant, at: float) -> Dictionary:
	var shot := _shot(effect if effect is Array else [effect])
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	var frame: Array = Cuts.sample(shot, at, false).portraits
	return frame[0].pose if not frame.is_empty() else {}


func _script(source: String, at := 0.5) -> Dictionary:
	return _pose(_effect("スクリプト制御", {}, {"スクリプト": source}), at)


# スクリプト制御：Lua の文が obj の値を変え、物の値に重なる。
func _scripts() -> void:
	var pose := _script("")
	_about(pose.x, 960.0, "空のスクリプトは何もしない")
	pose = _script("obj.ox = 100\nobj.oy = -50\nobj.rz = 30\nobj.zoom = 2\nobj.alpha = 0.5")
	_about(pose.x, 1060.0, "obj.ox で右へ")
	_about(pose.y, 540.0, "obj.oy で上へ")
	_about(pose.rotation, 30.0, "obj.rz で回る")
	_about(pose.scale, 2.0, "obj.zoom で拡大")
	_about(pose.opacity, 0.5, "obj.alpha で薄く")
	# 時刻で動く。obj.time は物が出てからの秒数、obj.x は画面の中心からの位置。
	pose = _script("obj.ox = obj.time * 100", 1.5)
	_about(pose.x, 1110.0, "obj.time で動く")
	pose = _script("obj.oy = obj.x + obj.frame", 0.5)
	_about(pose.y, 590.0 + 0.0 + 30.0, "obj.x と obj.frame を読める")
	pose = _script("obj.rx = math.sin(math.pi / 2) * 45\nobj.ry = 10")
	_about(pose.rotation_x, 45.0, "math を使える")
	_about(pose.rotation_y, 10.0, "obj.ry")
	# obj.rand は同じ種とコマなら同じ値で、範囲に収まる。
	var first := _script("obj.ox = obj.rand(-50, 50, 7)", 0.5)
	var again := _script("obj.ox = obj.rand(-50, 50, 7)", 0.5)
	_check(first.x == again.x and first.x >= 910.0 and first.x <= 1010.0, "obj.rand は決まった値で範囲内 %s" % first.x)
	# 誤った文・止まらない文・数でない値は何も変えない。絵を描く命令は何もしない。
	_about(_script("obj.ox = ").x, 960.0, "文の誤りは何もしない")
	_about(_script("while true do end").x, 960.0, "止まらない文は止めて何もしない")
	_about(_script("obj.ox = 'abc'").x, 960.0, "数でない値は何もしない")
	_about(_script("obj.effect('ぼかし', '範囲', 10)\nobj.draw()\nobj.ox = 5").x, 965.0, "描く命令は無視して続ける")
	_about(_script("os = nil\nobj.ox = io == nil and 1 or 2").x, 961.0, "ファイルや外の命令は使えない")


func _about(got: Variant, expected: float, label: String, tolerance := 0.01) -> void:
	_check(got is float and absf(got - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


func _poses() -> void:
	var pose := _pose([], 0.5)
	_about(pose.x, 960.0, "効果なし X")
	_scripts()
	# 座標・拡大率・透明度・回転は値をそのまま足す・掛ける。
	pose = _pose(_effect("座標", {"effect_86_01": 100.0, "effect_86_02": -40.0}), 0.5)
	_about(pose.x, 1060.0, "座標 X")
	_about(pose.y, 550.0, "座標 Y")
	pose = _pose(_effect("拡大率", {"effect_87_01": 200.0}), 0.5)
	_about(pose.scale, 2.0, "拡大率 200%")
	pose = _pose(_effect("拡大率", {"effect_87_02": 50.0}), 0.5)
	_about(pose.scale, 1.0, "拡大率 X 50% の大きさ")
	_about(pose.aspect, 50.0, "拡大率 X 50% は横に縮む")
	pose = _pose(_effect("拡大率", {"effect_87_03": 50.0}), 0.5)
	_about(pose.aspect, -50.0, "拡大率 Y 50% は縦に縮む")
	pose = _pose(_effect("透明度", {"effect_88_01": 25.0}), 0.5)
	_about(pose.opacity, 0.75, "透明度 25")
	pose = _pose(_effect("回転", {"effect_89_01": 10.0, "effect_89_02": 20.0, "effect_89_03": 45.0}), 0.5)
	_about(pose.rotation_x, 10.0, "回転 X")
	_about(pose.rotation_y, 20.0, "回転 Y")
	_about(pose.rotation, 45.0, "回転 Z")
	# 振動：周期のコマ数ごとに向きが入れ替わる。周期 1 なら 1 コマごと。
	var steady := _effect("振動", {}, {"ランダムに強さを変える": false})
	pose = _pose(steady, 0.5)
	_about(pose.x, 970.0, "振動（30 コマ目）X")
	_about(pose.y, 600.0, "振動（30 コマ目）Y")
	pose = _pose(steady, 31.0 / 60.0)
	_about(pose.x, 950.0, "振動（31 コマ目）X")
	pose = _pose(_effect("振動", {"effect_68_04": 4.0}, {"ランダムに強さを変える": false}), 1.0 / 60.0)
	_about(pose.x, 960.0 + 10.0 * cos(PI / 4.0), "振動（周期 4 の 1 コマ目）X")
	pose = _pose(_effect("振動", {"effect_68_04": 4.0}, {"ランダムに強さを変える": false, "複雑に振動": true}), 0.0)
	_about(pose.x, 960.0 + 10.0 * (0.5 + 0.25 + 0.125), "複雑に振動（0 コマ目）X")
	var random := []
	for frame in 8:
		random.append(float(_pose(_effect("振動"), frame / 60.0).x) - 960.0)
	_check(random.all(func(v: float) -> bool: return absf(v) <= 10.0001), "振動（強さはばらつくが振幅を超えない）%s" % [random])
	_check(random.any(func(v: float) -> bool: return absf(absf(v) - 10.0) > 0.5), "振動（強さがばらつく）%s" % [random])
	_check(float(_pose(_effect("振動"), 0.25).x) == float(_pose(_effect("振動"), 0.25).x), "振動（同じ時刻は同じ値）")
	# 震える：振幅・角度の中で毎コマ変わる。間隔を付けるとなめらかにつながる。
	var shakes := []
	for frame in 6:
		var p := _pose(_effect("震える"), frame / 60.0)
		shakes.append(Vector3(float(p.x) - 960.0, float(p.y) - 590.0, float(p.get("rotation", 0.0))))
	_check(shakes.all(func(v: Vector3) -> bool: return absf(v.x) <= 5.0 and absf(v.y) <= 5.0 and absf(v.z) <= 10.0),
		"震える（振幅・角度の中）%s" % [shakes])
	_check(shakes[0] != shakes[1] or shakes[1] != shakes[2], "震える（毎コマ変わる）")
	var smooth_a := float(_pose(_effect("震える", {"effect_70_03": 50.0}), 0.5).x)
	var smooth_b := float(_pose(_effect("震える", {"effect_70_03": 50.0}), 0.5 + 1.0 / 60.0).x)
	_check(absf(smooth_a - smooth_b) < 2.0, "震える（間隔 50 はなめらか）%s %s" % [smooth_a, smooth_b])
	# 振り子：sin(経過秒 × 速さ × π) × 角度。
	_about(_pose(_effect("振り子"), 0.25).rotation, 30.0, "振り子（0.25 秒）")
	_about(_pose(_effect("振り子"), 0.75).rotation, -30.0, "振り子（0.75 秒）")
	# 弾む：速さ 20 で 0.5 秒ごとに弾み、真ん中で高さ 150 まで上がる。
	_about(_pose(_effect("弾む"), 0.25).y, 440.0, "弾む（頂点）")
	_about(_pose(_effect("弾む"), 0.5).y, 590.0, "弾む（着地）")
	_about(_pose(_effect("弾む", {"effect_72_03": 90.0}), 0.25).x, 1110.0, "弾む（角度 90 は右へ）")
	# 反復移動：sin(経過秒 × 速さ × π / 10) × 距離 を角度の向きへ。
	_about(_pose(_effect("反復移動"), 0.25).y, 490.0, "反復移動（角度 0 は上へ）")
	_about(_pose(_effect("反復移動", {"effect_73_03": 90.0}), 0.75).x, 860.0, "反復移動（角度 90・0.75 秒）")
	# 拡大縮小して登場：始めは透明で 3 倍、0.3 秒で元に戻る。
	pose = _pose(_effect("拡大縮小して登場"), 0.0)
	_about(pose.opacity, 0.0, "拡大縮小して登場（始め）透明度")
	_about(pose.scale, 3.0, "拡大縮小して登場（始め）拡大率")
	pose = _pose(_effect("拡大縮小して登場"), 0.15)
	_about(pose.opacity, cos(PI / 4.0), "拡大縮小して登場（途中）透明度")
	_about(pose.scale, 1.5, "拡大縮小して登場（途中・加減速）拡大率")
	pose = _pose(_effect("拡大縮小して登場", {}, {"加減速": false}), 0.15)
	_about(pose.scale, 2.0, "拡大縮小して登場（途中・加減速なし）拡大率")
	pose = _pose(_effect("拡大縮小して登場"), 0.5)
	_about(pose.opacity, 1.0, "拡大縮小して登場（終わった後）透明度")
	_about(pose.scale, 1.0, "拡大縮小して登場（終わった後）拡大率")
	pose = _pose(_effect("拡大縮小して登場", {"effect_61_01": -0.3}), 1.85)
	_about(pose.scale, 1.5, "拡大縮小して退場（時間が負なら終わり際）")
	_about(_pose(_effect("拡大縮小して登場", {"effect_61_01": 0.0}), 0.0).scale, 1.0, "拡大縮小して登場（時間 0 はかけない）")
	# 広がって登場：横（縦方向なら縦）が 0 から広がる。
	_about(_pose(_effect("広がって登場"), 0.15).aspect, 25.0, "広がって登場（途中）")
	_about(_pose(_effect("広がって登場", {}, {"縦方向": true}), 0.15).aspect, -25.0, "広がって登場（縦方向）")
	_about(_pose(_effect("広がって登場"), 0.5).aspect, 0.0, "広がって登場（終わった後）")
	# 起き上がって登場：始めは X 軸で 90 度倒れていて、起き上がる。
	_about(_pose(_effect("起き上がって登場"), 0.0).rotation_x, -90.0, "起き上がって登場（始め）")
	_about(_pose(_effect("起き上がって登場"), 1.0).rotation_x, 0.0, "起き上がって登場（終わった後）")
	_about(_pose(_effect("起き上がって登場", {"effect_65_02": 0.0}), 0.3).rotation_x, -22.5, "起き上がって登場（勢い 0 は t²）")
	# ランダム間隔で落ちながら登場：間隔 0 なら上から距離ぶん落ちてくる。
	pose = _pose(_effect("ランダム間隔で落ちながら登場", {"effect_62_02": 0.0}), 0.25)
	_about(pose.y, 590.0 - 400.0 * 0.25, "落ちながら登場（途中・加減速）")
	_about(pose.opacity, cos(PI / 8.0), "落ちながら登場（途中）透明度")
	_about(_pose(_effect("ランダム間隔で落ちながら登場", {"effect_62_02": 0.0}), 0.6).y, 590.0, "落ちながら登場（終わった後）")
	# 弾んで登場：横から弾みながら来る。
	pose = _pose(_effect("弾んで登場"), 0.25)
	_about(pose.x, 960.0 + DIAGONAL * 0.875, "弾んで登場 X", 0.1)
	_about(pose.y, 390.0, "弾んで登場 Y（弾みの頂点）")
	_about(_pose(_effect("弾んで登場"), 2.0).x, 960.0, "弾んで登場（終わり）")
	# 画面外から登場：角度の向きの画面外から来て、動く向きに方向ブラーがかかる。
	pose = _pose(_effect("画面外から登場"), 0.25)
	_about(pose.x, 960.0 + DIAGONAL * 0.5, "画面外から登場 X", 0.1)
	var nested: Array = pose.get("object_effects", [])
	_check(nested.size() == 1 and nested[0].filter_name == "方向ブラー", "画面外から登場は方向ブラーを掛ける")
	if nested.size() == 1:
		_about(Chain.number(nested[0], "filter_14_01"), DIAGONAL / 37.5, "画面外から登場の方向ブラーの範囲", 0.01)
		_about(Chain.number(nested[0], "filter_14_02"), 90.0, "画面外から登場の方向ブラーの角度")
	_check(not _pose(_effect("画面外から登場"), 0.6).has("object_effects"), "画面外から登場（終わった後は方向ブラーなし）")
	var mixed := _pose([_effect("色調補正"), _effect("画面外から登場"), _effect("透明度"), _effect("ぼかし")], 0.25)
	var names: Array = mixed.get("object_effects", []).map(func(item: Dictionary) -> String: return item.filter_name)
	_check(names == ["色調補正", "方向ブラー", "ぼかし"], "フィルタの並びは効果の位置に入る %s" % [names])
	# ランダム方向から登場：遠くから回りながら来て、明るさが変わる。
	pose = _pose(_effect("ランダム方向から登場"), 0.0)
	_check(Vector2(float(pose.x) - 960.0, float(pose.y) - 590.0).length() > 2000.0, "ランダム方向から登場（始めは遠く）")
	_about(pose.scale, 2.0, "ランダム方向から登場（始めは 2 倍）")
	nested = pose.get("object_effects", [])
	_check(nested.size() == 1 and nested[0].filter_name == "色調補正", "ランダム方向から登場は明るさを変える")
	pose = _pose(_effect("ランダム方向から登場"), 1.6)
	_about(pose.x, 960.0, "ランダム方向から登場（終わった後）")
	_check(not pose.has("object_effects"), "ランダム方向から登場（終わった後は明るさそのまま）")
	# リール回転：物の長さ 2 秒で回転数 0 なら 4 回転。0.5 秒では絵が 0.343 周ぶん下へ送られ、縦にぼかす。
	pose = _pose(_effect("リール回転"), 0.5)
	var reel: Array = pose.get("object_effects", [])
	_check(reel.map(func(item: Dictionary) -> String: return item.filter_name) == ["画像ループ", "ぼかし"], "リール回転のフィルタの並び")
	if reel.size() == 2:
		var sized := Chain._sized(reel[0], Rect2(-50, -50, 100, 100))
		_about(Chain.number(sized, "effect_50_04"), 100.0 * fposmod(4.0 * (pow(1.0 - cos(PI / 4.0), 2.0) - 1.0), 1.0), "リール回転の送り", 0.01)
		_about(Chain.number(sized, "effect_50_03"), 0.0, "リール回転は横に送らない")
		var middle: Array = _pose(_effect("リール回転"), 1.0).object_effects
		_about(Chain.number(Chain._sized(middle[1], Rect2(-50, -50, 100, 100)), "filter_11_01"), 2.0 / 120.0 * 4.0 * 100.0,
			"リール回転のぼかし（真ん中で最大）", 0.01)
		_about(Chain.number(middle[1], "filter_11_02"), -100.0, "リール回転は縦にぼかす")
	var sideways: Array = _pose(_effect("リール回転", {}, {"横回転": true}), 0.5).object_effects
	_about(Chain.number(Chain._sized(sideways[0], Rect2(-50, -50, 100, 100)), "effect_50_03"),
		-100.0 * fposmod(4.0 * (pow(1.0 - cos(PI / 4.0), 2.0) - 1.0), 1.0), "リール回転（横回転）の送り", 0.01)
	# 何処からともなく登場：出始めの間、毎コマばらばらの透明度・縦横比で、ぼかし・明るさ・位置ずらしを掛ける。
	for frame in 4:
		pose = _pose(_effect("何処からともなく登場"), frame / 60.0)
		var listed: Array = pose.get("object_effects", []).map(func(item: Dictionary) -> String: return item.filter_name)
		_check(listed == ["ぼかし", "色調補正", "クリッピング"], "何処からともなく登場のフィルタの並び %s" % [listed])
		_check(float(pose.opacity) >= 0.0 and float(pose.opacity) <= 1.0, "何処からともなく登場の透明度 %s" % pose.opacity)
		_check(absf(float(pose.aspect)) >= 50.0 and absf(float(pose.aspect)) <= 90.0, "何処からともなく登場の縦横比 %s" % pose.aspect)
	_check(not _pose(_effect("何処からともなく登場"), 0.4).has("object_effects"), "何処からともなく登場（終わった後）")
	# 物の大きさの割合の値は、その効果をかける前の物の大きさで画素に直す。
	var share := {"kind": Filters.EFFECT, "enabled": true, "filter_name": "クリッピング", "properties": {}, "filter_options": {},
		"of_size": {"move": Vector2(0.5, -0.25)}}
	_check(Chain._clip_shift(Chain._sized(share, Rect2(0, 0, 200, 80))) == Vector2(100, -20), "大きさの割合で動かす量")
	# 無効な効果はかけない。
	var off := _effect("座標", {"effect_86_01": 100.0})
	off.enabled = false
	_about(_pose(off, 0.5).x, 960.0, "無効な座標")
	# 式そのもの。
	_about(Moves.rise(1.0, 2.0), 1.0, "起き上がりの式（始め）")
	_about(Moves.rise(0.0, 2.0), 0.0, "起き上がりの式（終わり）")
	_check(Moves.rand(0, 100, 0, 5, 1) == Moves.rand(0, 100, 0, 5, 1), "乱数は同じ入力で同じ")


func _cases(label: String) -> void:
	var got: Array = await _look([], [TL, BR])
	_check(_near(got[0], RED) and _near(got[1], WHITE), "%s 効果なし" % label)
	got = await _look(_effect("座標", {"effect_86_01": 200.0}), [TL, TL + Vector2(200, 0)])
	_check(_empty(got[0]) and _near(got[1], RED), "%s 座標で動く %s" % [label, got])
	got = await _look(_effect("透明度", {"effect_88_01": 50.0}), [TL])
	_check(_near(got[0], RED * 0.5 + background * 0.5, 4), "%s 透明度 50 %s" % [label, got])
	got = await _look(_effect("拡大縮小して登場"), [TL], 0.0)
	_check(_empty(got[0]), "%s 拡大縮小して登場（始めは透明）%s" % [label, got])
	got = await _look(_effect("拡大縮小して登場"), [TL], 0.5)
	_check(_near(got[0], RED), "%s 拡大縮小して登場（終わった後）%s" % [label, got])
	got = await _look(_effect("画面外から登場"), [TL, BR], 0.25)
	_check(_empty(got[0]) and _empty(got[1]), "%s 画面外から登場（途中は画面の外）%s" % [label, got])
	got = await _look(_effect("画面外から登場", {"effect_59_02": 0.0}), [TL, BR], 0.6)
	_check(_near(got[0], RED) and _near(got[1], WHITE), "%s 画面外から登場（終わった後）%s" % [label, got])
	# 数4なら、右・下・左・上の4方向から写しが同時に来る（終わる直前は物の周りに少しずつはみ出る）。
	got = await _look(_effect("画面外から登場", {"effect_59_03": 4.0}), [Vector2(1030, 590), Vector2(960, 520), Vector2(1045, 525)], 0.49)
	_check(not _empty(got[0]) and not _empty(got[1]) and _empty(got[2]), "%s 画面外から登場（数4）%s" % [label, got])
	got = await _look(_effect("画面外から登場"), [Vector2(1030, 590), Vector2(960, 520)], 0.49)
	_check(not _empty(got[0]) and _empty(got[1]), "%s 画面外から登場（数1は1方向だけ）%s" % [label, got])
	got = await _look(_effect("リール回転"), [TL, TL + Vector2(50, 0)], 0.5)
	_check(_near(got[0], BLUE, 6) and _near(got[1], WHITE, 6), "%s リール回転（下へ送られる）%s" % [label, got])
	got = await _look(_effect("リール回転", {}, {"横回転": true}), [TL, BR], 0.5)
	_check(_near(got[0], GREEN, 6) and _near(got[1], BLUE, 6), "%s リール回転（横回転は左へ送られる）%s" % [label, got])
	got = await _look(_effect("何処からともなく登場"), [FAR], 0.05)
	_check(_empty(got[0]), "%s 何処からともなく登場（遠くには出ない）" % label)
	got = await _look(_effect("何処からともなく登場"), [TL, BR], 0.5)
	_check(_near(got[0], RED) and _near(got[1], WHITE), "%s 何処からともなく登場（終わった後）%s" % [label, got])
	got = await _look(_effect("広がって登場"), [TL, Vector2(960, 590)], 0.05)
	_check(_empty(got[0]) and not _empty(got[1]), "%s 広がって登場（途中は横が細い）%s" % [label, got])


func _look(effect: Variant, points: Array, at := 0.5) -> Array:
	_show(_shot(effect if effect is Array else [effect]), at)
	return await _read(points)


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


func _show(shot: Dictionary, at := 0.5) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(at)


func _read(points: Array) -> Array:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _finish() -> void:
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
