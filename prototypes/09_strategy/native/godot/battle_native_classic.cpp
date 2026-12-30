// つなぎ役：原作式の技（部品の木・技・弾の見た目と位置）を C++ と受け渡す。
// 技の欄（辞書）から C++ の部品へ直すのは classic_part_from。欄を足すときはここと scripts/classic_skill.gd の FIELDS。
// 全体の地図：docs/battle-code-map.md
#include "battle_native.h"
#include "../core/classic_visual.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace godot;

// 番号ごとの呼び出し元。始めからいた兵は -1。
// 原作式の技で呼ばれたユニットの強さ（%、#1583）。ユニットの番号の順。原作式の召喚でないユニットは −1。
PackedFloat32Array BattleNative::get_classic_summon_levels() const {
	PackedFloat32Array result;
	result.resize(battle.units.size());
	float *out = result.ptrw();
	for (const vx::Unit &u : battle.units) *out++ = u.classic_summon_level;
	return result;
}

// 原作式の技の部品（#1493）。数値は原作の単位（px・コマ）のまま。str・attr は GDScript が番号にしてから渡す。
// 数でない値・範囲の外は既定に戻す（読み込みの検査 classic_skill.gd を通った後なので、ここは守りだけ）。
static vx::ClassicPart classic_part_from(const Dictionary &d) {
	vx::ClassicPart p;
	const auto num = [&d](const char *key, float fallback, float lo, float hi) {
		const Variant v = d.get(key, fallback);
		const float f = (v.get_type() == Variant::INT || v.get_type() == Variant::FLOAT) ? (float)v : fallback;
		return std::isfinite(f) ? std::clamp(f, lo, hi) : fallback;
	};
	// 整数はそのまま受け取る。num（単精度の小数）を通すと 2^24 を超える整数が丸められ、
	// 回復の並びの体力の印（#2727）や武器の印（#2767）が化ける。
	const auto whole = [&](const char *key, int fallback, int lo, int hi) {
		const Variant v = d.get(key, fallback);
		if (v.get_type() == Variant::INT) return (int)std::clamp((int64_t)v, (int64_t)lo, (int64_t)hi);
		return (int)std::lround(num(key, (float)fallback, (float)lo, (float)hi));
	};
	const auto flag = [&d](const char *key) { return (bool)d.get(key, false); };
	constexpr float BIG = 1000000.0f;
	p.func = whole("func", vx::CLASSIC_MISSILE, vx::CLASSIC_NONE, vx::CLASSIC_CHARGE);   // 0＝働きなし（"none"、#2288）
	p.has_str = d.has("str_type");
	p.vt.str_type = whole("str_type", vx::VT_STR_ATTACK, vx::VT_STR_ATTACK, vx::VT_STR_FIXED);
	p.vt.str_pct = num("str_pct", 100, -BIG, BIG);
	const Variant fixed_opt_in = d.get("vt_fixed_power", Variant());
	if (p.has_str && p.func != vx::CLASSIC_HEAL && p.vt.str_type == vx::VT_STR_FIXED &&
			p.vt.str_pct > 0.0f && fixed_opt_in.get_type() == Variant::BOOL && (bool)fixed_opt_in)
		p.vt.str_type = vx::VT_STR_FIXED_VT_ORIGINAL;
	// 混合係数は100で両能力の和、200で第1能力の2倍。負値は従来どおり省略。
	p.vt.str_ratio = num("str_ratio", -1, -1, BIG);
	p.vt.attr = whole("attr", -1, -1, 255);
	p.damage = whole("damage", 0, -BIG, BIG);
	p.range = num("range", 0, 0, BIG);
	p.range_min = num("range_min", 0, 0, BIG);
	p.check = num("check", 0, 0, BIG);
	p.speed = num("speed", 0, -BIG, BIG);
	p.w = num("w", 32, 0, BIG);
	p.h = num("h", 32, 0, BIG);
	p.time = whole("time", -1, -1, BIG);
	p.homing = num("homing", 0, -180, 3610);   // 原作の on・fix・hold・origin は GDScript で数にする（#1915）
	p.bom = flag("bom");
	p.onehit = flag("onehit");
	p.allfunc = flag("allfunc");
	p.random_space_min = num("random_space_min", 0, 0, BIG);
	p.hard = whole("hard", 0, 0, BIG);
	p.wait_time = whole("wait_time", 0, 0, BIG);
	p.next_first = flag("next_first");
	p.next_last = flag("next_last");
	p.next_order = flag("next_order");
	p.vt_chain = flag("vt_chain");
	p.vt_blank = flag("vt_blank");
	p.send_target = flag("send_target");
	p.joint_skill = flag("joint_skill");
	p.origin = flag("origin");
	p.center_end = flag("center_end");
	p.d360 = flag("d360");
	p.vt_d360_hitbox = flag("vt_d360_hitbox");
	const Variant warning = d.get("vt_warning_post_range", false);
	p.vt_warning_post_range = warning.get_type() == Variant::BOOL && bool(warning);
	const Variant alpha_age = d.get("vt_alpha_absolute_age", false);
	p.vt_alpha_absolute_age = alpha_age.get_type() == Variant::BOOL && bool(alpha_age);
	const Variant selected_stat = d.get("vt_drop_selected_stat", false);
	p.vt_drop_selected_stat = selected_stat.get_type() == Variant::BOOL && bool(selected_stat);
	const Variant contact_before_finish = d.get("vt_contact_before_finish", false);
	p.vt_contact_before_finish = contact_before_finish.get_type() == Variant::BOOL && bool(contact_before_finish);
	p.d360_adj = num("d360_adj", 0, -360, 360);
	p.start_degree_turnunit = flag("start_degree_turnunit");
	p.vt_keep_sprite_mirror = p.start_degree_turnunit && flag("vt_keep_sprite_mirror");
	p.send_image_degree = flag("send_image_degree");
	p.rotate = num("rotate", 0, -3600, 3600);   // 度／コマ（#1956）
	p.rush = whole("rush", 1, 0, 1000);
	p.rush_interval = whole("rush_interval", 5, -BIG, BIG);   // #2232 既定5。−1→0 は GDScript で直す。負は1コマ1発
	p.rush_degree = num("rush_degree", 0, -360, 360);
	p.rush_random_degree = num("rush_random_degree", 0, 0, 360);
	p.start_degree = num("start_degree", 0, -360, 360);
	p.start_random_degree = num("start_random_degree", 0, 0, 360);
	p.mp = num("mp", 0, 0, BIG);
	p.delay = whole("delay", 0, 0, BIG);
	p.gun_delay = whole("gun_delay", 0, 0, BIG);
	// 技中移動力（#1877）。原作どおり 0 は既定（slow_per は 75、slow_time は 1）。
	p.slow_per = num("slow_per", 75, -100, 100000);
	if (p.slow_per == 0.0f) p.slow_per = 75;
	p.slow_time = whole("slow_time", 1, -1, BIG);
	if (p.slow_time == 0) p.slow_time = 1;
	// 吹き飛ばし・当たる相手（#1892）。knock_speed は px/コマ（GDScript が原作の数 × 0.01 にしてから渡す。0 は既定）。
	p.knock = whole("knock", 0, -100000, 100000);
	p.knock_speed = num("knock_speed", 0, -100000, 100000);   // 負は「1区間を1コマ」（#2315）
	p.knock_power = whole("knock_power", 0, -1, 100000000);
	p.attack_us = whole("attack_us", 0, 0, 7);
	p.wait_time2 = whole("wait_time2", 0, -100000, 100000);       // 弾の出し方（#1902）
	p.start_degree_type = whole("start_degree_type", 0, 0, 7);
	p.random_space = num("random_space", 0, 0, BIG);
	// 当たったときの状態（#1894）。add_kind と add_attr は同じ長さ。種類の範囲外は捨てる。
	{
		const PackedInt32Array kinds = d.get("add_kind", PackedInt32Array());
		const PackedInt32Array attrs = d.get("add_attr", PackedInt32Array());
		for (int i = 0; i < kinds.size(); i++) {
			if (kinds[i] < 0 || kinds[i] > vx::VT_ADD_KIND_MAX) continue;
			p.add_kind.push_back(kinds[i]);
			p.add_attr.push_back(i < attrs.size() ? attrs[i] : -1);
		}
		p.add_pick = whole("add_pick", 0, 0, 1);
		const Variant single = d.get("vt_status_single_pick", false);
		const bool damages = p.func == vx::CLASSIC_NONE || p.func == vx::CLASSIC_SWORD || p.func == vx::CLASSIC_MISSILE;
		// Keep legacy wire values 0/1 and their bounds; only the separate marker opts in.
		if (single.get_type() == Variant::BOOL && bool(single) && damages && p.add_pick == 0
			&& kinds.size() == 1 && p.add_kind.size() == 1) p.add_pick = 2;
		p.add_per = whole("add_per", 100, 0, 100);
	}
	// 段階4：動きの型と変化（#1495）
	p.movetype = whole("movetype", vx::CLASSIC_MOVE_STRAIGHT, vx::CLASSIC_MOVE_STRAIGHT, vx::CLASSIC_MOVE_CIRCLE);
	p.height = num("height", 0, -BIG, BIG);
	p.drop_degree = num("drop_degree", 0, -360, 360);
	p.drop_degree2 = num("drop_degree2", 0, -360, 360);
	p.homing2 = num("homing2", 0, 0, 180);
	p.start_degree_fix = (int)num("start_degree_fix", 0, 0, 100000);
	p.circle_radius = num("circle_radius", 32, 0, BIG);
	p.circle_spin = whole("circle_spin", 0, 0, 2);
	const Variant ellipse = d.get("throw_half_ellipse_visual", false);
	p.throw_half_ellipse_visual = ellipse.get_type() == Variant::BOOL && bool(ellipse);
	p.throw_max = num("throw_max", 160, 0, BIG);
	p.alpha = num("a", 255, 0, 255);
	p.resize_interval = whole("resize_interval", 0, 0, BIG);
	p.resize_start = whole("resize_start", 0, 0, BIG);
	p.resize_reverse = whole("resize_reverse", 0, 0, BIG);
	const auto resize = [&](const char *name, vx::ClassicResize &r) {
		const String base = String("resize_") + name;
		const auto get = [&](const String &key, float fallback, float lo, float hi) {
			const Variant v = d.get(key, fallback);
			const float f = (v.get_type() == Variant::INT || v.get_type() == Variant::FLOAT) ? (float)v : fallback;
			return std::isfinite(f) ? std::clamp(f, lo, hi) : fallback;
		};
		r.step = get(base, 0, -BIG, BIG);
		r.start = (int)std::lround(get(base + String("_start"), -1, -1, BIG));
		r.min = get(base + String("_min"), -1, -1, BIG);
		r.max = get(base + String("_max"), -1, -1, BIG);
	};
	resize("w", p.resize_w);
	resize("h", p.resize_h);
	resize("a", p.resize_a);
	resize("s", p.resize_s);
	// 段階4c：撃ち手の動きと相殺（#1690）。相殺の印は GDScript が属性・武器の名前を番号にしてから渡す。
	p.slide = num("slide", 0, -BIG, BIG);
	p.slide_speed = num("slide_speed", 4, 0, BIG);
	p.slide_delay = whole("slide_delay", 0, 0, BIG);
	p.slide_stamp = flag("slide_stamp");
	p.follow = flag("follow");
	p.follow_gap = num("follow_gap", 0, 0, BIG);
	p.forward = flag("forward");
	p.offset_mode = whole("offset_mode", 0, 0, 2);
	const PackedInt32Array tags = d.get("offset_tags", PackedInt32Array());
	for (int i = 0; i < tags.size() && i < 64; i++) p.offset_tags.push_back(tags[i]);
	p.weapon_tag = whole("weapon_tag", -1, -1, 2147483000);
	p.hard2 = whole("hard2", 0, 0, 1000);
	p.afterdeath_kind = whole("afterdeath_kind", 0, 0, 3);
	p.summon_type = whole("summon_type", -1, -1, 1 << 20);
	p.special = whole("special", 0, -1000000, 1000000);
	// 段階6：wave（#1588）。GDScript が原作の wave の文字列を読んでから渡す。角度は度。
	p.wave_mode = whole("wave_mode", 0, 0, 2);
	p.wave_rate = num("wave_rate", 0, -3600, 3600);
	p.wave_hold = whole("wave_hold", 0, -1000, 1000);
	p.wave_interval = whole("wave_interval", 0, 0, 1000000);
	p.wave_oneside = whole("wave_oneside", 0, -1000, 1000);
	p.wave_fix = whole("wave_fix", 0, -1000000, 1000000);
	p.wave_min = num("wave_min", 0, -3600, 3600);
	p.wave_max = num("wave_max", 0, -3600, 3600);
	p.wave_rotate = flag("wave_rotate");
	// 段階6：ray（#1589）。GDScript が原作の「α,R,G,B」を1つの数にしてから渡す。
	p.ray_color = (uint32_t)std::clamp((int64_t)d.get("ray_color", 0), (int64_t)0, (int64_t)0xFFFFFFFFLL);
	p.force_ray = flag("force_ray");
	const Variant sound_at_wait_end = d.get("vt_sound_at_wait_end", false);
	p.vt_sound_at_wait_end = sound_at_wait_end.get_type() == Variant::BOOL && bool(sound_at_wait_end);
	p.sound = whole("sound", -1, -1, 65535);   // 効果音の番号（#1776）
	p.msg = whole("msg", -1, -1, 65535);       // 台詞の番号（#1805）
	p.cutin = whole("cutin", -1, -1, 65535);   // カットインの番号（#1923）
	p.flash_hit = flag("flash_hit");
	p.stat = whole("stat", -1, -1, vx::HEAL_STAT_MAX);   // 回復の弾で足し引きするもの（#2037。番号か並び、battle_core.h）
	p.exp_per = whole("exp_per", -1, -1, 10000);   // 当てたときの経験値の倍率 %（#1985）   // 当たった相手の所の光（#1983）
	p.summon_level = (float)std::clamp((double)d.get("summon_level", 0.0), 0.0, 100000.0);
	p.summon_anime_frames = whole("summon_anime_frames", 0, 0, 1 << 20);   // 召喚の光が着いた後に絵を回すコマ（#2243）
	if (d.has("summon_list")) {
		const PackedInt32Array list = d["summon_list"];
		for (int i = 0; i < list.size() && i < 64; i++) {
			if (list[i] >= 0) p.summon_list.push_back(list[i]);
		}
	}
	// Unsupported combinations retain their previous contact-time zero interval.
	const bool signed_period = p.vt_chain && p.speed == 0.0f && p.time >= 0 && vx::classic_chain_clock_shape(p);
	p.next_interval = whole("next_interval", 0, signed_period ? -BIG : 0, BIG);
	return p;
}

