// #3117・#3118 物が弾を止める（blocks_shots）・物の後ろの兵を守る（cover）の C++ 単体試験。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/shot_block_test.cpp battle_*.cpp classic_core.cpp -o /tmp/sb && /tmp/sb
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 撃つ人（4.5, 12.5）と敵（12.5, 12.5）の間の x=8 の列に物を置き、弾の種類ごとに止まるか・山なりの弾が低い物を越えるか、
// 遮蔽のマスで遠くからの攻撃が減るか（近接・反対側の遮蔽では減らないか）を確かめる。
// 続き（CPU の狙い）：一番近い敵が壁の向こうなら、弓は線の通る敵を狙う。線の通る敵がいなければ壁を回って進み、
//   壁に撃ち続けない（止められた弾を数える）。山なりの弾は低い壁を越えるので、今までどおり一番近い敵を狙う。
// 続き（複数の技・原作式の技の狙い）：近接＋弓の2つの技を持つ兵、原作式の矢の兵、原作式の近接＋矢の兵も同じ。
//   狙いの試験では「壁の向こうの敵に技を使った回数」で数える。原作式の山なりの弾（throw）は低い壁を越えるので一番近い敵を撃つ。
//   変える前のコードで組むと（-DBEFORE_AIM_TEST）、数を出すだけで確かめない（前と後の比べ用）。
// 続き（原作式の弾そのもの）：狙いを通さずに直に撃たせた原作式の矢は壁で消え（当たらない・止められた弾に数える）、
//   原作式の山なりの弾（throw）は低い壁を越え、高い塔（25）には止められる。高い所から撃つ矢は低い柵を越える。
//   途中保存から読み戻しても同じ。変える前のコードで組むと（-DBEFORE_CLASSIC_STOP）、数を出すだけで確かめない。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

enum Kind { PLAIN, HOMING, CHAIN, PIERCE, BEAM, RICOCHET, ARC, MELEE,
	MULTI,            // 近接（1つ目）＋弓（ほかの技、#1112）
	CLASSIC,          // 原作式の矢（#1493）
	CLASSIC_MULTI,    // 原作式の近接（1つ目）＋原作式の矢（ほかの技、#1797）
	CLASSIC_THROW };  // 原作式の山なりの弾（throw）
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

// CPU の狙いの試験。撃つ人（4.5, 12.5）、x=8 の列の wall_from〜wall_to 行に高さ 12 の壁。
//   near：壁の向こうの近い敵（12.5, 12.5）、far：壁を通らない遠い敵（4.5, 21.5）。
struct AimSetup {
	Kind kind = PLAIN;
	bool far_enemy = true;    // 線の通る遠い敵を置く
	bool hold = true;         // 撃つ人の部隊はその場で止まる（false なら CPU が攻めて行く）
	int wall_from = 0, wall_to = 23;
	int ticks = 60;
};
// near_casts：近い敵（壁の向こう）に技を使った回数。wasted：技を使ったときに相手への線が物に止められる回数
//   （原作式の弾は物に止められないので、止められた弾の数 shots_blocked の代わりにこれで数える）。
struct AimResult { float near_damage = 0, far_damage = 0; int blocked = 0, near_casts = 0, wasted = 0; };

static bool classic_kind(Kind k) { return k == CLASSIC || k == CLASSIC_MULTI || k == CLASSIC_THROW; }

// 原作式の矢の部品（10 px/コマ、range 320）。throw なら山なり。
static ClassicPart classic_arrow(bool thrown) {
	ClassicPart p; p.func = CLASSIC_MISSILE; p.has_str = true; p.vt.str_type = VT_STR_ATTACK; p.vt.str_pct = 100;
	p.speed = 10; p.range = 320; p.w = 8; p.h = 8;
	if (thrown) p.movetype = CLASSIC_MOVE_THROW;
	return p;
}

