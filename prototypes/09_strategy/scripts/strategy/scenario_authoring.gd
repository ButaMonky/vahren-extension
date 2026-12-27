# 戦略シナリオと同じ形式で、拠点・道・退却路を編集する。
extends RefCounted

const Flow := preload("scenario_event.gd")
const StrategyCore := preload("core.gd")
const Composition := preload("cutscene_composition.gd")
const Cuts := preload("cutscene_sample.gd")
const Equipment := preload("scenario_equipment.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")
const SkillCastLua := preload("res://scripts/skill_cast_lua.gd")
const TargetPickLua := preload("res://scripts/target_pick_lua.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const BattleTime := preload("res://scripts/battle_time.gd")
const MoveStyles := preload("res://scripts/move_styles.gd")
const BattleObjectives := preload("res://scripts/battle_objectives.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")
const UNIT_FIELDS := {
	"hp": [1.0, 9999.0], "atk": [0.0, 9999.0], "def": [0.0, 9999.0],
	"speed": [0.0, 20.0], "range": [0.0, 30.0], "cooldown": [0.05, 60.0], "radius": [0.05, 5.0]
}
const Assets := preload("scenario_assets.gd")
const BATTLE_SWITCH_MAX_SECONDS := 300.0
# #1207：検査で保存できない作業内容を残す、制作専用の下書き。通常の作品（vahren-strategy）とは別の形式名にし、
# 通常の読み込み・ゲーム登録・配布では受け付けない。制作の［開く…］だけが中身の data を取り出す。
const DRAFT_FORMAT := "vahren-strategy-draft"
const DRAFT_SUFFIX := ".下書き"
const DRAFT_REJECTED := "制作の下書きです（制作専用）。ゲーム登録・通常の読み込み・配布には使えません。制作の［開く…］で開いて直し、［名前を付けて保存…］で通常の作品として保存してください。"

var data := {}
var problem := ""
var _portable_root := ""
var repairing_assets := false
var _repair_source := ""
var _staged_rigs: Array[String] = []
# 修復用の下書きを開いている（または保存した）ときの情報。通常の作品なら空。
# path（下書きの絶対パス）・source（元の作品のファイル名）・source_sha256・name・work_id・saved_at・problem。
var draft := {}


# 新しい作品の下書きに、ほかの作品の拠点や人物を持ち込まない。
func begin_new() -> void:
	draft = {}
	repairing_assets = false
	_repair_source = ""
	_staged_rigs.clear()
	data = {"format": "vahren-strategy", "version": 1, "name": "新しい作品",
		"map_image": "strategy/world.png", "start": {"year": 1, "month": 5},
		"bases": [], "roads": [], "retreat_routes": [], "factions": [], "persons": [],
		"events": [], "intro_events": {}}
	problem = ""
	_portable_root = ""


# 試遊のタイトルから編集へ戻る場合も、元の同梱素材の場所を保つ。
func begin_trial_edit(initial: Dictionary, portable_work: Dictionary) -> void:
	data = initial.duplicate(true)
	draft = {}
	_portable_root = String(portable_work.get("path", "")).get_base_dir()


# ID は名前を変えても維持し、空いている番号を選ぶ。
func add_faction() -> int:
	var known := {}
	for faction: Dictionary in data.factions:
		known[faction.id] = true
	var index := 1
	while known.has("faction_%d" % index):
		index += 1
	var colors := ["#4877c9", "#bc6653", "#53956c", "#a97cb1"]
	data.factions.append({"id": "faction_%d" % index, "name": "新しい勢力 %d" % index,
		"color": colors[(index - 1) % colors.size()], "money": 500, "initiative": 50, "capital": ""})
	return data.factions.size() - 1


# 使われている勢力を外して、既存の参照を壊さない。
func remove_faction(id: String) -> bool:
	if data.get("intro_events", {}).has(id) or data.bases.any(func(base: Dictionary): return base.get("owner") == id) \
			or data.persons.any(func(person: Dictionary): return person.get("faction") == id):
		return false
	for faction: Dictionary in data.factions:
		if faction.id == id:
			data.factions.erase(faction)
			var relations: Array = data.get("faction_relations", [])
			for index in range(relations.size() - 1, -1, -1):
				if relations[index][0] == id or relations[index][1] == id:
					relations.remove_at(index)
			if relations.is_empty():
				data.erase("faction_relations")
			return true
	return false


# 拠点の持ち主を変更する。前の勢力の本拠地が外れたかを返す。
func set_base_owner(base: Dictionary, owner: String) -> bool:
	base.owner = owner
	var cleared := false
	for faction: Dictionary in data.factions:
		if faction.get("capital", "") == base.id and faction.id != owner:
			faction.capital = ""
			cleared = true
	return cleared


# allow_draft は制作の［開く…］だけが使う。下書きの外枠を確かめ、中の作品データを開く。
# 制作画面で開いた作品に限り、選択肢と結末の切れた行き先を編集できる。
func open_for_editing(path: String) -> Error:
	return open(path, true, true, true, true, true, true)


func open(path: String, allow_unresolved_refs := false, allow_missing_assets := false,
		allow_draft := false, allow_missing_choice_destinations := false, allow_damaged_particle_images := false,
		allow_missing_ending_chapters := false) -> Error:
	problem = ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var decoded := JSON.new()
	var result := decoded.parse(file.get_as_text())
	if result != OK:
		problem = "%d行目：%s" % [decoded.get_error_line(), decoded.get_error_message()]
		return result
	var content: Variant = decoded.data
	var draft_info := {}
	if allow_draft and content is Dictionary and content.get("format") == DRAFT_FORMAT:
		problem = draft_problem(content)
		if not problem.is_empty():
			return ERR_INVALID_DATA
		draft_info = _draft_summary(content, path)
		content = content.data
	problem = validate(content, allow_unresolved_refs, allow_missing_choice_destinations,
		allow_damaged_particle_images, allow_missing_ending_chapters)
	if not problem.is_empty():
		return ERR_INVALID_DATA
	var opened: Dictionary = content
	var home := ""
	var needs_repair := allow_damaged_particle_images and (not skill_particle_image_issues(opened).is_empty()
			or not event_particle_image_issues(opened).is_empty())
	if opened.get("portable_assets") == 1:
		home = ProjectSettings.globalize_path(path).get_base_dir().simplify_path()
		var assets := Assets.new()
		assets.resolve(opened, home, allow_missing_assets)
		if not assets.problem.is_empty():
			problem = assets.problem
			return ERR_INVALID_DATA
		needs_repair = needs_repair or assets.has_missing or (allow_missing_assets and not Assets.issues(opened, home).is_empty())
	data = opened
	draft = draft_info
	_portable_root = home
	repairing_assets = needs_repair
	_repair_source = _absolute_file(path) if needs_repair else ""
	_staged_rigs.clear()
	return OK


# 作業中の参照を読み直し、元の参照と使用箇所を現在の状態から示す。
func asset_issues() -> Array[Dictionary]:
	var issues := Assets.issues(data, _portable_root)
	issues.append_array(skill_particle_image_issues(data))
	issues.append_array(event_particle_image_issues(data))
	return issues


# 専用の修復一覧と通常の作品検査で同じ技・同じ粒子欄へ案内する。
static func skill_particle_image_issues(work: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var skills: Variant = work.get("battle_skills", {})
	if not skills is Dictionary:
		return result
	for id: Variant in skills:
		var skill: Variant = skills[id]
		if not id is String or not skill is Dictionary:
			continue
		for image: Dictionary in Skill.damaged_particle_images(skill):
			var message := "技「%s」［ID %s］／%s：%s" % [
				skill.get("name", id), id, image.caption, image.problem]
			result.append({"route": "skill_definition", "id": id, "node": "", "severity": "error",
				"slot": image.field + "/" + image.phase, "message": message})
	return result


# 通常の演出に保存した粒の絵を、修復一覧と作品検査で同じ帯に結び付ける。
static func event_particle_image_issues(work: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var events: Variant = work.get("events", [])
	if not events is Array:
		return result
	for event: Variant in events:
		if not event is Dictionary or not event.get("id") is String or not event.get("nodes") is Array:
			continue
		for node: Variant in event.nodes:
			if not node is Dictionary or node.get("kind") != "shot" or not node.get("id") is String \
					or not node.get("shot") is Dictionary:
				continue
			var label := "イベント「%s」［ID %s］／場面「%s」［ID %s］" % [
				event.get("name", event.id), event.id, node.get("title", node.id), node.id]
			var context := {"id": event.id, "node": node.id, "label": label, "locked": false}
			var path: Array[String] = []
			_collect_particle_image_issues(result, node.shot, context, path)
	return result


# 参照先はその場面で報告し、ここでは埋め込んだ子の帯だけをたどる。
static func _collect_particle_image_issues(result: Array[Dictionary], shot: Dictionary, context: Dictionary,
		prefix: Array[String]) -> void:
	var tracks: Variant = shot.get("tracks", [])
	if prefix.size() > Cuts.COMPOSITION_MAX_DEPTH or not tracks is Array:
		return
	for track: Variant in tracks:
		if not track is Dictionary or not track.get("id") is String or track.id.is_empty():
			continue
		var path := prefix.duplicate()
		path.append(track.id)
		var label := "%s／帯「%s」［ID %s］" % [context.label, track.get("title", track.id), track.id]
		var locked: bool = context.locked or track.get("locked", false) == true
		var kind: Variant = track.get("kind")
		if kind == Cuts.COMPOSITION and track.get("shot") is Dictionary and not track.has("shot_ref"):
			_collect_particle_image_issues(result, track.shot, {
				"id": context.id, "node": context.node, "label": label, "locked": locked}, path)
		elif kind == Cuts.PARTICLE and track.get("emitter") is Dictionary and track.emitter.has("sprite"):
			var sprite: Variant = track.emitter.sprite
			var problem := Cuts.ParticleSprites.repairable_image_problem(sprite)
			if not problem.is_empty():
				result.append({"route": "event_particle_image", "id": context.id, "node": context.node,
					"track_path": path, "track_identity": Composition.UseIdentity.new(track),
					"track_locked": locked, "field": "particle_image", "severity": "error",
					"sprite_key": Cuts.ParticleSprites.image_key(sprite),
					"message": "%s／粒の絵：%s" % [label, problem]})


# 修復用読込でも、画像を外した検査用の複製で技全体の規則を確認する。
static func _skills_without_damaged_particle_images(skills: Dictionary) -> Dictionary:
	var checked := skills.duplicate()
	for id: Variant in skills:
		var skill: Variant = skills[id]
		if not skill is Dictionary:
			continue
		var damaged := Skill.damaged_particle_images(skill)
		if damaged.is_empty():
			continue
		var copy: Dictionary = skill.duplicate(true)
		for image: Dictionary in damaged:
			copy[image.field][image.phase].emitter.erase("sprite")
		checked[id] = copy
	return checked


# 欠落を残した修復版の保存・書き出し・試遊を止める。
func validate_assets() -> String:
	if not repairing_assets:
		return ""
	var issues := asset_issues()
	if not issues.is_empty():
		return "欠落素材を修復してください。　" + String(issues[0].message)
	return ""


# 選んだ使用箇所の参照を、検査を通った素材へ置き換える。
func repair_asset(issue: Dictionary, replacement_path: String, replace_all := false) -> bool:
	var assets := Assets.new()
	var repaired := assets.replace_missing(data, _portable_root, issue, replacement_path, replace_all, _staged_rigs)
	problem = assets.problem
	return repaired


# 戦場内部の素材は元の地図を残し、修復版を作品から参照する。
func repair_embedded_map_asset(issue: Dictionary, replacement_path: String, replace_all := false) -> bool:
	var assets := Assets.new()
	var repaired := assets.replace_embedded_source(data, issue, replacement_path, replace_all, _staged_rigs)
	problem = assets.problem
	return repaired


# 修復を取り消した文書のためだけに作った素材と地図の複製を取り除く。
func discard_asset_repair() -> void:
	for path: String in _staged_rigs:
		DirAccess.remove_absolute(path)
	_staged_rigs.clear()


func save(path: String) -> Error:
	if is_draft_file(path):
		problem = "下書きのファイルには通常の作品を保存しません。元の作品の名前など、別のファイル名を選んでください。"
		return ERR_ALREADY_EXISTS
	if not _repair_source.is_empty() and _absolute_file(path) == _repair_source:
		problem = "元の作品を残すため、修復版は別のファイル名か作品フォルダーに保存してください。"
		return ERR_ALREADY_EXISTS
	problem = validate_assets()
	if problem.is_empty():
		problem = validate(data)
	if not problem.is_empty():
		return ERR_INVALID_DATA
	var destination := ProjectSettings.globalize_path(path)
	var payload := data
	var detached := false
	if not _portable_root.is_empty():
		payload = data.duplicate(true)
		if _absolute_file(destination.get_base_dir()) == _absolute_file(_portable_root):
			Assets.retain_relative_paths(payload, _portable_root)
		else:
			detached = true
			payload.erase("portable_assets")
			payload.erase(Assets.WORK_ID)
	var result := _write_document(destination, payload)
	if result == OK and detached:
		_portable_root = ""
		data.erase("portable_assets")
		data.erase(Assets.WORK_ID)
	if result == OK:
		draft = {}
	return result


# #1207：検査で通常保存できない作業内容を、制作専用の下書きとして別のファイルに書く。
# 下書きではない既存のファイル（正常な作品など）は上書きしない。編集中のデータは変えない。
func save_draft(path: String, source: String, source_sha256: String, reason: String) -> Error:
	problem = ""
	var destination := ProjectSettings.globalize_path(path).simplify_path()
	if FileAccess.file_exists(destination) and not is_draft_file(destination):
		problem = "「%s」は下書きではないため上書きしません。正常な作品を守るため、別の名前を選んでください。" % destination.get_file()
		return ERR_ALREADY_EXISTS
	if repairing_assets:
		problem = "欠落素材の修復中は下書きを作れません。修復を終えるか、修復を取り消してください。"
		return ERR_UNAVAILABLE
	# 制作の［開く…］で開き直せない内容は、下書きにしても直せないため書かない。
	problem = validate(data, true)
	if not problem.is_empty():
		problem = "下書きとしても開き直せない問題があるため保存できません。　" + problem
		return ERR_INVALID_DATA
	var payload := data.duplicate(true)
	if not _portable_root.is_empty():
		if _absolute_file(destination.get_base_dir()) == _absolute_file(_portable_root):
			Assets.retain_relative_paths(payload, _portable_root)
		else:
			payload.erase("portable_assets")
			payload.erase(Assets.WORK_ID)
	var envelope := {"format": DRAFT_FORMAT, "version": 1, "source": source, "source_sha256": source_sha256,
		"name": String(data.get("name", "")), "saved_at": Time.get_datetime_string_from_system(),
		"problem": reason, "data": payload}
	if data.get(Assets.WORK_ID) is String:
		envelope.work_id = data[Assets.WORK_ID]
	var result := _write_document(destination, envelope)
	if result == OK:
		draft = _draft_summary(envelope, destination)
	return result


# 下書きの外枠の形と版。中の作品データは validate で別に確かめる。
static func draft_problem(envelope: Variant) -> String:
	if not envelope is Dictionary or envelope.get("format") != DRAFT_FORMAT or envelope.get("version") != 1 \
			or not envelope.get("data") is Dictionary or not envelope.get("source", "") is String \
			or not envelope.get("source_sha256", "") is String or not envelope.get("name", "") is String \
			or not envelope.get("saved_at", "") is String or not envelope.get("problem", "") is String \
			or not envelope.get("work_id", "") is String:
		return "修復用の下書きの形式または版が違います。"
	return ""


static func _draft_summary(envelope: Dictionary, path: String) -> Dictionary:
	return {"path": ProjectSettings.globalize_path(path).simplify_path(),
		"source": String(envelope.get("source", "")), "source_sha256": String(envelope.get("source_sha256", "")),
		"name": String(envelope.get("name", "")), "work_id": String(envelope.get("work_id", "")),
		"saved_at": String(envelope.get("saved_at", "")), "problem": String(envelope.get("problem", ""))}


# ファイルの中身が下書きかを調べる。名前だけでは判断しない。
static func is_draft_file(path: String) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	var decoded := JSON.new()
	if decoded.parse(FileAccess.get_file_as_string(path)) != OK:
		return false
	return decoded.data is Dictionary and decoded.data.get("format") == DRAFT_FORMAT


# 正常版と同じフォルダーに置く下書きの名前（例：シナリオ.json → シナリオ.下書き.json）。
static func draft_path_for(source_path: String) -> String:
	var base := source_path.get_basename() if source_path.get_extension().to_lower() == "json" else source_path
	return base + DRAFT_SUFFIX + ".json"


# 元の作品を別表記の同じファイル名で上書きしないよう比較する。
static func _absolute_file(path: String) -> String:
	var absolute := ProjectSettings.globalize_path(path).simplify_path()
	return absolute.to_lower() if OS.get_name() == "Windows" else absolute


# 個別の保存とは別に、この作品が参照する外部の素材も書き出す。
func export_portable(folder: String) -> Error:
	problem = validate_assets()
	if problem.is_empty():
		problem = validate(data)
	if problem.is_empty():
		problem = validate_switch_maps()
	if not problem.is_empty():
		return ERR_INVALID_DATA
	var assets := Assets.new()
	var result := assets.export_folder(ProjectSettings.globalize_path(folder), data, _write_document, _portable_root)
	problem = assets.problem
	return result


# JSONの中身を先に一時ファイルに書き、すべて書けたときだけ差し替える。
static func _write_document(destination: String, payload: Dictionary) -> Error:
	var temp := "%s.%d.tmp" % [destination, Time.get_ticks_usec()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(payload, " ", false, true) + "\n")
	file.flush()
	var result := file.get_error()
	file.close()
	if result == OK:
		result = DirAccess.rename_absolute(temp, destination)
	if result != OK:
		DirAccess.remove_absolute(temp)
	return result


# 作品を開く段階では値の形を検査する。欠けた地図は制作画面で選び直せる。
static func battle_switch_problem(base: Dictionary, check_file := false) -> String:
	if not base.has(Assets.BATTLE_SWITCH_SLOT):
		return ""
	var config: Variant = base[Assets.BATTLE_SWITCH_SLOT]
	var label := "拠点「%s」の戦闘中の切替先" % base.get("name", base.get("id", ""))
	if not config is Dictionary:
		return label + "の設定が正しくありません。"
	var after: Variant = config.get("after_sec")
	if not (after is float or after is int) or not is_finite(float(after)) \
			or float(after) < 0.0 or float(after) > BATTLE_SWITCH_MAX_SECONDS:
		return label + "を選び、切替時刻を0〜300秒で指定してください。"
	var path: Variant = config.get("map")
	if not path is String or (check_file and path.strip_edges().is_empty()):
		return label + "の地図を指定してください。"
	if check_file:
		var reason := Assets.new().replacement_map_problem(DataLoader.battle_map_path(path))
		if not reason.is_empty():
			return label + "　" + reason
	return ""


func validate_switch_maps() -> String:
	for base: Dictionary in data.get("bases", []):
		var reason := battle_switch_problem(base, true)
		if not reason.is_empty():
			return reason
	return ""


static func validate(value: Variant, allow_unresolved_refs := false, allow_missing_choice_destinations := false,
		allow_damaged_particle_images := false, allow_missing_ending_chapters := false) -> String:
	if value is Dictionary and value.get("format") == DRAFT_FORMAT:
		return DRAFT_REJECTED
	if not value is Dictionary or value.get("format") != "vahren-strategy" or value.get("version") != 1:
		return "戦略シナリオの形式または版が違います。"
	if value.has(Assets.WORK_ID) and (value.get("portable_assets") != 1 or not Assets.valid_work_id(value[Assets.WORK_ID])):
		return "同梱作品の識別子が正しくありません。"
	for key in ["bases", "roads", "factions", "persons"]:
		if not value.get(key) is Array:
			return "%s の一覧がありません。" % key
	if not value.get("name") is String or not value.get("start") is Dictionary:
		return "シナリオ名または開始年月がありません。"
	if not StrategyCore.valid_sortie_limit(value.get("main_sortie_limit", 0)):
		return "出撃する本隊の部隊数上限は0〜%dの整数で指定してください。" % StrategyCore.SORTIE_LIMIT_MAX
	if not StrategyCore.valid_sortie_limit(value.get("reinforcement_origin_limit", 0)):
		return "援軍の派遣元1拠点あたりの部隊数上限は0〜%dの整数で指定してください。" % StrategyCore.SORTIE_LIMIT_MAX
	var bases := {}
	for base in value.bases:
		if not base is Dictionary or not base.get("id") is String or base.id.is_empty() or bases.has(base.id):
			return "拠点のIDが空か重複しています。"
		if not base.get("name") is String or not _coordinate(base.get("x")) or not _coordinate(base.get("y")):
			return "拠点「%s」の名前または座標を確認してください。" % base.id
		if base.has("hidden_until_revealed") and (not base.hidden_until_revealed is bool \
				or (base.hidden_until_revealed and base.get("kind") != "castle")):
			return "拠点「%s」の初期非公開は城にだけ指定できます。" % base.id
		var maps: Variant = base.get("maps", {})
		if maps is Dictionary:
			for slot: String in maps:
				if slot.begins_with("chapter:"):
					var path: Variant = maps[slot]
					if not slot.trim_prefix("chapter:").is_valid_identifier() or not path is String or path.strip_edges().is_empty():
						return "拠点「%s」の章用の戦場IDか地図を確認してください。" % base.id
		if not StrategyCore.valid_fortification_percent(base.get("fortification_percent", 100)):
			return "拠点「%s」の城壁・門の耐久割合を確認してください。" % base.id
		if not StrategyCore.valid_garrison_capacity(base.get("garrison_capacity", 0)):
			return "拠点「%s」の駐留上限を指定範囲内の整数で入力してください。" % base.id
		var switch_problem := battle_switch_problem(base)
		if not switch_problem.is_empty():
			return switch_problem
		if base.has(BattleTime.BASE_FIELD) and BattleTime.authored_seconds(base[BattleTime.BASE_FIELD]) == 0:
			return "拠点「%s」の戦闘の制限時間は1〜%d秒で指定してください。" % [base.id, BattleTime.MAX_AUTHORED_SECONDS]
		if base.has(BattleObjectives.BASE_FIELD) and not BattleObjectives.valid(base[BattleObjectives.BASE_FIELD]):
			return "拠点「%s」の戦闘の勝ち条件を確認してください（倒す・壊す・取る・占領する対象と、勝つ側が要ります。取る・占領は秒数も確かめてください）。" % base.id
		bases[base.id] = true
	for key in ["roads", "retreat_routes", "closed_roads"]:
		var links: Variant = value.get(key, [])
		if not links is Array:
			return "%s の一覧を確認してください。" % key
		var seen := {}
		for link in links:
			if not link is Array or link.size() != 2 or link[0] == link[1] or not bases.has(link[0]) or not bases.has(link[1]):
				return "道の両端には、異なる拠点を指定してください。"
			var arc := [link[0], link[1]]
			if key == "closed_roads" and arc not in value.roads and [arc[1], arc[0]] not in value.roads:
				return "すでに引いた道を開通待ちにしてください。"
			if key != "retreat_routes":
				arc.sort()
			if seen.has(arc):
				return "同じ道が二重に指定されています。"
			seen[arc] = true
	for faction in value.factions:
		if not faction is Dictionary or not _optional_base(faction, "capital", bases):
			return "勢力の本拠地が見つかりません。"
		var identity_problem := _faction_identity_problem(faction)
		if not identity_problem.is_empty():
			return identity_problem
		if not faction.get("dormant", false) is bool:
			return "勢力の休眠には true または false を指定してください。"
		if faction.get("dormant", false):
			if faction.get("neutral", false):
				return "休眠勢力「%s」を中立にはできません。" % faction.get("id", "")
			for base: Dictionary in value.bases:
				if base.get("owner", "") == faction.get("id"):
					return "休眠勢力「%s」は開始時に拠点「%s」を所有できません。" % [faction.id, base.id]
	var relation_problem := _initial_faction_relation_problem(value.get("faction_relations", []), value.factions)
	if not relation_problem.is_empty():
		return relation_problem
	if value.has("list_rules"):
		var list_rules_problem := StrategyCore.list_rules_problem(value.list_rules)
		if not list_rules_problem.is_empty():
			return list_rules_problem
	var skills: Variant = value.get("battle_skills", {})
	if not skills is Dictionary:
		return "戦闘の技の一覧が正しくありません。"
	if allow_damaged_particle_images:
		skills = _skills_without_damaged_particle_images(skills)
	var unit_defs: Dictionary = DataLoader.load_json("res://data/units.json")
	var custom: Variant = value.get("unit_defs", {})
	if not custom is Dictionary:
		return "この作品の兵種一覧が正しくありません。"
	var unit_problem := _validate_unit_defs(custom, unit_defs, UnitStats.vt_combat(value))
	if not unit_problem.is_empty():
		return unit_problem
	unit_defs.merge(custom)
	var effect_problem := EffectData.private_effect_problem(value.get("effect_defs", {}), DataLoader.effects_for({}))
	if not effect_problem.is_empty():
		return effect_problem
	var effects := DataLoader.effects_for(value)
	var equipment: Variant = value.get("equipment_defs", {})
	if not equipment is Dictionary:
		return "この作品の装備一覧が正しくありません。"
	for id: Variant in equipment:
		var problem := Equipment.definition_problem(str(id), equipment[id])
		if not id is String or not problem.is_empty():
			return problem if not problem.is_empty() else "装備のIDは文字で指定してください。"
	var lua_runners := {}
	for id in skills:
		if not id is String or id.is_empty() or not skills[id] is Dictionary:
			return "戦闘の技「%s」の定義を確認してください。" % str(id)
		var skill: Dictionary = skills[id]
		var effect: Variant = skill.get("on_hit_effect", "")
		if effect is String and not effect.is_empty() and not Skill.ON_HIT_EFFECTS.has(effect) and float(effects.get(effect, {}).get("duration_sec", 0.0)) <= 0.0:
			return "戦闘の技「%s」で使う効果「%s」の定義と続く秒を確認してください。" % [id, effect]
		var followup_problem := Skill.impact_followup_problem(skill, skills, effects)
		if not followup_problem.is_empty():
			return "戦闘の技「%s」　%s" % [id, followup_problem]
		if Skill.Classic.is_classic(skill):
			# 原作式の技（#1492）：形の問題をそのまま伝え、部品の参照はほかの技も見て確かめる。
			var classic_problem := Skill.Classic.shape_problem(skill)
			if classic_problem.is_empty():
				classic_problem = Skill.Classic.reference_problem(skill, skills)
			if classic_problem.is_empty() and not Skill.valid(skill, effects):
				classic_problem = "今使える欄は %s です（ほかの欄は後の段階で使えるようになります）。" % ", ".join(Skill.CLASSIC_KEYS)
			if not classic_problem.is_empty():
				return "原作式の技「%s」　%s" % [id, classic_problem]
		if not Skill.Classic.is_classic(skill):
			var vt_problem := _vt_skill_problem(skill)
			if not vt_problem.is_empty():
				return "戦闘の技「%s」　%s" % [id, vt_problem]
		if not Skill.valid(skill, effects):
			return "戦闘の技「%s」の名前・射程・発動条件を確認してください。" % id
		var lua_problem := _skill_lua_problem(skill, lua_runners)
		if not lua_problem.is_empty():
			return "戦闘の技「%s」の%s" % [skill.get("name", id), lua_problem]
		# 人材を呼ぶ技（BATTLE-SUMMON-SKILLS §2）は unit を持たず、名指しの人材が作品にいるかを見る（#1770）。
		var called_persons := Skill.summon_person_ids(skill)
		if skill.kind == "summon_wave" and not called_persons.is_empty():
			var known: Array = value.persons.map(func(person: Variant) -> Variant:
				return person.get("id") if person is Dictionary else null)
			for person_id: Variant in called_persons:
				if not person_id in known:
					return "召喚の技「%s」で選んだ人材「%s」が見つかりません。" % [skill.name, person_id]
		elif skill.kind == "summon_wave" and not Skill.summon_unit_exists(skill.get("unit"), unit_defs):
			return "召喚の技「%s」で選んだ兵種「%s」が見つかりません。" % [skill.name, skill.get("unit")]
	for person in value.persons:
		if not person is Dictionary or not _optional_base(person, "base", bases):
			return "人材の拠点が見つかりません。"
		if person.has("portraits"):
			var portraits: Variant = person.portraits
			if not portraits is Dictionary:
				return "人材「%s」の顔の絵を表情名ごとに指定してください。" % person.get("name", person.get("id", ""))
			for face: Variant in portraits:
				var picture: Variant = portraits[face]
				if not face is String or face.strip_edges().is_empty() or not picture is String \
						or picture.strip_edges().is_empty() or picture.get_extension().to_lower() != "png":
					return "人材「%s」の顔の絵には表情名とPNG画像を指定してください。" % person.get("name", person.get("id", ""))
		if not StrategyCore.valid_person_level(person.get("level", 1)):
			return "人材「%s」の初期レベルを正の整数にしてください。" % person.get("name", person.get("id", ""))
		var bonus_error := Equipment.bonuses_problem(person.get("battle_bonuses", {}))
		if not bonus_error.is_empty():
			return "人材「%s」：%s" % [person.get("name", person.get("id", "")), bonus_error]
		# 兵1人ずつのレベル（troop_ranks）。長さの違いは読むときにそろえるので誤りにしない。
		var troop_def: Variant = unit_defs.get(person.get("troop", ""), {}) if person.get("troop", "") is String else {}
		var ranks_error := Growth.ranks_problem(person.get("troop_ranks"),
			Growth.level_cap(troop_def if troop_def is Dictionary else {}, Growth.rules_with(value.get("growth", {}), Growth.default_rules())))
		if not ranks_error.is_empty():
			return "人材「%s」：%s" % [person.get("name", person.get("id", "")), ranks_error]
		for field: String in StrategyCore.PERSON_ECONOMY_LABELS:
			if not StrategyCore.valid_person_money(person.get(field, 0)):
				return "人材「%s」の初期%sは0〜10億の整数にしてください。" % [
					person.get("name", person.get("id", "")), StrategyCore.PERSON_ECONOMY_LABELS[field]]
		for field: String in ["leader", "troop"]:
			if person.has(field) and (not person[field] is String or not unit_defs.has(person[field])):
				var role := "隊長" if field == "leader" else "配下"
				return "人材「%s」の%sに指定した兵種「%s」が見つかりません。" % [
					person.get("name", person.get("id", "")), role, str(person[field])]
		if person.has("battle_skill") and (not person.battle_skill is String or not skills.has(person.battle_skill)):
			return "人材「%s」の戦闘の技が見つかりません。" % person.get("name", person.get("id", ""))
		# 人材の常に効く技の一覧（BATTLE-SUMMON-SKILLS §5.3、段階 S6）。
		if person.has("battle_passives"):
			var passive_problem := Skill.person_passives_problem(person.battle_passives, skills)
			if not passive_problem.is_empty():
				return "人材「%s」の%s。" % [person.get("name", person.get("id", "")), passive_problem]
		# 人材のほかの攻撃の技（#1112）。
		if person.has("battle_extra_skills"):
			var extra_problem := Skill.person_extra_skills_problem(person.battle_extra_skills, skills, str(person.get("battle_skill", "")))
			if not extra_problem.is_empty():
				return "人材「%s」の%s。" % [person.get("name", person.get("id", "")), extra_problem]
		var gear_problem := Equipment.loadout_problem(person.get("equipment", {}), equipment)
		if not gear_problem.is_empty():
			return "人材「%s」の初期装備　%s" % [person.get("name", person.get("id", "")), gear_problem]
	if value.has("person_starts"):
		var starts: Variant = value.person_starts
		if not starts is Array:
			return "本人として開始できる人材は、人材IDの一覧で指定してください。"
		var candidates := person_start_problems(value)
		var seen := {}
		for id: Variant in starts:
			if not id is String or id.strip_edges().is_empty():
				return "本人として開始できる人材に空のIDや文字以外は指定できません。"
			if seen.has(id):
				return "開始人材「%s」が重複しています。" % id
			var problem: String = candidates.get(id, "人材が見つかりません。")
			if not problem.is_empty():
				return "開始人材「%s」：%s" % [id, problem]
			seen[id] = true
	return _validate_events(value, bases, allow_unresolved_refs, allow_missing_choice_destinations,
		allow_missing_ending_chapters, allow_damaged_particle_images)


# 作品の検査と設定画面で、同じ配置・所属を使って開始できる人材を選ぶ。
static func person_start_problems(scenario: Dictionary) -> Dictionary:
	var sites := {}
	for base: Dictionary in scenario.bases:
		sites[base.get("id")] = base
	var groups := {}
	var commanders := {}
	for faction: Dictionary in scenario.factions:
		groups[faction.get("id")] = faction
		if faction.has("leader_person"):
			commanders[faction.leader_person] = true
	var problems := {}
	for person: Dictionary in scenario.persons:
		var id: Variant = person.get("id")
		if not id is String or id.strip_edges().is_empty():
			continue
		var base: Dictionary = sites.get(person.get("base"), {})
		var group: Variant = person.get("faction")
		var faction: Dictionary = groups.get(group, {})
		var reason := ""
		if problems.has(id):
			reason = "同じIDの人材が複数います。"
		elif base.is_empty() or not StrategyCore._base_is_visible(base):
			reason = "開始時に公開されている拠点に配置してください。"
		elif commanders.has(id):
			reason = "勢力の指揮役は勢力から開始します。"
		elif not group is String or (group != "" and (faction.is_empty() or faction.get("neutral", false) or faction.get("dormant", false))):
			reason = "在野か、活動中の中立でない勢力の家臣を選んでください。"
		elif group != "" and base.get("owner") != group:
			reason = "家臣を所属勢力の拠点に配置してください。"
		problems[id] = reason
	return problems


# 勢力選択に出す絵と説明は、古い作品では省略できる。
# 新方式の戦闘の欄（#1581、BATTLE-VT-COMBAT.md §3〜§5）。書いていなければ確かめない。
# 技の Lua を書き出しの前に組み立てて確かめる（#1468 の残り）。誤りは「欄の名前　誤りの文」、無ければ空。
#   命中時・印・戻る直前・合図の Lua は命中時の係、発動条件は発動条件の係、「Luaで選ぶ」は選ぶ係で組み立てる。
#   runners は係を技の間で使い回す入れ物（Lua を起動できない環境では何もしない）。
static func _skill_lua_problem(skill: Dictionary, runners: Dictionary) -> String:
	if not ClassDB.class_exists("LuaAPI"):
		return ""
	var hit_bodies: Array = []
	for pair: Array in [["on_hit_lua", "命中時のLua"], ["timer_lua", "印のLua"], ["rewind_lua", "戻る直前のLua"]]:
		var body: Variant = skill.get(pair[0], "")
		if body is String and not body.is_empty():
			hit_bodies.append([body, pair[1]])
	var hooks: Variant = skill.get("hooks", [])
	if hooks is Array:
		for row: Variant in hooks:
			var body: Variant = row.get("lua", "") if row is Dictionary else ""
			if body is String and not body.is_empty():
				var hook_name: Variant = row.get("name", "")
				hit_bodies.append([body, "合図のLua" if not hook_name is String or hook_name.is_empty() else "合図「%s」のLua" % hook_name])
	for entry: Array in hit_bodies:
		if not runners.has("hit"):
			runners["hit"] = SkillHitLua.new()
		var problem: String = runners.hit.compile("check", entry[0], entry[1])
		if not problem.is_empty():
			return "%s　%s" % [entry[1], problem]
	var cast: Variant = skill.get("cast_lua", "")
	if cast is String and not cast.is_empty():
		if not runners.has("cast"):
			runners["cast"] = SkillCastLua.new()
		var problem: String = runners.cast.compile("check", cast)
		if not problem.is_empty():
			return "発動条件のLua　%s" % problem
	var target: Variant = skill.get("target", {})
	var pick: Variant = target.get("pick_lua", "") if target is Dictionary else ""
	if pick is String and not pick.is_empty():
		if not runners.has("pick"):
			runners["pick"] = TargetPickLua.new()
		var problem: String = runners.pick.compile("check", pick)
		if not problem.is_empty():
			return "「Luaで選ぶ」のLua　%s" % problem
	return ""


static func _vt_skill_problem(skill: Dictionary) -> String:
	if skill.has("str") and UnitStats.parse_str(skill.str).is_empty():
		return "威力の元（str）の種類を確認してください（attack・magic・attack_magic・attack_dext・magic_dext・fixed のどれかと%）。"
	if skill.has("attr") and not skill.attr is String:
		return "属性（attr）は属性の名前で書いてください。"
	if skill.has("mp") and not ((skill.mp is int or skill.mp is float) and is_finite(float(skill.mp)) and float(skill.mp) >= -1.0):
		return "使う魔力（mp）は −1 以上の数にしてください。"
	if skill.has("add"):
		var names: Array = skill.add if skill.add is Array else [skill.add]
		for name: Variant in names:
			if not name is String or name.strip_edges().is_empty():
				return "掛ける状態（add）は状態の名前を並べてください。"
	if skill.has("add_per") and not ((skill.add_per is int or skill.add_per is float) and float(skill.add_per) >= 0.0 and float(skill.add_per) <= 100.0):
		return "状態の確率（add_per）は 0〜100 の数にしてください。"
	return ""


static func _faction_identity_problem(faction: Dictionary) -> String:
	var label: Variant = faction.get("name", faction.get("id", ""))
	for field: String in ["flag", "crest"]:
		var path: Variant = faction.get(field, "")
		if not path is String or (not path.is_empty() and path.get_extension().to_lower() != "png"):
			return "勢力「%s」の%sにはPNGを指定してください。" % [label, "旗" if field == "flag" else "紋章"]
	var description: Variant = faction.get("description", "")
	if not description is String or description.length() > 1000:
		return "勢力「%s」の説明は1,000文字以内の文章にしてください。" % label
	return ""


# 作品の開始時は勢力の組ごとに一件だけ設定できる。
static func _initial_faction_relation_problem(relations: Variant, factions: Array) -> String:
	var invalid := StrategyCore.faction_relation_problem(relations, factions)
	if not invalid.is_empty():
		return "初期の外交関係：%s" % invalid
	var seen := {}
	for row: Array in relations:
		var pair := [row[0], row[1]]
		pair.sort()
		if seen.has(pair):
			return "初期の外交関係「%s・%s」は一件だけ指定してください。" % [row[0], row[1]]
		seen[pair] = true
	return ""


# 兵種は元の戦闘定義を複製して作り、絵の差し替えはボーンの動きで指定する。
#   原作と同じ能力の名前（attack・defense・move・movetype）は、計算で使う名前にそろえてから範囲を確かめる。
#   新しい欄（mp・magic など）は残すだけで、ここではまだ確かめない（段階①）。
static func _validate_unit_defs(custom: Dictionary, stock: Dictionary, vt := false) -> String:
	if custom.is_empty():
		return ""
	var moves := EffectData.move_types(DataLoader.load_json("res://data/move_types.json"))
	var chips: Array = []
	for unit: Dictionary in stock.values():
		chips.append(unit.get("chip"))
	for id in custom:
		if not id is String or id.is_empty() or id != id.strip_edges() or stock.has(id):
			return "この作品の兵種ID「%s」が空か、本体の兵種と重複しています。" % str(id)
		var unit: Variant = UnitStats.unit_def(custom[id], vt) if custom[id] is Dictionary else custom[id]
		if not Skill.summon_unit_exists(id, custom):
			return "兵種「%s」の名前を確認してください。" % id
		if not (chips.has(unit.get("chip")) or own_chip_ok(unit.get("chip"))) or not moves.has(unit.get("move")) \
				or not unit.get("ranged") is bool:
			return "兵種「%s」のチップ、動き方、攻撃の種類を確認してください。" % id
		if not unit.get("motion", "") is String:
			return "兵種「%s」の動きのファイルを確認してください。" % id
		var style_problem := MoveStyles.unit_problem(id, unit)   # 動き方の型（#1813）
		if not style_problem.is_empty():
			return style_problem
		for field: String in UNIT_FIELDS:
			var bounds: Array = UNIT_FIELDS[field]
			var number: Variant = unit.get(field)
			if not _coordinate(number) or float(number) < bounds[0] or float(number) > bounds[1]:
				return "兵種「%s」の能力値「%s」を確認してください。" % [id, field]
	return ""


static func _validate_events(value: Dictionary, bases: Dictionary, allow_unresolved_refs: bool,
		allow_missing_choice_destinations: bool, allow_missing_ending_chapters: bool,
		allow_damaged_particle_images: bool) -> String:
	var events: Variant = value.get("events", [])
	var intro: Variant = value.get("intro_events", {})
	if not events is Array or not intro is Dictionary:
		return "イベント一覧と最初のイベントを確認してください。"
	var ids := {}
	for entry in events:
		if not entry is Dictionary or not entry.get("id") is String or entry.id.is_empty() or ids.has(entry.id):
			return "イベントのIDが空か重複しています。"
		var invalid := Flow.validate(entry, allow_missing_choice_destinations, allow_damaged_particle_images)
		if not invalid.is_empty():
			return "%s：%s" % [entry.get("name", entry.id), invalid]
		for node: Dictionary in entry.nodes:
			if node.kind == "battle" and not bases.has(node.base):
				return "イベント「%s」の戦闘の拠点が見つかりません。" % entry.id
		ids[entry.id] = true
	for entry: Dictionary in events:
		if not _optional_base(entry, "next_event", ids):
			return "結末の後に開くイベントが見つかりません。"
		for node: Dictionary in entry.nodes:
			if node.kind != "end":
				continue
			var next_chapter: String = node.get("next_event", "")
			if next_chapter == entry.id or (not _optional_base(node, "next_event", ids)
					and (not allow_missing_ending_chapters or next_chapter.strip_edges().is_empty())):
				return "イベント「%s」の結末「%s」の次の章を確認してください。" % [entry.id, node.id]
	for id: Variant in intro.values():
		if not ids.has(id):
			return "勢力ごとの最初のイベントが見つかりません。"
	var person_intro: Variant = value.get("person_intro_events", {})
	if not person_intro is Dictionary:
		return "人材ごとの開始時の章には人材IDとイベントIDを指定してください。"
	for person_id: Variant in person_intro:
		if not person_id is String or person_id not in value.get("person_starts", []):
			return "開始時の章を指定した人材「%s」を、本人として開始できる人材に登録してください。" % str(person_id)
		if not _optional_base(person_intro, person_id, ids):
			return "開始人材「%s」の開始時の章が見つかりません。" % person_id
	if not allow_unresolved_refs:
		var issues := Composition.issues(value)
		if not issues.is_empty():
			return "%s　%s" % [issues[0].label, issues[0].problem]
	return ""


# 作品の兵種の自分のチップ（#1761）：{"image": PNG のパス, "w", "h", "foot_x", "foot_y"}。
#   両方の陣営で同じ絵を使う（陣営は縁取りの色で見分ける）。陣営ごとの %d の絵と本体の res:// の絵は、本体の兵種の chip だけ。
const OWN_CHIP_SIZE_MAX := 256
static func own_chip_ok(chip: Variant) -> bool:
	if not chip is Dictionary or not chip.get("image") is String:
		return false
	var image: String = chip.image
	if image.is_empty() or image.begins_with("res://") or "%d" in image or image.get_extension().to_lower() != "png":
		return false
	for key: String in ["w", "h"]:
		if not _coordinate(chip.get(key)) or float(chip[key]) < 1.0 or float(chip[key]) > OWN_CHIP_SIZE_MAX:
			return false
	for key: String in ["foot_x", "foot_y"]:
		if not _coordinate(chip.get(key)) or float(chip[key]) < 0.0 or float(chip[key]) > OWN_CHIP_SIZE_MAX:
			return false
	return true


static func _coordinate(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _optional_base(entry: Dictionary, key: String, bases: Dictionary) -> bool:
	var id: Variant = entry.get(key, "")
	return id is String and (id.is_empty() or bases.has(id))


func get_base(id: String) -> Dictionary:
	for base: Dictionary in data.get("bases", []):
		if base.id == id:
			return base
	return {}


func add_base(label: String, pos: Vector2, kind: String, owner: String) -> String:
	if not data.has("bases") or label.strip_edges().is_empty() or not pos.is_finite():
		return ""
	var sequence := 1
	while not get_base("base_%d" % sequence).is_empty():
		sequence += 1
	var id := "base_%d" % sequence
	data.bases.append({"id": id, "name": label.strip_edges(), "x": pos.x, "y": pos.y,
		"kind": kind, "region": "center", "income": 0, "tags": [],
		"maps": {"default": "maps/st_field.json"}, "owner": owner})
	return id


func move_base(id: String, pos: Vector2) -> bool:
	var base := get_base(id)
	if base.is_empty() or not pos.is_finite() or Vector2(float(base.x), float(base.y)) == pos:
		return false
	base.x = pos.x
	base.y = pos.y
	return true


func remove_base(id: String) -> bool:
	var base := get_base(id)
	if base.is_empty() or data.bases.size() <= 1:
		return false
	for faction: Dictionary in data.factions:
		if faction.get("capital") == id:
			return false
	for person: Dictionary in data.persons:
		if person.get("base") == id:
			return false
	for event: Dictionary in data.get("events", []):
		for node: Dictionary in event.nodes:
			if node.kind == "battle" and node.base == id:
				return false
	data.bases.erase(base)
	for key in ["roads", "retreat_routes", "closed_roads"]:
		if data.has(key):
			data[key] = data[key].filter(func(link: Array) -> bool: return id not in link)
	return true


func set_road(first: String, second: String, enabled: bool) -> bool:
	if not _set_link("roads", first, second, enabled):
		return false
	if not enabled:
		_set_link("closed_roads", first, second, false)
	return true


# 開通待ちは、既に引いた双方向の道にだけ指定できる。
func set_road_closed(first: String, second: String, closed: bool) -> bool:
	var roads: Array = data.roads
	if [first, second] not in roads and [second, first] not in roads:
		return false
	return _set_link("closed_roads", first, second, closed)


func road_is_closed(first: String, second: String) -> bool:
	var closed: Array = data.get("closed_roads", [])
	return [first, second] in closed or [second, first] in closed


func set_retreat(origin: String, destination: String, enabled: bool) -> bool:
	return _set_link("retreat_routes", origin, destination, enabled)


func _set_link(key: String, first: String, second: String, enabled: bool) -> bool:
	if first == second or get_base(first).is_empty() or get_base(second).is_empty():
		return false
	var links: Array = data.get(key, [])
	var index := links.find([first, second])
	if index < 0 and key != "retreat_routes":
		index = links.find([second, first])
	if enabled == (index >= 0):
		return false
	if enabled:
		links.append([first, second])
	else:
		links.remove_at(index)
	data[key] = links
	return true