int BattleNative::add_classic_part(const Dictionary &d) {
	vx::ClassicPart p = classic_part_from(d);
	// This importer-only placement marker belongs to the registered parts rebuilt at battle resume.
	const Variant anchor = d.get("vt_child_foot_anchor", false);
	p.vt_child_foot_anchor = anchor.get_type() == Variant::BOOL && bool(anchor);
	const Variant marker = d.get("vt_direct_owner_foot_anchor", false);
	p.vt_direct_owner_foot_anchor = marker.get_type() == Variant::BOOL && bool(marker);
	return battle.add_classic_part(std::move(p));
}

// Lua の shot{...} で作った部品の組（#1496）。parts は add_classic_part と同じ形の辞書、
// links は [部品, つなぎの一覧の番号, PackedInt32Array 先] の並び（先の 0 以上＝この組の中、負＝登録した部品 −n−1）。
int BattleNative::add_classic_lua_graph(const String &key, const Array &parts, const Array &links) {
	if (parts.is_empty() || parts.size() > 256) return -1;
	std::vector<vx::ClassicPart> list;
	list.reserve(parts.size());
	for (int i = 0; i < parts.size(); i++) {
		if (parts[i].get_type() != Variant::DICTIONARY) return -1;
		list.push_back(classic_part_from(parts[i]));
	}
	for (int i = 0; i < links.size(); i++) {
		if (links[i].get_type() != Variant::ARRAY) return -1;
		const Array link = links[i];
		if (link.size() != 3) return -1;
		const int part = link[0], kind = link[1];
		if (part < 0 || part >= (int)list.size() || kind < 0 || kind >= vx::CLASSIC_PART_LISTS) return -1;
		const PackedInt32Array to = link[2];
		std::vector<int> &next = list[part].list(kind);
		next.clear();
		for (int k = 0; k < to.size(); k++) next.push_back(to[k]);
	}
	const CharString utf8 = key.utf8();
	const std::vector<uint8_t> bytes(utf8.get_data(), utf8.get_data() + utf8.length());
	return battle.add_classic_lua_graph(bytes, std::move(list));
}

