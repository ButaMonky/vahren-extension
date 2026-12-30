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
// 続き（止められた弾が物に当たる・爆発する）：x=8 の列の壁を、体力のある物（動かないユニット、(8.5, 12.5)）にして、
//   そのマスの持ち主として送る（set_shot_owners）。壁の向こうの敵（12.5, 12.5）へ、撃つ人（自分では撃たない兵）に技を直に使わせる。
//   ふつうの弓・追いかける弾・連鎖・貫通・光線・跳ね返り：壁の体力が、壁を直に撃ったときと同じだけ減る（敵は無傷）。
//   体力の無い壁・味方の壁は何も受けない。持ち主を送っても止める物が無ければ何も変わらない。
//   Ex の山なりの範囲の弾は高い塔で止まった所で爆発し、手前の敵に当たる。原作式の矢の next_last（爆発）は壁の所で出る。
// 続き（爆風は壁を越えない・瓦礫の体力）：x=8 の列の壁の手前（7.2, 12.5）で爆発させ、手前の敵（6.5, 13.5）には当たり、
//   壁の向こうの敵（9.5, 12.5）には当たらない（範囲の当たり・巻き込み・物の爆発の当たり判定・原作式の爆発）。壁が無ければ両方に当たる。
//   長い壁の物（(8.5, 14.5)、持ち主は x=8 の列すべて）は、線が自分のマスで止まっても当たる。
//   瓦礫：壁の物を倒して rubble_hp を入れると、止められた弾が瓦礫を削り、0 になると弾が通る（6 種の弾・原作式の矢・山なりの弾の爆発）。
//   rubble_hp を入れなければ今までどおり止め続ける。変える前のコードで組むと（-DBEFORE_BLAST）、新しい欄を使わずに回す（前は NG）。
// 続き（CPU の弓が瓦礫を削って通す）：x=8 の列を1つの瓦礫（体力 100）にすると、CPU の Ex の弓は瓦礫の向こうの敵を撃って瓦礫を削り、
//   削りきってから当てる。線の通る敵がいればそちらが先。瓦礫の体力が無い・瓦礫の先にほかの壁がある・味方の瓦礫なら撃たない。
//   景観物への物の爆発（blast_reaches_point）は壁の向こうに届かない。
// 続き（瓦礫そのものを狙う）：瓦礫越しの敵が届かない所にいる・敵が探す距離の外にいる（部隊が攻める敵の隊長を見る）とき、
//   線を届く所の削れる瓦礫だけがふさぐなら、Ex のふつうの弓はその瓦礫を撃って削りきる（途中保存から読み戻しても続ける）。
//   体力の無い瓦礫・先にほかの壁・味方の瓦礫・攻めていない部隊・人が動かす陣営は撃たない。届かない瓦礫は届いてから撃つ。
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

// ---- 止められた弾が物に当たる・爆発する（#3117 の続き） ----
// 変える前のコードで組むと（-DBEFORE_STOP_HIT）、持ち主のマスを送らずに同じ試験を回す（前は NG になるのを見る用）。
static void send_owners(Battle &b, const std::vector<int> &owner) {
#ifdef BEFORE_STOP_HIT
	(void)b; (void)owner;
#else
	b.set_shot_owners(owner);
#endif
}

// 撃つ人（4.5, 12.5）は自分では撃たない兵で、kind の技を15刻みごとに直に使う（start_attack に技の型を渡す）。
//   wall：x=8 の列に止める物（高さ block）。structure：(8.5, 12.5) に体力 500 の動かない物（持ち主として送る）。
//   reference：止める物を置かず、壁の物を直に撃つ（ふつうに当てたときの1回の量）。
struct StopSetup {
	Kind kind = PLAIN;
	bool wall = true, structure = true, owners = true, reference = false, checkpoint = false;
	int block = 12, wall_team = 1;
};
struct StopRun { int wall_hits = 0, enemy_hits = 0, blocked = 0; float first_wall_hit = 0, wall_damage = 0, enemy_damage = 0; };

static UnitType shooter_type(Kind kind) {
	UnitType t; t.hp = 1000; t.atk = 50; t.reach = 12; t.ranged = true; t.cooldown = 0.5f;
	switch (kind) {
		case HOMING: t.homing.speed = 20; t.homing.distance = 15; break;
		case CHAIN: t.chain.speed = 20; t.chain.distance = 15; t.chain.hop_range = 3; break;
		case PIERCE: t.piercing.speed = 20; t.piercing.distance = 15; break;
		case BEAM: t.instant_beam.width = 0.4f; break;   // 細い光線（幅で壁の物の体の円に触れない）
		case RICOCHET: t.ricochet.speed = 20; t.ricochet.distance = 15; t.ricochet.max_bounces = 0; break;
		default: break;
	}
	return t;
}

