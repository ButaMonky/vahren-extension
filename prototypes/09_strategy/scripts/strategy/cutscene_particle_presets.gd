# 粒子の見た目と発生器を、演出や特定のファイルに依存しない設定として扱う。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const DIRECTORY := "user://cutscene_particle_presets"
const FORMAT := "vahren-particle-preset"
const VERSION := 1
const LOOK := ["color", "size", "opacity"]
const PURPOSES := {"fire": "火・炎", "water": "水", "hit": "命中", "buff": "強化"}


# 元の粒子描画で再生できる独自の見本。どれも別画像を用意せず使える。
static func examples() -> Array[Dictionary]:
	return [
		_example("風に乗る火の粉", "fire", 2.4, {"color": "#ffd16b", "size": 26.0},
			{"rate": 34, "lifetime": 0.92, "spread": 58.0, "speed": 220.0, "gravity": -120.0,
				"wind_angle": 90.0, "wind_strength": 88.0, "drag": 0.7, "aspect": 0.55, "seed": 3381,
				"lifetime_curves": {"color": [[0.0, "#ffffffff"], [0.65, "#ff741dff"], [1.0, "#e92609ff"]],
					"opacity": [[0.0, 100.0], [0.56, 88.0, "out"], [1.0, 0.0]]}}),
		_example("弾ける水しぶき", "water", 1.7, {"color": "#80deffff", "size": 26.0},
			{"continuous": false, "bursts": [[0, 38], [7, 12]], "lifetime": 0.79,
				"spread": 112.0, "speed": 322.0, "gravity": 720.0, "aspect": 0.76, "seed": 5280,
				"lifetime_curves": {"size": [[0.0, 76.0], [0.18, 143.0], [1.0, 61.0]],
					"opacity": [[0.0, 100.0], [0.58, 89.0], [1.0, 0.0]]}}),
		_example("命中の閃光", "hit", 1.15, {"color": "#ffb95cff", "size": 30.0},
			{"continuous": false, "bursts": [[0, 29]], "lifetime": 0.48, "angle": 270.0,
				"spread": 180.0, "speed": 480.0, "gravity": 10.0, "drag": 1.35, "aspect": 0.58, "seed": 602,
				"lifetime_curves": {"size": [[0.0, 90.0, "out"], [0.24, 150.0, "in"], [0.68, 90.0, "out"], [1.0, 0.0]],
					"opacity": [[0.0, 100.0], [0.48, 100.0, "in"], [1.0, 0.0]]}}),
		_example("強化の光の輪", "buff", 2.8, {"color": "#d9adffff", "size": 33.0},
			{"rate": 32, "lifetime": 1.15, "spread": 33.0, "speed": 98.0, "gravity": -135.0, "seed": 9123,
				"emission": {"kind": "ellipse", "fill": false, "width": 234.0, "height": 130.0, "rotation": 0.0},
				"lifetime_curves": {"size": [[0.0, 45.0], [0.44, 100.0], [1.0, 24.0]],
					"color": [[0.0, "#ffffffff"], [1.0, "#f197ffff"]],
					"opacity": [[0.0, 40.0], [0.21, 100.0], [1.0, 0.0]]}}),
	]


# 用途の情報は一覧でだけ使い、既存の曲線や適用先の帯には追加しない。
static func _example(label: String, purpose: String, span: float, look: Dictionary, values: Dictionary) -> Dictionary:
	return {"format": FORMAT, "version": VERSION, "name": label, "purpose": purpose, "span": span,
		"emitter": Cuts.EMITTER_DEFAULT.merged(values, true), "properties": look, "keys": {}}


static func purpose_of(preset: Dictionary) -> String:
	var key: Variant = preset.get("purpose")
	return key if PURPOSES.has(key) else "other"


# 帯の時刻と位置を外し、見た目の曲線は帯の中の秒で保存する。
static func capture(name: String, track: Dictionary) -> Dictionary:
	if track.get("kind") != Cuts.PARTICLE:
		return {"preset": {}, "problem": "粒子の帯を選んでください。"}
	var preset := {"format": FORMAT, "version": VERSION, "name": name.strip_edges(),
		"span": maxf(float(track.get("key_duration", 0)), float(track.end) - Cuts.key_origin(track)),
		"emitter": track.emitter.duplicate(true),
		"properties": _look_fields(track.get("properties", {})),
		"keys": _look_fields(track.get("keys", {}))}
	return {"preset": preset, "problem": validate(preset)}


# 見た目の項目だけを抽出し、キーや補間の配列も別に持つ。
static func _look_fields(values: Dictionary) -> Dictionary:
	var result := {}
	for field: String in LOOK:
		if values.has(field):
			result[field] = values[field]
	return result.duplicate(true)