int BattleNative::fire_classic_part(int part, int owner, int target, int at_unit, bool dead_ok, bool death_skill) {
	return battle.fire_classic_part(part, owner, target, at_unit, dead_ok, death_skill);
}

int BattleNative::get_classic_part_count() const {
	return (int)battle.classic_parts().parts.size();
}

bool BattleNative::set_classic_part_next(int part, int list, const PackedInt32Array &next) {
	std::vector<int> n(next.size());
	for (int i = 0; i < next.size(); i++) n[i] = next[i];
	return battle.set_classic_part_next(part, list, n);
}

int BattleNative::add_classic_skill(int entry_part) { return battle.add_classic_skill(entry_part); }

bool BattleNative::set_unit_type_classic_skill(int type, int skill, double range_min_px, double check_px) {
	return battle.set_unit_type_classic_skill(type, skill, (float)range_min_px, (float)check_px);
}

// 1人に複数の技（#1797）：ほかの原作式の技の型の番号を、使う順に並べて渡す（8 個まで）。
bool BattleNative::set_unit_type_classic_gun_delay(int type, int key, int delay) {
	return battle.set_unit_type_classic_gun_delay(type, key, delay);
}

bool BattleNative::set_unit_type_classic_alternates(int type, PackedInt32Array profiles) {
	std::vector<int> list;
	for (int64_t i = 0; i < profiles.size(); i++) list.push_back(profiles[i]);
	return battle.set_unit_type_classic_alternates(type, list);
}

