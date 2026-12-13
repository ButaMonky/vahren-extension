# 制限時間の設定と、戦闘エンジンが返す時間切れの値。
extends RefCounted

const DEFAULT_SECONDS := 300
const MAX_AUTHORED_SECONDS := 3600
const BASE_FIELD := "battle_time_limit_sec"
const RULE_FIELD := "time_limit_sec"
const TIMEOUT_WINNER := 2


# 指定がない戦闘や範囲外の指定は、従来の戦闘ルールに任せる。
static func authored_seconds(value: Variant) -> int:
	if not (value is int or value is float):
		return 0
	var seconds := float(value)
	if not is_finite(seconds) or seconds < 1.0 or seconds > MAX_AUTHORED_SECONDS or floorf(seconds) != seconds:
		return 0
	return int(seconds)


# 両軍が同じ刻みに全滅した（相打ち）か（#1787・#1791）。戦闘の計算（C++）は相打ちも時間切れと同じ値（2）で返し、
#   守り側の勝ちとする（#1311 の作者決定）。勝敗は変えず、青・赤の生き残りが 0 かどうかを読むだけで見分ける。
#   戦闘画面（main.gd）と戦略へ返す戦闘結果（strategy_battle.gd）の両方がこの1か所の決まりを使う。
static func is_mutual_destruction(winner: int, alive_blue: int, alive_red: int) -> bool:
	return winner == TIMEOUT_WINNER and alive_blue == 0 and alive_red == 0