static StopRun run_stop(const StopSetup &s) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	UnitType idle; idle.hp = 1000; idle.atk = 50; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
	UnitType wall; wall.hp = 500; wall.atk = 0; wall.def = 2; wall.speed = 0; wall.cooldown = 1000; wall.radius = 0.2f;
	const int ti = b.add_unit_type(idle), td = b.add_unit_type(dummy), tw = b.add_unit_type(wall);
	const int tk = b.add_unit_type(shooter_type(s.kind));
	b.begin(1);
	const int sc = b.add_squad(0, ti, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int se = b.add_squad(1, td, s.reference ? Vec2(12.5f, 20.5f) : Vec2(12.5f, 12.5f), Vec2(-1, 0));
	const int sw = s.structure ? b.add_squad(s.wall_team, tw, Vec2(8.5f, 12.5f), Vec2(-1, 0)) : -1;
	b.set_squad_hold(sc, true);
	b.set_squad_hold(se, true);
	if (sw >= 0) b.set_squad_hold(sw, true);
	b.finish_setup();
	const int shooter = b.squads[sc].leader, enemy = b.squads[se].leader, wall_id = sw >= 0 ? b.squads[sw].leader : -1;
	if (wall_id >= 0) b.set_unit_flags(wall_id, true, false);
	std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
	std::vector<int> owner(W * H, -1);
	for (int y = 0; y < H; y++) {
		if (s.wall && !s.reference) block[y * W + 8] = (uint8_t)s.block;
		owner[y * W + 8] = wall_id;
	}
	b.set_shot_grid(block, cover);
	if (s.owners && wall_id >= 0) send_owners(b, owner);
	StopRun r;
	const auto tally = [&]() {
		for (const Event &e : b.events) {
			if (e.type != EV_HIT || e.a != shooter) continue;
			if (e.b == wall_id && wall_id >= 0) {
				if (r.wall_hits++ == 0) r.first_wall_hit = e.value;
			}
			if (e.b == enemy) r.enemy_hits++;
		}
	};
	for (int i = 0; i < 60; i++) {
		if (i % 15 == 0 && i < 45) {
			// 刻みの外で直に使う：ふつうの弓はその場で当たり、光線はその場で当てる（step の頭で消えるため）
			b.events.clear();
			Unit &u = b.units[shooter];
			Unit &aim = b.units[s.reference ? wall_id : enemy];
			u.set_facing((aim.pos - u.pos).normalized());
			b.start_attack(u, &aim, aim.pos, 0, tk);
			if (!b.beams.empty()) b.resolve_instant_beams();
			tally();
		}
		if (s.checkpoint && i == 2) {   // 1発目が飛んでいる所で途中保存し、持ち主のマスを消してから読み戻す
			const std::vector<uint8_t> bytes = b.capture_checkpoint();
#ifndef BEFORE_STOP_HIT
			const std::vector<int> kept = b.shot_owner;
			b.set_shot_owners({});
#endif
			CHECK(b.restore_checkpoint(bytes.data(), bytes.size()), "止められる弾が飛んでいる所で途中保存を読み戻せる");
#ifndef BEFORE_STOP_HIT
			CHECK(!kept.empty() && b.shot_owner == kept, "途中保存に止められた弾が当たる物のマスが入っている");
#endif
		}
		b.step();
		tally();
	}
	if (wall_id >= 0) r.wall_damage = 500 - b.units[wall_id].hp;
	r.enemy_damage = 1000 - b.units[enemy].hp;
	r.blocked = b.shots_blocked;
	return r;
}

// Ex の山なりの範囲の弾（area_burst の arc_height）を、撃つ人（4.5, 12.5）から壁の向こう（12.5, 12.5）へ1発だけ直に置く。
//   x=8 の列に高さ block の物。手前の敵（7.4, 13.2）・向こうの敵（12.5, 12.5）・壁の物（8.5, 12.5、structure のとき）。
struct ArcStopRun { float near_damage = 0, far_damage = 0, wall_damage = 0, impact_x = -1; int blocked = 0; };
static ArcStopRun run_arc_stop(int block, bool structure) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	UnitType idle; idle.hp = 1000; idle.atk = 50; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
	UnitType wall; wall.hp = 500; wall.atk = 0; wall.def = 2; wall.speed = 0; wall.cooldown = 1000; wall.radius = 0.2f;
	UnitType arc = shooter_type(ARC); arc.area_burst.windup = 0.3; arc.area_burst.radius = 1.0f; arc.area_burst.arc_height = 4;
	const int ti = b.add_unit_type(idle), td = b.add_unit_type(dummy), tw = b.add_unit_type(wall), ta = b.add_unit_type(arc);
	b.begin(1);
	const int sc = b.add_squad(0, ti, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int sn = b.add_squad(1, td, Vec2(7.4f, 13.2f), Vec2(-1, 0));
	const int sf = b.add_squad(1, td, Vec2(12.5f, 12.5f), Vec2(-1, 0));
	const int sw = structure ? b.add_squad(1, tw, Vec2(8.5f, 12.5f), Vec2(-1, 0)) : -1;
	for (int sq : {sc, sn, sf, sw}) if (sq >= 0) b.set_squad_hold(sq, true);
	b.finish_setup();
	const int wall_id = sw >= 0 ? b.squads[sw].leader : -1;
	if (wall_id >= 0) b.set_unit_flags(wall_id, true, false);
	std::vector<uint8_t> grid(W * H, 0), cover(W * H, 0);
	std::vector<int> owner(W * H, -1);
	for (int y = 0; y < H; y++) { grid[y * W + 8] = (uint8_t)block; owner[y * W + 8] = wall_id; }
	b.set_shot_grid(grid, cover);
	if (wall_id >= 0) send_owners(b, owner);
	b.step();
	b.arcs.push_back({b.squads[sc].leader, ta, b.tick, b.tick + 1, Vec2(4.5f, 12.5f), Vec2(12.5f, 12.5f), 0, 0});
	ArcStopRun r;
	for (int i = 0; i < 3; i++) {
		b.step();
		for (const AreaImpact &m : b.impacts) if (m.area_caster == b.squads[sc].leader) r.impact_x = m.center.x;
	}
	r.near_damage = 1000 - b.units[b.squads[sn].leader].hp;
	r.far_damage = 1000 - b.units[b.squads[sf].leader].hp;
	if (wall_id >= 0) r.wall_damage = 500 - b.units[wall_id].hp;
	r.blocked = b.shots_blocked;
	return r;
}