static AimResult run_aim(const AimSetup &s) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	for (int y = s.wall_from; y <= s.wall_to; y++) walk[y * W + 8] = 0;   // 壁は通れない
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	if (classic_kind(s.kind)) {   // 原作式の技は新方式の能力の計算で使う（classic_battle_test と同じ）
		Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;
		b.set_vt_rules(v);
	}
	UnitType caster; caster.hp = 1000; caster.atk = 50; caster.reach = 10; caster.ranged = true; caster.cooldown = 0.5f; caster.speed = 2.0f;
	caster.notify_cast = true;
	if (s.kind == HOMING) { caster.homing.speed = 20; caster.homing.distance = 15; }
	if (s.kind == ARC) { caster.area_burst.windup = 0.3; caster.area_burst.radius = 1.0f; caster.area_burst.arc_height = 4; }
	if (classic_kind(s.kind)) caster.vt.action_speed = 4000;   // 毎刻み技を使える
	UnitType melee = caster; melee.ranged = false; melee.reach = 0.6f;   // 複数の技の1つ目（近接）
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
	const bool multi = s.kind == MULTI || s.kind == CLASSIC_MULTI;
	const int tc = b.add_unit_type(multi ? melee : caster), td = b.add_unit_type(dummy);
	const int talt = multi ? b.add_unit_type(caster) : -1;
	if (classic_kind(s.kind)) {
		const int arrow = b.add_classic_skill(b.add_classic_part(classic_arrow(s.kind == CLASSIC_THROW)));
		if (s.kind == CLASSIC_MULTI) {
			ClassicPart sword; sword.func = CLASSIC_SWORD; sword.has_str = true; sword.vt.str_type = VT_STR_ATTACK; sword.vt.str_pct = 100;
			sword.w = 24; sword.h = 24;
			b.set_unit_type_classic_skill(tc, b.add_classic_skill(b.add_classic_part(sword)), 0, 0);
			b.set_unit_type_classic_skill(talt, arrow, 0, 320);
			CHECK(b.set_unit_type_classic_alternates(tc, {talt}), "原作式の近接＋矢の兵を作る");
		} else {
			b.set_unit_type_classic_skill(tc, arrow, 0, 320);
		}
	} else if (s.kind == MULTI) {
		CHECK(b.set_unit_type_skill_alternates(tc, {talt}), "近接＋弓の兵を作る");
	}
	b.begin(1);
	const int sc = b.add_squad(0, tc, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int sn = b.add_squad(1, td, Vec2(12.5f, 12.5f), Vec2(-1, 0));
	const int sf = s.far_enemy ? b.add_squad(1, td, Vec2(4.5f, 21.5f), Vec2(0, -1)) : -1;
	b.set_squad_hold(sc, s.hold);
	b.set_squad_hold(sn, true);
	if (sf >= 0) b.set_squad_hold(sf, true);
	b.finish_setup();
	std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
	for (int y = s.wall_from; y <= s.wall_to; y++) block[y * W + 8] = 12;
	b.set_shot_grid(block, cover);
	AimResult r;
	const int shooter = b.squads[sc].leader, near = b.squads[sn].leader;
	for (int i = 0; i < s.ticks; i++) {
		b.step();
		for (const Event &e : b.events) {
			if (e.type != EV_CAST || e.a != shooter || e.b < 0) continue;
			if (e.b == near) r.near_casts++;
			if (b.shot_line_stops(b.units[shooter], b.units[e.b])) r.wasted++;
		}
	}
	r.near_damage = 1000 - b.units[near].hp;
	if (sf >= 0) r.far_damage = 1000 - b.units[b.squads[sf].leader].hp;
	r.blocked = b.shots_blocked;
	return r;
}

#ifdef BEFORE_AIM_TEST
#define CHECK_AFTER(c, msg) std::printf("前 %s\n", msg)
#else
#define CHECK_AFTER(c, msg) CHECK(c, msg)
#endif

// 複数の技・原作式の技を持つ兵の狙い（線を見る技をまとめて見る）
static void check_aim_skills() {
	char msg[220];
	const char *names[] = {"近接＋弓の兵", "原作式の矢の兵", "原作式の近接＋矢の兵"};
	const Kind kinds[] = {MULTI, CLASSIC, CLASSIC_MULTI};
	for (int k = 0; k < 3; k++) {
		AimSetup pick; pick.kind = kinds[k]; pick.wall_from = 8; pick.wall_to = 16;
		const AimResult a = run_aim(pick);
		std::snprintf(msg, sizeof msg, "%s：壁の向こうの近い敵ではなく線の通る敵を撃つ（近 %.0f・遠 %.0f・近い敵へ技 %d 回・止められた弾 %d・線の止まる技 %d 回）",
				names[k], a.near_damage, a.far_damage, a.near_casts, a.blocked, a.wasted);
		CHECK_AFTER(a.near_damage == 0 && a.far_damage > 0 && a.near_casts == 0 && a.blocked == 0 && a.wasted == 0, msg);
		AimSetup walk = pick; walk.far_enemy = false; walk.hold = false; walk.wall_from = 0; walk.wall_to = 17; walk.ticks = 900;
		const AimResult m = run_aim(walk);
		std::snprintf(msg, sizeof msg, "%s：攻めて行くと壁を回って進み、線が通ってから撃つ（当てた %.0f・止められた弾 %d・線の止まる技 %d 回）",
				names[k], m.near_damage, m.blocked, m.wasted);
		CHECK_AFTER(m.near_damage > 0 && m.blocked == 0 && m.wasted == 0, msg);
	}
	// 原作式の山なりの弾は低い壁（高さ 12）を越えるので、今までどおり一番近い敵を撃つ
	AimSetup thrown; thrown.kind = CLASSIC_THROW; thrown.wall_from = 8; thrown.wall_to = 16;
	const AimResult t = run_aim(thrown);
	std::snprintf(msg, sizeof msg, "原作式の山なりの弾は低い壁を越えて一番近い敵を撃つ（近 %.0f・近い敵へ技 %d 回）", t.near_damage, t.near_casts);
	CHECK(t.near_casts > 0 && t.near_damage > 0, msg);
}

