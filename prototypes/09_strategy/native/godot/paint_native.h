// 高さの一筆を Godot の配列・矩形で受け渡す。筆の計算は core/paint_core にまとめる。
#pragma once

#include "../core/paint_core.h"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/rect2i.hpp>
#include <godot_cpp/variant/vector2.hpp>

namespace godot {

class PaintNative : public RefCounted {
	GDCLASS(PaintNative, RefCounted)
	PackedFloat32Array layer_start_heights, layer_start_influence;
	vx::PaintStroke stroke;

protected:
	static void _bind_methods();

public:
	bool begin(Vector2i size, const PackedInt32Array &heights, int sea, const PackedFloat32Array &selection, const Dictionary &options);
	bool begin_layer(const Dictionary &layer, int sea, const PackedFloat32Array &selection, const Dictionary &options);
	Rect2i dab(Vector2 position);
	Rect2i line(Vector2 from, Vector2 to);
	Dictionary end();
	void write_layer_rect(Dictionary layer, Rect2i rect) const;
	Dictionary end_layer();
	PackedInt32Array get_heights() const;
	PackedByteArray get_height_bytes(Rect2i rect) const;
	int get_dab_count() const { return stroke.dab_count(); }
	int get_changed_count() const { return stroke.changed_count(); }
	PackedInt32Array apply_patch(PackedInt32Array heights, Vector2i size, Rect2i rect, const PackedInt32Array &values) const;
	int preview(int original, int sea, double selection, const Dictionary &options) const;
};

} // namespace godot
