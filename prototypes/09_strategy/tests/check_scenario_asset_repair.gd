# 持ち運んだ作品の戦場と演出を修復し、元の作品を保ったまま再び持ち運べることを確かめる。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const FILE := "シナリオ.json"
const ASSETS := "./assets/"
const STOCK := "res://data/strategy/scenario.json"
const FIELD := "res://data/maps/st_field.json"
const MISSING := "./assets/0001.json"
const MAP_NAME := "修復後の戦場"

var _ok := 0
var _ng := 0
var _folder := ""
var _first := ""
var _second := ""


func _initialize() -> void:
	call_deferred("_run_all")


# 戦場と演出の結果を分けて表示し、最後に試験全体の成否を返す。
func _run_all() -> void:
	_run()
	var map_ok := _ok
	var map_ng := _ng
	_run_media()
	var media_ok := _ok - map_ok
	var media_ng := _ng - map_ng
	if media_ng > 0:
		print("演出の確認用の作品: " + _folder)
	else:
		_remove_media_fixtures()
	print("演出素材の修復　成功 %d、失敗 %d" % [media_ok, media_ng])
	print("作品の素材修復　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 同じ欠落ファイルを、異なる拠点・季節で使う作品を用意する。
func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://scenario-asset-repair-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	var source := _folder.path_join("original/シナリオ.json")
	var prepared := DirAccess.make_dir_recursive_absolute(_folder.path_join("original/assets"))
	if not _check(prepared == OK, "検証用フォルダーを作る"):
		_finish()
		return
	var scenario: Dictionary = Loader.load_json(STOCK)
	scenario.name = "欠落戦場を修復する作品"
	scenario.portable_assets = 1
	_first = scenario.bases[0].id
	_second = scenario.bases[1].id
	scenario.bases[0].name = "石畳の宿"
	scenario.bases[0].maps = {"default": "maps/st_field.json", "winter": MISSING}
	scenario.bases[1].name = "風見の砦"
	scenario.bases[1].maps = {"default": MISSING}
	if not _check(_write_json(source, scenario), "欠落した戦場を参照する作品を書き出す"):
		_finish()
		return
	var original := FileAccess.get_file_as_string(source)

	var doc = Document.new()
	_check(doc.open(STOCK) == OK, "正常な作品を開く")
	var active: Dictionary = doc.data.duplicate(true)
	_check(doc.open(source) != OK and doc.data == active, "通常の読込は欠落を拒み、開いていた作品を保つ")
	if not _check(doc.has_method("asset_issues") and doc.has_method("repair_asset"),
			"欠落した素材を作品内で修復できる"):
		_finish()
		return
	_check_rejected_inputs(doc, scenario, active)
	if not _check(doc.open(source, true, true) == OK, "編集用に欠落した作品を読み込む"):
		_finish()
		return
	var winter := _issue_for(doc.asset_issues(), _first, "winter")
	var shared := _issue_for(doc.asset_issues(), _second, "default")
	if not _check(not winter.is_empty() and not shared.is_empty() and doc.asset_issues().size() == 2,
			"同じ欠落でも石畳の宿と風見の砦の使用欄を個別に示す"):
		_finish()
		return
	_check(winter.original_path == MISSING and shared.original_path == MISSING,
		"両方の使用欄に保存されていた相対パスを示す")
	var separate := _folder.path_join("修復後.json")
	var exported := _folder.path_join("portable")
	_check(not String(doc.validate_assets()).is_empty(), "修復が済むまで試遊の素材検査を通さない")
	_check(doc.save(separate) != OK and not FileAccess.file_exists(separate),
		"欠落したまま保存してもファイルを作らない")
	_check(doc.export_portable(exported) != OK and not DirAccess.dir_exists_absolute(exported),
		"欠落したまま書き出してもフォルダーを作らない")

	var invalid := _folder.path_join("invalid-map.json")
	var replacement := _folder.path_join("replacement.json")
	var replacement_ref := ProjectSettings.localize_path(replacement)
	var map: Dictionary = Loader.load_json(FIELD)
	map.name = MAP_NAME
	if not _check(_write_json(invalid, {"format": "other"}) and _write_json(replacement, map),
			"誤った地図と正しい差し替え用地図を用意する"):
		_finish()
		return
	var before_repair: Dictionary = doc.data.duplicate(true)
	_check(not doc.repair_asset(winter, invalid) and doc.data == before_repair,
		"戦場の形式が違うファイルではどの使用欄も変えない")
	_check(doc.repair_asset(winter, replacement), "石畳の宿の冬の戦場だけを差し替える " + doc.problem)
	_check(doc.get_base(_first).maps.default == "maps/st_field.json"
		and doc.get_base(_first).maps.winter == replacement_ref
		and doc.asset_issues().size() == 1
		and not _issue_for(doc.asset_issues(), _second, "default").is_empty(),
		"標準の戦場と別拠点を変えず、残った欠落を示す")
	_check(not String(doc.validate_assets()).is_empty(), "片方だけ修復しても素材検査を通さない")

	_check(doc.open(source, true, true) == OK, "元の作品から一括修復をやり直す")
	winter = _issue_for(doc.asset_issues(), _first, "winter")
	_check(doc.repair_asset(winter, replacement, true) and doc.asset_issues().is_empty()
		and doc.get_base(_first).maps.default == "maps/st_field.json"
		and doc.get_base(_first).maps.winter == replacement_ref and doc.get_base(_second).maps.default == replacement_ref,
		"同じ欠落パスの二つの使用欄だけを一括で差し替える")
	_check(String(doc.validate_assets()).is_empty(), "修復後は試遊の素材検査を通る")
	var saved = Document.new()
	_check(doc.save(separate) == OK and saved.open(separate) == OK
		and saved.get_base(_second).maps.default == replacement_ref, "修復後に別名で保存して読み直せる")
	_check(FileAccess.get_file_as_string(source) == original
		and not FileAccess.file_exists(source.get_base_dir().path_join("assets/0001.json")),
		"元の作品ファイルも欠落していた素材の場所も変更しない")
	_check_portable(doc, exported, replacement)
	_finish()


# 欠落で修復を始めても、後続する不正な相対パスや形式は拒む。
func _check_rejected_inputs(doc, scenario: Dictionary, active: Dictionary) -> void:
	var invalid := _folder.path_join("unsafe.json")
	var probe := scenario.duplicate(true)
	probe.bases[1].maps.default = "./assets/../outside.json"
	_check(_write_json(invalid, probe) and doc.open(invalid, true, true) != OK
		and doc.data == active, "先に欠落があってもフォルダー外を指す相対パスを拒む")
	probe.format = "other"
	_check(_write_json(invalid, probe) and doc.open(invalid, true, true) != OK
		and doc.data == active, "作品形式が違うファイルは修復として開かない")


# 修復先の素材を消し、移動した出力だけで作品と地図を読む。
func _check_portable(doc, exported: String, replacement: String) -> void:
	var received := _folder.path_join("received")
	if not _check(doc.export_portable(exported) == OK and DirAccess.rename_absolute(exported, received) == OK
			and DirAccess.remove_absolute(replacement) == OK, "修復した作品を書き出し、移動して差し替え元を外す"):
		return
	var reopened = Document.new()
	if not _check(reopened.open(received.path_join("シナリオ.json")) == OK, "移動先の作品を通常の読込で開く"):
		return
	var first_path: String = reopened.get_base(_first).maps.winter
	var second_path: String = reopened.get_base(_second).maps.default
	_check(first_path == second_path and first_path.get_base_dir() == received.path_join("assets")
		and FileAccess.file_exists(first_path) and Loader.load_json(first_path).name == MAP_NAME,
		"両拠点の修復済み戦場を出力先の同じ素材から読める")


# 使用欄の順序に頼らず、拠点と季節で一つの行を選ぶ。
func _issue_for(issues: Array, base_id: String, slot: String) -> Dictionary:
	for issue: Dictionary in issues:
		if issue.id == base_id and issue.slot == slot:
			return issue
	return {}


func _write_json(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	return file.get_error() == OK


func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
	return ok


# 検証用フォルダーの中で、この試験が作った場所だけを片付ける。
func _finish() -> void:
	for folder: String in ["original", "portable", "received"]:
		var child := _folder.path_join(folder)
		var assets := child.path_join("assets")
		if DirAccess.dir_exists_absolute(assets):
			for file_name: String in DirAccess.get_files_at(assets):
				DirAccess.remove_absolute(assets.path_join(file_name))
			DirAccess.remove_absolute(assets)
		DirAccess.remove_absolute(child.path_join("シナリオ.json"))
		DirAccess.remove_absolute(child)
	for file_name: String in ["unsafe.json", "修復後.json", "invalid-map.json", "replacement.json"]:
		DirAccess.remove_absolute(_folder.path_join(file_name))
	DirAccess.remove_absolute(_folder)
	print("戦場の欠落と作品の修復　成功 %d、失敗 %d" % [_ok, _ng])


# わざと素材を置かない作品と、読み直しで外す差し替え元を用意する。
func _run_media() -> void:
	_folder = ProjectSettings.globalize_path("user://scenario-asset-repair-media-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	var packed := _folder.path_join("欠落した作品")
	var replacement := _folder.path_join("差し替え元")
	for path in [packed.path_join("assets"), replacement]:
		_check(DirAccess.make_dir_recursive_absolute(path) == OK, "試験専用フォルダーを作成")
	var original := packed.path_join(FILE)
	var old_rig := packed.path_join("assets/existing-rig.json")
	_check(Rig.save_file(old_rig, _rig("missing-piece.png")) == OK, "画像だけ欠けた動きの文書を用意")
	var fresh_rig := replacement.path_join("replacement-rig.json")
	_check(Rig.save_file(fresh_rig, _rig("figure.png")) == OK, "動きの文書の差し替え元を用意")
	_check(_png(replacement.path_join("first.png"), Color.RED), "先に直す背景画像を作成")
	_check(_png(replacement.path_join("rest.png"), Color.GREEN), "まとめて直す背景画像を作成")
	_check(_png(replacement.path_join("figure.png"), Color.BLUE), "立ち絵と部品の画像を作成")
	_check(_png(replacement.path_join("mask.png"), Color.WHITE), "マスク画像を作成")
	_check(_wav(replacement.path_join("voice.wav")), "短い音声を作成")
	_check(_write(replacement.path_join("broken.png"), "PNGの形式ではない"), "壊れた画像の候補を作成")
	_check(_write(original, JSON.stringify(_project())), "portable の素材参照を持つ作品を書き出す")
	var original_text := FileAccess.get_file_as_string(original)
	var rig_text := FileAccess.get_file_as_string(old_rig)
	var doc := Document.new()
	_check(doc.open(original) != OK, "既定の開き方では欠落を拒否する")
	if _check(doc.open(original, true, true) == OK, "修復用の開き方では作品を読み込む"):
		_repair_media(doc, replacement)
		_check(FileAccess.get_file_as_string(original) == original_text
			and FileAccess.get_file_as_string(old_rig) == rig_text, "元の作品と動きを上書きしない")
		if _check(doc.asset_issues().is_empty() and doc.validate_assets().is_empty(), "全素材を直した作品は検査を通る"):
			_export_and_move(doc, replacement, packed)
	else:
		print("読込の理由: " + doc.problem)
	_embedded()


# 同じ名前の欠落を複数場面、別の種類、入れ子で照合する。
func _repair_media(doc, replacement: String) -> void:
	var issues: Array[Dictionary] = doc.asset_issues()
	var image_uses := _matching(issues, "shared.png", "image")
	var audio_uses := _matching(issues, "shared.png", "audio")
	_check(image_uses.size() == 3 and audio_uses.size() == 1, "2場面と入れ子の同じ画像、同名の別種類を数える")
	if _check(not image_uses.is_empty(), "画像の使用箇所へ移れる項目がある"):
		var issue: Dictionary = image_uses[0]
		_check(issue["route"] == "repair_event" and issue.get("original_path", "") == ASSETS + "shared.png",
			"元の相対パスを保持し、イベント設定へ案内")
		var nodes := {}
		for use in image_uses:
			nodes[use.get("node", "")] = true
		_check(nodes.has("first") and nodes.has("second") and issue.get("id") == "water",
			"二つの場面とイベントを設定画面の移動先として示す")
		_check(not doc.repair_asset(issue, replacement.path_join("broken.png"), false), "開けないPNGを拒否する")
		_check(not doc.repair_asset(issue, replacement.path_join("voice.wav"), false), "画像の代わりの音声を拒否する")
		_check(doc.repair_asset(issue, replacement.path_join("first.png"), false), "背景の選んだ一箇所を直す")
		issues = doc.asset_issues()
		_check(_matching(issues, "shared.png", "image").size() == 2, "個別修復で別の場面と子帯を保持")
		_fix(doc, "shared.png", "image", replacement.path_join("rest.png"), true)
		issues = doc.asset_issues()
		_check(_matching(issues, "shared.png", "image").is_empty()
			and _matching(issues, "shared.png", "audio").size() == 1
			and _matching(issues, "portrait.png", "image").size() == 1,
			"一括修復は同じパスと種類のみに適用する")
		_check(not doc.validate_assets().is_empty(), "一部だけ直しても残る欠落を検査で止める")
	_fix(doc, "shared.png", "audio", replacement.path_join("voice.wav"))
	_fix(doc, "portrait.png", "image", replacement.path_join("figure.png"))
	_fix(doc, "voice.wav", "audio", replacement.path_join("voice.wav"))
	_fix(doc, "alpha.png", "image", replacement.path_join("mask.png"))
	var rig_uses := _matching(doc.asset_issues(), "absent-rig.json", "rig")
	if _check(rig_uses.size() == 1, "無い動きのJSONと動きの画像を区別する"):
		_check(not doc.repair_asset(rig_uses[0], replacement.path_join("figure.png")), "動きの文書にPNGを指定できない")
	_fix(doc, "absent-rig.json", "rig", replacement.path_join("replacement-rig.json"))
	var image_in_rig := _matching(doc.asset_issues(), "missing-piece.png")
	if _check(not image_in_rig.is_empty() and image_in_rig[0].get("route") == "repair_rig", "不足した動きの部品と使用元を調べられる"):
		_check(doc.repair_asset(image_in_rig[0], replacement.path_join("figure.png")), "元の動きを残し部品画像を修復する")


# 同梱されたファイルだけで画像・動き・音声を開けることを確かめる。
func _export_and_move(doc, replacement: String, packed: String) -> void:
	var save_target := _folder.path_join("修復済み下書き.json")
	var saved := Document.new()
	_check(doc.save(save_target) == OK and saved.open(save_target) == OK
		and saved.validate_assets().is_empty(), "修復済み作品を保存して読み直せる")
	var package := _folder.path_join("再書き出し")
	if not _check(doc.export_portable(package) == OK, "修復した演出素材を作品に再同梱できる"):
		return
	var moved := _folder.path_join("別フォルダー")
	if not _check(DirAccess.rename_absolute(package, moved) == OK
			and DirAccess.rename_absolute(replacement, _folder.path_join("退避した差し替え元")) == OK
			and DirAccess.rename_absolute(packed, _folder.path_join("退避した欠落作品")) == OK,
			"書き出し先を移動し差し替え元と元作品を退避できる"):
		return
	doc.discard_asset_repair()
	var reopened := Document.new()
	if not _check(reopened.open(moved.path_join(FILE)) == OK and reopened.validate_assets().is_empty(),
			"元の素材が開けなくても別フォルダーから通常の開き方で読み直せる"):
		return
	var tracks: Array = reopened.data.events[0].nodes[0].shot.tracks
	var second: Array = reopened.data.events[0].nodes[1].shot.tracks
	var colors: Array[Color] = []
	for path in [tracks[0].source, second[0].source, second[1].shot.tracks[0].source]:
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			colors.append(img.get_pixel(0, 0))
	_check(colors.count(Color.RED) == 1 and colors.count(Color.GREEN) == 2, "個別と一括の背景差し替えが再移動先でも残る")
	_check(_has_color(tracks[1].source, Color.BLUE) and _has_color(tracks[1].mask.source, Color.WHITE), "立ち絵とマスクの画素を再移動先で読める")
	_check(Canvas.load_audio(tracks[2].source) != null and Canvas.load_audio(tracks[3].source) != null, "音声ストリームを再移動先で開ける")
	for index in [4, 5]:
		var rig_path: String = tracks[index].source
		var rig := Rig.load_file(rig_path)
		_check(not rig.is_empty() and _has_color(Rig.image_path(rig_path, rig.parts[0].image), Color.BLUE), "動きと同梱部品を再移動先で開ける")

# 戦場に埋めた素材の欠落は、地図の設定から案内する。
func _embedded() -> void:
	var packed := _folder.path_join("戦闘演出の欠落")
	var assets := packed.path_join("assets")
	_check(DirAccess.make_dir_recursive_absolute(assets) == OK, "戦場に埋め込む試験用フォルダーを作成")
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map["gimmick_scripts"] = {"canal_warning": {"tracks": [
		{"type": "cutscene", "shot": _shot([_track("signal_board", "background", "./signal.png")])}]}}
	var path := assets.path_join("field.json")
	_check(_write(path, JSON.stringify(map)), "埋め込み演出を含む試験用地図を書き出す")
	var doc := Document.new()
	doc.begin_new()
	var data: Dictionary = doc.data
	data["portable_assets"] = 1
	data.bases = [{"id":"canal", "name":"水路の詰所", "x":40, "y":80, "maps":{"default":ASSETS + "field.json"}}]
	var project := packed.path_join(FILE)
	_check(_write(project, JSON.stringify(data)), "埋め込み演出を使う作品を用意")
	if _check(doc.open(project, true, true) == OK, "埋め込み演出の欠落も修復用に開ける"):
		var rows: Array[Dictionary] = []
		for issue in doc.asset_issues():
			if issue.get("route") == "repair_embedded":
				rows.append(issue)
		_check(not rows.is_empty(), "戦場に埋めた素材の使用箇所を案内する")
		if not rows.is_empty():
			var label := str(rows[0])
			_check(label.contains("canal_warning") and label.contains("signal") and rows[0].get("id") == "canal",
				"拠点、地図のギミックのIDと欠落ファイルを区別")
			var original_map := FileAccess.get_file_as_string(path)
			_check(not doc.repair_asset(rows[0], "res://data/strategy/world.png")
				and FileAccess.get_file_as_string(path) == original_map, "案内から地図に埋め込んだ素材を上書きしない")
		_check(not doc.validate_assets().is_empty(), "埋め込み素材の欠落も試遊の検査で止める")
	else:
		print("戦場の読込の理由: " + doc.problem)


# 修復の直前に見つかった項目だけを選ぶ。
func _fix(doc, leaf: String, kind: String, replacement: String, all := false) -> void:
	var rows := _matching(doc.asset_issues(), leaf, kind)
	if _check(not rows.is_empty(), "%s の使用箇所を見つける" % leaf):
		_check(doc.repair_asset(rows[0], replacement, all), "%s を直せる" % leaf)


# 画面上の順番や文言に依存せず、元のファイル名と種類を照合する。
func _matching(issues: Array[Dictionary], leaf: String, kind := "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for issue in issues:
		if str(issue.get("original_path", issue.get("path", ""))).get_file() == leaf \
				and (kind.is_empty() or issue.get("kind") == kind):
			result.append(issue)
	return result


# 素材を複数の場面で共有する短い自作の演出を作る。
func _project() -> Dictionary:
	var doc := Document.new()
	doc.begin_new()
	var opening := _shot([
		_track("background", "background", ASSETS + "shared.png"),
		_track("portrait", "portrait", ASSETS + "portrait.png"),
		_track("speech", "audio", ASSETS + "voice.wav"),
		_track("same_name_audio", "audio", ASSETS + "shared.png"),
		_track("missing_rig", "portrait", ASSETS + "absent-rig.json"),
		_track("rig_image", "portrait", ASSETS + "existing-rig.json"),
	])
	opening.tracks[1]["mask"] = {"kind": "png_alpha", "source": ASSETS + "alpha.png"}
	var nested := _track("inset", "composition")
	nested["shot"] = _shot([_track("inset_bg", "background", ASSETS + "shared.png")])
	var gallery := _shot([_track("second_bg", "background", ASSETS + "shared.png"), nested])
	doc.data.name = "水辺の知らせ"
	doc.data["portable_assets"] = 1
	doc.data.events = [{"id":"water", "name":"知らせ", "start":"first", "nodes":[
		{"id":"first", "title":"最初の場面", "kind":"shot", "next":"second", "shot":opening},
		{"id":"second", "title":"次の場面", "kind":"shot", "next":"last", "shot":gallery},
		{"id":"last", "title":"終わり", "kind":"end", "text":"水路に日が差した。"},
	]}]
	return doc.data


# 再生用の尺が揃う短い場面を用意する。
func _shot(tracks: Array) -> Dictionary:
	return {"duration": 1.0, "tracks": tracks}


# 既存の演出形式でひとつの帯を作る。
func _track(id: String, kind: String, source := "") -> Dictionary:
	return {"id": id, "kind": kind, "source": source, "start": 0.0, "end": 1.0}


# 画像1枚の動きの文書を作る。
func _rig(image: String) -> Dictionary:
	return {"format":"vahren-motion", "version":1, "name":"試し描き", "bones":[{"id":"root"}],
		"parts":[{"id":"figure", "bone":"root", "image":image}], "clips":{}}


# 実際に読み取れる1色のPNGを用意する。
func _png(path: String, color: Color) -> bool:
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png(path) == OK


# 1秒未満の自作の試験音を保存する。
func _wav(path: String) -> bool:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 8000
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(800)
	for i in samples.size():
		samples[i] = int(sin(TAU * 220 * i / 8000.0) * 24.0) & 255
	stream.data = samples
	return stream.save_to_wav(path) == OK


# 書き込んだ内容が途中で失われていないことを調べる。
func _write(path: String, value: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(value)
	file.flush()
	return file.get_error() == OK


# 書き出し後の参照先を、目印の画素で区別する。
func _has_color(path: String, color: Color) -> bool:
	var image := Image.load_from_file(path)
	return image != null and not image.is_empty() and image.get_pixel(0, 0).is_equal_approx(color)


# テストが作った既知の場所だけを片付ける。
func _remove_media_fixtures() -> void:
	for folder: String in ["欠落した作品", "退避した欠落作品", "戦闘演出の欠落", "再書き出し", "別フォルダー"]:
		var child := _folder.path_join(folder)
		var assets := child.path_join("assets")
		if DirAccess.dir_exists_absolute(assets):
			for file_name: String in DirAccess.get_files_at(assets):
				DirAccess.remove_absolute(assets.path_join(file_name))
			DirAccess.remove_absolute(assets)
		DirAccess.remove_absolute(child.path_join(FILE))
		DirAccess.remove_absolute(child)
	for folder: String in ["差し替え元", "退避した差し替え元"]:
		var child := _folder.path_join(folder)
		if DirAccess.dir_exists_absolute(child):
			for file_name: String in DirAccess.get_files_at(child):
				DirAccess.remove_absolute(child.path_join(file_name))
			DirAccess.remove_absolute(child)
	DirAccess.remove_absolute(_folder.path_join("修復済み下書き.json"))
	DirAccess.remove_absolute(_folder)
