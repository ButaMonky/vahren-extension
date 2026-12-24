# 戦略シナリオが参照する外部の地図・動き・演出素材を、選んだフォルダーにまとめる。
extends RefCounted

const BATTLE_SWITCH_SLOT := "battle_map_switch"
const EMBEDDED_PARTICLE_PNG := "embedded_particle_png"
const Rig := preload("res://scripts/motion_rig.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Canvas := preload("cutscene_canvas.gd")
const AUDIO_REPLACEMENT_PROBLEM := "開ける音声を選んでください（WAV・OGG・MP3・FLAC・AAC・M4A・Opusなど）。"
const Cuts := preload("cutscene_sample.gd")
const Composition := preload("cutscene_composition.gd")
const Timing := preload("cutscene_timeline_diagnostics.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const GimmickSprites := preload("res://scripts/gimmick_sprite_assets.gd")
const ObjectLoops := preload("res://scripts/object_loop_assets.gd")
const MapBackdrop := preload("res://scripts/map_backdrop.gd")
const Library := preload("res://scripts/library.gd")
const ScriptSound := preload("cutscene_script_sound.gd")
const FILE_NAME := "シナリオ.json"
const PREFIX := "./assets/"
const WORK_ID := "portable_work_id"
# 初めての持ち出しで scripts/ を写す元と、写す下のフォルダの深さ。
const SCRIPT_BUNDLED_ROOT := "res://data/strategy"
const SCRIPT_FOLDER_DEPTH := 8

var problem := ""
var has_missing := false
var _copies: Dictionary = {}
var _reserved: Dictionary = {}
var _new_asset_prefix := ""
var _source_root := ""    # 書き出し元の作品フォルダー（AI ファイルの相対パスの元）


# 外部参照を先に調べ、問題がなければ新しいフォルダーにだけ書く。
func export_folder(folder: String, data: Dictionary, write_scenario: Callable, source_root := "",
		copy_scripts := true) -> Error:
	var payload := data.duplicate(true)
	payload.portable_assets = 1
	_source_root = source_root
	if not source_root.is_empty() and valid_work_id(payload.get(WORK_ID)):
		_retain_package_assets(source_root)
		# 同じ作品を別々に再書き出しても、新しい素材の名前が衝突しない。
		_new_asset_prefix = "add-" + Crypto.new().generate_random_bytes(16).hex_encode() + "-"
	else:
		payload[WORK_ID] = Crypto.new().generate_random_bytes(16).hex_encode()
	var image_checks: Dictionary[String, bool] = {}
	var audio_checks := {}
	for ref: Dictionary in _references(payload):
		var kind: String = ref.get("pack_kind", ref.kind)
		if kind in ["frame_png", "gpu_font", "dialogue_audio"] and not _exists(_source_path(ref), kind):
			problem = "%s の素材を開けません：%s" % [ref.label, ref.path]
			return ERR_INVALID_DATA
		if _checks_image_content(ref):
			var source := _source_path(ref)
			if _exists(source, "image") and not _checked_image(source, image_checks):
				problem = "%s の画像を開けません：%s" % [ref.label, ref.path]
				return ERR_INVALID_DATA
		# 演出の音の帯は、黙って無音になる配布物を作らないよう中身まで確かめる（#1227）。
		var audio_problem := _timeline_audio_problem(ref, audio_checks)
		if not audio_problem.is_empty():
			problem = audio_problem
			return ERR_INVALID_DATA
		if kind == "rig" and not _is_external_asset(ref.path):
			_check_builtin_rig(_source_path(ref))
		ref.owner[ref.key] = _pack_external(ref.path, kind)
		if not problem.is_empty():
			return ERR_INVALID_DATA
	if DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder):
		problem = "同じ名前の作品フォルダーがあるため書き出せません。別の保存先を選んでください。"
		return ERR_ALREADY_EXISTS
	var result := DirAccess.make_dir_absolute(folder)
	if result != OK:
		problem = "新しい作品フォルダーを作れません。同じ名前のフォルダーがあれば、別の保存先を選んでください。"
		return result
	var assets := folder.path_join("assets")
	var created: PackedStringArray = []
	var created_folders: PackedStringArray = []
	result = DirAccess.make_dir_absolute(assets)
	if result == OK:
		for entry: Dictionary in _copies.values():
			var target := folder.path_join(String(entry.relative).trim_prefix("./"))
			created.append(target)
			if entry.has("rig"):
				result = Rig.save_file(target, entry.rig)
			elif entry.has("map"):
				result = write_scenario.call(target, entry.map)
			elif entry.has("sprite_bytes"):
				var file := FileAccess.open(target, FileAccess.WRITE)
				result = FileAccess.get_open_error() if file == null else OK
				if file != null:
					file.store_buffer(entry.sprite_bytes)
					file.flush()
					result = file.get_error()
					file.close()
			else:
				result = DirAccess.copy_absolute(entry.source, target)
			if result != OK:
				problem = "素材をコピーできませんでした：" + String(entry.source)
				break
	if result == OK and copy_scripts:
		var scripts := (source_root if not source_root.is_empty() else SCRIPT_BUNDLED_ROOT).path_join("scripts")
		result = _copy_scripts(scripts, folder.path_join("scripts"), 0, created, created_folders)
	# 台本の効果音（sounds/）。同梱の作品は写さない（組み立てた版では res:// を一覧できないため）。
	var top := DirAccess.open(source_root) if not source_root.is_empty() else null
	# sounds フォルダ自体がリンクなら写さない（作品の外の音を持ち出さないため）。
	if result == OK and copy_scripts and top != null and not top.is_link("sounds"):
		result = _copy_scripts(source_root.path_join("sounds"), folder.path_join("sounds"), 0, created, created_folders,
			ScriptSound.EXTENSIONS, "効果音")
	if result == OK:
		result = write_scenario.call(folder.path_join(FILE_NAME), payload)
	if result != OK:
		for path: String in created:
			DirAccess.remove_absolute(path)
		# 下のフォルダから順に消す。
		for i in range(created_folders.size() - 1, -1, -1):
			DirAccess.remove_absolute(created_folders[i])
		DirAccess.remove_absolute(assets)
		DirAccess.remove_absolute(folder)
		if problem.is_empty():
			problem = "作品を書き出せませんでした。"
	return result


# require の部品（scripts/ の .lua）と効果音（sounds/）を、下のフォルダ8段まで写す。写し元が無ければ何もしない。
func _copy_scripts(from: String, to: String, depth: int, created: PackedStringArray, folders: PackedStringArray,
		extensions: Array = ["lua"], label := "スクリプトの部品") -> Error:
	if not DirAccess.dir_exists_absolute(from):
		return OK
	# リンク（ショートカットの一種）はたどらない。作品の外の物を写さないため。
	var here := DirAccess.open(from)
	if here == null:
		return OK
	for leaf: String in DirAccess.get_files_at(from):
		if leaf.get_extension().to_lower() not in extensions or here.is_link(leaf):
			continue
		var result := _make_script_folder(to, folders)
		if result == OK:
			created.append(to.path_join(leaf))
			result = DirAccess.copy_absolute(from.path_join(leaf), to.path_join(leaf))
		if result != OK:
			problem = label + "をコピーできませんでした：" + from.path_join(leaf)
			return result
	if depth >= SCRIPT_FOLDER_DEPTH:
		return OK
	for leaf: String in DirAccess.get_directories_at(from):
		if here.is_link(leaf):
			continue
		var result := _copy_scripts(from.path_join(leaf), to.path_join(leaf), depth + 1, created, folders, extensions, label)
		if result != OK:
			return result
	return OK


# 写し先のフォルダを上から順に作り、作った物を覚える（失敗した時に消すため）。
func _make_script_folder(path: String, folders: PackedStringArray) -> Error:
	if DirAccess.dir_exists_absolute(path):
		return OK
	var result := _make_script_folder(path.get_base_dir(), folders)
	if result == OK:
		result = DirAccess.make_dir_absolute(path)
		if result == OK:
			folders.append(path)
	if result != OK:
		problem = "作品のフォルダーの中に下のフォルダーを作れません：" + path
	return result


# 演出の帯が使う音源について、見つからない・読めないときの理由を返す。
static func _timeline_audio_problem(ref: Dictionary, audio_checks: Dictionary) -> String:
	if not _checks_timeline_audio(ref):
		return ""
	var state := Timing.audio_source_state(_source_path(ref), audio_checks)
	if state == Timing.AUDIO_READABLE:
		return ""
	return "%s　%s" % [ref.label, Timing.audio_problem_text(ref.path, state)]


static func _checks_timeline_audio(ref: Dictionary) -> bool:
	var field: String = ref.get("field", "")
	# 通常会話の voice は、演出の帯とは別の経路で検査する。
	var text_voice: bool = field == "voice" and (ref.has("track_path") or ref.route == "repair_embedded")
	return ref.kind == "audio" and (field == "source" or text_voice) and Timing.checkable_audio_source(ref.path)


# 旧セーブの参照も維持するため、同じ作品の再書き出しでは未使用の素材も同名で残す。
func _retain_package_assets(source_root: String) -> void:
	var assets := source_root.path_join("assets")
	for leaf: String in DirAccess.get_files_at(assets):
		var path := assets.path_join(leaf)
		var entry := {"source": path, "relative": PREFIX + leaf}
		_copies["retained|" + path] = entry
		_reserved[entry.relative] = entry


# 持ち運び用の明示した参照だけを、新しいシナリオの場所から開く。
func resolve(data: Dictionary, root: String, allow_missing := false, check_map_header := false) -> void:
	var image_checks: Dictionary[String, bool] = {}
	var audio_checks := {}
	for ref: Dictionary in _references(data):
		var resolved := _resolve_path(ref.path, ref.kind, root, allow_missing, check_map_header)
		ref.owner[ref.key] = resolved
		var kind: String = ref.get("pack_kind", ref.kind)
		if not ref.path.begins_with(PREFIX):
			continue
		if (kind in ["frame_png", "gpu_font", "dialogue_audio"] or _checks_image_content(ref)
				or _checks_timeline_audio(ref)) and _embedded_asset_missing(ref, resolved, kind, image_checks, audio_checks):
			if allow_missing:
				has_missing = true
			else:
				var label := "音声" if _checks_timeline_audio(ref) else ("書体" if ref.kind == "gpu_font" else "画像")
				problem = "%s の%sを開けません：%s" % [ref.label, label, ref.path]


func _embedded_asset_missing(ref: Dictionary, resolved: String, kind: String,
		image_checks: Dictionary[String, bool], audio_checks: Dictionary) -> bool:
	var missing_only: bool = problem == "作品のフォルダーに素材が見つかりません：" + ref.path
	if not problem.is_empty() and not missing_only:
		return false
	if _checks_image_content(ref):
		return not missing_only and not _checked_image(resolved, image_checks)
	if _checks_timeline_audio(ref):
		return not missing_only and Timing.audio_source_state(resolved, audio_checks) != Timing.AUDIO_READABLE
	return not _exists(resolved, kind)


# 参照と使用箇所を同時に集め、壊れた親素材と動きの部品を区別する。
static func missing_uses(data: Dictionary, root: String) -> Array[Dictionary]:
	return _missing_references(_references(data), root, {})


# 通常の作品検査も、修復画面と同じ演出素材の使用箇所を使う。
static func event_issues(data: Dictionary, root: String = "", audio_checks := {}) -> Array[Dictionary]:
	return _issue_rows(_missing_references(_event_references(data), root, audio_checks))


# 作品に直接設定した素材も、専用修復と同じ使用箇所で通常の検査に出す。
static func project_issues(data: Dictionary, root: String) -> Array[Dictionary]:
	return _issue_rows(_missing_references(_project_references(data), root, {}))


# 普段の検査でも戦場内部の素材だけを専用の修復一覧と同じ方法で集める。
static func embedded_issues(data: Dictionary, root: String) -> Array[Dictionary]:
	var rows := _missing_references(_map_references(data), root, {})
	return _issue_rows(rows.filter(func(row: Dictionary) -> bool: return row.route == "repair_embedded"))


# 共通の素材検査で、素材そのものと動きに含まれる部品を区別する。
static func _missing_references(refs: Array[Dictionary], root: String, audio_checks: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var image_checks: Dictionary[String, bool] = {}
	for ref: Dictionary in refs:
		var source := _source_path(ref)
		if ref.kind == "ai_script" and is_work_relative(ref.path) and not root.is_empty():
			source = root.path_join(ref.path)
		if ref.kind == "rig":
			_collect_rig_missing(result, ref, source, root)
		elif _checks_timeline_audio(ref):
			var state := Timing.audio_source_state(source, audio_checks)
			if state != Timing.AUDIO_READABLE:
				var unavailable := ref.duplicate()
				unavailable.audio_state = state
				_add_missing(result, unavailable, root)
		elif not _exists(source, ref.get("pack_kind", ref.kind)):
			_add_missing(result, ref, root)
		elif _checks_image_content(ref) and not _checked_image(source, image_checks):
			var unreadable := ref.duplicate()
			unreadable.image_unreadable = true
			_add_missing(result, unreadable, root)
		elif ref.kind == "map":
			_collect_map_missing(result, ref, source, root, audio_checks, image_checks)
	return result


# 演出帯と戦略画面の画像は、存在するだけでなく描画できることを確かめる。
static func _checks_image_content(ref: Dictionary) -> bool:
	return ref.kind == "image" and (
		ref.has("track_path") or ref.route in ["repair_background", "repair_faction"])


static func _checked_image(path: String, readings: Dictionary[String, bool]) -> bool:
	var key := _asset_key(path)
	if not readings.has(key):
		readings[key] = _rig_image_readable(path)
	return readings[key]


# 修復用の一覧には参照先のコンテナを渡さない。
static func issues(data: Dictionary, root: String) -> Array[Dictionary]:
	return _issue_rows(missing_uses(data, root))


# 一覧用に、変更可能な辞書への参照を取り除く。
static func _issue_rows(result: Array[Dictionary]) -> Array[Dictionary]:
	for entry: Dictionary in result:
		entry.erase("owner")
		entry.erase("key")
	return result


static func _add_missing(out: Array[Dictionary], ref: Dictionary, root: String) -> void:
	var problem := ref.duplicate()
	problem.original_path = stored_path(ref.path, root)
	problem.message = "%s　%s" % [ref.label, problem.original_path]
	if ref.get("image_unreadable", false):
		problem.message = "%sを開けません。　%s" % [ref.label, problem.original_path]
	elif ref.has("audio_state"):
		problem.message = "%s　%s" % [ref.label, Timing.audio_problem_text(problem.original_path, ref.audio_state)]
	out.append(problem)


# 作品フォルダーからの相対パス（res://・user://・絶対パス・./assets/ ではないもの）。
static func is_work_relative(path: String) -> bool:
	return not path.is_empty() and not path.is_absolute_path() and not path.begins_with("user://") \
		and not path.begins_with("./")


static func _source_path(ref: Dictionary) -> String:
	if ref.kind == "map" or ref.route == "repair_background":
		return Loader.battle_map_path(ref.path)
	if ref.route == "repair_rig" and not ref.has("node"):
		return ref.path
	return Rig.image_path(Canvas.SOURCE_BASE, ref.path)


static func _exists(path: String, kind: String) -> bool:
	if kind == "rig":
		return not _read_rig_revision(path).is_empty()
	if kind == "frame_png":
		return Cuts.FrameClip.readable_png(path)
	if kind == "gpu_font":
		return Cuts.Gpu.load_font(path) != null
	if kind == "dialogue_audio":
		return Canvas.probe_audio_length(path) >= 0.0
	if FileAccess.file_exists(path):
		return true
	if kind == "image":
		return ResourceLoader.exists(path, "Texture2D")
	if kind == "audio":
		return ResourceLoader.exists(path, "AudioStream")
	return false


# 部品の索引と照合値は、同じ一回の読込から求める。
static func _read_rig_revision(path: String) -> Dictionary:
	var raw := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if not raw.is_empty() and json.parse(raw) == OK and json.data is Dictionary and Rig.validate(json.data).is_empty():
		return {"data": json.data, "revision": raw.sha256_text()}
	return {}


# 動きの文書を使う箇所ごとに、そこで欠けている部品画像を示す。
static func _collect_rig_missing(out: Array[Dictionary], ref: Dictionary, source: String, root: String) -> void:
	var snapshot := _read_rig_revision(source)
	if snapshot.is_empty():
		_add_missing(out, ref, root)
		return
	var rig: Dictionary = snapshot.data
	var revision: String = snapshot.get("revision", "")
	for field: Dictionary in _rig_fields(rig):
		var path := Rig.image_path(source, field.path)
		if _rig_image_readable(path):
			continue
		var missing := ref.duplicate()
		missing.route = "repair_rig"
		missing.label = "%s／動きの部品画像「%s」" % [ref.label, field.label]
		missing.kind = "image"
		missing.path = path
		missing.rig_source = source
		missing.rig_slot = field.slot
		if not revision.is_empty():
			missing.rig_revision = revision
			if field.has("part_id"):
				missing.label += "［部品ID %s］" % field.part_id
		_add_missing(out, missing, root)


# 戦闘地図に埋め込まれた参照は、地図と使用箇所の案内だけを返す。
static func _collect_map_missing(out: Array[Dictionary], base_ref: Dictionary, path: String, root: String,
		audio_checks: Dictionary, image_checks: Dictionary[String, bool]) -> void:
	base_ref = base_ref.duplicate()
	base_ref.label = "%s［拠点ID %s］" % [base_ref.label, base_ref.id]
	var raw := FileAccess.get_file_as_string(path)
	var model: Variant = JSON.parse_string(raw)
	if model is Dictionary:
		var rows := _bundled_sheet_issues(model, path)
		if not model.has(Loader.TerrainAssets.FIELD) and model.get("format") == "vahren-map":
			var terrain := Loader.TerrainAssets.plan_map(model.duplicate(true), path)
			if not terrain.problem.is_empty():
				rows.append({"message": terrain.problem})
		for missing: Dictionary in rows:
			var issue := base_ref.duplicate()
			issue.route = "repair_embedded"
			issue.map_path = path
			issue.map_slot = base_ref.slot
			issue.slot = "%s/sheet/%s" % [base_ref.slot, JSON.stringify(missing.get("sheet_field", [missing.message]))]
			issue.kind = "image"
			issue.path = missing.get("path", path)
			issue.label = "%s／%s" % [base_ref.label, missing.message]
			if missing.has("sheet_field"):
				issue.path = BattleCutscene.adjacent_asset_path(path, missing.sheet_path, true)
				issue.merge({"map_revision": raw.sha256_text(), "map_owner": Composition.UseIdentity.new(base_ref.owner),
					"sheet_field": missing.sheet_field, "sheet_path": missing.sheet_path})
			_add_missing(out, issue, root)
		for issue: Dictionary in _embedded_particle_images(path, base_ref, model):
			if not issue.repairable:
				continue
			issue.erase("sprite")
			issue.map_revision = raw.sha256_text()
			issue.map_owner = Composition.UseIdentity.new(base_ref.owner)
			issue.original_path = stored_path(path, root)
			out.append(issue)
	for ref: Dictionary in _embedded_fields(path, base_ref, model):
		var source := _embedded_source(path, ref.path)
		var safe: bool = not ref.path.begins_with("./") or not BattleCutscene.adjacent_asset_path(path, ref.path, true).is_empty()
		var audio_state := _embedded_audio_state(ref, source, audio_checks) if safe else Timing.AUDIO_READABLE
		var unreadable_image := safe and _embedded_image_unreadable(ref, source, image_checks)
		if not safe or audio_state != Timing.AUDIO_READABLE or unreadable_image or not _exists(source, ref.kind):
			if safe:
				ref.map_revision = raw.sha256_text()
				ref.map_owner = Composition.UseIdentity.new(base_ref.owner)
			if audio_state != Timing.AUDIO_READABLE:
				ref.audio_state = audio_state
			if unreadable_image:
				ref.image_unreadable = true
			ref.path = source
			_add_missing(out, ref, root)
		elif ref.kind == "rig":
			ref.map_revision = raw.sha256_text()
			ref.map_owner = Composition.UseIdentity.new(base_ref.owner)
			var rows: Array[Dictionary] = []
			_collect_rig_missing(rows, ref, source, root)
			for row: Dictionary in rows:
				row.route = "repair_embedded"
				out.append(row)


# 同梱画像は各ローダーで再検査し、欠落した正確な欄を返す。
static func _bundled_sheet_issues(map: Dictionary, path: String) -> Array[Dictionary]:
	var rows := GimmickSprites.issues(map, path)
	rows.append_array(ObjectLoops.read_map(map, path).issues)
	rows.append_array(Loader.TerrainAssets.issues(map, path))
	return rows


static func _embedded_source(map: String, asset: String) -> String:
	return Rig.image_path(map, asset) if asset.begins_with("./") else Rig.image_path(Canvas.SOURCE_BASE, asset)


# 戦闘演出の音の帯も、作品の演出と同じ読み方で内容を確認する。
static func _embedded_audio_state(ref: Dictionary, source: String, audio_checks: Dictionary) -> String:
	if _checks_timeline_audio(ref):
		return Timing.audio_source_state(source, audio_checks)
	return Timing.AUDIO_READABLE


# 画像が存在しても、戦闘演出の通常の画像ローダーで開けるとは限らない。
static func _embedded_image_unreadable(ref: Dictionary, source: String, image_checks: Dictionary[String, bool]) -> bool:
	return ref.kind == "image" and _exists(source, ref.kind) and not _checked_image(source, image_checks)


# 配布や厳格な読込の前に、開けない画像・音源の使用箇所を示す。
func _check_battle_shot_assets(path: String, map: Dictionary, allow_missing := false) -> void:
	var audio_checks := {}
	var image_checks: Dictionary[String, bool] = {}
	var scope := {"id": "", "slot": "", "label": "戦闘"}
	for issue: Dictionary in _embedded_particle_images(path, scope, map):
		if not allow_missing or not issue.repairable:
			problem = issue.message
			return
		has_missing = true
	for ref: Dictionary in _embedded_fields(path, scope, map):
		if not _checks_timeline_audio(ref) and ref.kind != "image":
			continue
		var source := _embedded_source(path, ref.path)
		if ref.path.begins_with("./") and BattleCutscene.adjacent_asset_path(path, ref.path, true).is_empty():
			problem = "戦闘の演出素材の場所が正しくありません：" + String(ref.path)
			return
		var state := _embedded_audio_state(ref, source, audio_checks)
		var detail := ""
		if state != Timing.AUDIO_READABLE:
			detail = Timing.audio_problem_text(ref.path, state)
		elif _embedded_image_unreadable(ref, source, image_checks):
			detail = "画像を開けません：" + String(ref.path)
		if detail.is_empty():
			continue
		if not allow_missing:
			problem = "%s　%s" % [ref.label, detail]
			return
		has_missing = true


static func _embedded_fields(path: String, base_ref: Dictionary, map: Variant = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if map == null:
		map = JSON.parse_string(FileAccess.get_file_as_string(path))
	for entry: Dictionary in _embedded_cutscenes(path, base_ref, map):
		_shot_fields(out, entry.shot, entry.context)
	return out


# 画像本体は外部パスではなく、地図の版と帯までの経路で特定する。
static func _embedded_particle_images(path: String, base_ref: Dictionary, map: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _embedded_cutscenes(path, base_ref, map):
		for damage: Dictionary in BattleCutscene.particle_image_issues(entry.shot):
			var issue: Dictionary = entry.context.duplicate()
			issue.merge(damage)
			issue.slot = JSON.stringify([base_ref.slot, entry.program, entry.index, damage.track_path])
			issue.node = str(entry.program)
			issue.track = entry.index
			issue.kind = EMBEDDED_PARTICLE_PNG
			issue.field = "particle_image"
			issue.path = path
			issue.label = "%s／%s" % [issue.label, damage.message]
			issue.message = issue.label
			out.append(issue)
	return out


# 外部素材と埋め込み画像を調べるときに、同じ戦場演出の使用箇所を使う。
static func _embedded_cutscenes(path: String, base_ref: Dictionary, map: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not map is Dictionary or not map.get("gimmick_scripts", {}) is Dictionary:
		return out
	for program: Variant in map.get("gimmick_scripts", {}):
		var script: Variant = map.gimmick_scripts[program]
		if not script is Dictionary or not script.get("tracks", []) is Array:
			continue
		var tracks: Array = script.get("tracks", [])
		for index: int in tracks.size():
			var track: Variant = tracks[index]
			if not track is Dictionary or track.get("type") != "cutscene" or not track.get("shot") is Dictionary:
				continue
			var context := {"route": "repair_embedded", "id": base_ref.id, "slot": "%s/%s/%d" % [base_ref.slot, program, index],
				"map_slot": base_ref.slot, "map_path": path,
				"label": "%s／地図「%s」／ギミック「%s」の%d番目の演出" % [base_ref.label, path.get_file(), program, index + 1]}
			context.scene_name = String(track.get("shot_name", ""))
			out.append({"shot": track.shot, "context": context, "program": program, "index": index})
	return out


# 作品の assets 直下に読み替えた参照を、保存時の表記で表示する。
static func stored_path(path: String, root: String) -> String:
	var assets := root.path_join("assets") + "/"
	if not root.is_empty() and path.begins_with(assets) and path.trim_prefix(assets) == path.get_file():
		return PREFIX + path.get_file()
	return path


# 戦闘を起動する前に、ゲーム用地図として読める基本構造か調べる。
static func exported_battle_map_problem(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "戦場ファイルを読み取れません。" if FileAccess.file_exists(path) else "戦場ファイルが見つかりません。"
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return "JSONの構文に誤りがあります（%d行）。" % (json.get_error_line() + 1)
	var map: Variant = json.data
	if not map is Dictionary or map.get("format") != "vahren-map" or map.has("editor_layers"):
		return "マップエディターから書き出したゲーム用の地図を選んでください。"
	var version: Variant = map.get("version")
	if version != 1 and version != 2:
		return "地図の版が対応範囲外です（版1・2のみ）。"
	if not _valid_battle_map_header(map):
		return "地図の幅と高さが正しくありません。"
	var dimensions: Array = map["size"]
	var width := int(dimensions[0])
	var height := int(dimensions[1])
	if width < 1 or height < 1:
		return "地図の幅と高さが正しくありません。"
	var terrain: Variant = map.get("terrain")
	var levels: Variant = map.get("height")
	var palette: Variant = map.get("terrain_palette")
	if not terrain is Array or not levels is Array or not palette is Dictionary \
			or terrain.size() < height or levels.size() < height or not map.get("edge", []) is Array:
		return "地形と高さの行、または地形の記号表がありません。"
	var seen := {}
	for y in height:
		var row: Variant = terrain[y]
		if not row is String or row.length() < width or not levels[y] is String:
			return "地形と高さの行が正しくありません（地図の%d行目）。" % (y + 1)
		if seen.has(row):
			continue
		for symbol: String in row.left(width):
			if not palette.has(symbol):
				return "地形の記号「%s」が記号表にありません（地図の%d行目）。" % [symbol, y + 1]
		seen[row] = true
	return ""


# 修復に使う地図はゲーム用の書き出しに限り、埋め込み演出も検査する。
func replacement_map_problem(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "指定した戦場ファイルが見つかりません。"
	var map: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not map is Dictionary or map.get("format") != "vahren-map" or map.has("editor_layers"):
		return "マップエディターから書き出したゲーム用の地図を選んでください。"
	var version: Variant = map.get("version")
	if version != 1 and version != 2:
		return "マップエディターから書き出したゲーム用の地図を選んでください。"
	_check_battle_map(ProjectSettings.globalize_path(path).simplify_path())
	return problem


# 欠落一覧の選択を現在の参照に照合し、検査した素材だけを書き換える。
func replace_missing(data: Dictionary, root: String, issue: Dictionary, replacement: String,
		replace_all: bool, staged: Array[String]) -> bool:
	var uses := missing_uses(data, root)
	var selected: Dictionary = {}
	for ref: Dictionary in uses:
		if same_use(ref, issue):
			selected = ref
			break
	if selected.is_empty():
		problem = "欠落一覧を開き直し、修復する欄を選んでください。"
		return false
	if selected.route == "repair_embedded":
		problem = "この素材は戦闘地図に埋め込まれています。地図の使用箇所を確認して書き出し直してください。"
		return false
	var respect_lock: bool = issue.get("respect_track_lock", false)
	if respect_lock and selected.get("track_locked", false):
		problem = "帯に鍵がかかっています。鍵を外してから素材を選び直してください。"
		return false
	var stored := ProjectSettings.localize_path(ProjectSettings.globalize_path(replacement).simplify_path())
	problem = _replacement_use_problem(selected, stored)
	if not problem.is_empty():
		return false
	var matches: Array[Dictionary] = []
	for ref: Dictionary in uses:
		if same_use(ref, selected) or (replace_all and ref.route != "repair_embedded"
				and (not respect_lock or not ref.get("track_locked", false))
				and ref.kind == selected.kind and ref.has("rig_source") == selected.has("rig_source")
				and _asset_key(_source_path(ref)) == _asset_key(_source_path(selected))):
			matches.append(ref)
	if replace_all and supports_cutscene_images(selected) and stored.get_extension().to_lower() != "png":
		var original := _asset_key(_source_path(selected))
		for ref: Dictionary in uses:
			var png_only_use: bool = (ref.kind in ["image", "frame_png"]
				and ref.route != "repair_embedded" and not supports_cutscene_images(ref)
				and (not respect_lock or not ref.get("track_locked", false))
				and _asset_key(_source_path(ref)) == original)
			if png_only_use:
				problem = "同じ画像を使うPNG専用の欄があります。一括置換を外して選び直してください。"
				return false
	if selected.has("rig_source"):
		return _replace_rig_images(matches, stored, staged)
	for ref: Dictionary in matches:
		ref.owner[ref.key] = stored
	return true


# 素材を置き換えた地図を新しく作り、最後に選ばれた拠点の参照だけを更新する。
func replace_embedded_source(data: Dictionary, issue: Dictionary, replacement: String,
		replace_all: bool, staged: Array[String]) -> bool:
	var maps := _map_references(data)
	var selected: Dictionary = {}
	for ref: Dictionary in maps:
		if ref.id == issue.id and ref.slot == issue.map_slot and _source_path(ref) == issue.map_path \
				and issue.get("map_owner") is Composition.UseIdentity and issue.map_owner.matches(ref.owner):
			selected = ref
			break
	var path: String = issue.map_path
	var raw := FileAccess.get_file_as_string(path) if not selected.is_empty() else ""
	if raw.is_empty() or raw.sha256_text() != issue.map_revision:
		problem = "戦場が変わりました。作品の検査から選び直してください。"
		return false
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		problem = "戦場ファイルを読み直せませんでした。"
		return false
	problem = exported_battle_map_problem(path)
	if not problem.is_empty():
		return false
	var stored := ProjectSettings.localize_path(ProjectSettings.globalize_path(replacement).simplify_path())
	var sheet := {}
	if issue.has("sheet_field"):
		problem = replacement_problem(issue.kind, stored)
		if not problem.is_empty():
			return false
		sheet = _prepare_bundled_sheet(parsed, path, issue, stored)
		if sheet.is_empty():
			return false
	var found := not sheet.is_empty()
	if issue.kind == EMBEDDED_PARTICLE_PNG:
		if not _replace_embedded_particle(parsed, path, selected, issue, stored):
			return false
		found = true
	var staged_motion: Array[String] = []
	var audio_checks := {}
	var image_checks: Dictionary[String, bool] = {}
	for ref: Dictionary in _embedded_fields(path, selected, parsed):
		var relative: bool = ref.path.begins_with("./")
		var source := _embedded_source(path, ref.path)
		if relative:
			source = BattleCutscene.adjacent_asset_path(path, ref.path, true)
			if source.is_empty():
				problem = "戦闘の演出素材の場所が正しくありません：" + String(ref.path)
				for staged_path: String in staged_motion:
					DirAccess.remove_absolute(staged_path)
				return false
		if sheet.is_empty() and ref.slot == issue.slot and ref.kind == "rig" and issue.has("rig_slot") \
				and _asset_key(source) == _asset_key(issue.rig_source):
			problem = replacement_problem(issue.kind, stored)
			if not problem.is_empty():
				return false
			if not _repair_embedded_rig_part(ref, source, issue, stored, staged_motion):
				return false
			found = true
		elif sheet.is_empty() and ref.slot == issue.slot and ref.kind == issue.kind and _asset_key(source) == _asset_key(issue.path) \
				and (not _exists(source, ref.kind) or _embedded_audio_state(ref, source, audio_checks) != Timing.AUDIO_READABLE
					or _embedded_image_unreadable(ref, source, image_checks)):
			problem = _replacement_use_problem(ref, stored)
			if not problem.is_empty():
				return false
			ref.owner[ref.key] = stored
			found = true
		elif relative:
			ref.owner[ref.key] = source
	if not found:
		problem = "欠落状態が変わりました。作品の検査から選び直してください。"
		return false
	var destination := _stage_repaired_map(parsed, path, staged, sheet)
	if destination.is_empty():
		for staged_path: String in staged_motion:
			DirAccess.remove_absolute(staged_path)
		return false
	staged.append_array(staged_motion)
	for ref: Dictionary in maps:
		if is_same(ref, selected) or (replace_all and _asset_key(_source_path(ref)) == _asset_key(path)):
			ref.owner[ref.key] = destination
	return true


# 格子や支点を維持したまま、新しいPNGが元の設定で読める場合にだけ交換する。
func _replace_embedded_particle(map: Dictionary, source: String, base_ref: Dictionary,
		issue: Dictionary, replacement: String) -> bool:
	var rows := _embedded_particle_images(source, base_ref, map).filter(
		func(row: Dictionary) -> bool: return row.slot == issue.slot)
	if rows.size() != 1 or not rows[0].repairable:
		problem = "欠落状態が変わりました。作品の検査から選び直してください。"
		return false
	var row: Dictionary = rows[0]
	if row.track_locked:
		problem = "鍵がかかっている帯の画像は差し替えられません。"
		return false
	var loaded := Cuts.ParticleSprites.read_png_file(replacement)
	problem = loaded.problem
	if not problem.is_empty():
		return false
	var candidate: Dictionary = row.sprite.duplicate()
	candidate.png = Marshalls.raw_to_base64(loaded.bytes)
	problem = Cuts.ParticleSprites.validate(candidate)
	if not problem.is_empty():
		return false
	row.sprite.png = candidate.png
	return true


# 戦場から参照した動きも、文書の版と部品欄を照合してから複製を作る。
func _repair_embedded_rig_part(ref: Dictionary, source: String, issue: Dictionary,
		replacement: String, staged: Array[String]) -> bool:
	var rows: Array[Dictionary] = []
	_collect_rig_missing(rows, ref, source, "")
	for row: Dictionary in rows:
		if row.get("rig_slot") == issue.rig_slot and row.get("rig_revision") == issue.rig_revision \
				and _asset_key(row.path) == _asset_key(issue.path):
			return _replace_rig_images([row], replacement, staged)
	problem = "欠落状態が変わりました。作品の検査から選び直してください。"
	return false


# 壊れたPNGでも該当欄を再検査し、検証した画像のバイト列をそのまま書き出す。
func _prepare_bundled_sheet(map: Dictionary, source: String, issue: Dictionary, replacement: String) -> Dictionary:
	for row: Dictionary in _bundled_sheet_issues(map, source):
		if row.get("sheet_field") != issue.sheet_field or row.get("sheet_path") != issue.sheet_path:
			continue
		var bytes := FileAccess.get_file_as_bytes(replacement)
		var image := Image.new()
		if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK or image.is_empty():
			problem = "差し替えるPNG画像を読めません。"
			return {}
		if row.sheet_field[0] == Loader.TerrainAssets.FIELD and not Loader.TerrainAssets.tile_image_size_ok(image):
			problem = "地形タイルのPNGは、16区画を収めた画像を選んでください。"
			return {}
		if image.get_width() % int(row.sheet_frames) != 0:
			problem = "画像の横幅が、この欄のコマ数（%d）で割り切れません。" % row.sheet_frames
			return {}
		return {"field": row.sheet_field, "source": row.sheet_path, "bytes": bytes}
	problem = "欠落状態が変わりました。作品の検査から選び直してください。"
	return {}


# 複製した地図では既存の同梱処理が正常な画像を先に移す。欠落の残った一欄だけを交換する。
func _apply_bundled_sheet(map: Dictionary, sheet: Dictionary, images: Dictionary) -> bool:
	var field: Array = sheet.field
	var owner: Variant = map
	for i in field.size() - 1:
		var key: Variant = field[i]
		if owner is Dictionary:
			owner = owner.get(key)
		elif owner is Array and key is int and key >= 0 and key < owner.size():
			owner = owner[key]
		else:
			owner = null
			break
	var target: Variant = field.back()
	if not owner is Dictionary or owner.get(target) != sheet.source:
		problem = "コピーした戦場で画像の欄を確認できませんでした。"
		return false
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(sheet.bytes)
	var leaf := "repaired-sheet-" + hash.finish().hex_encode() + ".png"
	images[leaf] = sheet.bytes
	owner[target] = "./" + leaf
	return true


# コピー先に必要なコマ画像も用意し、元の地図・画像・台帳は変更しない。
func _stage_repaired_map(map: Dictionary, source: String, staged: Array[String], repair_sheet: Dictionary = {}) -> String:
	var sprites := GimmickSprites.plan_map(map, source, false, true)
	var loops := ObjectLoops.plan_map(map, source, {}, Library.ROOT, false, true)
	problem = sprites.problem if not sprites.problem.is_empty() else loops.problem
	if not problem.is_empty():
		return ""
	var terrain := Loader.TerrainAssets.plan_map(map, source, false, true)
	problem = terrain.problem
	if not problem.is_empty():
		return ""
	MapBackdrop.attach_origin(map, source)
	var sheets: Dictionary = sprites.sheets
	sheets.merge(loops.sheets)
	sheets.merge(terrain.sheets)
	sheets.merge(MapBackdrop.plan_map(map).sheets)
	if not repair_sheet.is_empty() and not _apply_bundled_sheet(map, repair_sheet, sheets):
		return ""
	var folder := ProjectSettings.globalize_path("user://scenario_asset_repairs").path_join(
		Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		problem = "修復した戦場の作業フォルダーを作れません。"
		return ""
	var destination := folder.path_join(source.get_file())
	problem = GimmickSprites.write_sheets(sheets, destination)
	if problem.is_empty():
		var file := FileAccess.open(destination, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(map, " ", false, true) + "\n")
			file.flush()
			var result := file.get_error()
			file.close()
			if result == OK:
				for leaf: String in sheets:
					staged.append(folder.path_join(leaf))
				staged.append_array([destination, folder])
				return destination
		problem = "修復した戦場のコピーを保存できません。"
	for leaf: String in sheets:
		DirAccess.remove_absolute(folder.path_join(leaf))
	DirAccess.remove_absolute(destination)
	DirAccess.remove_absolute(folder)
	return ""


# 帯の使用箇所は並べ替えで変わる欄番号を使わず、元の素材まで照合する。
static func same_use(a: Dictionary, b: Dictionary) -> bool:
	if a.get("asset_route", a.get("route")) != b.get("asset_route", b.get("route")):
		return false
	for key: String in ["id", "node", "kind", "path", "rig_source", "rig_slot", "rig_revision"]:
		if a.get(key) != b.get(key):
			return false
	if a.has("project_owner") or b.has("project_owner"):
		return a.get("slot") == b.get("slot") \
			and Composition.same_identity(a.get("project_owner"), b.get("project_owner"))
	if a.has("map_revision") or b.has("map_revision"):
		return a.get("map_revision") == b.get("map_revision") and a.get("map_path") == b.get("map_path") \
			and a.get("slot") == b.get("slot") and Composition.same_identity(a.get("map_owner"), b.get("map_owner"))
	if a.has("track_path") or b.has("track_path"):
		return a.get("track_path") == b.get("track_path") and a.get("field") == b.get("field") \
			and a.get("track_kind") == b.get("track_kind") and Composition.same_identity(a.get("track_identity"), b.get("track_identity"))
	if a.has("line_identity") or b.has("line_identity"):
		return Composition.same_identity(a.get("line_identity"), b.get("line_identity")) and a.get("field") == b.get("field")
	return a.get("slot") == b.get("slot")


# 台詞を並べ替えてからでも、現在の行を選んで編集欄を開く。
static func dialogue_line_index(node: Dictionary, issue: Dictionary) -> int:
	var identity := issue.get("line_identity") as Composition.UseIdentity
	if identity == null:
		return int(issue.get("dialogue_line", -1))
	var lines: Variant = node.get("lines")
	if lines is Array:
		for index: int in lines.size():
			if lines[index] is Dictionary and identity.matches(lines[index]):
				return index
	return -1


static func _asset_key(path: String) -> String:
	var absolute := ProjectSettings.globalize_path(path).simplify_path()
	return absolute.to_lower() if OS.get_name() == "Windows" else absolute


# 背景と立ち絵の画像本体に限って、演出の画像選択と同じ形式を使える。
static func supports_cutscene_images(ref: Dictionary) -> bool:
	var field: String = ref.get("field", "")
	return ref.get("kind") == "image" and not ref.has("rig_slot") \
		and (field == "source" and ref.get("track_kind") in ["background", "portrait"] or field == "cast")


# 現在の参照欄を確かめてから、その欄で使える画像として開く。
func _replacement_use_problem(ref: Dictionary, path: String) -> String:
	if supports_cutscene_images(ref):
		return Canvas.asset_problem("background", path)
	return replacement_problem(ref.kind, path)


# 実際の下見と同じデコーダーで、差し替え元を検査する。
func replacement_problem(kind: String, path: String) -> String:
	if not FileAccess.file_exists(path):
		return "指定した素材ファイルが見つかりません。"
	match kind:
		"map":
			return replacement_map_problem(path)
		"image", "frame_png":
			if not _png_signature(path) or Rig.read_image(path, path) == null:
				return "開けるPNG画像を選んでください。"
		"audio":
			if Canvas.missing_audio_decoder(path):
				return Canvas.ExternalAudio.MISSING_PROBLEM
			if Canvas.probe_audio_length(path) < 0.0:
				return AUDIO_REPLACEMENT_PROBLEM
		"video":
			var extension := path.get_extension().to_lower()
			if extension != "ogv" and (extension == "gif" or not Cuts.MediaImport.INPUT_FORMATS.has(extension)):
				return "動画ファイルを選んでください。"
		"gpu_font":
			if Cuts.Gpu.load_font(path) == null:
				return "開けるTTF・OTF・TTCの書体を選んでください。"
		"rig":
			if path.get_extension().to_lower() != "json":
				return "ボーン・動きから保存したJSONを選んでください。"
			var rig := Rig.load_file(path)
			if rig.is_empty():
				return "ボーン・動きから保存したJSONを選んでください。"
			for field: Dictionary in _rig_fields(rig):
				if not _rig_image_readable(Rig.image_path(path, field.path)):
					return "指定した動きの部品画像が開けません：" + String(field.path)
	return ""


# 拡張子だけがPNGの別形式を画像デコーダーに渡さない。
static func _png_signature(path: String) -> bool:
	if path.get_extension().to_lower() != "png":
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_buffer(8) == PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])


# 実際に描画できる画像を使う。PNGは拡張子だけを付けた別形式も拒む。
static func _rig_image_readable(path: String) -> bool:
	var present := FileAccess.file_exists(path)
	var image := Image.new()
	if present and path.get_extension().to_lower() == "png":
		return _png_signature(path) and image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK
	if ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") is Texture2D
	return present and image.load(path) == OK and not image.is_empty()


# 元の動きは変更せず、使用元ごとに直した画像を参照する複製を作る。
func _replace_rig_images(matches: Array[Dictionary], replacement: String, staged: Array[String]) -> bool:
	var by_source := {}
	for ref: Dictionary in matches:
		if not by_source.has(ref.rig_source):
			by_source[ref.rig_source] = {"slots": {}, "uses": []}
		by_source[ref.rig_source].slots[ref.rig_slot] = true
		by_source[ref.rig_source].uses.append(ref)
	var folder := ProjectSettings.globalize_path("user://scenario_asset_repairs")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		problem = "修復した動きの作業フォルダーを作れません。"
		return false
	var created: Array[String] = []
	for source: String in by_source:
		var instructions: Dictionary = by_source[source]
		var snapshot := _read_rig_revision(source)
		if snapshot.is_empty():
			problem = "選んだ動きの文書を開き直せません。"
			break
		var rig: Dictionary = snapshot.data
		var revision: String = snapshot.revision
		if instructions.uses.any(func(ref: Dictionary) -> bool: return ref.get("rig_revision", revision) != revision):
			problem = "動きの文書が変わりました。作品の検査から選び直してください。"
			break
		for field: Dictionary in _rig_fields(rig):
			field.owner[field.key] = replacement if instructions.slots.has(field.slot) else Rig.image_path(source, field.path)
		var destination := folder.path_join(Crypto.new().generate_random_bytes(16).hex_encode() + ".json")
		if Rig.save_file(destination, rig) != OK:
			problem = "修復した動きの複製を保存できません。"
			break
		instructions.destination = destination
		created.append(destination)
	if not problem.is_empty():
		for path: String in created:
			DirAccess.remove_absolute(path)
		return false
	for instructions: Dictionary in by_source.values():
		for ref: Dictionary in instructions.uses:
			ref.owner[ref.key] = instructions.destination
	staged.append_array(created)
	return true


static func valid_work_id(value: Variant) -> bool:
	return value is String and value.length() == 32 and value == value.to_lower() \
		and value.is_valid_hex_number() and value[0] not in ["+", "-"]


# 作品の同一性と版を区別し、両方とも同じ読み込みのバイト列から確認する。
static func portable_identity(path: String) -> Dictionary:
	if path.is_empty():
		return {}
	var absolute := ProjectSettings.globalize_path(path).simplify_path()
	var bytes := FileAccess.get_file_as_bytes(absolute)
	if bytes.is_empty():
		return {}
	var doc: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not doc is Dictionary or doc.get("format") != "vahren-strategy" or doc.get("portable_assets") != 1:
		return {}
	if doc.has(WORK_ID) and not valid_work_id(doc[WORK_ID]):
		return {}
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(bytes) != OK:
		return {}
	var identity := {"path": absolute, "sha256": hash.finish().hex_encode()}
	if doc.has(WORK_ID):
		identity.id = doc[WORK_ID]
	return identity


# 進行側は拠点・人材を独立して持つ。その参照も埋め込んだ作品と同じ場所から辿る。
static func with_relative_save_paths(saved: Dictionary) -> Dictionary:
	var copy := saved.duplicate(true)
	var root := String(copy.portable_work.path).get_base_dir()
	retain_relative_paths(copy.scenario, root)
	retain_relative_paths(copy, root)
	return copy


# use_current：同じ作品ID の新しい版が登録されていたら、その版の台本で続ける（#1130 作者の決定 12/11）。
# そのとき result.updated が true になる。合わなければ呼ぶ側が use_current=false で読み直す。
static func resolve_portable_save(saved: Dictionary, selected := "", use_current := false) -> Dictionary:
	var portable: Variant = saved.get("portable_work")
	var result := {"problem": "", "data": {}, "choose": false, "updated": false}
	if not portable is Dictionary or not portable.get("path") is String \
			or not portable.get("sha256") is String or portable.sha256.length() != 64 \
			or not portable.path.is_absolute_path() \
			or (portable.has("id") and not valid_work_id(portable.id)):
		result.problem = "セーブに記録された作品の情報を読み込めません。"
		return result
	result.choose = true
	var candidate: String = portable.path if selected.is_empty() else selected
	if not FileAccess.file_exists(candidate):
		result.problem = "元の作品が見つかりません。同じ作品のシナリオJSONを選んでください。"
		return result
	var actual := portable_identity(candidate)
	if portable.has("id"):
		if actual.get("id") != portable.id:
			result.problem = "セーブの作品と異なるシナリオです。セーブを作った作品のシナリオJSONを選んでください。"
			return result
	elif actual.get("sha256") != portable.sha256:
		result.problem = "セーブの作品と異なるシナリオです。このセーブは書き出したときと同じ版の作品を選んでください。"
		return result
	var copy := saved.duplicate(true)
	if use_current and portable.has("id") and actual.get("sha256") != portable.sha256:
		var current: Variant = JSON.parse_string(FileAccess.get_file_as_string(actual.path))
		if current is Dictionary:
			copy.scenario = current
			copy.portable_work.sha256 = actual.sha256
			result.updated = true
	var root := String(actual.path).get_base_dir()
	var assets = new()
	for scope: Dictionary in [copy.scenario, copy]:
		assets.resolve(scope, root, false, true)
		if not assets.problem.is_empty():
			result.problem = assets.problem
			return result
		var missing := issues(scope, root)
		if not missing.is_empty():
			result.problem = "作品に必要な素材が見つかりません。 " + String(missing[0].message)
			return result
	# 進行は初回の作品版から続ける（use_current で新しい版を選んだときを除く）。移設によって変えるのは素材を探す場所だけ。
	copy.portable_work.path = actual.path
	result.data = copy
	return result


# 持ち運び用フォルダーで保存し直すときも、同じ素材は相対参照で書く。
static func retain_relative_paths(data: Dictionary, root: String) -> void:
	_update_paths(data, func(path: String, _kind: String) -> String:
		return stored_path(path, root))


# ファイルを参照する欄だけを列挙する。技・イベントを結ぶIDは対象外。
static func _update_paths(data: Dictionary, convert: Callable) -> void:
	for ref: Dictionary in _references(data):
		ref.owner[ref.key] = convert.call(ref.path, ref.kind)


static func _references(data: Dictionary) -> Array[Dictionary]:
	var out := _project_references(data, true)
	out.append_array(_event_references(data))
	out.append_array(_ai_script_references(data))
	return out


# 戦闘の AI の Lua ファイル（勢力の ai_script・拠点の戦闘の ai_script_attack / ai_script_defend、#2438 段階2）。
# 作品の assets に一緒に書き出し、開くときに元の場所へ戻す。
static func _ai_script_references(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var factions: Variant = data.get("factions", [])
	if factions is Array:
		for faction: Variant in factions:
			if faction is Dictionary and faction.get("id") is String:
				_ref(out, faction, "ai_script", "ai_script", {"route": "repair_ai_script", "id": faction.id,
					"slot": "ai_script", "label": "勢力「%s」［ID %s］／戦闘の AI ファイル" % [faction.get("name", faction.id), faction.id]})
	var bases: Variant = data.get("bases", [])
	if bases is Array:
		for base: Variant in bases:
			if not base is Dictionary or not base.get("id") is String:
				continue
			for key: String in ["ai_script_attack", "ai_script_defend"]:
				_ref(out, base, key, "ai_script", {"route": "repair_ai_script", "id": base.id, "slot": key,
					"label": "拠点「%s」／戦闘の AI ファイル（%s）" % [base.get("name", base.id), "攻め手" if key.ends_with("attack") else "守り手"]})
	return out


# 壊れた入力の検査でも、辞書として読める既存の作品素材だけを列挙する。
static func _project_references(data: Dictionary, include_maps := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_ref(out, data, "map_image", "image", {"route": "repair_background", "id": "", "slot": "map_image",
		"label": "戦略地図／背景画像", "project_category": "地図"})
	var factions: Variant = data.get("factions", [])
	if factions is Array:
		for faction: Variant in factions:
			if not faction is Dictionary or not faction.get("id") is String:
				continue
			for key: String in ["flag", "crest"]:
				_ref(out, faction, key, "image", {"route": "repair_faction", "id": faction.id,
					"slot": key, "project_category": "勢力", "label": "勢力「%s」［ID %s］／%s" % [
						faction.get("name", faction.id), faction.id, "旗" if key == "flag" else "紋章"]})
	if include_maps:
		out.append_array(_map_references(data))
	var units: Variant = data.get("unit_defs", {})
	if units is Dictionary:
		for id: Variant in units:
			var unit: Variant = units[id]
			if not id is String or not unit is Dictionary:
				continue
			_ref(out, unit, "motion", "rig", {"route": "repair_rig", "id": id, "slot": "motion",
				"label": "兵種「%s」［ID %s］／動き" % [unit.get("name", id), id], "project_category": "兵種"})
			# 自分のチップ画像（#1761）。陣営ごとの %d の絵と本体の res:// の絵は、作品の素材として運ばない。
			var chip: Variant = unit.get("chip")
			if chip is Dictionary and chip.get("image") is String and not String(chip.image).begins_with("res://") \
					and not "%d" in String(chip.image):
				_ref(out, chip, "image", "image", {"route": "repair_unit_chip", "id": id, "slot": "chip",
					"label": "兵種「%s」［ID %s］／チップ" % [unit.get("name", id), id], "project_category": "兵種"})
	var people: Variant = data.get("persons", [])
	if people is Array:
		for person: Variant in people:
			if not person is Dictionary or not person.get("id", "") is String:
				continue
			var person_id: String = person.get("id", "")
			var caption := "人材「%s」［ID %s］" % [person.get("name", person_id), person_id]
			_ref(out, person, "leader_motion", "rig", {"route": "repair_rig", "id": person_id,
				"slot": "leader_motion", "label": caption + "／動き", "project_category": "人材"})
			var portraits: Variant = person.get("portraits")
			if portraits is Dictionary:
				for face: Variant in portraits:
					if not face is String:
						continue
					var label: String = "基本" if face == "default" else face
					_ref(out, portraits, face, "image", {"route": "repair_person_portrait", "id": person_id, "slot": face,
						"pack_kind": "frame_png", "label": "%s／顔の絵「%s」" % [caption, label], "project_category": "人材"})
	for ref: Dictionary in out:
		if ref.has("project_category"):
			ref.project_owner = Composition.UseIdentity.new(ref.owner)
	return out


# 拠点ごとの戦場の指定先を集める。
static func _map_references(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bases: Variant = data.get("bases", [])
	if not bases is Array:
		return out
	for base: Variant in bases:
		if not base is Dictionary or not base.get("id") is String or base.id.is_empty():
			continue
		var caption: Variant = base.get("name", base.id)
		var switch: Variant = base.get(BATTLE_SWITCH_SLOT)
		if switch is Dictionary:
			_ref(out, switch, "map", "map", {"route": "repair_battle_switch", "id": base.id,
				"slot": BATTLE_SWITCH_SLOT, "label": "拠点「%s」／戦闘中の切替先" % caption})
		var maps: Variant = base.get("maps")
		if not maps is Dictionary:
			continue
		for season: Variant in maps:
			var label := "標準" if season == "default" else str(season)
			_ref(out, maps, season, "map", {"route": "repair_map", "id": base.id, "slot": str(season),
				"label": "拠点「%s」／戦う地図（%s）" % [caption, label]})
	return out


# 参照先のシーンを再帰展開せず、作品に保存された場面から直接集める。
static func _event_references(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var events: Variant = data.get("events", [])
	if not events is Array:
		return out
	for event: Variant in events:
		if not event is Dictionary or not event.get("id") is String or not event.get("nodes") is Array:
			continue
		for node: Variant in event.nodes:
			if not node is Dictionary or not node.get("id") is String:
				continue
			var context := {"route": "repair_event", "id": event.id, "node": node.id,
				"slot": node.id, "label": "イベント「%s」／場面「%s」" % [event.get("name", event.id), node.get("title", node.id)]}
			if node.get("kind") == "shot" and node.get("shot") is Dictionary:
				var track_path: Array[String] = []
				context.track_path = track_path
				_shot_fields(out, node.shot, context)
			elif node.get("kind") == "dialogue" and node.get("lines") is Array:
				for index: int in node.lines.size():
					var row: Variant = node.lines[index]
					if row is Dictionary:
						var use := context.duplicate()
						use.dialogue_line = index
						use.line_identity = Composition.UseIdentity.new(row)
						use.pack_kind = "dialogue_audio"
						use.slot = "%s/lines/%d" % [node.id, index]
						use.label = "%s／台詞%d" % [context.label, index + 1]
						_ref(out, row, "voice", "audio", _with_field(use, "voice", "音声"))
	return out


# 参照帯は元の場面で数える。インラインの子帯だけはここで辿る。
static func _shot_fields(out: Array[Dictionary], shot: Dictionary, parent: Dictionary, depth := 0) -> void:
	if depth > Cuts.COMPOSITION_MAX_DEPTH:
		return
	var tracks: Variant = shot.get("tracks", [])
	if not tracks is Array:
		return
	for index: int in tracks.size():
		var track: Variant = tracks[index]
		if not track is Dictionary:
			continue
		var context := parent.duplicate()
		context.slot = "%s/%d/%s" % [parent.slot, index, track.get("id", "")]
		context.track = index if depth == 0 else parent.track
		context.track_kind = track.get("kind")
		if context.has("track_path"):
			if not track.get("id") is String or String(track.id).is_empty():
				continue
			context.track_path = parent.track_path.duplicate()
			context.track_path.append(track.id)
			context.track_identity = Composition.UseIdentity.new(track)
			context.track_locked = parent.get("track_locked", false) or track.get("locked", false) == true
		context.label = "%s／帯「%s」" % [parent.label, track.get("title", track.get("id", index + 1))]
		var kind: String = track.kind if track.get("kind") is String else ""
		# #1185：呼び出し側で差し替えた出演者の素材も、作品の素材に数える。
		var cast: Variant = track.get("cast")
		if kind == Cuts.COMPOSITION and cast is Dictionary and cast.get("source") is String:
			var rig_cast: bool = String(cast.source).get_extension().to_lower() == "json"
			_ref(out, cast, "source", "rig" if rig_cast else "image", _with_field(context, "cast", "差し替えの素材"))
		if kind == Cuts.COMPOSITION and track.get("shot") is Dictionary and not track.has("shot_ref"):
			_shot_fields(out, track.shot, context, depth + 1)
		var mask: Variant = track.get("mask")
		if mask is Dictionary and mask.get("source") is String and String(mask.source).get_extension().to_lower() == "png":
			_ref(out, mask, "source", "image", _with_field(context, "mask", "マスク画像"))
		match kind:
			"background":
				_ref(out, track, "source", "image", _with_field(context, "source", "背景画像"))
			"portrait":
				var source: Variant = track.get("source")
				var rig: bool = source is String and source.get_extension().to_lower() == "json"
				_ref(out, track, "source", "rig" if rig else "image", _with_field(context, "source", "立ち絵の動き" if rig else "立ち絵画像"))
			"audio":
				_ref(out, track, "source", "audio", _with_field(context, "source", "音声"))
			"text":
				_ref(out, track, "voice", "audio", _with_field(context, "voice", "台詞の声"))
				_ref(out, track, "font", "gpu_font", _with_field(context, "font", "文字の書体"))
			Cuts.Choice.KIND:
				for item: Dictionary in Cuts.Choice.image_items(track):
					var id := String(item.get("id", ""))
					var label := "選択項目「%s」（%s）の絵" % [item.get("label", ""), id]
					_ref(out, item, "image", "image", _with_field(context, "choice/%s/image" % id, label))
			"message_window":
				var settings: Variant = track.get("properties", {})
				if settings is Dictionary:
					_ref(out, settings, "image", "image", _with_field(context, "message/image", "メッセージ窓の画像"))
			Cuts.GPU_PARTICLE:
				for field: Dictionary in Cuts.Gpu.asset_fields(track):
					_ref(out, field.owner, field.key, field.get("kind", "image"), _with_field(context, field.slot, field.label))
			Cuts.FRAME_CLIP:
				# 動画ファイルの物は、取り込んだ .ogv と音声の WAV を作品へ運ぶ。
				var video: Variant = track.get("video")
				if video is Dictionary:
					_ref(out, video, "stream", "video", _with_field(context, "video/stream", "動画ファイル"))
					_ref(out, video, "sound", "audio", _with_field(context, "video/sound", "動画ファイルの音声"))
				var clip: Variant = track.get("frame_clip")
				if not clip is Dictionary or not clip.get("images") is Array:
					continue
				var scene_name := String(context.get("scene_name", ""))
				if not scene_name.is_empty():
					context.label = "場面「%s」／%s" % [scene_name, context.label]
				for order in clip.images.size():
					var image: Variant = clip.images[order]
					if image is Dictionary:
						var label := "コマ送り素材「%s」の画像%d" % [clip.get("name", clip.get("id", "")), order + 1]
						_ref(out, image, "source", "frame_png", _with_field(context, "frame/%d" % order, label))


static func _with_field(context: Dictionary, field: String, label: String) -> Dictionary:
	var result := context.duplicate()
	result.slot = "%s/%s" % [context.slot, field]
	result.label = "%s／%s" % [context.label, label]
	result.field = field
	return result


static func _ref(out: Array[Dictionary], owner: Dictionary, key: Variant, kind: String, context: Dictionary) -> void:
	var path: Variant = owner.get(key)
	if not path is String or path.is_empty():
		return
	var result := context.duplicate()
	result.owner = owner
	result.key = key
	result.path = path
	result.kind = kind
	out.append(result)


# ゲーム本体の相対参照と res:// は別環境にもある。外部ファイルだけをコピーする。
# 外部フォルダーにある参照だけを作品の assets に移す。
static func _is_external_asset(path: String) -> bool:
	return not path.begins_with("res://") and (path.is_absolute_path() or path.begins_with("user://"))


# ゲーム本体の動きは参照を保つが、作者側の素材検査には通す。
func _check_builtin_rig(path: String, allow_missing := false) -> void:
	if not problem.is_empty():
		return
	var rig: Dictionary = _read_rig_revision(path).get("data", {})
	if rig.is_empty():
		if allow_missing:
			has_missing = true
		else:
			problem = "動きのJSONを開けません：" + path
		return
	for field: Dictionary in _rig_fields(rig):
		if not _rig_image_readable(Rig.image_path(path, field.path)):
			if allow_missing:
				has_missing = true
			else:
				problem = "動きの部品画像を開けません：%s／%s" % [path, field.path]
			return


func _pack_external(path: String, kind: String) -> String:
	# 戦闘の AI ファイル：作品フォルダーからの相対パスは、作品フォルダーの中から探して一緒に運ぶ。
	if kind == "ai_script" and is_work_relative(path):
		if _source_root.is_empty():
			return path
		if path.contains("..") or path.contains("\\") or path.contains(":"):
			problem = "戦闘の AI ファイルの場所が正しくありません：" + path
			return path
		return _plan_copy(_source_root.path_join(path).simplify_path(), kind)
	# 台帳付きの素材は本体の res:// にあっても作品へ同梱する。
	if kind in ["frame_png", "gpu_font", "dialogue_audio"]:
		var source := ProjectSettings.globalize_path(Rig.image_path(Canvas.SOURCE_BASE, path)).simplify_path()
		var copy_kind: String = {"frame_png": "image", "dialogue_audio": "audio"}.get(kind, kind)
		return _plan_copy(source, copy_kind)
	if not _is_external_asset(path):
		# 本体にある地図は従来の参照を保つ。同梱画像のある自作地図だけ一緒に運ぶ。
		if kind == "map":
			var source := Loader.battle_map_path(path)
			var model: Variant = JSON.parse_string(FileAccess.get_file_as_string(source)) if FileAccess.file_exists(source) else null
			if model is Dictionary:
				var terrain := Loader.TerrainAssets.plan_map(model.duplicate(true), source)
				if not terrain.problem.is_empty():
					problem = terrain.problem
					return path
				if terrain.changed or terrain.sheets.size() > 0 or GimmickSprites.has_references(model) or ObjectLoops.has_references(model) \
						or MapBackdrop.has_reference(model):
					return _plan_copy(ProjectSettings.globalize_path(source).simplify_path(), kind)
				_check_battle_shot_assets(source, model)
				if not problem.is_empty():
					return path
				# 地図自体をコピーしない場合も、演出の動きは配布前に開く。
				for ref: Dictionary in _embedded_fields(source, {"id": "", "slot": "", "label": ""}, model):
					if ref.kind == "rig":
						var motion: String = ref.path
						var origin := BattleCutscene.adjacent_asset_path(source, motion, true) if motion.begins_with("./") \
							else _embedded_source(source, motion)
						if origin.is_empty():
							problem = "戦闘の演出の動きの場所が正しくありません：" + motion
							return path
						_check_builtin_rig(origin)
		return path
	return _plan_copy(ProjectSettings.globalize_path(path).simplify_path(), kind)


# 同じ素材の参照は一つにまとめ、異なるフォルダーにある同名の素材を区別する。
func _plan_copy(path: String, kind: String) -> String:
	if not problem.is_empty():
		return path
	var retained := "retained|" + path
	if _copies.has(retained):
		if kind == "map":
			_check_battle_map(path)
		elif kind == "rig":
			_check_rig_file(path, path, false)
		return _copies[retained].relative
	var key := kind + "|" + path
	if _copies.has(key):
		return _copies[key].relative
	if not FileAccess.file_exists(path):
		problem = "作品に必要な素材が見つかりません：" + path
		return path
	var extension := path.get_extension().to_lower()
	if extension.is_empty() or not extension.is_valid_filename():
		problem = "素材の拡張子を確認してください：" + path
		return path
	var index := _copies.size() + 1
	var relative := "%s%s%04d.%s" % [PREFIX, _new_asset_prefix, index, extension]
	while _reserved.has(relative):
		index += 1
		relative = "%s%s%04d.%s" % [PREFIX, _new_asset_prefix, index, extension]
	var entry := {"source": path, "relative": relative}
	_copies[key] = entry
	_reserved[relative] = entry
	if kind == "rig":
		var rig: Dictionary = _read_rig_revision(path).get("data", {})
		if rig.is_empty():
			problem = "動きのJSONを開けません：" + path
			return path
		_update_rig_images(rig, _pack_rig_image.bind(path))
		entry.rig = rig
	elif kind == "map":
		_pack_battle_map(path, entry)
	return relative


# 戦闘の台本の素材も、地図と同じ assets フォルダーで開けるようにする。
func _pack_battle_map(path: String, entry: Dictionary) -> void:
	var map: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not map is Dictionary:
		return
	_check_battle_shot_assets(path, map)
	if not problem.is_empty():
		return
	var shots := BattleCutscene.map_shots(map)
	var sprites := GimmickSprites.plan_map(map, path, true)
	if not sprites.problem.is_empty():
		problem = sprites.problem
		return
	var loops := ObjectLoops.plan_map(map, path)
	if not loops.problem.is_empty():
		problem = loops.problem
		return
	var terrain := Loader.TerrainAssets.plan_map(map, path)
	if not terrain.problem.is_empty():
		problem = terrain.problem
		return
	# 遠景（#1793）は地図の隣から読み、作品の assets へ同じ名前で並べる。欠けていても書き出しは止めない。
	MapBackdrop.attach_origin(map, path)
	var backdrop := MapBackdrop.plan_map(map)
	var sheets: Dictionary = sprites.sheets
	sheets.merge(loops.sheets)
	sheets.merge(terrain.sheets)
	sheets.merge(backdrop.sheets)
	for filename: String in sheets:
		var key := "map_sprite|" + filename
		var relative := PREFIX + filename
		if _copies.has(key):
			continue
		if _reserved.has(relative):
			if FileAccess.get_file_as_bytes(_reserved[relative].source) != sheets[filename]:
				problem = "既存の同梱素材と名前が重複しています：" + filename
				return
			continue
		var sprite := {"source": filename, "relative": relative, "sprite_bytes": sheets[filename]}
		_copies[key] = sprite
		_reserved[relative] = sprite
	if shots.is_empty():
		if sprites.changed or loops.changed or terrain.changed or backdrop.changed:
			entry.map = map
		return
	var resolved := BattleCutscene.resolve_map(map, path)
	if not resolved.problem.is_empty():
		problem = _describe_missing_frame(path, resolved.problem)
		return
	for shot: Dictionary in BattleCutscene.map_shots(map):
		BattleCutscene.change_sources(shot, func(source: String, asset_kind: String) -> String:
			if asset_kind == "rig" and not _is_external_asset(source):
				_check_builtin_rig(Rig.image_path(Canvas.SOURCE_BASE, source))
			var packed := _pack_external(source, asset_kind)
			return "./" + packed.get_file() if packed.begins_with(PREFIX) else packed)
	entry.map = map


# 動きのJSONから、手前・奥・表情・口で使う画像を集める。
static func _rig_fields(rig: Dictionary) -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	for index: int in rig.parts.size():
		var part: Dictionary = rig.parts[index]
		for key: String in ["image", "image_far"]:
			_ref(fields, part, key, "image", {"slot": JSON.stringify(["parts", index, key]), "part_id": part.get("id", index + 1),
				"label": "%s／%s" % [part.get("name", part.get("id", index+1)), "奥" if key == "image_far" else "手前"]})
	for section: String in ["expressions", "mouths"]:
		var caption := "表情" if section == "expressions" else "口の形"
		var choices: Dictionary = rig.get(section, {})
		for name: String in choices:
			var choice: Dictionary = choices[name]
			for id: String in choice:
				_ref(fields, choice, id, "image", {"slot": JSON.stringify([section, name, id]),
					"label": "%s「%s」／%s" % [caption, name, id]})
	return fields


static func _update_rig_images(rig: Dictionary, convert: Callable) -> void:
	for field: Dictionary in _rig_fields(rig):
		field.owner[field.key] = convert.call(field.path)


# 動きのファイルと画像は同じ assets の中に置く。
func _pack_rig_image(image: String, rig: String) -> String:
	var path := Rig.image_path(rig, image)
	if not _rig_image_readable(path):
		problem = "動きの部品画像を開けません：%s／%s" % [rig, image]
		return image
	if path.begins_with("res://"):
		return path
	var packed := _pack_external(path, "image")
	return packed.get_file() if packed.begins_with(PREFIX) else packed


# 別の場所を指す相対参照や不足した素材は、試遊前に見つける。
func _resolve_path(path: String, kind: String, root: String, allow_missing: bool, check_map_header: bool) -> String:
	if not path.begins_with("./"):
		return path
	var leaf := path.trim_prefix(PREFIX)
	if not path.begins_with(PREFIX) or leaf != path.get_file() or not leaf.is_valid_filename() or leaf in [".", ".."]:
		if problem.is_empty():
			problem = "持ち運び用の素材の場所が正しくありません：" + path
		return path
	var absolute := root.path_join("assets").path_join(leaf)
	if problem.is_empty():
		if not FileAccess.file_exists(absolute):
			if allow_missing:
				has_missing = true
			else:
				problem = "作品のフォルダーに素材が見つかりません：" + path
		elif kind == "rig":
			_check_rig_file(absolute, path, allow_missing)
		elif kind == "map":
			_check_battle_map(absolute, allow_missing, check_map_header)
	return absolute


# 戦闘の演出も、作品を開いた時点で必要な部品を確かめる。
func _check_battle_map(path: String, allow_missing := false, check_header := false) -> void:
	var map: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if check_header and not _valid_battle_map_header(map):
		problem = "作品の戦場を開けません。地図の形式が正しくありません：" + path.get_file()
		return
	if not map is Dictionary:
		return
	var issues := _bundled_sheet_issues(map, path)
	for issue: Dictionary in issues:
		if issue.unsafe or not allow_missing:
			problem = issue.message
			return
		has_missing = true
	# 既存の戦闘演出の読込は維持し、修復用だけ欠落と危険な場所を分ける。
	if allow_missing:
		var scope := {"id": "", "slot": "", "label": ""}
		for ref: Dictionary in _embedded_fields(path, scope):
			var asset: String = ref.path
			if not asset.begins_with("./"):
				continue
			if BattleCutscene.adjacent_asset_path(path, asset).is_empty():
				problem = "戦闘の演出素材の場所が正しくありません：" + asset
				return
	_check_battle_shot_assets(path, map, allow_missing)
	if not problem.is_empty():
		return
	var resolved := BattleCutscene.resolve_map(map, path, allow_missing)
	if not resolved.problem.is_empty():
		if not allow_missing or not String(resolved.problem).begins_with("戦闘の演出素材が見つかりません："):
			problem = _describe_missing_frame(path, resolved.problem)
			return
		has_missing = true
	for shot: Dictionary in BattleCutscene.map_shots(map):
		BattleCutscene.change_sources(shot, func(source: String, kind: String) -> String:
			if problem.is_empty() and kind == "rig":
				if _is_external_asset(source):
					_check_rig_file(source, source, allow_missing)
				else:
					_check_builtin_rig(Rig.image_path(Canvas.SOURCE_BASE, source), allow_missing)
			return source)


# 埋め込んだ演出のコマが欠けていたら、開けないパスを実際の使用箇所で案内する。
static func _describe_missing_frame(path: String, fallback: String) -> String:
	if not fallback.begins_with("戦闘の演出素材が見つかりません："):
		return fallback
	for ref: Dictionary in _embedded_fields(path, {"id":"", "slot":"", "label":"戦闘"}):
		if ref.kind == "frame_png":
			var absolute := _embedded_source(path, ref.path)
			if (fallback.ends_with(absolute) or fallback.ends_with(ref.path)) and not _exists(absolute, ref.kind):
				return "戦闘の演出素材が見つかりません。%s の画像を開けません：%s" % [ref.label, ref.path]
	return fallback


static func _valid_battle_map_header(map: Variant) -> bool:
	if not map is Dictionary or map.get("format") != "vahren-map":
		return false
	var size: Variant = map.get("size")
	return size is Array and size.size() == 2 and size.all(func(edge: Variant) -> bool:
		return (edge is float or edge is int) and is_finite(float(edge)) and float(edge) >= 1.0)


# 文書が壊れた場合も、制作画面では動き全体を選び直せる。
func _check_rig_file(source: String, shown_path: String, allow_missing: bool) -> void:
	var rig: Dictionary = _read_rig_revision(source).get("data", {})
	if not rig.is_empty():
		_update_rig_images(rig, _check_rig_image.bind(source, allow_missing))
	elif allow_missing:
		has_missing = true
	else:
		problem = "作品の動きのJSONを開けません：" + shown_path


# 動きのJSONだけが残った場合も、足りない部品を開く前に案内する。
func _check_rig_image(image: String, rig: String, allow_missing := false) -> String:
	if not problem.is_empty():
		return image
	if not image.begins_with("res://") and (image != image.get_file() or image in [".", ".."] or not image.is_valid_filename()):
		problem = "作品の動きの部品の場所が正しくありません：" + image
	else:
		var path := Rig.image_path(rig, image)
		if not _rig_image_readable(path):
			if allow_missing:
				has_missing = true
			elif FileAccess.file_exists(path):
				problem = "作品の動きの部品画像を開けません：" + image
			else:
				problem = "作品の動きの部品が見つかりません：" + image
	return image