// 1人に複数の技（#1112、新方式の技）：ほかの技の型の番号を、使う順に並べて渡す。
bool BattleNative::set_unit_type_skill_alternates(int type, PackedInt32Array profiles) {
	std::vector<int> list;
	for (int64_t i = 0; i < profiles.size(); i++) list.push_back(profiles[i]);
	return battle.set_unit_type_skill_alternates(type, list);
}

// 突撃（#1929）：突撃の技の型の番号と、地形の番号ごとの地形の値（原作 movetype の consti）。
bool BattleNative::set_unit_type_classic_charge(int type, int profile, PackedInt32Array consti) {
	std::vector<int> list;
	for (int64_t i = 0; i < consti.size(); i++) list.push_back(consti[i]);
	return battle.set_unit_type_classic_charge(type, profile, list);
}

// 動いている原作式の弾を、部品の番号・位置（マス）・向き・幅・高さ（px）・撃った人の番号の 8 つ組で返す。
// 待ちの残っている弾（まだ出ていない rush の弾など）は返さない。
// 原作式の弾の見た目の値（#1495）。get_classic_shots と同じ順で、1つの弾に4つ：
// [地面からの高さ px, 不透明度 0〜255, 部品の動きの型, 傾き]。傾きは drop なら落ちてくる向きの傾き（度）、
// throw・arc なら上がり方（地面 1px あたりの高さの変わり方、上がるとき正。classic_shot_climb、#2187）。
PackedFloat32Array BattleNative::get_classic_shot_looks() const {
	const auto &shots = battle.classic_shots();
	const auto &parts = battle.classic_parts().parts;
	PackedFloat32Array result;
	for (const vx::ClassicShot &s : shots) {
		if (s.done || s.wait > 0) continue;
		const vx::ClassicPart &p = parts[s.part];
		const bool thrown = p.movetype == vx::CLASSIC_MOVE_THROW || p.movetype == vx::CLASSIC_MOVE_ARC;
		const float row[4] = {vx::classic_shot_render_height(p, s), s.alpha, (float)p.movetype, thrown ? vx::classic_shot_climb(p, s) : s.drop_degree};
		for (float v : row) result.push_back(v);
	}
	return result;
}

