#include "../core/terrain_mesh.h"

#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <cstdio>
#include <map>

using Quad = std::array<float, 33>;
using Picture = std::vector<std::vector<int>>;

// 画素中央の左右を半開区間とし、塗る素材と頂点列を奥から一枚ずつ照合する。
static Picture render(const std::vector<vx::DrawBatch> &batches, std::map<Quad, int> &ids, std::map<Quad, int> &counts) {
	Picture pixels(640 * 480);
	for (const auto &batch : batches) {
		assert(batch.pos.size() == batch.uv.size() && batch.pos.size() * 2 == batch.col.size());
		for (size_t i = 0; i < batch.pos.size(); i += 8) {
			Quad q;
			std::copy_n(batch.pos.begin() + i, 8, q.begin());
			std::copy_n(batch.uv.begin() + i, 8, q.begin() + 8);
			std::copy_n(batch.col.begin() + i * 2, 16, q.begin() + 16);
			q[32] = float(batch.tex);
			++counts[q];
			int id = ids.emplace(q, int(ids.size())).first->second;
			for (int t : {2, 4}) {
				int p[4] = {0, t, t + 2, 0};
				int top = std::max(0, int(std::floor(std::min({q[1], q[t+1], q[t+3]}))));
				int bottom = std::min(480, int(std::ceil(std::max({q[1], q[t+1], q[t+3]}))));
				for (int y = top; y < bottom; ++y) {
					double left = 640, right = 0;
					for (int k = 0; k < 3; ++k) {
						int a = p[k], b = p[k+1];
						if (q[a+1] > q[b+1]) std::swap(a, b);
						if (y + 0.5 < q[a+1] || y + 0.5 >= q[b+1]) continue;
						double x = q[a] + (y + 0.5 - q[a+1]) * (q[b] - q[a]) / (q[b+1] - q[a+1]);
						left = std::min(left, x);
						right = std::max(right, x);
					}
					for (int x = std::max(0, int(std::ceil(left - 0.5))); x < 640 && x + 0.5 < right; ++x)
						pixels[y * 640 + x].push_back(id);
				}
			}
		}
	}
	return pixels;
}

int main() {
	constexpr int n = 64 * 64;
	for (int mode = 0; mode < 3; ++mode) {
		vx::TerrainMesh mesh;
		std::vector<int> heights(n), layers(n);
		for (int i = 0; i < n; ++i) {
			if (mode) heights[i] = ((i % 64) / 12 + i / 576) % 4 * 5;
			if (mode == 2) layers[i] = i % 64 % 21 < 4;
		}
		mesh.setup(64, 64, 32, 16, 4, 2, 4, heights, layers, std::vector<uint8_t>(n), {0,1},
				std::vector<std::vector<uint8_t>>(32, std::vector<uint8_t>(32 * 16 * 4, 170)));
		for (int off : {-300, 0}) {
			std::vector<vx::DrawBatch> old, gpu;
			mesh.emit_rect(0, 0, 640, 480, 320, off, false, old);
			mesh.emit_rect(0, 0, 640, 480, 320, off, false, gpu, true);
			std::map<Quad, int> ids, before, after;
			Picture a = render(old, ids, before);
			Picture b = render(gpu, ids, after);
			assert(!before.empty() && before == after && a == b);
			if (mode == 0) assert(gpu.size() < old.size());
			std::printf("mode %d off %d batches %zu -> %zu\n", mode, off, old.size(), gpu.size());
		}
	}
}
