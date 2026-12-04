# #640 戦闘で撤退した後の章分岐

起点 cfd1033038d4f7e126cd5c3f7ac05f6a4f451ee8、枝 codex/chapter-retreat-route。作業場所 C:/Users/Saito/AppData/Local/Temp/vahren-chapter-retreat。

| 項目 | 結果 |
|---|---|
| 戦闘場面の撤退先 | できた。従来の勝敗と別に「撤退した後」を設定し、下見でも選べる |
| 通常戦闘から帰還 | できた。退却を戦略の保存データへ記録し、結果を閉じた後に指定先へ一度進む |
| 旧作品とLua | できた。通常決着時の battle_result() は従来通り。退却時は攻守とも物語では lose を返し、battle_withdrew() で退却を判別できる。撤退先が未設定なら敗北先に進む |
| 参照確認 | できた。無効な撤退先は台本検証の対象。作成画面で参照先を削除するには、先に撤退の参照を外す |
| 章全体の目標確認 | 一部。戦闘場面から撤退の行き先までを対象とした。章ごとの目標検査と独自キャンペーンの全経路は #640 と #643 で継続 |

- scenario_event は撤退先の検証と Lua 条件を扱う。scenario_event_editor と scenario_event_view は編集欄、下見の選択肢を追加した。
- scenario_project_inspector は撤退先も到達先としてたどる。strategy_main は帰還時の撤退の記録と消費を行う。戦闘計算や勝敗の戦略処理は既存の仕組みを使う。
- 戦闘場面で「撤退した後」を選択し、好きな場面を指定する。下見で「撤退した場合」を押す。通常の出撃後に決着前の退却を行い、戦闘結果を閉じる。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 撤退分岐専用（headless） | 18 | 0 |
| 編集から通常戦闘までの描画試験（1920×1080） | 16 | 0 |
| 戦略イベント | 10 | 0 |
| 結末ごとの次章 | 14 | 0 |
| 戦闘結果の保存と再開 | 20 | 0 |
| Lua条件の作者画面 | 13 | 0 |

変更前の専用試験は3成功・6失敗。通常戦闘の攻め手で実際に退出し、戦略の保存データから復元後に指定シーンへ進むことを確認した。レビューで、守備側が退却すると戦闘の勝敗値が勝利のまま物語に渡ることを確認し、物語の結果を下見と同じ敗北・撤退へそろえた。戦場の勝敗・領地処理はこの作業の範囲外。守備側は分岐の試験で確認し、実際の操作と、タイトル画面のファイル選択からの撤退結果の再開は未実施。

[撤退先を設定する画面](images/chapter-retreat-route-640.png)

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_event.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_main.gd
allow: prototypes/09_strategy/tests/check_chapter_retreat_route.gd
allow: docs/codex/reports/2026-12-04_ISSUE-640-retreat.md
allow: docs/codex/reports/images/chapter-retreat-route-640.png
```
