# テキストの制御文字（AviUtl2）と「文字毎に個別オブジェクト」を確かめる。
# 本文の読み方（cutscene_message.gd）・文字の置き場所（cutscene_text_markup.gd）・採時（cutscene_sample.gd）の値と、
# 再生用と編集下見の Canvas の実際の画素を見る。試験の機械に日本語の書体が無くても描けるよう、本文は英字にする。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const Markup := preload("res://scripts/strategy/cutscene_text_markup.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

var passed := 0
var failed := 0
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_reading()
	_layout()
	_sampling()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _names(marks: Array) -> Array:
	var names := []
	for mark: Dictionary in marks:
		names.append(mark.name)
	return names


# 本文の読み方：印は文字から外し、位置つきで残す。印でない「<」はそのまま。
func _reading() -> void:
	var words := Message.reveal_text("A<s90>B<@Serif,3B>C<gw10>D<tw2>E<tr+30>F<//memo//>G", 0.0)
	_check(words.text == "ABCDEFG", "印を外した本文：%s" % words.text)
	_check(_names(words.marks) == ["s", "@", "gw", "tw", "tr"], "印の並び（コメントは残さない）：%s" % [_names(words.marks)])
	_check(int(words.marks[0].at) == 1 and int(words.marks[4].at) == 5, "印の位置")
	# 素の <p> はクリック待ち、数のある <p> は座標。
	words = Message.reveal_text("A<p>B<p10,20>C", 0.0)
	_check(words.text == "ABC" and words.stops.size() == 1 and _names(words.marks) == ["p"], "<p> はクリック待ち、<p10,20> は座標")
	# 印に見えても形が違えば文字のまま。
	words = Message.reveal_text("<sample> <ruby> <tag>", 0.0)
	_check(words.text == "<sample> <ruby> <tag>", "形の違う「<」は文字のまま：%s" % words.text)
	# ルビ：</>漢字<!>かな</> のかなは本文に入れず、ルビの印にする。
	words = Message.reveal_text("x</>Kan<!0.6+>ka</>y", 0.0)
	_check(words.text == "xKany", "ルビのかなは本文に入れない：%s" % words.text)
	var ruby: Array = words.marks.filter(func(mark: Dictionary) -> bool: return mark.name == "ruby")
	_check(ruby.size() == 1 and ruby[0].text == "ka" and is_equal_approx(float(ruby[0].scale), 0.6) and ruby[0].expand,
		"ルビの印：%s" % [ruby])
	# <r速度>：以後の文字の速さを変える。10文字/秒で4文字の後、<r2> で2文字/秒。
	words = Message.reveal_text("abcd<r2>ef", 10.0, INF, 10.0)
	_about(words.duration, 0.4 + 1.0, "<r> で速さが変わる")
	words = Message.reveal_text("abcd<r2>ef", 20.0, INF, 10.0)
	_about(words.duration, 0.2 + 0.5, "<r> の速さにも遊ぶ人の文字の速さが掛かる")
	words = Message.reveal_text("abcd<r>ef", 10.0, 0.45, 10.0)
	_check(int(words.visible) == 4, "<r> だけなら元の速さ：%d" % int(words.visible))
	# <w*秒>：それまでに出した文字数を掛けた秒だけ待つ。
	words = Message.reveal_text("abcd<w*0.5>e", 10.0)
	_about(words.duration, 0.4 + 2.0 + 0.1, "<w*> は文字数を掛けて待つ")
	# <c秒>：待った後に消す。直後の改行は読まない。
	words = Message.reveal_text("abcd<c1>\nef", 10.0)
	_check(words.text == "abcdef" and words.clears.size() == 1, "<c> の後の改行は読まない：%s" % words.text)
	_check(int(words.clears[0].at) == 4 and int(words.clears[0].chars) == 4, "消す所")
	_about(words.clears[0].time, 1.4, "消す時刻は出し終えてから待った後")
	_about(words.duration, 1.6, "消した後の文字も続けて出す")
	# 文字ごとの出る時刻。
	var times := Message.char_times("ab<w1>c", 10.0)
	_check(times.size() == 3 and is_equal_approx(times[1], 0.1) and is_equal_approx(times[2], 1.2), "文字ごとの出る時刻：%s" % [times])


