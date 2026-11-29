// 地図座標で指定した矩形だけを合成し、編集画面と履歴の配列へ渡す。
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/rect2i.hpp>

namespace godot {

class LayerNative : public RefCounted {
	GDCLASS(LayerNative, RefCounted)
protected:
	static void _bind_methods();
public:
	PackedVector2Array project_handles(const PackedVector2Array &source,const PackedVector2Array &target,const PackedVector2Array &points) const;
	Dictionary warp_layer(const Dictionary &layer, const PackedVector2Array &corners, Rect2i bounds, int method) const;
	Dictionary blend_noise(const Dictionary &layer, const Dictionary &noise, double sea) const;
	Array noise_stages(Vector2i pixels,Vector2i world,const Array &parts,int global_seed) const;
	PackedFloat32Array noise_field(Rect2i rect,const Dictionary &settings) const;
	Dictionary compose_rect(const Array &layers, Rect2i rect, int sea) const;
	Dictionary compose_into(const Array &layers, Rect2i rect, int sea, Vector2i map_size,
			PackedInt32Array map_heights, Array map_terrain, bool update_terrain) const;
	PackedFloat32Array terrain_runs(const PackedByteArray &height, Vector2i size, Rect2i rect) const;
	PackedFloat32Array filter_heights(int kind, Vector2i size, PackedFloat32Array values, const Dictionary &options, int first, int count) const;
	void apply_layer_patch(Dictionary layer, Rect2i rect, const Dictionary &patch) const;
};

}