// 原作式の弾の射線（ray、#1589）。get_classic_shots と同じ順で、1つの弾に8つ：
// [射線があるか 0/1, 出た所 x・y（マス）, α, R, G, B（0〜255）, force_ray 0/1]。
// 原作は色が 0 でなく、force_ray か撃った人が人の操作する側のときに、出た所から弾まで線を引く（どちらの側かは描く側が決める）。
PackedFloat32Array BattleNative::get_classic_shot_rays() const {
	const auto &shots = battle.classic_shots();
	const auto &parts = battle.classic_parts().parts;
	PackedFloat32Array result;
	for (const vx::ClassicShot &s : shots) {
		if (s.done || s.wait > 0) continue;
		const vx::ClassicPart &p = parts[s.part];
		const uint32_t c = p.ray_color;
		const float row[8] = {c != 0 ? 1.0f : 0.0f, s.start.x / 32.0f, s.start.y / 32.0f, (float)((c >> 24) & 255),
				(float)((c >> 16) & 255), (float)((c >> 8) & 255), (float)(c & 255), p.force_ray ? 1.0f : 0.0f};
		for (float v : row) result.push_back(v);
	}
	return result;
}

PackedFloat32Array BattleNative::get_classic_shots() const {
	const auto &shots = battle.classic_shots();
	PackedFloat32Array result;
	for (const vx::ClassicShot &s : shots) {
		if (s.done || s.wait > 0) continue;
		const float row[8] = {(float)s.part, s.pos.x / 32.0f, s.pos.y / 32.0f, s.dir.x, s.dir.y, s.w, s.h, (float)s.owner};
		for (float v : row) result.push_back(v);
	}
	return result;
}

