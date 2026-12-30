#pragma once

#include <godot_cpp/classes/rendering_server.hpp>
#include <algorithm>
#include <cmath>

namespace godot {
// 同じ画像の矩形を隣接させて Canvas の GPU インスタンス描画を使う。
// 色や頂点を再量子化しない。重なる絵を追い越さず、別の命令の前には必ず送る。
class ShotBatch {
	struct Command {
		RID texture;
		Rect2 src, dst, bounds;
		Color color;
		Transform2D transform;
		bool transformed;
	};
	static constexpr int capacity = 64;
	Command commands[capacity];
	int order[capacity];
	int count = 0;
	int joined = 0;
	RID item;

public:
	explicit ShotBatch(RID canvas) : item(canvas) {}
	~ShotBatch() { flush(); }
	void append(RID texture, Rect2 src, Vector2 center, Vector2 size, double angle, Color color, bool mirror = false) {
		if (!texture.is_valid() || !center.is_finite() || !size.is_finite() || !std::isfinite(angle)) {
			flush();
			return;
		}
		if (count == capacity) flush();
		Command &cmd = commands[count];
		cmd.texture = texture;
		cmd.src = src;
		cmd.color = color;
		cmd.transformed = angle != 0.0 || mirror;
		cmd.dst = Rect2((cmd.transformed ? Vector2() : center) - size * 0.5, size);
		cmd.bounds = cmd.dst.abs();
		if (cmd.transformed) {
			cmd.transform = Transform2D(angle, center);
			if (mirror) cmd.transform.columns[0] *= -1;
			cmd.bounds = cmd.transform.xform(cmd.bounds);
		}
		// 拡大縮小時やピクセル丸めの境界も保守的に扱う。
		cmd.bounds = cmd.bounds.grow(2.0);
		int dest = count;
		for (int j = count - 1; j >= 0; --j) {
			const Command &prev = commands[order[j]];
			if (prev.texture == texture) {
				dest = j + 1;
				break;
			}
			if (cmd.bounds.intersects(prev.bounds, true)) break;
		}
		if (dest != count) {
			std::move_backward(order + dest, order + count, order + count + 1);
			++joined;
		}
		order[dest] = count++;
	}
	int flush() {
		if (!count) return joined;
		auto *rs = RenderingServer::get_singleton();
		for (int i = 0; i < count; ++i) {
			const Command &cmd = commands[order[i]];
			if (cmd.transformed) rs->canvas_item_add_set_transform(item, cmd.transform);
			rs->canvas_item_add_texture_rect_region(item, cmd.dst, cmd.texture, cmd.src, cmd.color, false, false);
			if (cmd.transformed) rs->canvas_item_add_set_transform(item, Transform2D());
		}
		count = 0;
		return joined;
	}
};
}