# 普段の演出を開く処理と同じ範囲で、発生器・衝突・曲線を検査する。
static func validate(preset: Variant) -> String:
	if not preset is Dictionary or preset.get("format") != FORMAT or preset.get("version") != VERSION:
		return "粒子プリセットの形式か版が違います。"
	var name: Variant = preset.get("name")
	if not name is String or name.strip_edges().is_empty() or name != name.strip_edges():
		return "プリセットの名前を指定してください。"
	var span: Variant = preset.get("span")
	if not (span is int or span is float) or not is_finite(float(span)) or span <= 0:
		return "プリセットの曲線の長さを確認してください。"
	for section: String in ["properties", "keys"]:
		var values: Variant = preset.get(section)
		if not values is Dictionary:
			return "プリセットの見た目や曲線を確認してください。"
		for field: Variant in values:
			if field not in LOOK:
				return "プリセットに帯の位置や時刻の設定は保存できません。"
	var sample := {"id": "preset", "kind": Cuts.PARTICLE, "start": 0.0, "end": span,
		"emitter": preset.get("emitter"), "properties": preset.properties, "keys": preset.keys}
	return Cuts.validate({"duration": span, "tracks": [sample]})


# 表示中の帯へ反映する候補を作る。失敗時は元のどの辞書も変更しない。
static func build_track(preset: Dictionary, track: Dictionary) -> Dictionary:
	var problem := validate(preset)
	if not problem.is_empty():
		return {"track": {}, "problem": problem}
	if track.get("kind") != Cuts.PARTICLE:
		return {"track": {}, "problem": "粒子の帯を選んでください。"}
	var next := track.duplicate(true)
	next.emitter = preset.emitter.duplicate(true)
	for section: String in ["properties", "keys"]:
		var values: Dictionary = next.get(section, {})
		for field: String in LOOK:
			values.erase(field)
		values.merge(preset[section].duplicate(true), true)
		if next.has(section) or not values.is_empty():
			next[section] = values
	problem = Cuts.validate({"duration": float(next.end), "tracks": [next]})
	if not problem.is_empty():
		return {"track": {}, "problem": "この帯に設定を適用できません。曲線の長さを確認してください。 " + problem}
	return {"track": next, "problem": ""}


# 単体で書き出したファイルも、保存先のライブラリと同じ検査を通す。
static func read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"preset": {}, "problem": "プリセットのファイルを開けません。"}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return {"preset": {}, "problem": "プリセットのJSONが壊れています。"}
	var problem := validate(json.data)
	return {"preset": json.data if problem.is_empty() else {}, "problem": problem}


# 名前で一件にそろえ、壊れたファイルがあっても他の設定を表示する。
static func library(directory := DIRECTORY) -> Dictionary:
	var entries: Array[Dictionary] = []
	var ignored := 0
	if not DirAccess.dir_exists_absolute(directory):
		return {"presets": entries, "ignored": ignored}
	var names := {}
	for file: String in DirAccess.get_files_at(directory):
		if not file.to_lower().ends_with(".json"):
			continue
		var result := read_file(directory.path_join(file))
		if not result.problem.is_empty():
			ignored += 1
			continue
		var preset: Dictionary = result.preset
		var key: String = preset.name.to_lower()
		if names.has(key):
			ignored += 1
			continue
		names[key] = true
		entries.append(preset)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name.nocasecmp_to(b.name) < 0)
	return {"presets": entries, "ignored": ignored}


# 名前の一部で絞り込み、登録順に頼らず結果を返す。
static func search(presets: Array, query: String) -> Array[Dictionary]:
	var needle := query.strip_edges().to_lower()
	var result: Array[Dictionary] = []
	for preset: Dictionary in presets:
		if needle.is_empty() or preset.name.to_lower().contains(needle):
			result.append(preset)
	return result


# ファイル名は安全な文字にそろえ、同じ表示名の設定を上書きしない。
static func save_new(directory: String, preset: Dictionary) -> String:
	var problem := validate(preset)
	if not problem.is_empty():
		return problem
	if not DirAccess.dir_exists_absolute(directory) and DirAccess.make_dir_recursive_absolute(directory) != OK:
		return "粒子プリセットの保存先を作れません。"
	var key: String = preset.name.to_lower()
	for entry: Dictionary in library(directory).presets:
		if entry.name.to_lower() == key:
			return "同じ名前のプリセットがあります。別の名前を指定してください。"
	return _write(directory.path_join(key.sha256_text() + ".json"), preset, false)


# 選んだ一件を、ほかの環境で読み込めるJSONとして書き出す。
static func write_file(path: String, preset: Dictionary) -> String:
	var problem := validate(preset)
	if not problem.is_empty():
		return problem
	return _write(path, preset, true)


# 書き込み途中で既存ファイルを壊さないよう、同じ場所の一時ファイルから名前を移す。
static func _write(path: String, preset: Dictionary, replace: bool) -> String:
	var temporary := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return "プリセットの書き出し先を開けません。"
	file.store_string(JSON.stringify(preset, "\t", true, true) + "\n")
	file.flush()
	var problem := file.get_error()
	file.close()
	if problem != OK:
		DirAccess.remove_absolute(temporary)
		return "プリセットの書き込みが完了しませんでした。"
	if not replace and FileAccess.file_exists(path):
		DirAccess.remove_absolute(temporary)
		return "同じ名前のプリセットがあります。別の名前を指定してください。"
	if DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)
		return "プリセットのファイルを保存できません。"
	return ""