// 原作式の矢（10 px/コマ）が、x=8 の列の壁（高さ 12）に止められる。矢の終わり（next_last）か当たり（next）で爆発（範囲 64px・bom）を出す。
//   手前の敵（7.2, 13.5）は矢の通り道から外れていて、爆発だけが届く。壁の物（8.5, 12.5、structure のとき）は体力 500。
struct ClassicStopRun { int casts = 0, near_hits = 0, far_hits = 0, wall_hits = 0, blocked = 0; float blast_x = -1; };
static ClassicStopRun run_classic_stop(bool on_end, bool structure) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;
	b.set_vt_rules(v);
	UnitType idle; idle.hp = 1000; idle.atk = 50; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	UnitType arrow = idle; arrow.ranged = true; arrow.reach = 12;
	UnitType wall = idle; wall.hp = 500; wall.atk = 0; wall.def = 2; wall.radius = 0.2f;
	const int ti = b.add_unit_type(idle), ta = b.add_unit_type(arrow), tw = b.add_unit_type(wall);
	ClassicPart blast; blast.func = CLASSIC_MISSILE; blast.has_str = true; blast.vt.str_type = VT_STR_ATTACK; blast.vt.str_pct = 100;
	blast.speed = 0; blast.range = 0; blast.w = 64; blast.h = 64; blast.bom = true; blast.time = 60; blast.damage = 0; blast.hard = 1000;   // 最初のコマに1回当たり、time まで残る
	const int pb = b.add_classic_part(blast);
	ClassicPart shot = classic_arrow(false);
	if (on_end) shot.next_last = true;   // 終わるとき（当たり・射程・止められた所）に爆発
	shot.next[CLASSIC_NEXT] = {pb};      // on_end でなければ、当たったときだけ爆発
	b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(shot)), 0, 320);
	b.begin(1);
	const int sc = b.add_squad(0, ti, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int sn = b.add_squad(1, ti, Vec2(7.2f, 13.5f), Vec2(-1, 0));
	const int sf = b.add_squad(1, ti, Vec2(12.5f, 12.5f), Vec2(-1, 0));
	const int sw = structure ? b.add_squad(1, tw, Vec2(8.5f, 12.5f), Vec2(-1, 0)) : -1;
	for (int sq : {sc, sn, sf, sw}) if (sq >= 0) b.set_squad_hold(sq, true);
	b.finish_setup();
	const int shooter = b.squads[sc].leader, near = b.squads[sn].leader, far = b.squads[sf].leader;
	const int wall_id = sw >= 0 ? b.squads[sw].leader : -1;
	if (wall_id >= 0) b.set_unit_flags(wall_id, true, false);
	std::vector<uint8_t> grid(W * H, 0), cover(W * H, 0);
	std::vector<int> owner(W * H, -1);
	for (int y = 0; y < H; y++) { grid[y * W + 8] = 12; owner[y * W + 8] = wall_id; }
	b.set_shot_grid(grid, cover);
	if (wall_id >= 0) send_owners(b, owner);
	ClassicStopRun r;
	for (int i = 0; i < 40; i++) {
		if (i == 0 && b.cast_classic(b.units[shooter], &b.units[far], Vec2(), b.types[ta])) r.casts++;
		b.step();
		for (const ClassicShot &c : b.classic.shots) if (c.part == pb && r.blast_x < 0) r.blast_x = c.pos.x / 32.0f;
		for (const Event &e : b.events) {
			if (e.type != EV_HIT || e.a != shooter) continue;
			if (e.b == near) r.near_hits++;
			if (e.b == far) r.far_hits++;
			if (e.b == wall_id && wall_id >= 0) r.wall_hits++;
		}
	}
	r.blocked = b.shots_blocked;
	return r;
}


static void check_stopped_hits() {
	char msg[260];
	const char *names[] = {"ふつうの弓", "追いかける弾", "連鎖の弾", "貫通の弾", "光線", "跳ね返りの弾"};
	for (int k = PLAIN; k <= RICOCHET; k++) {
		StopSetup hit; hit.kind = (Kind)k;
		StopSetup ref = hit; ref.reference = true;
		StopSetup bare = hit; bare.structure = false;
		const StopRun h = run_stop(hit), f = run_stop(ref), n = run_stop(bare);
		std::snprintf(msg, sizeof msg, "%s：壁を直に撃つと1回 %.2f（%d 回）", names[k - PLAIN], f.first_wall_hit, f.wall_hits);
		CHECK(f.wall_hits > 0 && f.first_wall_hit > 0, msg);
		std::snprintf(msg, sizeof msg, "%s：体力のある壁に止められた弾は壁に当たる（%d 回・1回 %.2f・減った体力 %.2f・敵 %.2f・止められた弾 %d）",
				names[k - PLAIN], h.wall_hits, h.first_wall_hit, h.wall_damage, h.enemy_damage, h.blocked);
		CHECK(h.wall_hits == 3 && h.blocked == 3 && std::fabs(h.first_wall_hit - f.first_wall_hit) < 1e-4f
				&& std::fabs(h.wall_damage - 3 * f.first_wall_hit) < 1e-3f && h.enemy_damage == 0, msg);
		std::snprintf(msg, sizeof msg, "%s：体力の無い壁は何も受けず、敵にも当たらない（当たり %d・止められた弾 %d）", names[k - PLAIN],
				n.enemy_hits, n.blocked);
		CHECK(n.enemy_hits == 0 && n.enemy_damage == 0 && n.blocked == 3, msg);
	}
	// 味方の壁には当たらない（味方の物には friendly_fire が無ければ当たらないのと同じ）
	StopSetup own; own.wall_team = 0;
	const StopRun o = run_stop(own);
	std::snprintf(msg, sizeof msg, "味方の壁に止められた矢は壁に当たらない（%d 回・止められた弾 %d）", o.wall_hits, o.blocked);
	CHECK(o.wall_hits == 0 && o.wall_damage == 0 && o.blocked == 3, msg);
	// 持ち主だけ送って止める物が無ければ、今までどおり敵に当たり、壁の物は何も受けない
	StopSetup open; open.wall = false;
	StopSetup plain_open = open; plain_open.owners = false;
	const StopRun a = run_stop(open), z = run_stop(plain_open);
	std::snprintf(msg, sizeof msg, "止める物が無ければ持ち主を送っても何も変わらない（敵 %.2f／%.2f・壁 %d 回）", a.enemy_damage, z.enemy_damage, a.wall_hits);
	CHECK(a.enemy_damage > 0 && a.enemy_damage == z.enemy_damage && a.wall_hits == 0 && a.blocked == 0, msg);
	// 追いかける弾が飛んでいる所で途中保存から読み戻しても、壁に当たる
	StopSetup saved; saved.kind = HOMING; saved.checkpoint = true;
	const StopRun c = run_stop(saved);
	std::snprintf(msg, sizeof msg, "追いかける弾：途中保存から読み戻しても壁に当たる（%d 回）", c.wall_hits);
	CHECK(c.wall_hits == 3 && c.enemy_damage == 0, msg);

	// Ex の山なりの範囲の弾：高い塔（25）で止まった所で爆発し、手前の敵と塔に当たる。向こうの敵には当たらない
	const ArcStopRun t = run_arc_stop(25, true), tb = run_arc_stop(25, false), low = run_arc_stop(12, true);
	std::snprintf(msg, sizeof msg, "山なりの範囲の弾：塔で止まった所（x=%.2f）で爆発し、手前の敵（%.1f）と塔（%.1f）に当たる（向こう %.1f）",
			t.impact_x, t.near_damage, t.wall_damage, t.far_damage);
	CHECK(t.blocked == 1 && t.impact_x > 7.5f && t.impact_x < 8.0f && t.near_damage > 0 && t.wall_damage > 0 && t.far_damage == 0, msg);
	std::snprintf(msg, sizeof msg, "山なりの範囲の弾：体力の無い塔でも爆発して手前の敵に当たる（%.1f）", tb.near_damage);
	CHECK(tb.blocked == 1 && tb.near_damage > 0 && tb.far_damage == 0, msg);
	std::snprintf(msg, sizeof msg, "山なりの範囲の弾：低い壁（12）は越えて向こうに着弾する（向こう %.1f・手前 %.1f・壁 %.1f）",
			low.far_damage, low.near_damage, low.wall_damage);
	CHECK(low.blocked == 0 && low.far_damage > 0 && low.near_damage == 0 && low.wall_damage == 0, msg);

	// 原作式の矢：壁に止められた所で終わり、next_last の爆発を壁の手前に出す。矢は体力のある壁に当たる
	const ClassicStopRun e = run_classic_stop(true, true), eb = run_classic_stop(true, false), hn = run_classic_stop(false, true);
	std::snprintf(msg, sizeof msg, "原作式の爆発する矢：壁の所（x=%.2f）で爆発し、手前の敵（%d）と壁（%d）に当たる（向こう %d・止められた弾 %d）",
			e.blast_x, e.near_hits, e.wall_hits, e.far_hits, e.blocked);
	CHECK(e.casts == 1 && e.blocked == 1 && e.blast_x > 7.5f && e.blast_x < 8.0f && e.near_hits == 1 && e.wall_hits >= 2
			&& e.far_hits == 0, msg);
	std::snprintf(msg, sizeof msg, "原作式の爆発する矢：体力の無い壁でも壁の所（x=%.2f）で爆発する（手前 %d・向こう %d）", eb.blast_x, eb.near_hits, eb.far_hits);
	CHECK(eb.blocked == 1 && eb.blast_x > 7.5f && eb.blast_x < 8.0f && eb.near_hits == 1 && eb.far_hits == 0, msg);
	std::snprintf(msg, sizeof msg, "原作式の当たったときだけ爆発する矢：壁に当たった所（x=%.2f）で爆発する（手前 %d・壁 %d）", hn.blast_x, hn.near_hits, hn.wall_hits);
	CHECK(hn.blocked == 1 && hn.blast_x > 7.5f && hn.blast_x < 8.0f && hn.near_hits == 1 && hn.wall_hits >= 2 && hn.far_hits == 0, msg);
}