func _font(_family: String, _bold: bool, _italic: bool) -> Font:
	return ThemeDB.fallback_font


func _base() -> Dictionary:
	return {"size": 40.0, "family": "", "bold": false, "italic": false, "decoration": 0, "outline": 0.0, "gw": 0.0, "step": 50.0,
		"anchor": 0, "align": "left", "width": 0.0, "ink": Color.WHITE, "edge": Color.BLACK}


# 置き場所：大きさ・字間・横の拡大・回転・座標・スタイル・揃え・改行。
func _layout() -> void:
	var words := Message.reveal_text("ab<s80>c<s>d<gw30>e<gw>f\ng<tw2>h<tw>i<tr45>j<p+10,+5>k<@+S>l", 0.0)
	var placed := Markup.layout(words.text, words.marks, [], _base(), _font)
	var glyphs: Array = placed.glyphs
	_check(glyphs.size() == 12 and placed.lines.size() == 2, "文字と行の数：%d %d" % [glyphs.size(), placed.lines.size()])
	_check(float(glyphs[2].size) == 80.0 and float(glyphs[3].size) == 40.0, "<s80> と <s>")
	var gap_e := float(glyphs[5].x) - (float(glyphs[4].x) + float(glyphs[4].advance))
	_check(is_equal_approx(gap_e, 30.0), "<gw30> で字間が空く：%s" % gap_e)
	_check(float(glyphs[6].baseline) > float(glyphs[0].baseline), "改行で下の行")
	_check(is_equal_approx(float(glyphs[7].tw), 2.0) and float(glyphs[7].advance) > float(glyphs[8].advance) * 1.5, "<tw2> で横に広い")
	_check(is_equal_approx(float(glyphs[9].tr), 45.0), "<tr45> で回す")
	_check(is_equal_approx(float(glyphs[10].baseline) - float(glyphs[9].baseline), 5.0), "<p+10,+5> で下へずれる")
	_check(glyphs[11].strike and not glyphs[10].strike, "<@+S> で取り消し線")
	# 揃え：中央揃え[中]（4）なら行の真ん中が物の位置。
	var center := _base()
	center.anchor = 4
	placed = Markup.layout("abcd", [], [], center, _font)
	var first: Dictionary = placed.glyphs[0]
	var last: Dictionary = placed.glyphs[3]
	_about(float(first.x) + (float(last.x) + float(last.advance)), 0.0, "中央揃えは左右が釣り合う", 0.5)
	# 幅で折り返す。
	var narrow := _base()
	narrow.width = 60.0
	placed = Markup.layout("aaaaaaaaaa", [], [], narrow, _font)
	_check(placed.lines.size() > 1, "行幅で折り返す：%d 行" % placed.lines.size())
	# <$> で初期値に戻す。<@書体,装飾> の装飾。
	words = Message.reveal_text("<s80><@,3B>a<$>b", 0.0)
	placed = Markup.layout(words.text, words.marks, [], _base(), _font)
	_check(float(placed.glyphs[0].size) == 80.0 and int(placed.glyphs[0].decoration) == 3, "<@,3B> で縁取り文字")
	_check(float(placed.glyphs[1].size) == 40.0 and int(placed.glyphs[1].decoration) == 0, "<$> で初期値に戻す")
	_vertical_layout()


