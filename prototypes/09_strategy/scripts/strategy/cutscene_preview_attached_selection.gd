# 付加効果の条件に合う元の番号だけを返す。編集・描画・保存には接続しない。
extends RefCounted

const PHYSICAL_SINGLE := 0
const ONE_ENABLED := 1


# 元の並びを保ち、指定した個数条件を満たす効果名を1件だけ選ぶ。
static func find_index(items: Variant, policy: int, first_name: StringName,
		alternate_name: StringName = &"") -> int:
	if not items is Array or first_name.is_empty() or policy not in [PHYSICAL_SINGLE, ONE_ENABLED]:
		return -1
	var entries: Array = items
	if policy == PHYSICAL_SINGLE and entries.size() != 1:
		return -1
	var picked := -1
	for i: int in entries.size():
		var entry: Variant = entries[i]
		if not entry is Dictionary:
			return -1
		var enabled: Variant = entry.get("enabled")
		if not enabled is bool:
			return -1
		if not enabled:
			continue
		if picked >= 0:
			return -1
		picked = i
	if picked < 0:
		return -1
	var title: Variant = entries[picked].get("filter_name")
	if not (title is String or title is StringName):
		return -1
	var exact_title := StringName(title)
	if exact_title != first_name and (alternate_name.is_empty() or exact_title != alternate_name):
		return -1
	return picked
