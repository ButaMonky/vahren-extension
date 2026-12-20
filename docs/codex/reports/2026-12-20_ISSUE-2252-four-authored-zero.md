# 作業報告 ISSUE-2252 明示ゼロ寸法の確認済み4部品

- 担当：6番。日付：2026-12-20 JST。
- 枝：`dot/2252-four-authored-zero` → `prototypes-02-09`。隔離Windows作業コピー。
- 管理仕様：`docs/codex/tasks/ISSUE-2252-four-authored-zero.md`。承認 #228 comment-7880536818／#2252 comment-7880536652。
- 開始コミット：`5ed55178f59a7938e922c9c39dc860bd1d801811`。管理コミット：`b1fd44e2c294e15a9c6331de346161afb4c64733`。管理仕様の正規LF SHA-256：`1006b81437cb1d88cf54e7ed03b28d7855216afb347b56264ed0dc1a2a702974`。
- [Draft PR の検索](https://github.com/ButaMonky/vahren-extension/pulls?q=head%3Adot%2F2252-four-authored-zero)。

## 実施と確認

| 対象 | 結果 |
|---|---|
| Babylon の `nt3`、`nt3b`、`nt8` と眼弾 `nt3b_r` | 完全参照と描画形状の既知値が一致する時だけ、解決後のコピーに既存フラグを付ける。 |
| 明示フラグ、原作互換外の別Ref・絵・数値・方向 | 変更しない。既存鞭/Abeの条件も維持。 |
| 拡大後の正寸法・役割・HP・衝突・発火 | 描画だけを分離し、Native辞書と非対象演出・戦闘を変えない。 |

変更は `prototypes/09_strategy/scripts/classic_skill.gd` と `prototypes/09_strategy/tests/classic_zero_body_test.gd`。非公開関数 `_imported_four_zero_size(ref, fields)` が非該当は入力を、その4件に限り既存描画フラグ付きのコピーを返す。公開API・Native・DLL・素材・実配備・保存は無変更。

## 試験

Godot 4.7.2 Windows、`--headless --path prototypes/09_strategy --script res://tests/<試験名>`。 `classic_skill.gd` は `--check-only`。管理コミット基準のコード・試験の範囲検査 OK 2 / NG 0。

- `classic_zero_body_test.gd` 新規52対照：変更前は陽性4件だけ失敗。変更後は失敗0、既存の陽性・負対照も維持。
- `check_classic_part_looks.gd` 11/11、`check_classic_missile.gd` 20/20、`check_issue_2248_omochi_size.gd` 19/19。RU光線90/90、既存の加算描画15/15。
- 最新5ed候補をWindows AMD/OpenGLの隔離画面で通常戦闘→実ClassicShotLayerに渡した。ゼロ寸法の4件で背景と異なる画素1825/1856/5552/404→0。正寸法6件はRGBA同一。元の2グラフにフラグを付けた別の戦闘比較では、2×260更新で位置・HP・弾・通知・描画入力一致。通常戦闘から取得した各対象描画行を同じ画面条件に分離した比較であり、全画面一致ではない。
- 原作0.67の局所描画命令は20条件でゼロ軸を保持。GPU全体や原作の通常発動結果は未確認。[既存Issueの証拠](https://github.com/ButaMonky/vahren-extension/issues/2252#issuecomment-7880504207)。

## 確認方法

1. 素材不要の `classic_zero_body_test.gd` を実行し、既存鞭・Abeと追加4参照の失敗0を確認する。
2. 実配備の検証環境があれば、Babylonと回転する眼弾の対象部品を通常戦闘で出し、ゼロ寸法のコマと伸長後を比較する。
3. 元と同じ当たり・HP・通知のまま、ゼロ時の原寸絵だけ消えることを確認する。

## 範囲外・次

通常光線の別参照は試験内で目的部品が発動せず未確認。原作GPU比較・実配備・前面操作・ほかのゼロ寸法・別の値や形状の推定はしていない。#2607を先行するためこのDraftを自分では取り込まない。管理コミット `b1fd44e2`、製品・試験コミット `e79c4a5`、本報告。

