# 戦闘の演出トラックで参照する台本と素材を扱う。描画は戦略イベントと共通。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const STRATEGY_SOURCE := "res://data/strategy/scenario.json"
const MIN_LAYER_ORDER := -1000
const MAX_LAYER_ORDER := 1000


# 同じ立ち絵を使う帯をまとめて役者に差し替える。必要な動きが足りなければ既定の立ち絵を使う。
static func cast_shot(shot: Dictionary, slot: String, motion: Dictionary) -> Dictionary:
	if slot.is_empty() or motion.is_empty():
		return shot
	var source := ""
	for track: Variant in shot.get("tracks", []):
		if track is Dictionary and track.get("id") == slot and track.get("kind") == "portrait":
			source = String(track.get("source", ""))
			break
	if source.get_extension().to_lower() != "json" or source == motion.path:
		return shot
	var indices: Array[int] = []
	for i: int in shot.tracks.size():
		var track: Variant = shot.tracks[i]
		if not track is Dictionary or track.get("kind") != "portrait" or track.get("source") != source:
			continue
		if not _actor_has_values(track, "clip", motion.data.clips) \
				or not _actor_has_values(track, "expression", motion.data.get("expressions", {})):
			return shot
		indices.append(i)
	var cast := shot.duplicate(true)
	for i: int in indices:
		cast.tracks[i].source = motion.path
	return cast


# 帯の初期値と途中のキーのどちらでも、役者の素材にある名前を使う。
static func _actor_has_values(track: Dictionary, field: String, available: Dictionary) -> bool:
	var value := String(track.get("properties", {}).get(field, ""))
	if not value.is_empty() and not available.has(value):
		return false
	for key: Variant in track.get("keys", {}).get(field, []):
		if not key is Array or key.size() < 2:
			continue
		var name := String(key[1])
		if not name.is_empty() and not available.has(name):
			return false
	return true


# 会話の終了後に切り替える人材と形。未入力の草稿や停止なしの演出では何も変えない。
static func awakening(track: Dictionary) -> Dictionary:
	if track.get("type") != "cutscene" or track.get("pause_battle") != true:
		return {}
	var person: Variant = track.get("awakening_person")
	var unit: Variant = track.get("awakening_unit")
	var skill: Variant = track.get("awakening_skill", "")
	if not person is String or person.is_empty() or not unit is String or unit.is_empty() or not skill is String:
		return {}
	var form := {"person": person, "unit": unit, "skill": skill}
	if track.get("awakening_persistent") == true:
		form.persistent = true
	return form


static func start_tick(track: Dictionary, base: int, rate: int) -> int:
	return base + ceili(maxf(0.0, float(track.get("at", 0.0))) * rate - 0.000001)


# 順番を省いた演出は、重なっても従来どおり一件だけ表示する。
static func layer_order(track: Dictionary) -> Variant:
	var value: Variant = track.get("cutscene_order")
	if not (value is int or value is float):
		return null
	var number := float(value)
	if not is_finite(number) or number < MIN_LAYER_ORDER or number > MAX_LAYER_ORDER or number != floorf(number):
		return null
	return int(number)


# 古い台本と未知の指定は従来どおりHUDの上へ表示する。
static func placement(track: Dictionary) -> String:
	var mode: Variant = track.get("cutscene_placement")
	return mode if mode in ["under_hud", "world"] else "top"


# 戦場の演出はマスの中央を支点に置く。
static func world_cell(track: Dictionary, map) -> Variant:
	var cell: Variant = track.get("cutscene_world_cell", [floori(map.width * 0.5), floori(map.height * 0.5)])
	return particle_anchor_cell({"cell": cell}, map) if cell is Array else null


# 台本の縦横比を保ち、ズーム前の戦場上の幅を使う。
static func world_size(track: Dictionary) -> Vector2:
	var width: Variant = track.get("cutscene_world_width", 360)
	if not (width is float or width is int) or not is_finite(float(width)):
		width = 360
	return Cuts.STAGE_SIZE * (clampf(float(width), 32.0, 1920.0) / Cuts.STAGE_SIZE.x)


# 位置名は作品の素材パスでなく出撃中の地図に対して解決する。
static func particle_anchor_cell(anchor: Dictionary, map) -> Variant:
	if not Cuts.valid_particle_anchor(anchor):
		return null
	var position: Variant
	if anchor.has("point"):
		position = map.points.get(anchor.point)
	else:
		position = Vector2(float(anchor.cell[0]) + 0.5, float(anchor.cell[1]) + 0.5)
	if not position is Vector2:
		return null
	var cell := Vector2i(floori(position.x), floori(position.y))
	return position if map.in_bounds(cell) and not map.is_void(cell) else null


static func particle_anchors(shot: Dictionary, prefix := "", depth := 0) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if depth > Cuts.COMPOSITION_MAX_DEPTH:
		return found
	for track: Variant in shot.get("tracks", []):
		if not track is Dictionary:
			continue
		var path := prefix + String(track.get("id", ""))
		if track.get("kind") == Cuts.PARTICLE and track.get("space") == "battle":
			var anchor: Variant = track.get("anchor")
			found.append({"path": path, "anchor": anchor if anchor is Dictionary else {}})
		elif track.get("kind") == Cuts.COMPOSITION and track.get("shot") is Dictionary:
			found.append_array(particle_anchors(track.shot, path + " / ", depth + 1))
	return found