// ---- 爆風は壁を越えない・瓦礫の体力（#3117 の続き） ----
// 撃つ人（3.5, 12.5）・手前の敵（6.5, 13.5）・壁の向こうの敵（9.5, 12.5）・長い壁の物（8.5, 14.5、long_wall のとき）。
//   中心（7.2, 12.5）・半径 2.6 で爆発させる。kind：0＝範囲の当たり（resolve_area_impact）、1＝巻き込み（area_victims）、
//   2＝物の爆発の当たり判定（break_blast と同じ円の hazard、walls）。
struct BlastRun { float front = 0, behind = 0, wall = 0; std::vector<int> victims; };
static BlastRun run_blast(int kind, bool wall, bool long_wall, bool walls_flag = true) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	UnitType idle; idle.hp = 1000; idle.atk = 50; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
	UnitType wt; wt.hp = 500; wt.atk = 0; wt.def = 2; wt.speed = 0; wt.cooldown = 1000; wt.radius = 0.2f;
	const int ti = b.add_unit_type(idle), td = b.add_unit_type(dummy), tw = b.add_unit_type(wt);
	b.begin(1);
	const int sc = b.add_squad(0, ti, Vec2(3.5f, 12.5f), Vec2(1, 0));
	const int sf = b.add_squad(1, td, Vec2(6.5f, 13.5f), Vec2(-1, 0));
	const int sb = b.add_squad(1, td, Vec2(9.5f, 12.5f), Vec2(-1, 0));
	const int sw = long_wall ? b.add_squad(1, tw, Vec2(8.5f, 14.5f), Vec2(-1, 0)) : -1;
	for (int sq : {sc, sf, sb, sw}) if (sq >= 0) b.set_squad_hold(sq, true);
	b.finish_setup();
	const int wall_id = sw >= 0 ? b.squads[sw].leader : -1;
	if (wall_id >= 0) b.set_unit_flags(wall_id, true, false);
	std::vector<uint8_t> grid(W * H, 0), cover(W * H, 0);
	std::vector<int> owner(W * H, -1);
	for (int y = 0; y < H; y++) { if (wall) grid[y * W + 8] = 12; owner[y * W + 8] = wall_id; }
	b.set_shot_grid(grid, cover);
	if (wall_id >= 0) send_owners(b, owner);
	const Vec2 center(7.2f, 12.5f);
	Unit &source = b.units[b.squads[sc].leader];
	BlastRun r;
	if (kind == 0) {
		b.resolve_area_impact(source, -1, center, 2.6f);
	} else if (kind == 1) {
		b.area_victims(source, center, 2.6f, -1, r.victims, -1);
	} else {
		Hazard h; h.shape = HAZARD_CIRCLE; h.cx = center.x; h.cy = center.y; h.r = 3.0f; h.t0 = b.tick; h.t1 = b.tick + 3; h.dps = 300;
#ifndef BEFORE_BLAST
		h.walls = walls_flag;
#else
		(void)walls_flag;
#endif
		b.add_hazard(h);
		for (int i = 0; i < 3; i++) b.step();
	}
	r.front = 1000 - b.units[b.squads[sf].leader].hp;
	r.behind = 1000 - b.units[b.squads[sb].leader].hp;
	if (wall_id >= 0) r.wall = 500 - b.units[wall_id].hp;
	return r;
}

