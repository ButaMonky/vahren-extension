// 原作式の技（kind "classic"、#1493 段階2）の弾の C++。仕様：docs/codex/tasks/CLASSIC-SKILL.md §2。
// 原作の単位（px・1秒100コマ）のまま動かす。Ex の刻み（1秒30回）との換算は呼ぶ側（Battle）が
// 「累計秒 × 100 の切り捨て」まで step_frame を呼んで合わせる。
// このファイルは battle_core.h の中（Vec2・Rng・VtStats の後）から読み込む。単体では読み込まない。
#pragma once

#include <array>
#include <cstdint>
#include <vector>

namespace vx {

// CLASSIC_NONE：func "none"＝働きなし（原作で func を書かない・読めない名前のときの 0、0x59CAE7、#2288）。
// 技の一覧から直接は使えないが、連鎖（next など）で出たときは弾（missile）と同じ道で動く（原作 0x54DF0D）。
// Ex で func を書かないときは今までどおり missile。原作の dat を移すときは変換ツールが "none" を書く。
enum ClassicFunc { CLASSIC_NONE = 0, CLASSIC_SWORD = 1, CLASSIC_MISSILE = 2, CLASSIC_HEAL = 3, CLASSIC_SUMMON = 4, CLASSIC_STATUS = 5, CLASSIC_CHARGE = 6 };
// 弾（missile）として動く働きか。働きなし（none）も連鎖で出たときは弾と同じ道で動く（原作 0x54DF0D、#2288）。
inline bool classic_moves_as_missile(int func) { return func == CLASSIC_MISSILE || func == CLASSIC_NONE; }

// 次の部品の一覧（部品を指す欄）。番号は ClassicBook::parts の添字。
// 動きの型（movetype、段階4）。仕様：CLASSIC-SKILL.md §2.3。
enum ClassicMove { CLASSIC_MOVE_STRAIGHT = 0, CLASSIC_MOVE_DROP, CLASSIC_MOVE_SWING, CLASSIC_MOVE_THROW, CLASSIC_MOVE_ARC,
		CLASSIC_MOVE_CIRCLE };

// 大きさ・速さ・不透明度の変化（resize_*、段階4）。1つの値について。
struct ClassicResize {
	float step = 0;                // 1回に足す量（0＝変えない）
	int start = -1;                // 変化を始めるコマ（−1＝resize_start を使う）
	float min = -1, max = -1;      // 下限・上限（−1＝決めない）
};

enum ClassicNextList { CLASSIC_NEXT = 0, CLASSIC_NEXT2, CLASSIC_NEXT3, CLASSIC_NEXT4, CLASSIC_PAIR_NEXT, CLASSIC_JUST_NEXT,
		CLASSIC_NEXT_LISTS };
// 相殺されたときに出す部品（collision）・倒したときに出す部品（afterdeath、#1587）。
// set_classic_part_next の一覧の番号としてだけ使う（next とは別に持つ）。部品を指す一覧は全部で CLASSIC_PART_LISTS 個。
constexpr int CLASSIC_COLLISION_LIST = CLASSIC_NEXT_LISTS;
constexpr int CLASSIC_AFTERDEATH_LIST = CLASSIC_NEXT_LISTS + 1;
// 当たって倒れなかったときに出す部品（afterhit、#1754）。
constexpr int CLASSIC_AFTERHIT_LIST = CLASSIC_NEXT_LISTS + 2;
constexpr int CLASSIC_PART_LISTS = CLASSIC_NEXT_LISTS + 3;
// 吹き飛ばしの既定の速さ（px/コマ。原作 context の unit_knock_speed の既定 400 × 0.01）。
constexpr float CLASSIC_KNOCK_SPEED = 4.0f;
// afterdeath が出る相手の種類（afterdeath_kind の印）。普通のユニットにはいつも出る。
enum ClassicDeathKind { CLASSIC_DEATH_SUMMON = 1, CLASSIC_DEATH_OBJECT = 2 };

// 部品1つ（原作の skill 1つ分）。数値は原作の単位のまま。
struct ClassicPart {
	int func = CLASSIC_MISSILE;
	VtStats vt;                    // str_type・str_pct・str_ratio・attr だけ使う（ダメージの式は Battle 側）
	bool has_str = false;          // str を書いたか（書いていなければダメージなし）
	bool throw_half_ellipse_visual = false;
	int damage = 0;                // 当たりを調べ始めるコマ。−1＝当たるがダメージなし、−2 以下＝調べない
	float range = 0;               // 進める距離 px（時間指定のある通常直進連鎖は 0 で即到達、その他は 0 で制限なし）
	float range_min = 0, check = 0;
	float speed = 0;               // 1コマに進む px（負は後ろ向き）
	float w = 32, h = 32;          // 当たりの四角 px
	int time = -1;                 // 経過がこれを超えたら終わり（負＝制限なし）
	// 1コマに向きを変えられる角度（度）。0＝まっすぐ。原作の on＝180、fix＝1810、hold＝3610、origin＝−180（#1915）。
	// 負なら撃ち手の方へ向く。速さ 0 で 0 でなければ撃ち手にくっつく（fix はずれを保つ、hold は撃ち手の向きへ回す）。
	float homing = 0;
	bool bom = false, onehit = false;
	bool allfunc = false;          // 回復（heal）：範囲の傷ついた味方全員に効く（段階3）
	float random_space_min = 0;    // 回復の allfunc：これより近い味方には効かない（px）
	int hard = 0;                  // 0＝貫かない、n＝n コマごとに当たり直す
	int wait_time = 0;
	// 待ちの下限（#1902、原作 +0x240）。0 でなければ、待ちは wait_time2〜wait_time の乱数（原作 0x548E90）。
	int wait_time2 = 0;
	// 角度の基準（#1902、原作 +0x2D0、0x548A3C）。0＝乱数で左右、1＝そのまま、2＝逆、3＝奇数発目は逆、
	// 4＝目標と関係ない画面の向き、5＝±start_degree の乱数、6＝撃ち手が左向きなら逆、7＝撃ち手の向き（8方向）。
	int start_degree_type = 0;   // 書いていなければ 0（原作の既定）
	// 狙う点のばらつき（#1902、原作 +0x84・+0x88、0x5483A5）：半径 random_space_min〜random_space の輪の中へずらす。
	float random_space = 0;
	bool next_first = false, next_last = false, next_order = false;
	bool vt_chain = false;  // #2231 通常弾の後続を原作の優先順で選ぶ。既存作品の全件発生は維持。
	bool vt_child_foot_anchor = false;
	bool vt_direct_owner_foot_anchor = false;
	bool vt_blank = false;  // 移植時の空き枠。抽選位置を保ち、弾は生成しない。
	bool send_target = false, joint_skill = false, origin = false;
	bool vt_contact_before_finish = false; // Explicit VT contact activates the successful branch before expiry.
	bool vt_warning_post_range = false; // Original decorative warning only.
	bool vt_drop_selected_stat = false; // An imported falling stat-only effect follows its passed target.
	bool vt_alpha_absolute_age = false; // Opt-in phase of an original visible, reversing alpha animation.
	bool vt_d360_hitbox = false; // 原作移植の縦長弾だけ判定を回す。
	float d360_adj = 0.0f;
	bool center_end = false, d360 = false;   // center=end：絵の向きへ h の半分前へ出す（#1915、原作 0x5490A8・0x54C5DA）   // 次の部品へ目標を渡す（#1905、原作 +0x1CD・+0x244）
	int next_interval = 0;
	int rush = 1, rush_interval = 5;   // #2232 原作の既定5（0 で同じコマに全部、負で1コマ1発）
	float rush_degree = 0, rush_random_degree = 0;
	float start_degree = 0, start_random_degree = 0;
	float mp = 0;
	int delay = 0, gun_delay = 0;
	// 技中移動力（#1877、原作 +0x200 / +0x208）。技を使えたら撃ち手は slow_time 回の行動のあいだ slow_per % の速さで歩く。
	// slow_per：% （既定 75＝原作で context に unit_slow_per が無いとき）。負なら止まる（原作の on）。100 なら遅くならない（off）。
	// slow_time：回数（既定 1）。−1 なら遅くしない（原作の off）。
	float slow_per = 75;
	int slow_time = 1;
	// 吹き飛ばし（#1892、原作 +0x1E8・+0x1F0・+0x1F8）。当たって倒れなかった相手を knock px 動かす（負は引き寄せる）。
	// knock_speed：1コマに進む px（原作の数×0.01。0 は既定 CLASSIC_KNOCK_SPEED、負は1コマに1区間＝体の半径・4px 以上、#2315）。knock_power：相手の no_knock との乱数の勝負。
	int knock = 0;
	float knock_speed = 0;
	int knock_power = 0;
	// 当たる相手（#1892、原作 attack_us +0x70）：1＝敵でなく味方、2＝反対の側にも、4＝自分にも（足し合わせ）。7 は自分だけ。
	int attack_us = 0;
	// 当たったときに掛ける状態（#1894、原作 add +0x13C・add2 +0x158・add_all +0x234・add_per +0x230）。
	// add_kind は VtStatusKind、add_attr は耐性を見る属性の番号（-1＝既定の耐性 5）。add_pick：0＝全部、1＝乱数で1つ。
	std::vector<int> add_kind, add_attr;
	int add_pick = 0;
	int add_per = 100;
	std::array<std::vector<int>, CLASSIC_NEXT_LISTS> next;
	// ---- 段階4：動きの型 ----
	int movetype = CLASSIC_MOVE_STRAIGHT;
	float height = 0;              // drop：落ち始めの高さ／上がる高さ（px）。throw：距離に対する山の高さ（%、0＝50）。
	                               // arc：山を高くする（%）。circle：1周ごとに伸びる半径（px）
	float drop_degree = 0;         // drop：落ちる向きを真上からずらす角度（見た目だけ）
	float drop_degree2 = 0;        // 0 でなければ drop_degree〜drop_degree2 の乱数を1発ごとに使う（#1919、原作 0x549AF4）
	// rotate：絵の角度に1コマごとに足す角度（度、原作 +0x3C0、0x54BAB8）。send_image_degree：次の部品を
	// 進む向きでなく絵の角度の向きへ出す（原作 +0x1CE、0x54DFA2、#1956）。
	float rotate = 0;
	bool send_image_degree = false;
	bool vt_keep_sprite_mirror = false;   // Only the imported body press preserves unit art orientation.
	bool start_degree_turnunit = false;   // 弾を出すとき撃ち手をその向きへ向ける（#1915、原作 +0x2D8、0x548C65）
	int start_degree_fix = 0;      // homing2 で向きを直し始めるコマ（#1915、原作 +0x2D4、0x54D03F）
	float homing2 = 0;             // 1コマに直せる角度。向きが合ったらまっすぐ（start_degree と使う）
	float circle_radius = 32;      // circle：始めの半径（px）
	int circle_spin = 0;           // circle：1＝左回り、2＝右回り、0＝ランダム
	float throw_max = 160;         // throw：山の高さの上限（px）
	// ---- 段階4：大きさ・速さ・不透明度の変化 ----
	float alpha = 255;             // 不透明度（1〜255）
	int resize_interval = 0, resize_start = 0, resize_reverse = 0;
	ClassicResize resize_w, resize_h, resize_a, resize_s;
	bool resizes() const { return resize_w.step != 0 || resize_h.step != 0 || resize_a.step != 0 || resize_s.step != 0; }
	// ---- 段階4c：撃ち手の動き（#1690） ----
	float slide = 0;               // 技を使ったとき撃ち手が滑る距離 px（正＝目標の側、負＝反対）
	float slide_speed = 4;         // 滑る速さ px/コマ
	int slide_delay = 0;           // 滑り始めを遅らせるコマ
	bool slide_stamp = false;      // 滑った先に留まる（false なら滑って元の所へ戻る）
	bool follow = false;           // rush の後の弾が先頭の弾について行く
	float follow_gap = 0;          // ついて行くときの間 px
	bool forward = false;          // 技を使いながら目標へ近づく
	// ---- 段階4c：相殺（#1690） ----
	int offset_mode = 0;           // 0＝相殺しない・されない、1＝相殺されるだけ、2＝offset_tags の弾を相殺する（自分も相殺される）
	std::vector<int> offset_tags;  // 相殺できる相手の印（属性の番号、または武器の印）
	int weapon_tag = -1;           // 自分の武器の印（offset_attr。−1＝無し）
	int hard2 = 0;                 // 魔法貫通の強さ。相手より強ければ一方的に打ち消して進む
	std::vector<int> collision;    // 相殺されたときに出す部品
	// ---- 段階6：倒したときに出す部品（#1587） ----
	std::vector<int> afterdeath;   // この部品で倒したとき、撃ち手から倒した所へ向けて出す部品（rush は 1、func は missile 扱い）
	int afterdeath_kind = 0;       // 召喚物（1）・物（2）を倒したときにも出すか（ClassicDeathKind の和）
	// 当たって倒れなかったとき、撃ち手から当たった相手へ向けて出す部品（#1754、原作 0x55ABB0・0x55B080。相手の種類は問わない）
	std::vector<int> afterhit;
	// 効果音（#1776）：部品が出たときに鳴らす音の番号（GDScript が音の名前の表で決める。−1＝鳴らさない）。見た目と同じく当たりには関わらない。
	int sound = -1;
	bool vt_sound_at_wait_end = false;
	// 台詞（#1805）：部品が出たときに出す台詞の番号（GDScript が決める。−1＝出さない）。当たりには関わらない。
	int msg = -1;
	// カットイン（#1923）：部品が出たときに出す一枚絵の番号（GDScript が決める。−1＝出さない）。当たりには関わらない。
	int cutin = -1;
	bool flash_hit = false;
	// exp_per（#1985、原作 +0x2A8、0x551E50）：当てたときの経験値の倍率（%）。−1＝書いていない（倍率 1）、0＝off（入らない）。
	// 回復の部品の attr が能力のとき、その UnitStat の番号（#2037、原作 0x551490）。−1＝体力を戻す（ふつうの回復）。
	int stat = -1;
	int exp_per = -1;        // 当たった相手の所に光を出す（flash が正、見た目だけ。原作 0x551177、#1983）
	// ---- 段階6：召喚（#1583、func summon） ----
	int summon_type = -1;          // 呼ぶ兵種の型の番号（原作の add。−1＝summon_list から選ぶ）
	std::vector<int> summon_list;  // 呼ぶ兵種の候補（原作の add2。next_order なら順に、でなければ乱数で1体ごとに選ぶ）
	float summon_level = 0;        // 呼んだユニットのレベル＝使い手のレベル × これ %（0＝100%、仮）
	// 召喚の光（原作 SummonFlash、研究 REF_UNIT_EXP_SUMMON §14.2、#2243）：飛んで着いた後に絵を回すコマの数＝anime × anime_interval。
	int summon_anime_frames = 0;
	// special（必殺技、#1586）：1〜99＝1回の戦闘で使える回数、100 以上＝何回でも。0 以外なら召喚の数の上限（summon_max）を見ない。
	int special = 0;
	// ---- 段階6：wave（#1588、原作 Vahren.exe 0x548F05・0x54D1F7 で確かめた） ----
	// 進む向きを、もとの向き（homing で変わる）から wave_angle だけずらす。1コマごとにずらす量を変える。
	int wave_mode = 0;             // 0＝なし、1＝左右に ±90 度まで振る（数・on）、2＝自由（free）
	float wave_rate = 0;           // 1コマに変える角度（度。原作の数 ÷ 100）。正負は向き
	int wave_hold = 0;             // 向きを変える所で、変えない確率 %
	int wave_interval = 0;         // free：向きを変えるか試す間隔（コマ。0＝毎コマ）
	int wave_oneside = 0;          // 始めの向きを wave_rate の符号にする確率 %（on は 100）
	int wave_fix = 0;              // 出てからこのコマ数は振らずにまっすぐ
	float wave_min = 0, wave_max = 0;   // 毎コマ足す乱数の幅（度）
	bool wave_rotate = false;      // 絵を進む向きに回す（見た目だけ）
	// ---- 段階6：ray（#1589、原作 Vahren.exe 0x59F2B0・0x5489AB で確かめた。見た目だけ） ----
	uint32_t ray_color = 0;        // 射線の色（原作の α,R,G,B を上から8ビットずつ。0＝出さない）
	bool force_ray = false;        // 人の操作する側でなくても射線を出す
	// 部品を指す一覧（0〜5 は next、6 は collision、7 は afterdeath、8 は afterhit）。
	std::vector<int> &list(int i) {
		return i == CLASSIC_COLLISION_LIST ? collision : i == CLASSIC_AFTERDEATH_LIST ? afterdeath : i == CLASSIC_AFTERHIT_LIST ? afterhit : next[i];
	}
	const std::vector<int> &list(int i) const {
		return i == CLASSIC_COLLISION_LIST ? collision : i == CLASSIC_AFTERDEATH_LIST ? afterdeath : i == CLASSIC_AFTERHIT_LIST ? afterhit : next[i];
	}
	bool cancels(const ClassicPart &other) const {
		if (offset_mode != 2 || other.offset_mode == 0) return false;
		for (int tag : offset_tags) {
			if (tag >= 0 && (tag == other.vt.attr || tag == other.weapon_tag)) return true;
		}
		return false;
	}
};

// Shape shared by the normal straight chain clock and signed-period import.
inline bool classic_chain_clock_shape(const ClassicPart &p) {
	return classic_moves_as_missile(p.func) && p.movetype == CLASSIC_MOVE_STRAIGHT &&
			!p.onehit && !p.follow && p.speed >= 0 && p.resize_s.step == 0 &&
			!p.wave_mode && p.homing == 0 && p.homing2 == 0 && p.offset_mode == 0;
}

// 技1つ（入口の部品と、発動の条件に使う値）。
struct ClassicSkillDef {
	int entry = -1;                // ClassicBook::parts の添字
	bool summon_chain = false;     // 入口が演出で、後続から召喚する必殺技
	bool targets_ally = false;     // 入口の種類は結線に依存しない
	mutable int linked_limit = 0;  // 登録済みの連鎖表だけから決まる上限のキャッシュ
};

// Lua の shot{...} で作った部品の組（#1496）。key は部品の組を並べた文字（同じ組は2回足さない）。
// 部品は ClassicBook::parts の first から count 個。登録した部品の後ろに、作った順に並ぶ。
struct ClassicLuaGraph {
	std::vector<uint8_t> key;
	int first = 0, count = 0;
};

// 全部の技の部品をまとめた表（技どうしの参照「技ID#部品名」は読み込み時に添字へ直してある）。
struct ClassicBook {
	std::vector<ClassicPart> parts;
	std::vector<ClassicSkillDef> skills;
	bool is_passive_light(int skill) const;  // #2306 自分に付く常時演出だけを識別
};

// 動いている弾1つ。
struct ClassicShot {
	int id = 0;                    // 作られた順の番号（更新の順）
	int part = -1, skill = -1, owner = -1, team = 0, target = -1;
	int cast = 0;                  // 同じ発動から出た弾の組の番号（弾の数の上限に使う）
	Vec2 pos, dir{1, 0};           // pos は px、dir は長さ1
	float travel = 0;              // 進んだ距離 px
	float w = 32, h = 32;
	int wait = 0;                  // 残りの待ち（wait_time、rush_interval）
	int frame = 0;                 // 待ちの後に数えるコマ（原作 +0x180）
	int order_cursor = 0;          // next_order で次に出す番号
	bool done = false;
	// ---- 段階4 ----
	float speed = 0;               // 今の速さ（resize_s で変わる）
	float alpha = 255;             // 今の不透明度
	float z = 0;                   // 地面からの高さ（px、見た目と「落ちるまで当たらない」に使う）
	Vec2 start, goal;              // 出た所・落ちる所（throw・arc・drop）
	float turn = 0;                // swing：回った角度。circle：今の角度（度）。arc：進んだ角度
	float radius = 0;              // circle の今の半径
	int spin = 1;                  // circle・swing の回る向き（+1／−1）
	int landed = -1;               // 着地または通常直進連鎖の停止後の経過を数え始めるコマ。未到達は−1
	bool aligned = false;          // homing2：向きが合った
	// ---- 段階4c ----
	int lead = -1;                 // follow：ついて行く先頭の弾の番号（id）
	int rank = 0;                  // follow：先頭から何発目か
	// ---- 段階6（#1588） ----
	float wave_angle = 0;          // wave：もとの向きからのずれ（度。正＝画面で左回り）
	int wave_sign = 1;             // wave：ずれを増やす向き（+1／−1）
	// ---- 段階6（#1587） ----
	bool plain = false;            // collision・afterdeath で出た弾：func に関わらず飛び道具として動く
	float drop_degree = 0;         // この弾の落ちる向きのずれ（#1919）
	float image_angle = 0;         // 絵の角度（度。出たときの進む向きから始め、rotate を毎コマ足す。#1956）
	Vec2 stick;                    // 撃ち手にくっつく弾の、出たときの撃ち手の中心からのずれ（#1915、原作 +0x168）
	// 召喚の光（#2243、原作 SummonFlash 0x54F490）：0＝召喚の光でない、1＝着く所（goal）へ飛んでいる、2＝着いて絵を回している。
	int summon_phase = 0;
	// 倒れたときの技（原作の break、#2244）から出た弾とその後続：持ち主が倒れていても召喚の注文ができる。
	// 原作の JOKER の break → joker_resummon のように、倒れた後に呼ぶ技がある（研究 REF_UNIT_EXP_SUMMON §18.7）。
	bool death_line = false;
	// 物（blocks_shots）・下を通れる橋の板に止められる線（#3117・#49）。弾が出たときに戦闘の側（ClassicWorld::launched）が決める。
	//   eye：線の高さ（Ex の高さの単位。1＝2px）、layer：撃った人の立つ面（lv。0 ふつう・1 橋の上・2 橋の下）、−1＝まだ決めていない。
	//   止める物も下を通れる橋も無い地図では使わない（途中保存にも書かない）。
	float eye = 0;
	int layer = -1;
};

// 召喚の光の飛ぶ速さ（px/コマ）。部品の speed が 0 のときの原作の既定（0x62A198 の 8.0）。
constexpr float CLASSIC_SUMMON_FLASH_SPEED = 8.0f;
// 召喚の光が飛んでいる間の大きさ（px、原作 0x54E9F4 の 20×20）。
constexpr float CLASSIC_SUMMON_FLASH_SIZE = 20.0f;
// 召喚の光が出てからユニットが出るまでのコマの数（飛ぶコマ＋着いた次のコマ＋time）。注文の待ちに使う。
int classic_summon_flash_delay(const struct ClassicPart &part, Vec2 from, Vec2 to);

// 世界とのつなぎ（Battle が実装する）。位置は px。
class ClassicWorld {
public:
	virtual ~ClassicWorld() = default;
	virtual bool unit_alive(int unit) const = 0;
	virtual Vec2 unit_center_px(int unit) const = 0;
	// 四角（中心 c、幅 w、高さ h）に重なる、team の敵。並びは番号の順。first なら最初の1体だけ。
	virtual void units_in_rect(int team, Vec2 c, float w, float h, bool first, std::vector<int> &out) const = 0;
	// 弾が当たる相手（#1892）。既定は units_in_rect と同じ（撃ち手の敵）。Battle は attack_us を見る。
	virtual void victims(const ClassicShot &shot, const ClassicPart &part, bool first, std::vector<int> &out) const {
		(void)part;
		units_in_rect(shot.team, shot.pos, shot.w, shot.h, first, out);
	}
	// 当てる。この当たりで相手が倒れたら true。
	virtual bool hit(const ClassicShot &shot, const ClassicPart &part, int victim) = 0;
	// 相手の種類：0＝普通、CLASSIC_DEATH_SUMMON＝召喚物、CLASSIC_DEATH_OBJECT＝物（建物など）。
	virtual int unit_kind(int) const { return 0; }
	// 部品が出た（効果音 #1776）。sound は部品の音の番号、owner は撃った人。
	virtual void sound(int, int) {}
	// 部品が出た（台詞 #1805）。number は部品の台詞の番号、owner は撃った人。
	virtual void message(int, int) {}
	virtual void cutin(int, int) {}
	// 連鎖の召喚を戦闘側へ渡す。弾だけの試験では兵を登録しない。
	virtual void support_arrived(int, int) {}
	// 光の弾（段階 3）が呼ぶ。実際に出す場所が決まれば shot.goal を書き換える（光はそこへ飛ぶ）。
	virtual void summon_child(ClassicShot &, const ClassicPart &) {}
	virtual float rand01() = 0;
	// 戦場の広さ（px、幅と高さ）。0 なら決めない。地図の外へ遠く出た弾を消すのに使う（#1800）。
	virtual Vec2 field_px() const { return Vec2(0, 0); }
	// 撃ち手の向き（#1902、start_degree_type 6・7）。既定は右。
	virtual Vec2 unit_facing(int) const { return Vec2(1, 0); }
	virtual void turn_unit(int, Vec2) {}
	virtual void turn_unit_preserving_sprite(int unit, Vec2 dir) { turn_unit(unit, dir); }   // 撃ち手を弾の向きへ向ける（start_degree_turnunit、#1915）
	// 物・橋の板が弾を止める地図か（#3117・#49）。戦闘の側が決める。false なら下の2つは呼ばない（今までと同じ道・同じ重さ）。
	bool shot_lines = false;
	// 弾が出た（shot_lines のときだけ）。線の高さと面（shot.eye・shot.layer）を決める。
	virtual void launched(ClassicShot &) {}
	// このコマに from（px）から今の位置まで動いた弾が、物・橋の板に止められたか（shot_lines のときだけ）。
	//   true なら戦闘の側が弾を止まった所へ戻し、struck に当たる物（体力のある物。いなければ −1）を入れる。
	//   弾は止まった所で当たったものとして終わる（ClassicRunner::stop_hit。当たりで出る次の部品・next_last も出す）。
	virtual bool shot_stopped(ClassicShot &, const ClassicPart &, Vec2, int &struck) { struck = -1; return false; }
};

// 弾の係。1コマずつ進める。
class ClassicRunner {
public:
	static constexpr int SHOTS_PER_CAST_MAX = 512;   // 部品の輪で増え続けないための上限
	static constexpr int SHOTS_MAX = 4096;

