# #2673 段階4a：スクリプト制御の obj.effect の対応表の係（cutscene_script_effects.gd）を確かめる。画面なし。
extends SceneTree

const FX := preload("res://scripts/strategy/cutscene_script_effects.gd")
const Fields := preload("res://scripts/strategy/cutscene_filter_fields.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")
const Options := preload("res://scripts/strategy/cutscene_filter_options.gd")
const Lights := preload("res://scripts/strategy/cutscene_camera_lights.gd")
const CustomDraw := preload("res://scripts/strategy/cutscene_custom_draw.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_categories()
	_coverage()
	_values()
	_existing_rules()
	_files()
	_choices()
	_sizes()
	_old_fields()
	_old_kinds()
	_file_sweep()
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


# 項目名で値を引く（数の項目は ROWS の並びで先に出る方、無ければ選択肢・チェック・文字の項目）。
func _field(item: Dictionary, label: String) -> Variant:
	for key: String in Fields.ROWS.get(item.filter_name, []):
		if Fields.NUMBERS.has(key) and Fields.NUMBERS[key][0] == label:
			return item.properties[key]
	return item.filter_options.get(label)


func _same(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	return a == b


# 1. 種類
func _categories() -> void:
	_check(FX.category("ぼかし") == "picture", "1 ぼかしは絵の効果")
	_check(FX.category("拡大率") == "pose" and FX.category("フェード") == "pose", "1 拡大率・フェードは動きの効果")
	_check(FX.category("円形配置") == "copy", "1 円形配置は写しの効果")
	for name: String in ["モーションブラー", "スクリプト制御", "シーンチェンジ", "音量調整", "標準描画", "無い名前"]:
		_check(FX.category(name) == "none", "1 無い効果: " + name)


# 2. 表の漏れ
func _coverage() -> void:
	var seen := {}
	for list: Array in [FX.PICTURE, FX.POSE, FX.COPY, FX.NONE]:
		for name: String in list:
			seen[name] = int(seen.get(name, 0)) + 1
	var once := true
	for name: String in seen:
		if seen[name] != 1:
			once = false
			print("  重なり: ", name)
	_check(once, "2 どの名前も1つの種類にだけある")
	var missing := []
	for name: String in Fields.ROWS:
		if not seen.has(name):
			missing.append(name)
	_check(missing.is_empty(), "2 ROWS の全部の名前が表にある " + str(missing))
	var unknown := []
	for name: String in seen:
		if not Fields.ROWS.has(name):
			unknown.append(name)
	_check(unknown.is_empty(), "2 表の名前が全部 ROWS にある " + str(unknown))
	var constants: Dictionary = FX.chain().get_script_constant_map()
	var supported: Array = constants["SUPPORTED"]
	var inner: Array = []
	inner.append_array(constants["COPY_TITLES"])
	inner.append_array([constants["ENTRY_COPIES"], constants["SCRIPT_COPIES"], Lights.PASS_TITLE, CustomDraw.TITLE, constants["OFFSCREEN"]])
	for name: String in FX.PICTURE:
		_check(supported.has(name), "2 絵の効果は SUPPORTED にある: " + name)
	var rest := []
	for name: String in supported:
		if not inner.has(name) and not FX.PICTURE.has(name):
			rest.append(name)
	_check(rest.is_empty(), "2 SUPPORTED の残りは全部 picture " + str(rest))
	for name: String in constants["COPY_TITLES"]:
		if Fields.ROWS.has(name) and not FX.PICTURE.has(name):
			_check(FX.COPY.has(name) or name == constants["SCRIPT_COPIES"], "2 写しの名前は copy: " + name)


# 3. 値
func _values() -> void:
	var item := FX.item_of(["縁取り", "サイズ", 8, "縁色", 0xff0000])
	_check(_same(_field(item, "サイズ"), 8) and item.filter_options["縁色"] == "ff0000", "3 縁取り サイズ 8・縁色 ff0000")
	item = FX.item_of(["縁取り", "サイズ", 8, "color", 0xff0000])
	_check(item.filter_options["縁色"] == "ff0000", "3 縁取りの古い color も縁色 ff0000")
	item = FX.item_of(["グロー", "type", 1])
	_check(item.filter_options["形状"] == "クロス(6本)", "3 グローの type 1 は クロス(6本)")
	item = FX.item_of(["グロー", "形状", "ライン"])
	_check(item.filter_options["形状"] == "ライン", "3 形状の名前はそのまま")
	item = FX.item_of(["ぼかし", "範囲", "10"])
	_check(_same(_field(item, "範囲"), 10), "3 数に読める文字")
	item = FX.item_of(["ぼかし", "サイズ固定", "1"])
	_check(item.filter_options["サイズ固定"] == true, "3 チェックに \"1\"")
	item = FX.item_of(["ぼかし", "サイズ固定", "x.png"])
	_check(item.filter_options["サイズ固定"] == false, "3 チェックにファイル名は入れない")
	item = FX.item_of(["発光", "no_color", 1])
	_check(item.filter_options["光色"] == "", "3 発光 no_color")
	item = FX.item_of(["シャドー", "X", 10])
	_check(item.filter_name == "ドロップシャドウ" and _same(_field(item, "X"), 10), "3 シャドーはドロップシャドウ")
	item = FX.item_of(["グラデーション", "開始色", "12345g"])
	_check(item.filter_options["開始色"] == "ffffff", "3 色の文字が不正なら無視")
	item = FX.item_of(["グラデーション", "形状", 99, "合成モード", -3])
	_check(item.filter_options["形状"] == "円錐形" and item.filter_options["合成モード"] == "通常", "3 選択肢の番号は範囲に収める")
	item = FX.item_of(["ぼかし", "範囲", 5, "範囲", 7])
	_check(_same(_field(item, "範囲"), 7), "3 同じ項目は後の値")
	item = FX.item_of(["簡易変形", "座標", "a,b"])
	_check(item.filter_options["座標"] == "a,b", "3 座標は文字のまま")
	item = FX.item_of(["簡易変形", "座標", 12])
	_check(item.filter_options["座標"] == "12", "3 座標に数は文字に直す")
	_check(FX.item_of(["モーションブラー", "残像", 1]).is_empty(), "3 無い効果は空")
	_check(FX.item_of(["拡大率", "X", 200]).filter_name == "拡大率", "3 動きの効果の辞書も作れる")


# 4. 既存の決まり
func _existing_rules() -> void:
	var item := FX.item_of(["ぼかし", "範囲", 30, "光の強さ", 20])
	_check(item.get("filter_name") == "ぼかし" and float(item.properties.filter_11_01) == 30.0
		and float(item.properties.filter_11_03) == 20.0, "4 obj.effect の項目名で値を入れる")
	item = FX.item_of(["ぼかし", "範囲", 99999, "サイズ固定", 1])
	_check(float(item.properties.filter_11_01) == 1000.0 and item.filter_options["サイズ固定"] == true,
		"4 範囲の外は端に収め、チェックの項目は 1 で入る")
	item = FX.item_of(["ぼかし", "知らない項目", 5])
	_check(float(item.properties.filter_11_01) == 5.0, "4 知らない項目は無視して既定値のまま")
	_check(FX.item_of(["無い効果", "範囲", 5]).is_empty(), "4 無い効果の名前は使わない")
	_check(FX.item_of([]).is_empty(), "4 名前を省いた obj.effect() は何もしない")
	for call: Array in [["ぼかし", "範囲", 30, "光の強さ", 20], ["縁取り", "サイズ", 8], ["無い効果"], [], ["グロー", "type", 2]]:
		_check(ScriptControl.effect_item(call) == FX.item_of(call), "4 effect_item と item_of が同じ " + str(call))


# 5. ファイル
func _files() -> void:
	var folder := ProjectSettings.globalize_path("user://zz_s4_names")
	DirAccess.make_dir_recursive_absolute(folder)
	Image.create_empty(4, 4, false, Image.FORMAT_RGBA8).save_png(folder.path_join("x.png"))
	var old_root := Assets.root
	Assets.root = folder
	var log := []
	var item := FX.item_of(["画像合成", "画像", "../x.png"], log)
	_check(item.filter_options["画像"] == "" and log.size() == 1, "5 外の名前は断る・ログ1回 " + str(log))
	log = []
	item = FX.item_of(["画像合成", "画像", "../x.png", "画像", "../y.png"], log)
	_check(item.filter_options["画像"] == "" and log.size() == 2, "5 別の名前は別のログ")
	log = []
	item = FX.item_of(["画像合成", "画像", "x.png"], log)
	_check(String(item.filter_options["画像"]).ends_with("/x.png") and log.is_empty(), "5 作品のフォルダの x.png は通る " + str(item.filter_options["画像"]))
	item = FX.item_of(["縁取り", "パターン画像", "x.png"])
	_check(String(item.filter_options["パターン画像"]).ends_with("/x.png"), "5 パターン画像も通る")
	item = FX.item_of(["画像合成", "画像", "x.txt"])
	_check(item.filter_options["画像"] == "", "5 画像でない拡張子は断る")
	item = FX.item_of(["画像合成", "画像", 5])
	_check(item.filter_options["画像"] == "", "5 数は画像にしない")
	Assets.root = old_root
	DirAccess.remove_absolute(folder.path_join("x.png"))
	DirAccess.remove_absolute(folder)


# 6. 選択肢の並び
func _choices() -> void:
	var keys_same := FX.CHOICES.size() == Options.CHOICES.size()
	for key: String in Options.CHOICES:
		keys_same = keys_same and FX.CHOICES.has(key) and FX.CHOICES[key] == Options.CHOICES[key]
	_check(keys_same, "6 CHOICES が画面の部品と同じ中身（キーの過不足なし）")
	_check(FX.CHOICES["グロー/形状"] != FX.CHOICES["レンズブラー/形状"] and FX.CHOICES["グラデーション/合成モード"] != FX.CHOICES["閃光/合成モード"]
		and FX.CHOICES["ノイズ/合成モード"] != FX.CHOICES["画像合成/合成モード"], "6 同じ項目名でも効果ごとに別の並び")
	_check(FX.FIGURE_TYPES == Cuts.FIGURE_TYPES, "6 FIGURE_TYPES が cutscene_sample.gd と同じ")
	_check(FX.choices_for("マスク", "マスクの種類") == Cuts.FIGURE_TYPES and FX.choices_for("ディスプレイスメントマップ", "マップの種類") == Cuts.FIGURE_TYPES,
		"6 マスク・マップの種類は FIGURE_TYPES")
	_check(FX.choices_for("拡張色調補正", "色空間") == FX.CHOICES["色調補正/色空間"] and FX.choices_for("グラデーションマップ", "色補間") == FX.CHOICES["グラデーション/色補間"],
		"6 色空間・色補間は共通の並び")
	# 文字の項目は全部どれかの扱いに入っている（絵・写しの効果）。
	var loose := []
	for name: String in FX.PICTURE + FX.COPY:
		for label: String in Fields.OPTIONS.get(name, {}):
			if Fields.OPTIONS[name][label] is String and not FX.COLOR_FIELDS.has(label) and not FX.FILE_FIELDS.has(label) \
					and not FX.TEXT_FIELDS.has(label) and FX.choices_for(name, label).is_empty():
				loose.append(name + "/" + label)
	_check(loose.is_empty(), "6 文字の項目の扱いに漏れが無い " + str(loose))


# 7. 大きさ
func _sizes() -> void:
	_check(FX.grown_size(FX.item_of(["ぼかし", "範囲", 20]), 100, 100) == Vector2i(140, 140), "7 ぼかし 範囲20 は 140×140")
	_check(FX.grown_size(FX.item_of(["ぼかし", "範囲", 20, "サイズ固定", 1]), 100, 100) == Vector2i(100, 100), "7 サイズ固定は変わらない")
	_check(FX.grown_size(FX.item_of(["縁取り", "サイズ", 10]), 100, 100) == Vector2i(120, 120), "7 縁取り サイズ10 は 120×120")
	var shadow := FX.item_of(["ドロップシャドウ", "X", 30, "Y", 0, "拡散", 0])
	_check(FX.grown_size(shadow, 100, 100) == Vector2i(160, 100), "7 ドロップシャドウは中心を保って 160×100 " + str(FX.grown_size(shadow, 100, 100)))
	_check(FX.grown_size(FX.item_of(["クリッピング", "上", 10, "下", 10]), 100, 100) == Vector2i(100, 80), "7 クリッピング 上10・下10 は 100×80")
	_check(FX.grown_size(FX.item_of(["ローテーション", "90度回転", 1]), 100, 50) == Vector2i(50, 100), "7 ローテーション 90度で縦横が入れ替わる")
	_check(FX.grown_size(FX.item_of(["クリッピング", "上", 60, "下", 60]), 100, 100) == Vector2i.ZERO, "7 全部切ると 0×0")
	_check(FX.grown_size({}, 30, 40) == Vector2i(30, 40), "7 空の効果は変わらない")
	# 8. 効果の鎖の grown_rect（直す前の _rects の値を書き写して比べる）。
	var chain: Script = FX.chain()
	var cases := [
		[["ぼかし", "範囲", 20], Rect2(-120, -70, 240, 140)],
		[["発光", "サイズ", 30, "拡散", 50], Rect2(-150, -100, 300, 200)],
		[["ドロップシャドウ", "X", 30, "Y", 10, "拡散", 5], Rect2(-100, -50, 235, 115)],
		[["クリッピング", "上", 10, "下", 20, "左", 5, "右", 7, "中心の位置を変更", 1], Rect2(-94, -35, 188, 70)],
		[["ローテーション", "90度回転", 1], Rect2(-50, -100, 100, 200)],
		[["リサイズ", "拡大率", 150], Rect2(-150, -75, 300, 150)],
		[["ミラー", "ミラーの方向", "左側"], Rect2(-300, -50, 400, 100)],
		[["ラスター", "横幅", 30, "高さ", 10], Rect2(-130, -50, 260, 100)],
		[["縁取り", "サイズ", 12], Rect2(-112, -62, 224, 124)],
		[["領域拡張", "上", 10, "下", 3, "左", 4, "右", 9], Rect2(-106.5, -56.5, 213, 113)]]
	var start := Rect2(-100, -50, 200, 100)
	for entry: Array in cases:
		var item := FX.item_of(entry[0])
		var rects: Array = chain.grown_rect([item], start)
		_check(rects.size() == 2 and rects[0] == start and rects[1] == entry[1], "8 grown_rect が直す前と同じ: " + String(entry[0][0]) + " " + str(rects))
		var instance: Object = chain.new()
		instance._rect = start
		_check(instance._rects([item]) == rects, "8 _rects が grown_rect と同じ: " + String(entry[0][0]))


# 9. 古い名前の表。[効果, 古い名前, 見本の値, 確かめる項目, 期待]
func _old_fields() -> void:
	var table := [
		["グラデーション", "color", 0x112233, "開始色", "112233"],
		["グラデーション", "color2", 0x445566, "終了色", "445566"],
		["グラデーション", "no_color", 1, "開始色", ""],
		["グラデーション", "no_color2", 1, "終了色", ""],
		["グラデーション", "blend", "加算", "合成モード", "加算"],
		["グラデーション", "type", 1, "形状", "円形"],
		["ノイズ", "type", 2, "ノイズの種類", "Type3"],
		["ノイズ", "seed", 5, "シード", 5],
		["ノイズ", "mode", 1, "合成モード", "明るさと乗算"],
		["単色化", "color", 0xff0000, "色", "ff0000"],
		["マスク", "type", "四角形", "マスクの種類", "四角形"],
		["発光", "color", 0x00ff00, "光色", "00ff00"],
		["発光", "no_color", 1, "光色", ""],
		["閃光", "color", 0x0000ff, "光色", "0000ff"],
		["閃光", "no_color", 1, "光色", ""],
		["閃光", "mode", 1, "合成モード", "後方に合成"],
		["色調補正", "ｺﾝﾄﾗｽﾄ", 150, "コントラスト", 150],
		["縁取り", "color", 0x123456, "縁色", "123456"],
		["リサイズ", "ドット数でサイズ指定", 1, "ピクセル数でサイズ指定", true],
		["ルミナンスキー", "ぼかし", 100, "輝度範囲", 100],
		["ルミナンスキー", "type", 1, "モード", "明るい部分を透過"],
		["カラーキー", "color_yc", 123, "基準色", ""],
		["クロマキー", "color_yc", 123, "基準色", ""],
		["特定色域変換", "color_yc", 123, "変換前の色", ""],
		["特定色域変換", "color_yc2", 123, "変換後の色", "ffffff"],
		["ドロップシャドウ", "color", 0xabcdef, "影色", "abcdef"],
		["エッジ抽出", "color", 0x102030, "色", "102030"],
		["ライト", "color", 0x405060, "色", "405060"],
		["色ずれ", "type", 2, "色ずれの種類", "緑青A"],
		["ディスプレイスメントマップ", "type", 1, "変形方法", "拡大変形"],
		["ディスプレイスメントマップ", "name", "四角形", "マップの種類", "四角形"],
		["ディスプレイスメントマップ", "param0", 10, "変形X", 10],
		["ディスプレイスメントマップ", "param1", 20, "変形Y", 20],
		["グロー", "color", 0x778899, "光色", "778899"],
		["グロー", "no_color", 1, "光色", ""],
		["グロー", "type", 2, "形状", "クロス(8本)"],
		["ワイプ", "type", 2, "ワイプの種類", "ワイプ(星型)"],
		["ワイプ", "name", "ワイプ(縦)", "ワイプの種類", "ワイプ(縦)"],
		["ミラー", "type", 2, "ミラーの方向", "左側"]]
	var pairs := {}
	for row: Array in table:
		var log := []
		var item := FX.item_of([row[0], row[1], row[2]], log)
		_check(not item.is_empty() and _same(_field(item, row[3]), row[4]), "9 %s の %s → %s %s" % [row[0], row[1], row[3], str(_field(item, row[3]))])
		if FX.YC_KEYS.has(row[1]):
			_check(log.size() == 1, "9 旧い色の形はログ1回: " + row[0])
		pairs[row[0] + "|" + row[1]] = true
	var actual := {}
	for title: String in FX.OLD_FIELDS:
		for old: String in FX.OLD_FIELDS[title]:
			actual[title + "|" + old] = true
	var extra := []
	for key: String in actual:
		if not pairs.has(key):
			extra.append(key)
	var lack := []
	for key: String in pairs:
		if not actual.has(key):
			lack.append(key)
	_check(extra.is_empty() and lack.is_empty(), "9 OLD_FIELDS が表とちょうど同じ 余り%s 不足%s" % [str(extra), str(lack)])
	var item := FX.item_of(["グロー", "color", 0xff0000, "no_color", 1])
	_check(item.filter_options["光色"] == "", "9 グロー color の後の no_color が勝つ")
	item = FX.item_of(["グロー", "no_color", 1, "color", 0xff0000])
	_check(item.filter_options["光色"] == "ff0000", "9 グロー no_color の後の color が勝つ")
	item = FX.item_of(["グロー", "color", 0xff0000, "no_color", 0])
	_check(item.filter_options["光色"] == "ff0000", "9 no_color が偽なら何もしない")
	item = FX.item_of(["グラデーション", "color2", 0x445566, "no_color2", 1])
	_check(item.filter_options["終了色"] == "", "9 no_color2 で終了色が色なし")
	_check(FX.title_of(["拡張描画"]) == "標準描画" and FX.OLD_NAMES["標準再生"] == "音声再生", "9 拡張描画・標準再生の読み替え")
	_check(FX.category(FX.title_of(["拡張描画"])) == "none", "9 読み替えた先の標準描画は無い効果")
	_check(FX.title_of(["シャドー"]) == "ドロップシャドウ" and FX.title_of(["画像ファイル合成"]) == "画像合成", "9 シャドー・画像ファイル合成")
	_check(FX.title_of(["  ぼかし "]) == "ぼかし", "9 名前の前後の空白を取る")


func _old_kinds() -> void:
	var item := FX.item_of(["アニメーション効果", "type", 0, "track0", 5])
	_check(item.filter_name == "震える" and float(item.properties.effect_70_01) == 5.0, "9 アニメーション効果 type 0 は震える・track0 は最初の数の項目")
	item = FX.item_of(["アニメーション効果", "name", "弾む"])
	_check(item.filter_name == "弾む", "9 name で弾む")
	var camera := FX.item_of(["カメラ効果", "type", 0])
	_check(camera.is_empty() and FX.title_of(["カメラ効果", "type", 0]) == "手ぶれ" and FX.category("手ぶれ") == "none", "9 カメラ効果 0 は手ぶれ＝none")
	_check(FX.item_of(["アニメーション効果", "type", 99]).is_empty() and FX.title_of(["アニメーション効果", "type", 99]) == "", "9 番号が表に無いと none")
	_check(FX.item_of(["アニメーション効果", "name", "知らない"]).is_empty(), "9 name が ROWS に無いと none")
	var log := []
	item = FX.item_of(["アニメーション効果", "type", 0, "track9", 5], log)
	_check(item.filter_name == "震える" and float(item.properties.effect_70_01) == Fields.NUMBERS["effect_70_01"][4] and log.is_empty(), "9 track9 は無視・ログ無し")
	item = FX.item_of(["アニメーション効果", "type", 0, "check0", 1], log)
	_check(item.filter_name == "震える" and log.is_empty(), "9 チェックの無い効果の check0 は無視・ログ無し")
	item = FX.item_of(["アニメーション効果", "type", 2, "track1", 7, "type", 5])
	_check(item.filter_name == "弾む" and float(item.properties.effect_72_02) == 7.0, "9 type は最初の1つだけ・track1 は2番目の数の項目")
	item = FX.item_of(["アニメーション効果", "type", 6, "check0", 0])
	_check(item.filter_name == "拡大縮小して登場" and item.filter_options["加減速"] == false, "9 check0 は最初のチェックの項目")
	item = FX.item_of(["アニメーション効果", "type", 3.5])
	_check(item.is_empty(), "9 小数の番号は none")


# 10. ファイルの総当たり
func _file_sweep() -> void:
	var bad := "../x.png"
	var kept := []
	for name: String in FX.PICTURE:
		for label: String in Fields.OPTIONS.get(name, {}):
			var item := FX.item_of([name, label, bad])
			if item.is_empty():
				kept.append(name + " 空")
			elif item.filter_options.get(label) is String and item.filter_options.get(label) == bad and not FX.TEXT_FIELDS.has(label):
				kept.append(name + "/" + label)
	_check(kept.is_empty(), "10 外を指す文字がそのまま残らない " + str(kept))
	var source := FileAccess.get_file_as_string(FX.CHAIN_PATH)
	var regex := RegEx.create_from_string("option\\(item, \"([^\"]+)\"")
	var image_names := {}
	var figure_names := {}
	for line: String in source.split("\n"):
		if line.contains("_image("):
			for found in regex.search_all(line):
				image_names[found.get_string(1)] = true
		if line.contains("_figure_texture("):
			for found in regex.search_all(line):
				figure_names[found.get_string(1)] = true
	_check(not image_names.is_empty() and not figure_names.is_empty(), "10 効果の鎖から項目名を拾えた")
	for label: String in image_names:
		_check(FX.FILE_FIELDS.has(label) and not FX.TEXT_FIELDS.has(label), "10 絵を読む項目は FILE_FIELDS: " + label)
	for label: String in FX.FILE_FIELDS:
		_check(image_names.has(label), "10 FILE_FIELDS に余りが無い: " + label)
	for label: String in figure_names:
		_check(FX.FIGURE_FIELDS.has(label) and not FX.FILE_FIELDS.has(label) and not FX.TEXT_FIELDS.has(label), "10 図形の項目は選択肢側: " + label)
	var item := FX.item_of(["マスク", "マスクの種類", bad])
	_check(item.filter_options["マスクの種類"] == "円", "10 マスクの種類に外の名前は入らない")
	_check(not _reads_file_with(source, "座標"), "10 座標の項目からファイルを読まない")


# 項目名がファイルを読む行（_image・load・FileAccess・ResourceLoader）に出ていないか。
func _reads_file_with(source: String, label: String) -> bool:
	for line: String in source.split("\n"):
		if line.contains("\"" + label + "\"") and (line.contains("_image(") or line.contains("load(") or line.contains("FileAccess") or line.contains("ResourceLoader")):
			return true
	return false
