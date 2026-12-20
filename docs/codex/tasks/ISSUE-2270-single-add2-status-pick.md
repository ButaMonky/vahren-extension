# #2270 原作由来の単独 add2 の候補抽選

通常ダメージ後、既存の確率抽選に成功した後に限り、原作移植部品に明示されたboolean trueの印があり、直接add・add_allの有効指定がなく、もとの候補が厳密に1件で既知の状態異常なら、候補の抽選を1回進め、0番を使う。次の耐性・量・後続の乱数を原作順に戻す。他の既存経路は変えない。原作区間・実配備の通常再生の比較は #2270／研究 #176。

- The opt-in counts raw source slots, before the legacy name filter. A comma-delimited string with a leading, trailing, or whitespace-only extra slot, or an array with any extra slot, is not the confirmed singleton form. These cases retain their legacy behavior; the original binary's treatment of empty DAT source slots is outside this acceptance.
- GDSの部品欄は厳密boolの独立した vt_status_single_pick。出所情報のないデータを技IDや既存vt_draw等から推測しない。
- Nativeは互換の印＋候補一件の場合にだけ既存の内部選択整数を2と解釈。従来のワイヤーadd_pick=0/1と範囲外値の丸め、回復/召喚/能力・候補複数／未知・無印・確率不成功を保持。既存checkpointの整数フィールドのまま、版/保存コードを変えない。候補抽選の回数が違う承認範囲では後続HP・ゲージの照合値の変化が意図された結果。
- Windows隔離、素材なし固定seed。印ありと同じ候補の重複で乱数だけを1回進めた対照の一致、初弾・位置・初HP、他経路の非変化を確認。公式SConsのDLLをコミットしない。私用変換・現用の4配備stage・現用PCは対象外（原作相当の印が無い既存配備は未更新）。

#2270 comment-7883411955 / #228 comment-7883412307

```scope
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/native/core/battle_damage.cpp
allow: prototypes/09_strategy/tests/check_issue_1894_classic_status.gd
allow: docs/codex/reports/2026-12-20_ISSUE-2270-single-add2-status-pick.md
```