	std::vector<ClassicShot> shots;
	std::vector<ClassicShot> pending;   // このコマに作られた弾（コマの終わりに shots へ入れる）
	int next_id = 1, next_cast = 1;
	std::vector<int> cast_counts;  // cast 番号ごとの今までの弾の数（cast − first_cast で引く）
	int first_cast = 1;
	int64_t frame_count = 0;       // 今までに進めたコマの数
	bool in_frame = false;         // step_frame の途中（新しい弾は pending へ）

	void clear();
	// 技の入口を出す。origin・aim は px。target は狙う相手（−1 可）。出した弾の数を返す。
	int cast(const ClassicBook &book, int skill, int owner, int team, Vec2 origin, Vec2 aim, int target, ClassicWorld &world);
	// 部品を直接出す（Lua の fire、#1496）。skill は −1 でよい。出した弾の数を返す。
	int cast_part(const ClassicBook &book, int part, int skill, int owner, int team, Vec2 origin, Vec2 aim, int target,
			ClassicWorld &world, bool death_line = false);
	void step_frame(const ClassicBook &book, ClassicWorld &world);
	// 召喚の光（#2243）を1つ出す。from から to（px）へ飛び、着いたら部品の絵・大きさに変わる。音・台詞も鳴らす。
	void spawn_summon_flash(const ClassicBook &book, int part, int skill, int owner, int team, Vec2 from, Vec2 to,
			ClassicWorld &world);
	int cancels_this_run = 0;      // 相殺の数（試験用。保存しない）
	// 弾を出さずに効いた部品（回復など、段階3）の「次の部品」を、at（px）から出す。出した弾の数を返す。
	int follow(const ClassicBook &book, int part, int skill, int owner, int team, Vec2 at, Vec2 dir, int target,
			ClassicWorld &world);
	// 弾を出さずに、部品の当たりを victim へ今すぐ1回与える（突撃の駆け込み、原作 0x550E70）。
	// ふつうの弾が当たったときと同じ処理（当たり・afterhit・afterdeath）を行う。damage < 0 か str が無ければ何もしない。
	void hit_now(const ClassicBook &book, int part, int skill, int owner, int team, int victim, ClassicWorld &world);

private:
	int spawn_part(const ClassicBook &book, int part, int skill, int owner, int team, int cast_id, Vec2 origin,
			Vec2 aim, int target, float extra_degree, int extra_wait, ClassicWorld &world, bool plain = false, bool contact_heal = false,
			bool death_line = false);
	void strike(const ClassicBook &book, ClassicShot &shot, const ClassicPart &part, int victim, ClassicWorld &world);
	// victim：当たって出したときの当たった相手（無ければ −1）。目標を渡さない次の部品はこの相手を目標にする（#1905）。
	void spawn_next(const ClassicBook &book, ClassicShot &from, Vec2 at, ClassicWorld &world, int victim = -1, bool range_terminal = false);
	bool cast_full(int cast_id, const ClassicBook &book, int skill) const;
	void count_cast(int cast_id);
	void step_chain(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world);
	void resolve_hits(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world);
	void stop_hit(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world, int struck);
	void finish(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world, bool range_terminal = false);
	bool move(const ClassicPart &part, ClassicShot &shot, int f, ClassicWorld &world, bool owner_foot = false);
	bool follow_lead(const ClassicPart &part, ClassicShot &shot);
	void step_wave(const ClassicPart &part, ClassicShot &shot, ClassicWorld &world);
	void resolve_cancel(const ClassicBook &book, ClassicWorld &world, ClassicShot &shot,
			const std::vector<ClassicShot *> &candidates);
};

// 投げる弾（throw・arc）の今の上がり方：地面を 1px 進むごとに高さが何 px 変わるか（上がるとき正）。
// 原作は毎コマ、前の位置から画面の上の新しい位置への向きを絵の角度にする（rotate が 0 のとき、0x54C0B0〜0x54C12C）。
// 描く側はこの値と地面の向きから絵の向きを作る。空中でない弾・ほかの型は 0。途中保存の値から毎回計算する。
float classic_shot_climb(const ClassicPart &part, const ClassicShot &shot);
float classic_shot_render_height(const ClassicPart &part, const ClassicShot &shot);

}  // namespace vx
