// 地形が置いた物を、マス番号で直接引ける軽い配列に保持する。
// 編集範囲とその境界だけを更新し、選択・戦闘への受け渡し時だけ物の辞書を作る。
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/rect2i.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <vector>

namespace godot {
class AutoPlacementNative : public RefCounted {
	GDCLASS(AutoPlacementNative, RefCounted)
	struct Choice { int type; double cumulative; };
	struct Kind {
		Vector2 anchor{0.5, 0.5};
		std::vector<Vector2i> cells;
	};
	struct Rule {
		std::vector<Choice> choices;
		double density = 0, offset = 0, min_scale = 1, max_scale = 1, min_angle = 0, max_angle = 0;
		int edge = 0;
		uint64_t seed = 0;
	};
	Vector2i size;
	Dictionary rule_ids;
	std::vector<Rule> rules;
	std::vector<Kind> kinds;
	std::vector<int> terrain_rules, candidates, distances;
	PackedInt32Array types;
	PackedVector2Array feet, variations;
	PackedStringArray ids;
	int total = 0, edge_radius = 0, footprint_radius = 0;
	bool physical = false;
protected:
	static void _bind_methods();
public:
	Dictionary stack_battle(Object *map, const Array &objects, Vector2i extent);
	void configure(Vector2i extent, const Dictionary &terrains, const Dictionary &objects);
	Rect2i refresh(Rect2i rect, const Array &ground, const Dictionary &cover, const PackedByteArray &holes,
			const Dictionary &occupied, const Dictionary &excluded);
	PackedInt32Array instance_types() const { return types; }
	PackedStringArray type_ids() const { return ids; }
	PackedVector2Array positions() const { return feet; }
	PackedVector2Array transforms() const { return variations; }
	int count() const { return total; }
	bool has_physics() const { return physical; }
	PackedInt32Array indices() const;
};
}