// 原作式の爆発（矢が壁で止まって next_last で出る 64px の爆発）が、壁のすぐ向こうの敵（9.4, 12.5。体の円が爆発の四角に触れる）に
//   当たらないか。壁は体力の無い物（高さ 12）。手前の敵（7.2, 13.5）には当たる。
struct ClassicBlastRun { int near_hits = 0, behind_hits = 0; };
static ClassicBlastRun run_classic_blast() {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;
	b.set_vt_rules(v);
	UnitType idle; idle.hp = 1000; idle.atk = 50; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	UnitType arrow = idle; arrow.ranged = true; arrow.reach = 12;
	const int ti = b.add_unit_type(idle), ta = b.add_unit_type(arrow);
	ClassicPart blast; blast.func = CLASSIC_MISSILE; blast.has_str = true; blast.vt.str_type = VT_STR_ATTACK; blast.vt.str_pct = 100;
	blast.speed = 0; blast.range = 0; blast.w = 64; blast.h = 64; blast.bom = true; blast.time = 60; blast.damage = 0; blast.hard = 1000;
	const int pb = b.add_classic_part(blast);
	ClassicPart shot = classic_arrow(false);
	shot.next_last = true;
	shot.next[CLASSIC_NEXT] = {pb};
	b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(shot)), 0, 320);
	b.begin(1);
	const int sc = b.add_squad(0, ti, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int sn = b.add_squad(1, ti, Vec2(7.2f, 13.5f), Vec2(-1, 0));
	const int sb = b.add_squad(1, ti, Vec2(9.4f, 12.5f), Vec2(-1, 0));
	const int sf = b.add_squad(1, ti, Vec2(12.5f, 12.5f), Vec2(-1, 0));
	for (int sq : {sc, sn, sb, sf}) b.set_squad_hold(sq, true);
	b.finish_setup();
	const int shooter = b.squads[sc].leader, near = b.squads[sn].leader, behind = b.squads[sb].leader, far = b.squads[sf].leader;
	std::vector<uint8_t> grid(W * H, 0), cover(W * H, 0);
	for (int y = 0; y < H; y++) grid[y * W + 8] = 12;
	b.set_shot_grid(grid, cover);
	ClassicBlastRun r;
	for (int i = 0; i < 40; i++) {
		if (i == 0) b.cast_classic(b.units[shooter], &b.units[far], Vec2(), b.types[ta]);
		b.step();
		for (const Event &e : b.events) {
			if (e.type != EV_HIT || e.a != shooter) continue;
			if (e.b == near) r.near_hits++;
			if (e.b == behind) r.behind_hits++;
		}
	}
	return r;
}

#ifdef BEFORE_BLAST
#define CHECK_BLAST(c, msg) do { std::printf("前 %s\n", msg); if (!(c)) fails++; } while (0)
#else
#define CHECK_BLAST(c, msg) CHECK(c, msg)
#endif

static void check_blasts() {
	char msg[260];
	const char *names[] = {"範囲の当たり", "巻き込み（area_victims）", "物の爆発の当たり判定"};
	for (int k = 0; k < 3; k++) {
		const BlastRun open = run_blast(k, false, false), wall = run_blast(k, true, false);
		if (k == 1) {
			const bool open_both = open.victims.size() == 2, wall_front = wall.victims.size() == 1;
			std::snprintf(msg, sizeof msg, "%s：壁が無ければ手前と向こうの2人（%d 人）", names[k], (int)open.victims.size());
			CHECK(open_both, msg);
			std::snprintf(msg, sizeof msg, "%s：壁の手前の爆発は壁の向こうの敵を外す（%d 人）", names[k], (int)wall.victims.size());
			CHECK_BLAST(wall_front, msg);
			continue;
		}
		std::snprintf(msg, sizeof msg, "%s：壁が無ければ手前（%.1f）と向こう（%.1f）の両方に当たる", names[k], open.front, open.behind);
		CHECK(open.front > 0 && open.behind > 0 && open.front == open.behind, msg);
		std::snprintf(msg, sizeof msg, "%s：壁の手前の爆発は手前（%.1f）に当たり、壁の向こう（%.1f）には当たらない", names[k], wall.front, wall.behind);
		CHECK_BLAST(wall.front == open.front && wall.behind == 0, msg);
	}
	const BlastRun lw = run_blast(0, true, true);
	std::snprintf(msg, sizeof msg, "長い壁の物は、爆風の線が自分のマスで止まっても当たる（壁 %.1f・向こう %.1f）", lw.wall, lw.behind);
	CHECK(lw.wall > 0 && lw.behind == 0 && lw.front > 0, msg);
	const BlastRun hz = run_blast(2, true, false, false);
	std::snprintf(msg, sizeof msg, "印（walls）の無い当たり判定（ギミックの hazard）は今までどおり壁を越える（向こう %.1f）", hz.behind);
	CHECK(hz.behind > 0, msg);
	const ClassicBlastRun c = run_classic_blast();
	std::snprintf(msg, sizeof msg, "原作式の爆発：壁の手前の敵に当たり（%d）、壁のすぐ向こうの敵には当たらない（%d）", c.near_hits, c.behind_hits);
	CHECK_BLAST(c.near_hits >= 1 && c.behind_hits == 0, msg);
}