static void check_aim() {
	char msg[200];
	// 弓：近い敵は壁の向こう、遠い敵は線が通る → 遠い敵を撃つ。壁に撃った弾は 0
	AimSetup bow; bow.wall_from = 8; bow.wall_to = 16;
	const AimResult a = run_aim(bow);
	std::snprintf(msg, sizeof msg, "弓は壁の向こうの近い敵ではなく線の通る敵を撃つ（近 %.0f・遠 %.0f・止められた弾 %d）", a.near_damage, a.far_damage, a.blocked);
	CHECK(a.near_damage == 0 && a.far_damage > 0 && a.blocked == 0, msg);
	AimSetup homing = bow; homing.kind = HOMING;
	const AimResult h = run_aim(homing);
	std::snprintf(msg, sizeof msg, "追いかける弾も線の通る敵を撃つ（近 %.0f・遠 %.0f・止められた弾 %d）", h.near_damage, h.far_damage, h.blocked);
	CHECK(h.near_damage == 0 && h.far_damage > 0 && h.blocked == 0, msg);
	// 線の通る敵がいない・その場で止まる部隊：撃たない（壁に撃ち続けない）
	AimSetup alone = bow; alone.far_enemy = false;
	const AimResult n = run_aim(alone);
	std::snprintf(msg, sizeof msg, "線の通る敵がいなければ撃たない（止められた弾 %d）", n.blocked);
	CHECK(n.near_damage == 0 && n.blocked == 0, msg);
	// 攻めて行く CPU の部隊：壁の切れ目（y=18〜23）を回って進み、線が通ったら撃つ
	AimSetup walk = alone; walk.hold = false; walk.wall_from = 0; walk.wall_to = 17; walk.ticks = 900;
	const AimResult m = run_aim(walk);
	std::snprintf(msg, sizeof msg, "攻めて行く弓は壁を回って進み、線が通ってから撃つ（当てた %.0f・止められた弾 %d）", m.near_damage, m.blocked);
	CHECK(m.near_damage > 0 && m.blocked == 0, msg);
	// 山なりの弾は低い壁（高さ 12）を越えるので、今までどおり一番近い敵を撃つ
	AimSetup arc = bow; arc.kind = ARC;
	const AimResult c = run_aim(arc);
	std::snprintf(msg, sizeof msg, "山なりの弾は低い壁を越えて一番近い敵を撃つ（近 %.0f・遠 %.0f）", c.near_damage, c.far_damage);
	CHECK(c.near_damage > 0 && c.far_damage == 0, msg);
}

// 原作式の弾を、狙い（choose_target）を通さずに直に撃たせる。撃つ人（4.5, 12.5、高さ shooter_height）は自分では撃たない兵、
//   敵（12.5, 12.5）は動かない的。x=8 の列に高さ block の物。15 刻みごとに1発、計3発撃って 60 刻み回す。
//   checkpoint なら1発目が壁の手前を飛んでいる所で途中保存し、読み戻してから回す（弾の高さが保存から戻るかは
//   bridge_two_level_test.cpp：撃った人が橋の下から出た後に読み戻す試験）。
struct ClassicShotSetup { bool thrown = false; int block = 0, shooter_height = 0; bool checkpoint = false; };
struct ClassicShotRun { int hits = 0, blocked = 0, casts = 0; };