# 縦書き（揃え 9〜17）で制御文字を使っても、縦に並べる（前は横書きで並べていた）。
func _vertical_layout() -> void:
	var tall := _base()
	tall.anchor = 9  # 縦書 上寄[右]
	var words := Message.reveal_text("ab<s80>c<s>
d<gw20>ef", 0.0)
	var placed := Markup.layout(words.text, words.marks, [], tall, _font)
	var glyphs: Array = placed.glyphs
	var middle := func(glyph: Dictionary) -> float: return float(glyph.x) + float(glyph.advance) * 0.5
	_check(glyphs.size() == 6 and placed.lines.size() == 2, "縦書きの文字と列の数：%d %d" % [glyphs.size(), placed.lines.size()])
	_check(is_equal_approx(middle.call(glyphs[0]), middle.call(glyphs[1])) and float(glyphs[1].baseline) > float(glyphs[0].baseline),
		"縦書きは同じ列で上から下へ並ぶ")
	_about(float(glyphs[1].baseline) - float(glyphs[0].baseline), 40.0, "縦の送りは文字の大きさ")
	_about(float(glyphs[2].baseline) - float(glyphs[1].baseline), 40.0 * 0.2 + 80.0 * 0.8, "<s80> の文字は大きく下へ送る")
	_check(middle.call(glyphs[3]) < middle.call(glyphs[0]), "改行で左の列へ移る")
	_about(middle.call(glyphs[0]) - middle.call(glyphs[3]), 50.0, "列の間は行の送り")
	_about(float(glyphs[5].baseline) - float(glyphs[4].baseline), 40.0 + 20.0, "<gw20> は縦の字間を空ける")
	# 上寄[右]：一列目の右端が物の位置（0）、文字の上端が 0。
	_about(middle.call(glyphs[0]), -20.0, "上寄[右] は一列目の中心が物の位置の左 半文字", 0.5)
	_about(float(glyphs[0].baseline), 32.0, "上寄[右] は列の上が物の位置", 0.5)
	# 中央[中]（13）：列の並びの真ん中と、列の真ん中が物の位置。
	tall.anchor = 13
	placed = Markup.layout("abcd", [], [], tall, _font)
	var top := float(placed.glyphs[0].baseline) - 40.0 * 0.8
	var bottom := float(placed.glyphs[3].baseline) + 40.0 * 0.2
	_about(top + bottom, 0.0, "中央[中] は列の上下が釣り合う", 0.5)
	_about(middle.call(placed.glyphs[0]), 0.0, "中央[中] は列の中心が物の位置", 0.5)
	# 印の無い縦書き（TextStyle）と同じ横の位置に並ぶ。
	tall.anchor = 15  # 縦書 上寄[左]
	placed = Markup.layout("ab\ncd", [], [], tall, _font)
	_check(middle.call(placed.glyphs[2]) < middle.call(placed.glyphs[0]), "左寄りでも一行目は右の列")
	_vertical_marks(tall, middle)


# 縦書きでの座標の印とふりがな。座標は横書きと同じく X=右、Y=下。
func _vertical_marks(tall: Dictionary, middle: Callable) -> void:
	tall.anchor = 9
	var words := Message.reveal_text("a<p+100,+0>bc<p+0,+10>d", 0.0)
	var glyphs: Array = Markup.layout(words.text, words.marks, [], tall, _font).glyphs
	_about(middle.call(glyphs[1]) - middle.call(glyphs[0]), 100.0, "縦書きの <p+100,+0> は右へ")
	_about(float(glyphs[1].baseline) - float(glyphs[0].baseline), 40.0, "<p+100,+0> は下へは文字の送りだけ")
	_about(middle.call(glyphs[2]), middle.call(glyphs[1]), "<p+> の後も同じ列")
	_about(middle.call(glyphs[3]), middle.call(glyphs[2]), "<p+0,+10> は横へ動かない")
	_about(float(glyphs[3].baseline) - float(glyphs[2].baseline), 50.0, "<p+0,+10> は下へ")
	words = Message.reveal_text("a<p100,200>bc<p+5,+0>d", 0.0)
	glyphs = Markup.layout(words.text, words.marks, [], tall, _font).glyphs
	_about(middle.call(glyphs[1]) - middle.call(glyphs[0]), 100.0, "<p X,Y> の X は右へ")
	_about(float(glyphs[1].baseline) - float(glyphs[0].baseline), 200.0, "<p X,Y> の Y は下へ")
	_about(middle.call(glyphs[2]), middle.call(glyphs[1]), "<p X,Y> の後の文字は同じ列")
	_about(float(glyphs[2].baseline) - float(glyphs[1].baseline), 40.0, "<p X,Y> の後の文字は縦に並ぶ")
	_about(middle.call(glyphs[3]) - middle.call(glyphs[2]), 5.0, "座標指定の後の <p+> は右へ")
	# ふりがな：対象の右側に上から下へ。
	words = Message.reveal_text("x</>ab<!>cde</>", 0.0)
	var placed := Markup.layout(words.text, words.marks, [], tall, _font)
	var owners: Array = placed.glyphs.slice(1)
	var font := ThemeDB.fallback_font
	var places := Markup.ruby_places(placed.rubies[0], owners, font, 20)
	_check(places.size() == 3, "縦書きのふりがなは1文字ずつ：%d" % places.size())
	if places.size() == 3:
		_check(float(places[0].at.x) >= middle.call(owners[0]) + 20.0 - 0.5, "ふりがなは対象の右側：%s" % places[0].at)
		_about(float(places[1].at.y) - float(places[0].at.y), 20.0, "ふりがなは上から下へ")
		var centre := (float(places[0].at.y) - 16.0 + float(places[2].at.y) + 4.0) * 0.5
		_about(centre, (float(owners[0].baseline) - 32.0 + float(owners[1].baseline) + 8.0) * 0.5, "ふりがなは対象の上下の真ん中", 0.5)
	# 広げる指定（+）は列の右を空ける。右寄せの端は越えない。
	words = Message.reveal_text("a\n</>b<!+>c</>", 0.0)
	placed = Markup.layout(words.text, words.marks, [], tall, _font)
	_about(middle.call(placed.glyphs[0]) - middle.call(placed.glyphs[1]), 70.0, "<!+> で列の間が広がる")
	_about(middle.call(placed.glyphs[0]), -20.0, "他の列のルビでは一列目は動かない")


func _text(body: String, extra := {}) -> Dictionary:
	var track := {"id": "words", "kind": "text", "layer": 1, "start": 0.0, "end": 5.0,
		"properties": {"text": body, "x": 960.0, "y": 540.0, "text_size": 60.0, "reveal_speed": 0.0, "color": "#ffffffff"},
		"text_style": {"anchor": 4, "decoration": 0}}
	track.merge(extra, true)
	return track


func _shot(tracks: Array) -> Dictionary:
	return {"duration": 5.0, "layer_order": "free", "tracks": tracks}


func _sample(shot: Dictionary, at: float) -> Dictionary:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	return Cuts.sample(shot, at, false)


func _bounce() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "弾む")
	item.properties.effect_72_04 = 20.0
	return item


