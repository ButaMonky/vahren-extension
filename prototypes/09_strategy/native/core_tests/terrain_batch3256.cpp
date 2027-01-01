#include "../core/terrain_mesh.h"

#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <cstdio>
#include <map>

using Quad = std::array<float, 8>;

// 内陸の平地は色と深度が同じ四角。深度の列を基準に色の並び替えを検査する。
int main() {
	constexpr int n = 96 * 96;
	vx::TerrainMesh mesh;
	mesh.setup(96, 96, 32, 16, 4, 2, 0, std::vector<int>(n), std::vector<int>(n),
			std::vector<uint8_t>(n), {0}, std::vector<std::vector<uint8_t>>(16, std::vector<uint8_t>(32 * 16 * 4, 255)));
	std::vector<vx::DrawBatch> depth, color;
	mesh.emit_rect(900, 560, 1280, 416, 1536, 0, true, depth);
	mesh.emit_rect(900, 560, 1280, 416, 1536, 0, false, color);
	assert(depth.size() == 1);
	std::map<Quad, int> ranks;
	const auto &pos = depth[0].pos;
	for (size_t i = 0; i < pos.size(); i += 8) {
		Quad q;
		std::copy_n(pos.begin() + i, 8, q.begin());
		const bool unique = ranks.emplace(q, int(i / 8)).second;
		assert(unique);
	}
	std::vector<int> order;
	std::vector<int> materials(ranks.size());
	for (const auto &batch : color) {
		assert(batch.pos.size() == batch.uv.size() && batch.pos.size() * 2 == batch.col.size());
		for (size_t i = 0; i < batch.pos.size(); i += 8) {
			Quad q;
			std::copy_n(batch.pos.begin() + i, 8, q.begin());
			const int index = ranks.at(q);
			assert(materials[index] == 0 && batch.tex > 0);
			materials[index] = batch.tex;
			for (int prev : order) {
				if (prev <= index) continue;
				// 上面の幅32、高さ16。辺で触れる場合にも順序を保つ。
				assert(std::abs(pos[prev * 8] - q[0]) > 33 || std::abs(pos[prev * 8 + 1] - q[1]) > 17);
			}
			order.push_back(index);
		}
	}
	assert(order.size() == ranks.size());
	size_t runs = 0;
	int last = 0;
	for (int tex : materials) {
		if (tex != last) ++runs;
		last = tex;
	}
	std::printf("quads %zu, consecutive %zu, grouped %zu\n", order.size(), runs, color.size());
	assert(color.size() < runs);
}