# 地図の作者が、欠けた地点とその帯をすぐに見つけられるようにする。
static func particle_anchor_issues(shot: Dictionary, map) -> Array[String]:
	var issues: Array[String] = []
	for usage: Dictionary in particle_anchors(shot):
		if particle_anchor_cell(usage.anchor, map) != null:
			continue
		var name := String(usage.anchor.get("point", str(usage.anchor.get("cell", []))))
		issues.append("粒子「%s」の戦場の地点「%s」がこの地図にありません。" % [usage.path, name])
	return issues


# 外部参照をたどらず、地図の台本自身に保存されたCPU粒子の絵だけを調べる。
static func particle_image_issues(shot: Dictionary) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	_collect_particle_image_issues(shot, [], false, issues)
	return issues


static func _collect_particle_image_issues(shot: Dictionary, prefix: Array, parent_locked: bool,
		issues: Array[Dictionary]) -> void:
	var tracks: Variant = shot.get("tracks", [])
	if prefix.size() > Cuts.COMPOSITION_MAX_DEPTH or not tracks is Array:
		return
	for track: Variant in tracks:
		if not track is Dictionary:
			continue
		var path := prefix.duplicate()
		path.append(String(track.id) if track.get("id") is String else "")
		var locked: bool = parent_locked or track.get("locked", false) == true
		if track.get("kind") == Cuts.COMPOSITION and not track.has("shot_ref") and track.get("shot") is Dictionary:
			_collect_particle_image_issues(track.shot, path, locked, issues)
		elif track.get("kind") == Cuts.PARTICLE and track.get("emitter") is Dictionary and track.emitter.has("sprite"):
			var sprite: Variant = track.emitter.sprite
			var problem := Cuts.ParticleSprites.validate(sprite)
			if not problem.is_empty():
				issues.append({"track_path": path, "track_locked": locked, "sprite": sprite,
					"repairable": not Cuts.ParticleSprites.repairable_image_problem(sprite).is_empty(),
					"message": "帯「%s」の粒の絵：%s" % ["／".join(path), problem]})


# 従来の演出を下に一件置き、指定のある演出を小さい順に重ねる。同値は台本の順。
static func active_layers(cues: Array[Dictionary], at: float) -> Array[Dictionary]:
	var legacy := {}
	var overlays: Array[Dictionary] = []
	for cue: Dictionary in cues:
		if not (at >= cue.start and at < cue.start + cue.length):
			continue
		if cue.order != null:
			overlays.append(cue)
		elif legacy.is_empty() or cue.start > legacy.start or (cue.start == legacy.start and cue.index > legacy.index):
			legacy = cue
	overlays.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order or (a.order == b.order and a.index < b.index))
	if not legacy.is_empty():
		overlays.push_front(legacy)
	return overlays


# 演出から、地図と一緒に運ぶ画像・音・動きの場所を取り出す。
static func change_sources(shot: Dictionary, change: Callable, depth := 0) -> void:
	if depth > Cuts.COMPOSITION_MAX_DEPTH:
		return
	for track: Variant in shot.get("tracks", []):
		if not track is Dictionary:
			continue
		if track.get("kind") == Cuts.COMPOSITION and track.get("shot") is Dictionary:
			change_sources(track.shot, change, depth + 1)
		if track.get("kind") == Cuts.GPU_PARTICLE:
			for field: Dictionary in Cuts.Gpu.asset_fields(track):
				var path: Variant = field.owner.get(field.key)
				if path is String and not path.is_empty():
					field.owner[field.key] = change.call(path, field.get("kind", "image"))
			continue
		var mask: Variant = track.get("mask")
		if mask is Dictionary:
			var image: Variant = mask.get("source")
			if image is String and image.get_extension().to_lower() == "png":
				mask.source = change.call(image, "image")
		var video: Variant = track.get("video")
		if track.get("kind") == Cuts.FRAME_CLIP and video is Dictionary:
			for pair: Array in [["stream", "video"], ["sound", "audio"]]:
				if video.get(pair[0]) is String and not String(video.get(pair[0])).is_empty():
					video[pair[0]] = change.call(video[pair[0]], pair[1])
		var clip: Variant = track.get("frame_clip")
		if track.get("kind") == Cuts.FRAME_CLIP and clip is Dictionary and clip.get("images") is Array:
			for image: Variant in clip.images:
				if image is Dictionary and image.get("source") is String:
					image.source = change.call(image.source, "frame_png")
		if track.get("kind") == "text":
			if track.get("voice") is String and not track.voice.is_empty():
				track.voice = change.call(track.voice, "audio")
			if track.get("font") is String and not track.font.is_empty():
				track.font = change.call(track.font, "gpu_font")
		if track.get("kind") == Cuts.Choice.KIND:
			for item: Dictionary in Cuts.Choice.image_items(track):
				item.image = change.call(item.image, "image")
		if track.get("kind") == "message_window":
			var properties: Variant = track.get("properties")
			if properties is Dictionary and properties.get("image") is String and not properties.image.is_empty():
				properties.image = change.call(properties.image, "image")
		var path: Variant = track.get("source")
		if not path is String or path.is_empty():
			continue
		match track.get("kind", ""):
			"background":
				track.source = change.call(path, "image")
			"portrait":
				track.source = change.call(path, "rig" if path.get_extension().to_lower() == "json" else "image")
			"audio":
				track.source = change.call(path, "audio")