# 採時：<c> で消した後は次の一枚だけ。個別オブジェクトなら文字ごとにずれを持つ。
func _sampling() -> void:
	var track := _text("abcd<c0.5>efg")
	track.properties.reveal_speed = 10.0
	var frame: Dictionary = _sample(_shot([track]), 0.2).texts[0]
	_check(frame.pose.text == "abcd" and int(frame.visible_characters) == 2, "消す前は一枚目だけ：%s %s" % [frame.pose.text, frame.visible_characters])
	frame = _sample(_shot([track]), 1.0).texts[0]
	_check(frame.pose.text == "efg" and int(frame.visible_characters) == 1, "消した後は二枚目：%s %s" % [frame.pose.text, frame.visible_characters])
	# 色の印は消した後の一枚でも続く。
	track = _text("<#ff0000>ab<c>cd")
	frame = _sample(_shot([track]), 0.1).texts[0]
	_check(frame.pose.text == "cd" and not frame.get("color_runs", []).is_empty() and int(frame.color_runs[0].at) == 0, "色は次の一枚へ続く")
	# 印が無ければ今までどおり（文字ごとに描かない）。
	frame = _sample(_shot([_text("plain")]), 0.1).texts[0]
	_check(not frame.has("rich"), "印の無い本文は今までの描き方")
	frame = _sample(_shot([_text("a<s80>b")]), 0.1).texts[0]
	_check(frame.has("rich") and frame.pose.text == "ab", "印のある本文は文字ごとに描く")
	# 文字毎に個別オブジェクト：弾むのずらしで、文字ごとの高さが違う。物全体は動かない。
	track = _text("abc", {"attached_effects": [_bounce()]})
	track.text_style.individual = true
	frame = _sample(_shot([track]), 0.3).texts[0]
	var moves: Array = frame.get("glyph_moves", [])
	_check(moves.size() == 3, "文字ごとのずれ：%d" % moves.size())
	if moves.size() == 3:
		_check(not is_equal_approx(float(moves[0].y), float(moves[1].y)), "ずらしで文字ごとに高さが違う：%s %s" % [moves[0].y, moves[1].y])
	_about(frame.pose.y, 540.0, "個別オブジェクトでは物全体は弾まない")
	track.text_style.individual = false
	frame = _sample(_shot([track]), 0.3).texts[0]
	_check(not is_equal_approx(float(frame.pose.y), 540.0) and not frame.has("glyph_moves"), "個別でなければ物全体が弾む")


