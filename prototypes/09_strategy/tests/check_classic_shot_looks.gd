# #1689 原作式の技 段階4「見た目」（docs/codex/tasks/CLASSIC-SKILL.md §3）。自作の数値と、試験の中で作る小さな絵だけを使う。
#   部品の欄を描く形にする（image・anime・bright・color・rotate・alpha_butt/tip・flash・shake・ground）、
#   コマ送りの何枚目か・回す角度・drop の傾き、刻みごとの弾の突き合わせ（経過・出た弾・消えた弾）、
#   技のエディターの再生が高さ・不透明度・揺れ・光を記録する。
# 使い方：godot --headless --path . --script res://tests/check_classic_shot_looks.gd
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")
const Playback := preload("res://scripts/strategy/classic_skill_playback.gd")
const DIR := "user://test_classic_shot_looks"
const STRIP := DIR + "/strip.png"

var passed := 0
var failed := 0


func _initialize() -> void:
	_style()
	_frames_and_angles()
	_tracker()
	_texture()
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_looks"), "戦闘ライブラリが見た目の値を返す"):
		_playback()
		_playback_throw()
	print("check_classic_shot_looks: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 横に4コマ並べた 32×8 の絵（1コマ 8×8、赤・緑・青・白）を作る。
static func make_strip(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var image := Image.create_empty(32, 8, false, Image.FORMAT_RGBA8)
	var colors := [Color.RED, Color.GREEN, Color.BLUE, Color.WHITE]
	for k in 4:
		image.fill_rect(Rect2i(k * 8, 0, 8, 8), colors[k])
	image.save_png(path)


func _style() -> void:
	var plain := Looks.style({})
	_check(plain.image == "" and plain.anime == 1 and not plain.bright and plain.color == Color.WHITE and plain.spin == 0.0
		and not plain.face and plain.alpha_butt < 0.0 and not plain.flash and plain.shake == 0.0 and not plain.ground,
		"欄が無い部品は絵の無い弾（今までの光の線）")
	var look := Looks.style({"image": " user://a.png ", "anime": 4, "anime_interval": 3, "bright": "on",
		"color": "255, 128, 0", "rotate": 12, "alpha_butt": 0, "alpha_tip": 75, "flash": 1, "shake": "on", "ground": true})
	_check(look.image == "user://a.png" and look.anime == 4 and look.anime_interval == 3 and look.texture_add and not look.bright and look.ground,
		"絵・コマ送り・加算・地面の欄を読む")
	_check(look.color.is_equal_approx(Color(1.0, 128.0 / 255.0, 0.0)), "色は「赤,緑,青」（0〜255）")
	_check(look.spin == 12.0 and not look.face, "rotate の数は1コマに回す角度")
	_check(look.alpha_butt < 0.0 and look.alpha_tip < 0.0, "d360 無効なら一様な不透明度")
	var edges := Looks.style({"d360": true, "alpha_tip": 75, "alpha_butt": 100})
	var colors := Looks.gradient_colors(Color.WHITE, edges)
	_check(colors[0].a8 == 191 and colors[1].a8 == 191 and colors[2].a8 == 255 and colors[3].a8 == 255,
			"回転前の上辺は75%、下辺は100%")
	colors = Looks.gradient_colors(Color(Color.WHITE, 202.0 / 255.0), edges)
	_check(colors[0].a8 == 152 and colors[2].a8 == 202, "変化後の不透明度に掛けて四捨五入")
	_check(look.flash and look.shake == float(Looks.SHAKE_ON_FRAMES), "flash で光り、shake = on は 30 コマ揺れる")
	_check(Looks.style({"rotate": "on"}).face and Looks.style({"d360": true}).face, "rotate = on と d360 は飛ぶ向きに回す")
	_check(Looks.style({"d360": true, "alpha_tip": 0}).alpha_butt == 1.0, "片端だけの指定なら反対側は100%")
	_check(Looks.style({"shake": 60}).shake == 60.0 and Looks.style({"shake": 99999}).shake == float(Looks.SHAKE_MAX_FRAMES)
		and Looks.style({"shake": 0}).shake == 0.0, "shake の数は揺れるコマの数（上限で止める）")
	# #1942：原作（0x551177）は flash が 0 より大きいときだけ光る。flash_image だけでは光らない。
	_check(not Looks.style({"flash_image": "user://f.png"}).flash and Looks.style({"image": "@"}).image == "", "flash_image だけでは光らない（原作どおり）、@ は絵なし")
	_check(Looks.style({"image": "@@"}).caster_image and Looks.style({"image": "@@"}).image == "" and not plain.caster_image,
		"image = @@ は使った人のユニットの絵")
	# 絵の無い弾と影（#2099）：決まりで変えられる。知らない値は既定。
	Looks.configure({"classic_shot_blank": "none", "classic_shot_shadow": false})
	var hidden := Looks.blank_style == "none" and not Looks.shadow
	Looks.configure({"classic_shot_blank": "fog", "classic_shot_shadow": "x"})
	_check(hidden and Looks.blank_style == "line" and Looks.shadow, "絵の無い弾の描き方と影は決まりで変えられ、読めない値は既定")
	Looks.configure({})
	# 揺れの幅（#2103）：部品の shake_power と全体の倍率 classic_shake_scale。
	_check(is_equal_approx(Looks.style({}).shake_power, 2.0) and is_equal_approx(Looks.style({"shake_power": 6}).shake_power, 6.0)
		and is_equal_approx(Looks.style({"shake_power": 999}).shake_power, Looks.SHAKE_POWER_MAX), "shake_power は書かなければ 2、上限あり")
	var strong := Looks.Shake.new()
	strong.start(10, 0.5, 6.0)
	strong.start(10, 0.5, 2.0)
	_check(is_equal_approx(strong.power, 6.0) and strong.offset().length() > 4.0, "揺れている間に弱い揺れが来ても強いほうのまま")
	_check(is_equal_approx(Looks.shake_amount([[0.0, 30, 6.0]], 0.1), 6.0), "shake_amount は幅を返す")
	Looks.configure({"classic_shake_scale": 0})
	var off := strong.offset(Looks.shake_scale) == Vector2.ZERO
	Looks.configure({"classic_shake_scale": "x"})
	_check(off and is_equal_approx(Looks.shake_scale, 1.0), "全体の倍率 0 で揺れない、読めない値は 1")
	Looks.configure({})
	# 技の強さで揺れを強める（#2112）。既定は切ってあり、原作どおり。
	var strong_look := Looks.style({"shake": 30, "str": {"type": "attack", "pct": 300}})
	var plain_power := Looks.shake_power_of(strong_look)
	Looks.configure({"classic_shake_by_str": 1})
	var auto_power := Looks.shake_power_of(strong_look)
	Looks.configure({"classic_shake_by_str": "x"})
	_check(is_equal_approx(plain_power, 2.0) and is_equal_approx(auto_power, 8.0) and Looks.shake_by_str == 0.0,
		"classic_shake_by_str 1 で str 300%% は 8 ドット、既定と読めない値は 0（%s・%s）" % [plain_power, auto_power])
	Looks.configure({})
	var lit := Looks.style({"flash": 3, "flash_image": "user://f.png", "flash_anime": 8})
	_check(lit.flash and lit.flash_size == 64.0 and is_equal_approx(lit.flash_alpha, 160.0 / 255.0), "大きさ (flash+1)×16、濃さ (flash+2)×32")
	_check(lit.flash_anime == 8 and is_equal_approx(Looks.flash_life(lit), 8 * Looks.FLASH_FRAME_SECONDS), "flash_anime 枚のコマを順に出す")
	_check(Looks.style({"flash": 10}).flash_alpha == 1.0 and Looks.style({"flash": 1, "anime": 5}).flash_anime == 5
		and Looks.style({"flash": 1, "flash_anime": 99}).flash_anime == Looks.FLASH_ANIME_MAX, "濃さは 255 まで、コマの数の省略は anime、32 まで")
	_check(not Looks.style({"flash": 0}).flash and Looks.style({"flash": "on"}).flash_size == 32.0, "flash 0 は光らない、on は 1")
	_check(Looks.color_of("1,2") == Color.WHITE and Looks.color_of("a,b,c") == Color.WHITE and Looks.color_of([0, 0, 255]) == Color.BLUE,
		"読めない色は白（色を変えない）")
	_check(Looks.style({"anime": 0}).anime == 1 and Looks.style({"anime": 9999}).anime == Looks.ANIME_MAX, "コマ送りの枚数は 1〜上限")


func _frames_and_angles() -> void:
	var look := Looks.style({"anime": 4, "anime_interval": 5})
	# 原作のコマは1秒100コマ。5コマずつ次の絵
	_check(Looks.anime_frame(look, 0.0) == 0 and Looks.anime_frame(look, 0.05) == 1 and Looks.anime_frame(look, 0.19) == 3
		and Looks.anime_frame(look, 0.2) == 0, "コマ送りは anime_interval コマずつ進み、最後の後は最初に戻る")
	_check(Looks.frame_rect(look, Vector2(32, 8), 0.1) == Rect2(16, 0, 8, 8), "絵を横に anime 枚に分けた1枚を使う")
	_check(Looks.frame_rect(Looks.style({}), Vector2(32, 8), 1.0) == Rect2(0, 0, 32, 8), "コマ送りの無い絵は全体")
	_check(Looks.style({"anime": 4}).anime_interval == 4 and Looks.style({"anime": 4, "anime_interval": 0}).anime_interval == 4
		and Looks.style({"anime": 4, "anime_interval": 2}).anime_interval == 2, "anime_interval を書かない・0 なら 4 コマ（原作）")
	var spin := Looks.style({"rotate": 10})
	_check(is_equal_approx(Looks.angle(spin, Vector2.RIGHT, 0.09), deg_to_rad(90.0)), "rotate は経過で回る（9コマで90度）")
	_check(is_equal_approx(Looks.angle(Looks.style({"d360": true}), Vector2.DOWN, 0.0), PI), "d360 は上向きの絵を飛ぶ向きへ向ける（下へ飛ぶなら 180 度、#2105）")
	_check(is_equal_approx(Looks.angle(Looks.style({"d360": true}), Vector2.RIGHT, 0.0), PI / 2.0), "右へ飛ぶ d360 の絵は 90 度回す")
	_check(Looks.angle(Looks.style({}), Vector2.DOWN, 1.0) == 0.0, "回さない絵はいつもまっすぐ")
	_check(Looks.style({"direct": "roll"}).face, "direct＝roll は飛ぶ向きに回す（#1976）")
	# d360_adj（#1909）：d360 の向きに足す。原作は反時計回りが＋なので、右へ飛ぶ弾に 90 を足すと画面の上向き。
	_check(is_equal_approx(Looks.angle(Looks.style({"d360": true, "d360_adj": 90}), Vector2.RIGHT, 0.0), 0.0), "d360_adj 90 は反時計回りに 90 度")
	_check(Looks.angle(Looks.style({"d360_adj": 90}), Vector2.RIGHT, 0.0) == 0.0, "d360 が無ければ d360_adj は効かない")
	_check(Looks.lift(40.0, 0, 0.0) == Vector2(0, -40) and Looks.lift(40.0, Looks.MOVETYPE_DROP, 90.0).is_equal_approx(Vector2(40, 0)),
		"高さは上へずらす。drop は drop_degree だけ真上から傾ける")
	_check(Looks.fall_heading(0.0).is_equal_approx(Vector2.DOWN), "まっすぐ落ちる弾は下向き")
	# 投げる弾は弧に沿って向きを変える（原作 0x54C0B0〜）：上りは右上、山で右、下りは右下。
	_check(Looks.throw_heading(Vector2.RIGHT, 1.0).is_equal_approx(Vector2(1, -1).normalized()), "投げる弾の上りは斜め上を向く")
	_check(Looks.throw_heading(Vector2.RIGHT, 0.0).is_equal_approx(Vector2.RIGHT), "投げる弾の山では進む向き")
	_check(Looks.throw_heading(Vector2.RIGHT, -1.0).is_equal_approx(Vector2(1, 1).normalized()), "投げる弾の下りは斜め下を向く")
	_check(Looks.thrown(Looks.MOVETYPE_THROW) and Looks.thrown(Looks.MOVETYPE_ARC) and not Looks.thrown(Looks.MOVETYPE_DROP), "throw・arc だけが投げる弾")
	# 原作の揺れ：幅 2px、決めたコマ数で止む。5 コマごとに向きを返す。揺れの間の次の揺れは（残り÷5 の余り）＋コマ数。
	_check(Looks.shake_amount([[1.0, 8.0]], 1.07) == Looks.SHAKE_POWER_PX and Looks.shake_amount([[1.0, 8.0]], 1.08) == 0.0,
		"揺れは幅 2px で、コマの数（8 コマ＝0.08 秒）だけ続く")
	var shake := Looks.Shake.new()
	shake.start(30, 0.0)
	var first := shake.offset()
	shake.advance(4)
	var same := shake.offset()
	shake.advance(1)
	_check(first.length() > 0.0 and same == first and shake.offset() != first and shake.offset().length() > 0.0, "5 コマごとに向きを逆へ返す")
	shake.advance(2)
	shake.start(10, 1.0)
	_check(shake.remaining == 23 % Looks.SHAKE_FLIP_FRAMES + 10, "揺れの間の次の揺れは（残り÷5 の余り）＋コマ数（%d）" % shake.remaining)


# 弾の並び（8つ組）を作る。
static func row(part: int, x: float, y: float, owner: int, w := 16.0) -> PackedFloat32Array:
	return PackedFloat32Array([part, x, y, 1, 0, w, w, owner])


func _tracker() -> void:
	var tracker := Looks.Tracker.new()
	var first := row(0, 1.0, 1.0, 5) + row(0, 1.0, 3.0, 5) + row(1, 2.0, 2.0, 6)
	var change := tracker.update(first, 0.0)
	_check(change.spawned == [0, 1, 2] and change.vanished.is_empty(), "初めの弾はすべて出た弾")
	var dt := 1.0 / 30.0
	# 1つ目が消え、2つ目は進み、3つ目はそのまま、新しい弾が後ろに足される
	var second := row(0, 1.5, 3.0, 5) + row(1, 2.0, 2.0, 6) + row(0, 0.5, 0.5, 5)
	change = tracker.update(second, dt)
	_check(change.spawned == [2], "後ろに足された弾だけが出た弾")
	_check(change.vanished.size() == 1 and change.vanished[0].pos == Vector2(1.0, 1.0) and change.vanished[0].part == 0
		and change.vanished[0].size == Vector2(16, 16), "抜けた弾は消えた弾（消えた所と大きさ）")
	_check(is_equal_approx(tracker.shots[0].age, dt) and is_equal_approx(tracker.shots[1].age, dt) and tracker.shots[2].age == 0.0,
		"続いている弾は経過が進む")
	_check(tracker.shots[0].heading.is_equal_approx(Vector2(0.5, 0.0)), "進んだ向きを覚える")
	change = tracker.update(PackedFloat32Array(), dt)
	_check(change.vanished.size() == 3 and tracker.shots.is_empty(), "全部消えたら全部消えた弾")
	# 遠くへ飛んだ（同じ弾とみなせない）弾は、消えて新しく出たとみなす
	tracker.update(row(2, 0.0, 0.0, 1), 0.0)
	change = tracker.update(row(2, 30.0, 0.0, 1), dt)
	_check(change.vanished.size() == 1 and change.spawned == [0], "遠すぎる弾は別の弾")
	# 同じ所から同時に出た弾（連射）が別々の向きへ進んでも、どれも消えたとみなさない
	tracker.update(row(3, 5.0, 5.0, 1) + row(3, 5.0, 5.0, 1), 0.0)
	change = tracker.update(row(3, 5.5, 5.0, 1) + row(3, 5.0, 5.5, 1), dt)
	_check(change.vanished.is_empty() and change.spawned.is_empty(), "同じ所から出た連射の弾を取り違えない")


func _texture() -> void:
	make_strip(STRIP)
	Looks.forget_textures()
	var tex := Looks.texture(STRIP)
	_check(tex != null and tex.get_size() == Vector2(32, 8), "PNG の絵を読む")
	_check(Looks.texture(STRIP) == tex, "同じ絵は1回だけ読む")
	# 灰色の煙の隣が透明な緑のとき、拡大しても縁に緑を混ぜない。
	var smoke := Image.create_empty(5, 5, false, Image.FORMAT_RGBA8)
	smoke.fill(Color(0, 1, 0, 0))
	smoke.set_pixel(2, 2, Color8(115, 115, 115))
	var edge := smoke.duplicate() as Image
	Looks._prepare_alpha_edges(edge)
	_check(edge.get_pixel(2, 1) == Color8(115, 115, 115, 0), "透明な縁は隣の煙の色で透明度を維持")
	_check(edge.get_pixel(2, 2) == smoke.get_pixel(2, 2), "煙の不透明な色は維持")
	smoke.set_pixel(1, 2, Color8(70, 80, 90, 128))
	var original := smoke.get_data()
	Looks._prepare_alpha_edges(smoke)
	_check(smoke.get_data() == original, "半透明の階調を含む画像には補正しない")
	_check(Looks.texture(DIR + "/missing.png") == null and Looks.texture("bolt") == null and Looks.texture("") == null,
		"読めない絵・名前だけの絵は光の線で描く")


static func lights(image: String) -> Dictionary:
	return {"name": "試しの光", "kind": "classic", "entry": "shot",
		"parts": {
			"shot": {"func": "missile", "str": {"type": "attack", "pct": 100}, "check": 200, "range": 240, "speed": 8,
				"w": 16, "h": 16, "image": image, "anime": 4, "anime_interval": 5, "bright": true, "color": "255,128,0",
				"alpha_butt": 0, "alpha_tip": 255, "d360": true, "flash": 1, "shake": 6, "next": ["burst"]},
			"burst": {"func": "missile", "speed": 0, "time": 10, "w": 32, "h": 32, "damage": -2, "ground": true,
				"rotate": 15},
		}}


func _playback() -> void:
	var skill := lights(STRIP)
	var record := Playback.new(skill, "cs_lights", {"cs_lights": skill})
	if not _check(record.problem.is_empty(), "再生できる（%s）" % record.problem):
		return
	_check(record.looks.size() == record.frames.size() and record.ages.size() == record.frames.size()
		and record.rays.size() == record.frames.size(), "刻みごとに見た目の値・経過・射線を記録する")
	var aligned := true
	var aged := false
	var burst_seen := false
	for i in record.frames.size():
		var count: int = record.frames[i].size() / 8
		aligned = aligned and record.looks[i].size() == count * 4 and record.ages[i].size() == count
		for k in count:
			aged = aged or record.ages[i][k] > 0.0
			burst_seen = burst_seen or record.style_of(int(record.frames[i][k * 8])).ground
	_check(aligned, "見た目の値と経過は弾と同じ順・同じ数")
	_check(aged, "弾ごとの経過が進む")
	_check(burst_seen, "当たった所から出た部品（ground）も記録する")
	var shot_style: Dictionary = record.style_of(0)
	_check(shot_style.image == STRIP and shot_style.texture_add and shot_style.shake == 6.0, "部品の番号から見た目を引ける")
	_check(not record.shakes.is_empty() and record.shake_at(int(record.shakes[0][0])) > 0.0, "揺れる部品が出た刻みに揺れる")
	_check(not record.flashes.is_empty(), "光る部品が消えた所を覚える")
	if not record.flashes.is_empty():
		var at: int = record.flashes[0].frame
		var now := record.flashes_at(at).filter(func(f: Dictionary) -> bool: return f.frame == at)
		var later := record.flashes_at(at + 8).filter(func(f: Dictionary) -> bool: return f.frame == at)
		_check(now.size() >= 1 and now[0].fade == 1.0 and later.is_empty(), "光は消えた刻みに出て、しばらくで消える")


func _playback_throw() -> void:
	var skill := {"name": "試しの投げ", "kind": "classic", "entry": "rock",
		"parts": {"rock": {"func": "missile", "movetype": "throw", "str": {"type": "attack", "pct": 100}, "check": 200,
			"speed": 4, "height": 50, "w": 16, "h": 16, "time": 2}}}
	var record := Playback.new(skill, "cs_lob", {"cs_lob": skill})
	var highest := 0.0
	var alpha_ok := true
	for looks: PackedFloat32Array in record.looks:
		for k in range(0, looks.size(), 4):
			highest = maxf(highest, looks[k])
			alpha_ok = alpha_ok and looks[k + 1] > 0.0 and int(looks[k + 2]) == 3
	_check(highest > 20.0, "投げた弾の高さ（C++ の値）を再生でも使う（いちばん高くて %.1f px）" % highest)
	_check(alpha_ok, "不透明度と動きの型も C++ の値")