// 瓦礫：run_stop と同じ並びで、壁の物（(8.5, 12.5)、体力 500）を始めに倒し、rubble_hp（守り armor）を入れる（rubble < 0 なら入れない）。
//   撃つ人は 15 刻みごとに kind の技を直に使う（3 回）。止められた弾が瓦礫を削り、0 になったら向こうの敵に当たる。
struct RubbleRun { int enemy_hits = 0, blocked = 0; float left = -1; bool cleared_cells = false, checkpoint_ok = true; };
static RubbleRun run_rubble(Kind kind, float rubble, float armor, bool checkpoint = false) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	const bool classic = kind == CLASSIC;
	if (classic) { Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f; b.set_vt_rules(v); }
	UnitType idle; idle.hp = 1000; idle.atk = 50; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
	UnitType wt; wt.hp = 500; wt.atk = 0; wt.def = 2; wt.speed = 0; wt.cooldown = 1000; wt.radius = 0.2f;
	UnitType arrow = idle; arrow.ranged = true; arrow.reach = 12;
	const int ti = b.add_unit_type(idle), td = b.add_unit_type(dummy), tw = b.add_unit_type(wt);
	const int tk = classic ? b.add_unit_type(arrow) : b.add_unit_type(shooter_type(kind));
	if (classic) b.set_unit_type_classic_skill(tk, b.add_classic_skill(b.add_classic_part(classic_arrow(false))), 0, 320);
	b.begin(1);
	const int sc = b.add_squad(0, ti, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int se = b.add_squad(1, td, Vec2(12.5f, 12.5f), Vec2(-1, 0));
	const int sw = b.add_squad(1, tw, Vec2(8.5f, 12.5f), Vec2(-1, 0));
	for (int sq : {sc, se, sw}) b.set_squad_hold(sq, true);
	b.finish_setup();
	const int shooter = b.squads[sc].leader, enemy = b.squads[se].leader, wall_id = b.squads[sw].leader;
	b.set_unit_flags(wall_id, true, false);
	std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
	std::vector<int> owner(W * H, -1);
	for (int y = 0; y < H; y++) { block[y * W + 8] = 12; owner[y * W + 8] = wall_id; }
	b.set_shot_grid(block, cover);
	b.set_shot_owners(owner);
	b.kill(b.units[wall_id]);   // 壊れた後も弾を止める瓦礫
#ifndef BEFORE_BLAST
	if (rubble >= 0) b.set_rubble(wall_id, rubble, armor);
#else
	(void)rubble; (void)armor;
#endif
	RubbleRun r;
	if (checkpoint) {
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
#ifndef BEFORE_BLAST
		const std::vector<float> kept = b.rubble_hp;
		b.rubble_hp.assign(b.rubble_hp.size(), -1.0f);
		r.checkpoint_ok = b.restore_checkpoint(bytes.data(), bytes.size()) && !kept.empty() && b.rubble_hp == kept;
#else
		r.checkpoint_ok = false;
#endif
	}
	const auto tally = [&]() {
		for (const Event &e : b.events) if (e.type == EV_HIT && e.a == shooter && e.b == enemy) r.enemy_hits++;
	};
	for (int i = 0; i < 60; i++) {
		if (i % 15 == 0 && i < 45) {
			b.events.clear();
			Unit &u = b.units[shooter];
			Unit &aim = b.units[enemy];
			u.set_facing((aim.pos - u.pos).normalized());
			if (classic) b.cast_classic(u, &aim, Vec2(), b.types[tk]);
			else b.start_attack(u, &aim, aim.pos, 0, tk);
			if (!b.beams.empty()) b.resolve_instant_beams();
			tally();
		}
		b.step();
		tally();
	}
	r.blocked = b.shots_blocked;
#ifndef BEFORE_BLAST
	r.left = b.rubble_left(wall_id);
#endif
	r.cleared_cells = b.shot_block[12 * W + 8] == 0;
	return r;
}