func _pixels(label: String) -> void:
	# 大きさ：<s120> の文字は普通の文字より高い所まで描く。
	_show(_shot([_text("II<s160>II")]))
	var image := await _image()
	var small := _column_top(image, Vector2(960, 540), -50.0)
	var big := _column_top(image, Vector2(960, 540), 40.0)
	_check(big < small - 30, "%s：<s160> の文字は高い（%d と %d）" % [label, big, small])
	# 色：<#ff0000> の後は赤。
	_show(_shot([_text("<#ff0000>HHHH")]))
	image = await _image()
	_check(_has_color(image, Rect2i(860, 480, 200, 120), Color.RED), "%s：<#> の色で描く" % label)
	# 個別オブジェクトの弾む：文字の高さがばらばらになる（物の位置の行に全部は並ばない）。
	var track := _text("IIIIIIII", {"attached_effects": [_bounce()]})
	track.text_style.individual = true
	_show(_shot([track]), 0.3)
	image = await _image()
	var tops := []
	for x in [-90.0, -30.0, 30.0, 90.0]:
		tops.append(_column_top(image, Vector2(960, 540), x, 26))
	tops.sort()
	_check(tops[3] - tops[0] > 10, "%s：1文字ずつ弾む %s" % [label, tops])
	# 縦書き（上寄[右]）で色の印を使っても、文字は縦に並ぶ：物の位置の真下の列に、上から下まで赤い文字がある。
	var tall := _text("<#ff0000>HH<s60>HHHH")
	tall.text_style.anchor = 9
	_show(_shot([tall]))
	image = await _image()
	_check(_has_color(image, Rect2i(930, 760, 30, 40), Color.RED) and not _has_color(image, Rect2i(1000, 540, 200, 60), Color.RED),
		"%s：縦書きで制御文字を使っても縦に並ぶ" % label)
	# 縦書きのふりがな：対象の右側にだけ描き、対象の上には描かない。
	tall = _text("<#ff0000></>HH<!>HHHH</>")
	tall.text_style.anchor = 9
	_show(_shot([tall]))
	image = await _image()
	_check(_has_color(image, Rect2i(961, 540, 30, 120), Color.RED) and not _has_color(image, Rect2i(900, 500, 120, 38), Color.RED),
		"%s：縦書きのふりがなは右側" % label)
	# 縦書きの打ち消し線は縦：文字の間の行（字間）を空けても、真ん中の列に線が通る。
	tall = _text("<#ff0000><@+S>..")
	tall.text_style.anchor = 9
	_show(_shot([tall]))
	image = await _image()
	_check(_has_color(image, Rect2i(926, 545, 8, 20), Color.RED) and not _has_color(image, Rect2i(904, 550, 18, 20), Color.RED),
		"%s：縦書きの打ち消し線は縦" % label)


func _show(shot: Dictionary, at := 0.1) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(at)


func _image() -> Image:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# 物の位置から横に dx ずれた列で、明るい画素の一番上の行（画面の画素）。見つからなければ大きな数。
func _column_top(image: Image, stage: Vector2, dx: float, spread := 8) -> int:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var at := Vector2i((transform * (stage + Vector2(dx, 0.0))).round())
	var best := 100000
	for x in range(at.x - spread, at.x + spread + 1):
		for y in range(maxi(at.y - 300, 0), mini(at.y + 300, image.get_height())):
			if image.get_pixel(x, y).v > 0.7:
				best = mini(best, y)
				break
	return best


func _has_color(image: Image, area: Rect2i, color: Color) -> bool:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var from := Vector2i((transform * Vector2(area.position)).round())
	var to := Vector2i((transform * Vector2(area.end)).round())
	for x in range(from.x, to.x, 2):
		for y in range(from.y, to.y, 2):
			var got := image.get_pixel(x, y)
			if absf(got.r - color.r) < 0.1 and absf(got.g - color.g) < 0.1 and absf(got.b - color.b) < 0.1:
				return true
	return false


func _about(got: Variant, expected: float, label: String, tolerance := 0.01) -> void:
	_check((got is float or got is int) and absf(float(got) - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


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