static ClassicShotRun run_classic_shot(const ClassicShotSetup &s) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	hts[12 * W + 4] = s.shooter_height;
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;
	b.set_vt_rules(v);
	UnitType idle; idle.hp = 1000; idle.atk = 50; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	UnitType arrow = idle; arrow.ranged = true; arrow.reach = 12;
	const int ti = b.add_unit_type(idle), ta = b.add_unit_type(arrow);
	b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(classic_arrow(s.thrown))), 0, 320);
	b.begin(1);
	const int sc = b.add_squad(0, ti, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int se = b.add_squad(1, ti, Vec2(12.5f, 12.5f), Vec2(-1, 0));
	b.set_squad_hold(sc, true);
	b.set_squad_hold(se, true);
	b.finish_setup();
	std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
	if (s.block > 0) for (int y = 0; y < H; y++) block[y * W + 8] = (uint8_t)s.block;
	b.set_shot_grid(block, cover);
	const int shooter = b.squads[sc].leader, enemy = b.squads[se].leader;
	ClassicShotRun r;
	for (int i = 0; i < 60; i++) {
		if (i % 15 == 0 && i < 45 && b.cast_classic(b.units[shooter], &b.units[enemy], Vec2(), b.types[ta])) r.casts++;
		if (s.checkpoint && i == 1) {   // 1発目がまだ壁の手前を飛んでいる所（止められた弾の数は途中保存に入らない）
			CHECK(b.classic.shots.size() == 1 && b.classic.shots[0].pos.x < 8 * 32.0f, "途中保存の時に原作式の矢が壁の手前を飛んでいる");
			const std::vector<uint8_t> bytes = b.capture_checkpoint();
			CHECK(b.restore_checkpoint(bytes.data(), bytes.size()), "原作式の弾が飛んでいる所で途中保存を読み戻せる");
		}
		b.step();
		for (const Event &e : b.events) {
			if (e.type == EV_HIT && e.a == shooter && e.b == enemy) r.hits++;
		}
	}
	r.blocked = b.shots_blocked;
	return r;
}

#ifdef BEFORE_CLASSIC_STOP
#define CHECK_CLASSIC(c, msg) std::printf("前 %s\n", msg)
#else
#define CHECK_CLASSIC(c, msg) CHECK(c, msg)
#endif

// 原作式の弾そのものが物に止められる（#3117 の決まり。classic_core.cpp の弾が1コマに動いた線を見る）
static void check_classic_shots() {
	char msg[220];
	ClassicShotSetup open;
	const ClassicShotRun a = run_classic_shot(open);
	std::snprintf(msg, sizeof msg, "原作式の矢：物が無ければ当たる（%d 発中 %d 回）", a.casts, a.hits);
	CHECK(a.casts == 3 && a.hits == 3 && a.blocked == 0, msg);
	ClassicShotSetup wall = open; wall.block = 12;
	const ClassicShotRun w = run_classic_shot(wall);
	std::snprintf(msg, sizeof msg, "原作式の矢：壁の向こうの敵を直に撃っても壁で消える（当たり %d・止められた弾 %d／%d 発）", w.hits, w.blocked, w.casts);
	CHECK_CLASSIC(w.casts == 3 && w.hits == 0 && w.blocked == 3, msg);
	ClassicShotSetup fence = open; fence.block = 3;
	const ClassicShotRun f = run_classic_shot(fence);
	std::snprintf(msg, sizeof msg, "原作式の矢：低い柵（3）も平地どうしなら止める（当たり %d・止められた弾 %d）", f.hits, f.blocked);
	CHECK_CLASSIC(f.hits == 0 && f.blocked == 3, msg);
	ClassicShotSetup high = fence; high.shooter_height = 20;
	const ClassicShotRun h = run_classic_shot(high);
	std::snprintf(msg, sizeof msg, "原作式の矢：高さ20の所から撃つと低い柵を越える（当たり %d・止められた弾 %d）", h.hits, h.blocked);
	CHECK(h.hits == 3 && h.blocked == 0, msg);
	ClassicShotSetup thrown = wall; thrown.thrown = true;
	const ClassicShotRun t = run_classic_shot(thrown);
	std::snprintf(msg, sizeof msg, "原作式の山なりの弾（throw）：高さ12の壁は越えて当たる（当たり %d・止められた弾 %d）", t.hits, t.blocked);
	CHECK(t.hits == 3 && t.blocked == 0, msg);
	ClassicShotSetup tower = thrown; tower.block = 25;
	const ClassicShotRun g = run_classic_shot(tower);
	std::snprintf(msg, sizeof msg, "原作式の山なりの弾（throw）：高さ25の塔には止められる（当たり %d・止められた弾 %d）", g.hits, g.blocked);
	CHECK_CLASSIC(g.hits == 0 && g.blocked == 3, msg);
	ClassicShotSetup saved = wall; saved.checkpoint = true;
	const ClassicShotRun c = run_classic_shot(saved);
	std::snprintf(msg, sizeof msg, "原作式の矢が飛んでいる所で途中保存から読み戻しても、壁で消える（当たり %d・止められた弾 %d）", c.hits, c.blocked);
	CHECK_CLASSIC(c.hits == 0 && c.blocked == 3, msg);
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
	check_aim();
	check_aim_skills();
	check_classic_shots();
	std::printf(fails ? "FAIL\n" : "ok 全部\n");
	return fails;
}
