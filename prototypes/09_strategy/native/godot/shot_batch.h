#pragma once
#include "shot_gpu.h"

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
		bool mirror;
		bool transformed;
		Vector2 center;
		float width, angle;
	};
	static constexpr int capacity = 64;
	Command commands[capacity];
	int order[capacity];
	int count = 0;
	int joined = 0;
	RID item;
	ShotGpu *gpu;

public:
	explicit ShotBatch(RID canvas, ShotGpu *state) : item(canvas), gpu(state) {}
	~ShotBatch() { flush(); }
	void append(RID texture, Rect2 src, Vector2 center, Vector2 size, double angle, Color color, bool mirror = false) {
		if (!texture.is_valid() || !center.is_finite() || !size.is_finite() || !std::isfinite(angle)) {
			flush();
			return;
		}
		if (count == capacity) flush();
		Command &cmd = commands[count];
		cmd.mirror = mirror;
		cmd.center = center;
		cmd.width = mirror ? -size.x : size.x;
		cmd.angle = float(angle);
		cmd.texture = texture;
		cmd.src = src;
		cmd.color = color;
		cmd.transformed = angle != 0.0 || mirror;
		cmd.dst = Rect2((cmd.transformed ? Vector2() : center) - size * 0.5, size);
		cmd.bounds = cmd.dst.abs();
		if (cmd.transformed) {
			// 回転に依存しない外接円で順序を守り、GPU向けには回転行列を作らない。
			const float radius = size.length()*0.5f;
			cmd.bounds = Rect2(center - Vector2(radius,radius), Vector2(2*radius,2*radius));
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
		int end = 0;
		for (int i = 0; i < count; ++i) {
			const Command &cmd = commands[order[i]];
			if (i == end) {
				end = i + 1;
				while (end < count && commands[order[end]].texture == cmd.texture) ++end;
				if (gpu && gpu->draw(item, cmd.texture, commands, order+i, end-i)) {
					i = end - 1;
					continue;
				}
			}
			if (cmd.transformed) {
				Transform2D transform(cmd.angle, cmd.center);
				if (cmd.mirror) transform.columns[0] *= -1;
				rs->canvas_item_add_set_transform(item, transform);
			}
			rs->canvas_item_add_texture_rect_region(item, cmd.dst, cmd.texture, cmd.src, cmd.color, false, false);
			if (cmd.transformed) rs->canvas_item_add_set_transform(item, Transform2D());
		}
		count = 0;
		return joined;
	}
};
}