// 山なりの範囲の弾が高い瓦礫（高さ 25、体力のある瓦礫）に止められて爆発すると、その瓦礫も削れる。
static float run_arc_rubble() {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	UnitType idle; idle.hp = 1000; idle.atk = 50; idle.reach = 0.3f; idle.speed = 0; idle.cooldown = 1000;
	UnitType wt; wt.hp = 500; wt.atk = 0; wt.def = 2; wt.speed = 0; wt.cooldown = 1000; wt.radius = 0.2f;
	UnitType arc = shooter_type(ARC); arc.area_burst.windup = 0.3; arc.area_burst.radius = 1.0f; arc.area_burst.arc_height = 4;
	const int ti = b.add_unit_type(idle), tw = b.add_unit_type(wt), ta = b.add_unit_type(arc);
	b.begin(1);
	const int sc = b.add_squad(0, ti, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int sf = b.add_squad(1, ti, Vec2(12.5f, 12.5f), Vec2(-1, 0));
	const int sw = b.add_squad(1, tw, Vec2(8.5f, 4.5f), Vec2(-1, 0));   // 物の点は離れた所（長い瓦礫）
	for (int sq : {sc, sf, sw}) b.set_squad_hold(sq, true);
	b.finish_setup();
	const int wall_id = b.squads[sw].leader;
	b.set_unit_flags(wall_id, true, false);
	std::vector<uint8_t> grid(W * H, 0), cover(W * H, 0);
	std::vector<int> owner(W * H, -1);
	for (int y = 0; y < H; y++) { grid[y * W + 8] = 25; owner[y * W + 8] = wall_id; }
	b.set_shot_grid(grid, cover);
	b.set_shot_owners(owner);
	b.kill(b.units[wall_id]);
#ifndef BEFORE_BLAST
	b.set_rubble(wall_id, 1000, 0);
#endif
	b.step();
	b.arcs.push_back({b.squads[sc].leader, ta, b.tick, b.tick + 1, Vec2(4.5f, 12.5f), Vec2(12.5f, 12.5f), 0, 0});
	for (int i = 0; i < 3; i++) b.step();
#ifndef BEFORE_BLAST
	return b.rubble_left(wall_id);
#else
	return 1000;
#endif
}

static void check_rubble() {
	char msg[260];
	const char *names[] = {"ふつうの弓", "追いかける弾", "連鎖の弾", "貫通の弾", "光線", "跳ね返りの弾"};
	for (int k = PLAIN; k <= RICOCHET; k++) {
		// 1回 50（攻撃 50 − 守り 0）。体力 100 の瓦礫は2発で削れきり、3発目は向こうの敵に当たる
		const RubbleRun w = run_rubble((Kind)k, 100, 0), keep = run_rubble((Kind)k, -1, 0);
		std::snprintf(msg, sizeof msg, "%s：体力 100 の瓦礫は2発止めて削れきり、3発目が通る（止められた弾 %d・敵に %d 回・残り %.1f）",
				names[k - PLAIN], w.blocked, w.enemy_hits, w.left);
		CHECK_BLAST(w.blocked == 2 && w.enemy_hits == 1 && w.left == 0 && w.cleared_cells, msg);
		std::snprintf(msg, sizeof msg, "%s：rubble_hp の無い瓦礫は今までどおり止め続ける（止められた弾 %d・敵に %d 回）",
				names[k - PLAIN], keep.blocked, keep.enemy_hits);
		CHECK(keep.blocked == 3 && keep.enemy_hits == 0 && !keep.cleared_cells, msg);
	}
	// 守り（armor 30）があれば1回 20：体力 100 は3発でも残る（40）
	const RubbleRun guard = run_rubble(PLAIN, 100, 30);
	std::snprintf(msg, sizeof msg, "瓦礫の守り 30 で1回 20 ずつ（残り %.1f・止められた弾 %d）", guard.left, guard.blocked);
	CHECK_BLAST(guard.left == 40 && guard.blocked == 3 && guard.enemy_hits == 0, msg);
	const RubbleRun cl = run_rubble(CLASSIC, 1, 0);
	std::snprintf(msg, sizeof msg, "原作式の矢：体力 1 の瓦礫は1発で削れ、次の矢は通る（止められた弾 %d・敵に %d 回）", cl.blocked, cl.enemy_hits);
	CHECK_BLAST(cl.blocked == 1 && cl.enemy_hits == 2 && cl.left == 0, msg);
	const RubbleRun cp = run_rubble(PLAIN, 100, 0, true);
	CHECK_BLAST(cp.checkpoint_ok && cp.blocked == 2 && cp.enemy_hits == 1, "瓦礫の体力は途中保存に入り、読み戻しても同じに削れる");
	const float arc_left = run_arc_rubble();
	std::snprintf(msg, sizeof msg, "山なりの範囲の弾は高い瓦礫に止められて爆発し、その瓦礫も削る（残り %.1f）", arc_left);
	CHECK_BLAST(arc_left == 950, msg);
}

// ---- CPU の弓が瓦礫を削って通す・景観物への爆風（#3117 の続き） ----
// run_aim と同じ並び（撃つ人（4.5, 12.5）・壁の向こうの近い敵（12.5, 12.5）・線の通る遠い敵（4.5, 21.5））で、
//   x=8 の列すべてを1つの壁の物（(8.5, 12.5)、持ち主は列すべて）にして始めに倒し、rubble_hp を入れる（rubble < 0 なら入れない）。
//   second_wall：x=10 の列に体力の無い壁（高さ 12）も置く。wall_team：壁の物の陣営（0 なら撃つ人の味方の瓦礫）。
//   撃つ人は CPU の Ex の弓（その場で止まる部隊。狙いは choose_target）。
struct AimRubbleSetup {
	float rubble = 100; bool far_enemy = false, second_wall = false; int wall_team = 1, ticks = 150;
	// 瓦礫そのものを狙う試験：敵の x（12.5 なら瓦礫の向こうの近い敵）、撃つ人の部隊がその場で止まるか、陣営 0 を CPU が動かすか、弓の届く距離
	float enemy_x = 12.5f; bool hold = true, cpu = true; float reach = 10; int casts = 0;
};
struct AimRubbleRun { float near_damage = 0, far_damage = 0, left = -1, first_cast_x = -1; int blocked = 0, casts = 0; bool cleared_cells = false, checkpoint_ok = false; };
static AimRubbleRun run_aim_rubble(const AimRubbleSetup &s) {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	for (int y = 0; y < H; y++) walk[y * W + 8] = 0;
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0;
	b.auto_team[0] = s.cpu;
	UnitType caster; caster.hp = 1000; caster.atk = 50; caster.reach = s.reach; caster.ranged = true; caster.cooldown = 0.5f; caster.speed = 2.0f;
	caster.notify_cast = true;
	UnitType dummy; dummy.hp = 1000; dummy.atk = 0; dummy.speed = 0; dummy.cooldown = 100;
	UnitType wt; wt.hp = 500; wt.atk = 0; wt.def = 2; wt.speed = 0; wt.cooldown = 1000; wt.radius = 0.2f;
	const int tc = b.add_unit_type(caster), td = b.add_unit_type(dummy), tw = b.add_unit_type(wt);
	b.begin(1);
	const int sc = b.add_squad(0, tc, Vec2(4.5f, 12.5f), Vec2(1, 0));
	const int sn = b.add_squad(1, td, Vec2(s.enemy_x, 12.5f), Vec2(-1, 0));
	const int sf = s.far_enemy ? b.add_squad(1, td, Vec2(4.5f, 21.5f), Vec2(0, -1)) : -1;
	const int sw = b.add_squad(s.wall_team, tw, Vec2(8.5f, 12.5f), Vec2(-1, 0));
	for (int sq : {sc, sn, sf, sw}) if (sq >= 0) b.set_squad_hold(sq, sq != sc || s.hold);
	b.finish_setup();
	const int near = b.squads[sn].leader, wall_id = b.squads[sw].leader;
	b.set_unit_flags(wall_id, true, false);
	std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
	std::vector<int> owner(W * H, -1);
	for (int y = 0; y < H; y++) {
		block[y * W + 8] = 12;
		owner[y * W + 8] = wall_id;
		if (s.second_wall) block[y * W + 10] = 12;
	}
	b.set_shot_grid(block, cover);
	b.set_shot_owners(owner);
	b.kill(b.units[wall_id]);   // 壊れた後も弾を止める瓦礫
	if (s.rubble >= 0) b.set_rubble(wall_id, s.rubble, 0);
	AimRubbleRun r;
	const int shooter = b.squads[sc].leader;
	for (int i = 0; i < s.ticks; i++) {
		b.step();
		for (const Event &e : b.events) {
			if (e.type != EV_CAST || e.a != shooter) continue;
			if (r.casts++ == 0) r.first_cast_x = b.units[shooter].pos.x;
		}
		if (i == s.ticks / 2 && s.casts < 0) {   // 途中保存して読み戻しても、瓦礫を狙ったまま続ける
			const std::vector<uint8_t> bytes = b.capture_checkpoint();
			r.checkpoint_ok = b.restore_checkpoint(bytes.data(), bytes.size());
		}
	}
	r.near_damage = 1000 - b.units[near].hp;
	if (sf >= 0) r.far_damage = 1000 - b.units[b.squads[sf].leader].hp;
	r.left = b.rubble_left(wall_id);
	r.blocked = b.shots_blocked;
	r.cleared_cells = b.shot_block[12 * W + 8] == 0;
	return r;
}

static void check_aim_rubble() {
	char msg[260];
	AimRubbleSetup wear;
	const AimRubbleRun a = run_aim_rubble(wear);
	std::snprintf(msg, sizeof msg, "CPU の弓は削れる瓦礫の向こうの敵を撃ち、瓦礫を削りきってから当てる（止められた弾 %d・残り %.1f・敵へ %.0f）",
			a.blocked, a.left, a.near_damage);
	CHECK(a.blocked == 2 && a.left == 0 && a.cleared_cells && a.near_damage > 0, msg);
	AimRubbleSetup keep = wear; keep.rubble = -1;
	const AimRubbleRun k = run_aim_rubble(keep);
	std::snprintf(msg, sizeof msg, "瓦礫の体力の無い壁の向こうは今までどおり撃たない（止められた弾 %d・敵へ %.0f）", k.blocked, k.near_damage);
	CHECK(k.blocked == 0 && k.near_damage == 0, msg);
	AimRubbleSetup ranked = wear; ranked.far_enemy = true;
	const AimRubbleRun f = run_aim_rubble(ranked);
	std::snprintf(msg, sizeof msg, "線の通る敵がいれば、瓦礫越しの近い敵より先にそちらを撃つ（遠 %.0f・近 %.0f・瓦礫の残り %.1f・止められた弾 %d）",
			f.far_damage, f.near_damage, f.left, f.blocked);
	CHECK(f.far_damage > 0 && f.near_damage == 0 && f.left == 100 && f.blocked == 0, msg);
	AimRubbleSetup behind = wear; behind.second_wall = true;
	const AimRubbleRun w2 = run_aim_rubble(behind);
	std::snprintf(msg, sizeof msg, "瓦礫の先に体力の無い壁もあれば撃たない（止められた弾 %d・瓦礫の残り %.1f）", w2.blocked, w2.left);
	CHECK(w2.blocked == 0 && w2.left == 100 && w2.near_damage == 0, msg);
	AimRubbleSetup own = wear; own.wall_team = 0;
	const AimRubbleRun o = run_aim_rubble(own);
	std::snprintf(msg, sizeof msg, "味方の瓦礫は削れない（friendly_fire なし）ので撃たない（止められた弾 %d・瓦礫の残り %.1f）", o.blocked, o.left);
	CHECK(o.blocked == 0 && o.left == 100 && o.near_damage == 0, msg);
}

// 瓦礫そのものを狙う：敵（20.5, 12.5）は弓の探す距離（engage_radius 5＋届く距離 10）の端で届かない。(23.5, 12.5) なら探す距離の外。
//   撃つ人の部隊は CPU が攻めて行く。x=8 の列の瓦礫は、撃つ人から届く所で、敵への線をふさぐ。
static void check_aim_rubble_itself() {
	char msg[260];
	AimRubbleSetup wear; wear.enemy_x = 20.5f; wear.hold = false;
	const AimRubbleRun a = run_aim_rubble(wear);
	std::snprintf(msg, sizeof msg, "CPU の弓は、瓦礫越しの敵が届かない所なら瓦礫そのものを撃って削りきる（止められた弾 %d・残り %.1f・技 %d 回）",
			a.blocked, a.left, a.casts);
	CHECK(a.blocked >= 2 && a.casts == a.blocked && a.left == 0 && a.cleared_cells && a.near_damage == 0, msg);
	AimRubbleSetup farther = wear; farther.enemy_x = 23.5f;
	const AimRubbleRun fa = run_aim_rubble(farther);
	std::snprintf(msg, sizeof msg, "敵が探す距離の外でも、攻める敵の隊長への線をふさぐ瓦礫を撃って削りきる（止められた弾 %d・残り %.1f）", fa.blocked, fa.left);
	CHECK(fa.blocked >= 2 && fa.left == 0, msg);
	AimRubbleSetup saved = wear; saved.casts = -1; saved.ticks = 80;
	const AimRubbleRun cp = run_aim_rubble(saved);
	std::snprintf(msg, sizeof msg, "途中保存を読み戻しても瓦礫を撃ち続ける（読み戻し %s・技 %d 回・残り %.1f）",
			cp.checkpoint_ok ? "ok" : "NG", cp.casts, cp.left);
	CHECK(cp.checkpoint_ok && cp.left == 0, msg);
	struct Case { const char *what; AimRubbleSetup s; };
	std::vector<Case> none;
	{ AimRubbleSetup c = wear; c.rubble = -1; none.push_back({"体力の無い瓦礫", c}); }
	{ AimRubbleSetup c = wear; c.second_wall = true; none.push_back({"瓦礫の先に体力の無い壁もある", c}); }
	{ AimRubbleSetup c = wear; c.wall_team = 0; none.push_back({"味方の瓦礫", c}); }
	{ AimRubbleSetup c = wear; c.hold = true; none.push_back({"その場で止まる部隊（攻める敵がいない）", c}); }
	{ AimRubbleSetup c = wear; c.cpu = false; none.push_back({"人が動かす陣営", c}); }
	for (const Case &c : none) {
		const AimRubbleRun n = run_aim_rubble(c.s);
		std::snprintf(msg, sizeof msg, "%s は撃たない（止められた弾 %d・残り %.1f・技 %d 回）", c.what, n.blocked, n.left, n.casts);
		CHECK(n.blocked == 0 && n.casts == 0 && (c.s.rubble < 0 || n.left == 100), msg);
	}
	AimRubbleSetup shortbow = wear; shortbow.reach = 2;
	const AimRubbleRun sb = run_aim_rubble(shortbow);
	std::snprintf(msg, sizeof msg, "届かない瓦礫は撃たず、部隊と進んで届いてから撃つ（初めて撃った所 x=%.2f・瓦礫の列 x=8・残り %.1f）",
			sb.first_cast_x, sb.left);
	CHECK(sb.casts > 0 && sb.first_cast_x >= 8.0f - 2.0f - 0.5f && sb.left < 100, msg);
	AimRubbleSetup near = wear; near.enemy_x = 12.5f;
	const AimRubbleRun k = run_aim_rubble(near);
	std::snprintf(msg, sizeof msg, "瓦礫越しの敵が探す距離の中なら今までどおりその敵を撃つ（止められた弾 %d・残り %.1f・敵へ %.0f）",
			k.blocked, k.left, k.near_damage);
	CHECK(k.blocked == 2 && k.left == 0 && k.near_damage > 0, msg);
}

// 景観物への物の爆発（scenery.gd の add_hazard が使う blast_reaches_point）：壁の手前の点には届き、壁の向こうの点には届かない。
static void check_blast_point() {
	Battle b; const int W = 24, H = 24;
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	const Vec2 center(7.2f, 12.5f), front(6.5f, 13.5f), behind(9.5f, 12.5f);
	CHECK(b.blast_reaches_point(center, behind), "止める物の無い地図では景観物にいつも届く");
	std::vector<uint8_t> block(W * H, 0), cover(W * H, 0);
	for (int y = 0; y < H; y++) block[y * W + 8] = 12;
	b.set_shot_grid(block, cover);
	CHECK(b.blast_reaches_point(center, front) && !b.blast_reaches_point(center, behind), "壁の手前の景観物には届き、壁の向こうには届かない");
	CHECK(b.blast_reaches_point(center, Vec2(7.8f, 12.2f)), "同じマスの景観物には届く");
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
	check_stopped_hits();
	check_blasts();
	check_rubble();
	check_aim_rubble();
	check_aim_rubble_itself();
	check_blast_point();
	std::printf(fails ? "FAIL\n" : "ok 全部\n");
	return fails;
}
