// #3117・#3118 物が弾を止める（blocks_shots）・物の後ろの兵を守る（cover）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/shot_block_test.cpp battle_*.cpp classic_core.cpp -o /tmp/sb && /tmp/sb
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 撃つ人（4.5, 12.5）と敵（12.5, 12.5）の間の x=8 の列に物を置き、弾の種類ごとに止まるか・山なりの弾が低い物を越えるか、
// 遮蔽のマスで遠くからの攻撃が減るか（近接・反対側の遮蔽では減らないか）を確かめる。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

enum Kind { PLAIN, HOMING, CHAIN, PIERCE, BEAM, RICOCHET, ARC, MELEE };
struct Setup {
	Kind kind = PLAIN;
	int block = 0;            // x=8 の列の物の高さ（0 = 置かない）
	int cover_cell_x = -1;    // 遮蔽を置く y=12 のマス
	int cover = 0;
	int shooter_height = 0;   // 撃つ人の立つマスの高さ
	bool checkpoint = false;  // 途中保存して読み戻してから回す
};
struct Result { float damage = 0, first_hit = 0; };

static Result run(const Setup &s) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	hts[12 * W + 4] = s.shooter_height;
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	UnitType caster; caster.hp = 1000; caster.atk = 50; caster.reach = 12; caster.ranged = true; caster.cooldown = 0.5f;
	switch (s.kind) {
		case HOMING: caster.homing.speed = 20; caster.homing.distance = 15; break;
		case CHAIN: caster.chain.speed = 20; caster.chain.distance = 15; caster.chain.hop_range = 3; break;
		case PIERCE: caster.piercing.speed = 20; caster.piercing.distance = 15; break;
		case BEAM: caster.instant_beam.width = 1.0f; break;
		case RICOCHET: caster.ricochet.speed = 20; caster.ricochet.distance = 15; caster.ricochet.max_bounces = 0; break;
		case ARC: caster.area_burst.windup = 0.3; caster.area_burst.radius = 1.0f; caster.area_burst.arc_height = 4; break;
		case MELEE: caster.ranged = false; caster.reach = 1.5f; break;
		default: break;
	}
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
	const int tc = b.add_unit_type(caster), td = b.add_unit_type(dummy);
	b.begin(1);
	const Vec2 from = s.kind == MELEE ? Vec2(11.4f, 12.5f) : Vec2(4.5f, 12.5f);
	const int sc = b.add_squad(0, tc, from, Vec2(1, 0));
	const int se = b.add_squad(1, td, Vec2(12.5f, 12.5f), Vec2(-1, 0));
	b.set_squad_hold(sc, true);
	b.set_squad_hold(se, true);
	b.finish_setup();
	std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
	if (s.block > 0) for (int y = 0; y < H; y++) block[y * W + 8] = (uint8_t)s.block;
	if (s.cover_cell_x >= 0) cover[12 * W + s.cover_cell_x] = (uint8_t)s.cover;
	b.set_shot_grid(block, cover);
	if (s.checkpoint) {
		// 途中保存してからマスを消し、読み戻すと元のマスに戻ること
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
		const std::vector<uint8_t> kept_block = b.shot_block, kept_cover = b.shot_cover;
		b.set_shot_grid({}, {});
		CHECK(b.restore_checkpoint(bytes.data(), bytes.size()), "途中保存を読み戻せる");
		CHECK(!kept_block.empty() && b.shot_block == kept_block && b.shot_cover == kept_cover, "途中保存に物のマスが入っている");
		return {};
	}
	const int caster_id = b.squads[sc].leader, enemy_id = b.squads[se].leader;
	Result r;
	for (int i = 0; i < 40; i++) {
		b.step();
		for (const Event &e : b.events) {
			if (e.type == EV_HIT && e.a == caster_id && e.b == enemy_id && r.first_hit == 0) r.first_hit = e.value;
		}
	}
	r.damage = 1000 - b.units[enemy_id].hp;
	return r;
}

int main() {
	const char *names[] = {"ふつうの弓", "追いかける弾", "連鎖の弾", "貫通の弾", "光線", "跳ね返りの弾", "山なりの弾"};
	for (int k = PLAIN; k <= ARC; k++) {
		Setup open; open.kind = (Kind)k;
		Setup wall = open; wall.block = 12;
		const Result a = run(open), w = run(wall);
		char msg[200];
		std::snprintf(msg, sizeof msg, "%s：物が無ければ当たる（%.1f）", names[k], a.damage);
		CHECK(a.damage > 0, msg);
		if (k == ARC) {
			std::snprintf(msg, sizeof msg, "%s：高さ12の城壁は越えて当たる（%.1f）", names[k], w.damage);
			CHECK(w.damage > 0, msg);
			Setup tower = open; tower.block = 25;
			std::snprintf(msg, sizeof msg, "%s：高さ25の塔には止められる", names[k]);
			CHECK(run(tower).damage == 0, msg);
		} else {
			std::snprintf(msg, sizeof msg, "%s：間の城壁（blocks_shots）で止まる（%.1f）", names[k], w.damage);
			CHECK(w.damage == 0, msg);
		}
	}
	// 高さ：低い柵（3）は平地どうしなら止め、高い所（20）から撃つ弾は越える
	Setup fence; fence.block = 3;
	CHECK(run(fence).damage == 0, "低い柵（高さ3）も平地どうしの弓を止める");
	Setup high = fence; high.shooter_height = 20;
	CHECK(run(high).damage > 0, "高さ20の所から撃つ弓は低い柵を越える");
	// 全部 0 の配列は「無し」と同じ結果
	Setup none; Setup zero = none; zero.cover_cell_x = 11; zero.cover = 0;
	CHECK(run(none).damage == run(zero).damage, "値が全部 0 なら物が無いのと同じ結果");
	// 遮蔽：相手の手前（撃つ人の向き）の隣のマス・相手のいるマスは減らし、向こう側のマス・近接は減らさない
	const Result base = run(none);
	Setup front; front.cover_cell_x = 11; front.cover = 50;
	Setup inside = front; inside.cover_cell_x = 12;
	Setup behind = front; behind.cover_cell_x = 13;
	const Result f = run(front), in = run(inside), bh = run(behind);
	std::printf("遮蔽 なし=%.3f 手前=%.3f 中=%.3f 向こう=%.3f\n", base.first_hit, f.first_hit, in.first_hit, bh.first_hit);
	CHECK(base.first_hit > 0 && std::fabs(f.first_hit - base.first_hit * 0.5f) < 1e-3f, "手前の遮蔽 50% で遠くからの攻撃が半分になる");
	CHECK(std::fabs(in.first_hit - base.first_hit * 0.5f) < 1e-3f, "遮蔽の物の中（通れる物）にいても半分になる");
	CHECK(bh.first_hit == base.first_hit, "向こう側の遮蔽は守らない");
	Setup melee; melee.kind = MELEE;
	Setup melee_cover = melee; melee_cover.cover_cell_x = 12; melee_cover.cover = 50;
	const Result m = run(melee), mc = run(melee_cover);
	CHECK(m.first_hit > 0 && m.first_hit == mc.first_hit, "近接の攻撃には遮蔽が効かない");
	Setup saved = front; saved.block = 12; saved.checkpoint = true;
	run(saved);
	std::printf(fails ? "FAIL\n" : "ok 全部\n");
	return fails;
}