# 戦略の場面を複製し、地図をどこに保存しても参照先が変わらない形にする。
static func copy_shot(shot: Dictionary, scenario_path: String) -> Dictionary:
	var copied := shot.duplicate(true)
	change_sources(copied, func(path: String, _kind: String) -> String:
		var source := Rig.image_path(scenario_path, path)
		return source if FileAccess.file_exists(source) else Rig.image_path(STRATEGY_SOURCE, path))
	return copied


static func map_shots(map: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var scripts: Variant = map.get("gimmick_scripts", {})
	if not scripts is Dictionary:
		return result
	for definition: Variant in scripts.values():
		if not definition is Dictionary or not definition.get("tracks", []) is Array:
			continue
		for track: Variant in definition.get("tracks", []):
			if track is Dictionary and track.get("type") == "cutscene" and track.get("shot") is Dictionary \
					and not track.shot.is_empty():
				result.append(track.shot)
	return result


# 地図の隣にある素材だけを、フォルダーを含まない ./名前 で開く。
static func adjacent_asset_path(document_path: String, path: String, reject_link := false) -> String:
	if document_path.is_empty() or not path.begins_with("./"):
		return ""
	var leaf := path.trim_prefix("./")
	if leaf != leaf.get_file() or leaf in [".", ".."] or not leaf.is_valid_filename():
		return ""
	var folder := document_path.get_base_dir()
	var dir := DirAccess.open(folder) if reject_link else null
	if dir != null and dir.is_link(leaf):
		return ""
	return folder.path_join(leaf)


# 作品内の地図は、同じフォルダーにある素材だけを ./名前 で指す。
# 絶対参照・ゲーム本体の参照は、通常の編集ファイルで従来どおり使う。
static func resolve_map(map: Dictionary, map_path: String, allow_damaged_particle_images := false) -> Dictionary:
	var result := {"relative": false, "problem": ""}
	var particle_problem := ""
	for shot: Dictionary in map_shots(map):
		var issues := particle_image_issues(shot)
		var unusable := false
		for issue: Dictionary in issues:
			if not allow_damaged_particle_images or not issue.repairable:
				if particle_problem.is_empty():
					particle_problem = "戦闘の粒子画像を開けません： " + issue.message
				unusable = true
				break
		# 壊れた演出は再生できないが、同じ地図の後続の演出素材は解決しておく。
		if unusable:
			continue
		var validation_shot := shot
		if not issues.is_empty():
			var problem := Cuts.validate(shot, true)
			if not problem.is_empty():
				result.problem = "戦闘の演出の参照を確認してください。 " + problem
				return result
			# 参照の検証に使う複製だけから画像を外し、修復する実データは保持する。
			validation_shot = shot.duplicate(true)
			for issue: Dictionary in issues:
				var track := Composition.track_at_path(validation_shot, issue.track_path)
				track.emitter.erase("sprite")
		var tracks: Variant = shot.get("tracks", [])
		if tracks is Array and tracks.any(func(track: Variant): return track is Dictionary and track.get("kind") == Cuts.COMPOSITION):
			var compiled := Composition.resolve(validation_shot, {})
			if not compiled.problem.is_empty():
				result.problem = "戦闘の演出の参照を確認してください。 " + compiled.problem
				return result
		change_sources(shot, func(path: String, kind: String) -> String:
			if not path.begins_with("./"):
				if not _typed_asset_readable(Rig.image_path(STRATEGY_SOURCE, path), kind):
					var label := "文字の書体 " if kind == "gpu_font" else "コマ送りの絵 "
					result.problem = "戦闘の演出素材が見つかりません：" + label + path
				return path
			result.relative = true
			var resolved := adjacent_asset_path(map_path, path)
			if resolved.is_empty():
				result.problem = "戦闘の演出素材の場所が正しくありません：" + path
				return ""
			if not FileAccess.file_exists(resolved) or not _typed_asset_readable(resolved, kind):
				result.problem = "戦闘の演出素材が見つかりません：" + resolved
			return resolved)
	if result.problem.is_empty():
		result.problem = particle_problem
	return result


# 専用の絵と書体は、名前が合うだけでなく実際に開けることを確かめる。
static func _typed_asset_readable(path: String, kind: String) -> bool:
	if kind == "frame_png":
		return Cuts.FrameClip.readable_png(path)
	if kind == "gpu_font":
		return Cuts.Gpu.load_font(path) != null
	return true


# トラックを表示する前に、共通の演出の形式を確かめる。
static func playable(shot: Variant) -> bool:
	return shot is Dictionary and not shot.is_empty() and Composition.resolve(shot, {}).problem.is_empty()