// get_classic_shots と同順。元の弾の進行・描画方向は変えず、対象弾の判定軸だけ添える。
Dictionary BattleNative::get_classic_visual_frames(const PackedInt32Array &parts) const {
	Dictionary result;
	if (parts.is_empty()) return result;
	int row = 0;
	for (const vx::ClassicShot &s : battle.classic_shots()) {
		if (s.done || s.wait > 0) continue;
		if (!s.plain && parts.has(s.part)) result[row] = s.frame;
		++row;
	}
	return result;
}

Dictionary BattleNative::get_classic_hitbox_axes() const {
	Dictionary result;
	int row = 0;
	for (const vx::ClassicShot &s : battle.classic_shots()) {
		if (s.done || s.wait > 0) continue;
		const vx::Vec2 axis = battle.classic_hitbox_axis(s);
		if (axis.length_sq() > 0.0f) result[row] = Vector2(axis.x, axis.y);
		++row;
	}
	return result;
}


// 原作式の弾の番号（#1883）。get_classic_shots と同じ順。弾が作られた順の番号で、同じ弾なら刻みが進んでも変わらない。
// 表示が前の刻みの弾と今の弾を突き合わせるのに使う（位置で探すより軽い）。
PackedInt32Array BattleNative::get_classic_shot_ids() const {
	PackedInt32Array result;
	for (const vx::ClassicShot &s : battle.classic_shots()) {
		if (s.done || s.wait > 0) continue;
		result.push_back(s.id);
	}
	return result;
}

// Same eligible rows and order as get_classic_shots. Drawing only.
PackedInt32Array BattleNative::get_classic_shot_activity() const {
	PackedInt32Array result;
	for (const vx::ClassicShot &s : battle.classic_shots()) {
		if (s.done || s.wait > 0) continue;
		result.push_back(s.frame);
	}
	return result;
}

// 戦闘の弾を直接描画しない。待機・終了を一度だけ除き、同じ添字の表示データをまとめる。
Array BattleNative::get_classic_visual_frame() const {
	const auto &all = battle.classic_shots();
	const auto &parts = battle.classic_parts().parts;
	int64_t n = 0;
	for (const auto &s : all) if (!s.done && s.wait <= 0) ++n;
	PackedFloat32Array shots, looks, rays;
	PackedInt32Array ids, frames;
	PackedByteArray visual;
	if (shots.resize(8*n)!=OK || looks.resize(4*n)!=OK || rays.resize(8*n)!=OK ||
			ids.resize(n)!=OK || frames.resize(n)!=OK || visual.resize(n)!=OK) return Array();
	auto *xy=shots.ptrw(), *light=looks.ptrw(), *ray=rays.ptrw();
	auto *id=ids.ptrw(), *clock=frames.ptrw();
	auto *role=visual.ptrw();
	for (const auto &s : all) {
		if (s.done || s.wait > 0) continue;
		const auto &p = parts[s.part];
		const bool thrown = p.movetype == vx::CLASSIC_MOVE_THROW || p.movetype == vx::CLASSIC_MOVE_ARC;
		const auto &dir = s.dir;
		*xy++ = float(s.part);
		*xy++ = s.pos.x/32.f; *xy++ = s.pos.y/32.f;
		*xy++ = dir.x; *xy++ = dir.y; *xy++ = s.w; *xy++ = s.h; *xy++ = float(s.owner);
		*light++ = vx::classic_shot_render_height(p,s); *light++ = s.alpha; *light++ = float(p.movetype);
		*light++ = thrown ? vx::classic_shot_climb(p,s) : s.drop_degree;
		const uint32_t c = p.ray_color;
		*ray++ = c ? 1.f : 0.f; *ray++ = s.start.x/32.f; *ray++ = s.start.y/32.f;
		for (int shift : {24,16,8,0}) *ray++ = float((c >> shift)&255);
		*ray++ = p.force_ray ? 1.f : 0.f;
		*id++ = s.id; *clock++ = s.frame;
		*role++ = vx::classic_visual_tail(p) && !c && !p.force_ray;
	}
	return Array::make(shots,looks,rays,ids,frames,visual);
}
