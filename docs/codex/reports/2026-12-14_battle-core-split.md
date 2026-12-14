# 報告：battle_core.cpp を役割ごとのファイルに分ける（#2023 段階1）

## したこと
- `prototypes/09_strategy/native/core/battle_core.cpp`（5683行）の関数を**中身を変えずに**次のファイルへ移した。

| ファイル | 中身 |
|---|---|
| battle_core.cpp | 全体の流れ：乱数・準備・命令・1刻み（step）・勝ち負け・照合値 |
| battle_squad_ai.cpp | 部隊の作戦＝CPU の判断（update_squad・付いて行く・隊長の交代・道を引く・退く） |
| battle_move_style.cpp | 動き方の型（原作式 classic の CPU の動き） |
| battle_unit.cpp | 1体の行動（狙い・攻撃の開始・技の予約・歩き方の選び分け） |
| battle_movement.cpp | 歩く・押し合い |
| battle_shots.cpp | 飛び道具（弾・ビーム・貫通・跳ね返り・連鎖・範囲・地面の効果） |
| battle_damage.cpp | 攻撃と被害の式・原作式の能力（vt）・倒れる |
| battle_effects.cpp | 効果（状態の変化） |
| battle_support.cpp | 回復・補助の技・対象選び |
| battle_summon.cpp | 召喚 |
| battle_classic.cpp | 原作式の技の戦闘側のつなぎ |
| battle_terrain.cpp | 地図の下調べ・地形の変化・危ない場所 |
| battle_pathfind.cpp | 道探し（A*） |
| battle_internal.h | 2つ以上のファイルで使う小さな部品（CLASSIC_PX・秒→刻みの換算） |

- 各ファイルの頭に、役割・入口の関数・新しい部品の足し方を書いた。`step()` には各段がどのファイルかの注を入れた。
- `native/core_tests/run_all.sh`：C++ 単体試験を全部まとめて組み立て・実行する（戦闘のファイルが増えても自動で拾う）。
- 移し方：関数ごとの範囲を機械的に切り出し、元のファイルの行（空行・見出し・include を除く）が全部どこかに残っていることを照合した。

## 確かめたこと
- 照合値（check_determinism）：`CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20`（分ける前と同じ）、同じ種で同じ結果：はい。
- C++ 単体試験：成功 13・失敗 0（`bash core_tests/run_all.sh`）。
- Godot の戦闘まわりの試験 152 本を、分ける前の .so と分けた後の .so で回して出力を比べた：違いは一時フォルダ名・辞書の表示順・終了時の警告だけ。失敗 2 本（check_battle_timeout・check_ground_skill）は分ける前も同じく失敗。
- 組み立て：`scons platform=linux target=template_release`・`scons platform=windows use_mingw=yes target=template_release`（godot-cpp 4.5、MinGW-w64 13.2、作業用の環境）。SConstruct は変えていない（core/*.cpp を自動で拾う）。

## 残り
- 段階2 の地図の文書 `docs/battle-code-map.md` はこの PR に入れた（各ファイルの頭から参照するため）。段階3 classic_skill.gd・battle_sim.gd、段階4 battle_native.cpp、段階5 CPU の判断の差し替え口（#2023）。
- 仕様書（docs/codex/tasks）の中の「battle_core.cpp の○○」という書き方は保護対象なので直していない。地図の文書で新しい場所を引けるようにする。
- Windows 用 .dll は作業用の環境の MinGW-w64 13.2（posix）で組んだ。前の .dll（作者 PC か別の環境で組んだもの）より約12%小さいが、設定（SConstruct）は同じ。Windows 実機での起動は未確認（クラウドでは確かめられない）。
