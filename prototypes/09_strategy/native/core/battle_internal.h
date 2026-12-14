// 戦闘の計算のファイル（battle_*.cpp）どうしで使う、小さな共通の部品。
// battle_core.cpp を節ごとのファイルに分けたとき、2つ以上のファイルで使う部品だけをここへ移した（中身は分ける前と同じ）。
// 外（native/godot や試験）からは battle_core.h だけを読めばよい。このファイルは戦闘の計算の中だけで使う。
#pragma once

#include "battle_core.h"
#include "battle_combat.h"   // 能力の計算の型（ステータスとダメージの式）
#include "battle_tactics.h"  // CPU の思考の型（狙い・動き方）

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <limits>
#include <utility>

namespace vx {

// 原作の 1マス＝32px（原作式の技と、動き方の型 classic で使う換算）
constexpr float CLASSIC_PX = 32.0f;

// 制作画面の秒数を、始まりから数えた刻みに切り上げる。
inline int ground_field_ticks(double seconds, int rate) {
	return std::max(1, (int)std::ceil(seconds * rate - 1e-7));
}

// 連射の間隔などの秒数を刻みに切り上げる（0 もありうる）。
inline int projectile_volley_ticks(double seconds, int rate) {
	return std::max(0, (int)std::ceil(seconds * rate - 1e-7));
}

} // namespace vx
