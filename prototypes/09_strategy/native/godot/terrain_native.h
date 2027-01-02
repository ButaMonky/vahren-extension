// 地形の作り直しと描く三角形づくり（native/core/terrain_mesh.*）を Godot につなぐ役。
// GDScript からは TerrainNative として使う（scripts/slope_renderer.gd が窓口）。
#pragma once
#include "shot_gpu.h"

#include "../core/terrain_mesh.h"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/vector3.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <godot_cpp/variant/rect2i.hpp>
#include <godot_cpp/variant/rid.hpp>
#include <godot_cpp/variant/vector2.hpp>

namespace godot {

class TerrainNative : public RefCounted {
	GDCLASS(TerrainNative, RefCounted)

	vx::TerrainMesh mesh;
	Vector2i ground_size;
	std::vector<RID> textures;

	void submit(const RID &item, const std::vector<vx::DrawBatch> &batches) const;

protected:
	static void _bind_methods();

public:
	bool floor_opaque(const Ref<Image> &image) const;
	Array decal_block(const Dictionary &cells, int width, Rect2i rect, const Callable &lookup) const;
	// tiles：層ごとに16枚（番号0〜15）の RGBA8 のバイト列を、層の順に並べた配列
	void setup(int w, int h, int tw, int th, float px, int climb, int ring, const PackedInt32Array &heights,
			const PackedInt32Array &layers, const PackedByteArray &edge, const PackedByteArray &liquid, const Array &tiles);
	Rect2i update_cells(const PackedInt32Array &cells, const PackedInt32Array &heights, const PackedInt32Array &layers,
			const PackedByteArray &edge);
	PackedInt32Array take_dirty_chunks();
	PackedByteArray chunk_data(int kind, int k) const;
	Vector2i chunk_size() const { return Vector2i(mesh.chunk_w(), mesh.chunk_h()); }
	int chunk_count() const { return mesh.chunks_x * mesh.chunks_y; }
	// テクスチャの番号の始まり（"atlas","shore","smask","liquid","cliff"）
	Dictionary tex_base() const;
	void set_textures(const Array &rids);
	void set_faces(const PackedInt32Array &cells, const PackedInt32Array &sides, const PackedInt32Array &lips);
	void set_shore_art(const PackedInt32Array &cells, const PackedInt32Array &layers, bool redraw);

	PackedFloat32Array corners(int x, int y) const;
	PackedFloat32Array walk_corners_rect(const Rect2i &r, Vector2i size, const PackedInt32Array &levels, const PackedInt32Array &added) const;
	PackedFloat32Array corners_rect(const Rect2i &r) const;
	int compact_dense(Array rows, const PackedFloat32Array &shots, const PackedFloat32Array &looks, const PackedInt32Array &frames, const Dictionary &families, const Dictionary &waves, Vector2 off, Vector3 scale) const;
	mutable ShotGpu shot_gpu;
	void begin_gpu_images(RID item, bool enabled) { shot_gpu.begin(item, enabled); }
	void gpu_texture(const Ref<Texture2D> &tex) { shot_gpu.remember(tex); }
	Vector3 gpu_image_stats() const { return shot_gpu.stats(); }
	int draw_shadow_run(const RID &item, const PackedInt32Array &rows, const PackedFloat32Array &shots,
			const PackedFloat32Array &looks, const Dictionary &styles, Vector2 off, Vector3 scale, Rect2 cull, double minimum) const;
	int draw_image_run(const RID &item, const Array &images) const;
	float ground_at(float cx, float cy) const { return mesh.ground_at(cx, cy); }
	Array ordered_depth_items(const Array &items) const;
	Rect2 screen_rect(const Rect2i &r, Vector2 off) const;
	Array waterfalls(const Rect2i &r, Vector2 off) const;

	// canvas_item（RID）に描く命令を足す。_draw() の中から呼ぶ
	void draw_all(const RID &item, Vector2 off, bool depth) const;
	void draw_rect(const RID &item, const Rect2 &rect, Vector2 off, bool depth) const;
};

} // namespace godot
