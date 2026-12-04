# #666 橋の崩落の絵からコマごとの当たり判定を作る

「ギミック」の「コマ表」で、連番のトラックと道筋を選び、使いたいコマへ移る。「表示中のコマに当たり判定を追加」で、その絵の区間に含まれる戦闘の刻みと、道筋上の1マスを新しい判定の帯へ写す。帯に移ったら、必要に応じて地図上の範囲とダメージを変えられる。

判定の帯は、短いものでも左側で移動、右端で伸縮できる。どちらも戦闘の1刻み単位。絵の速度が戦闘の刻みより細かく、そこに戦闘の刻みがないコマは、空の判定を作らず調整を案内する。同梱のPNGシートも実際の枚数を使う。絵の速度や道筋を変更する場合、写した判定の時間と範囲は個別に調整する。

![橋の崩落中、真上と斜めに同じ当たり判定が出る](images/bridge-frame-hazard-preview.png)

新規の40×30の地図で、橋へ攻守あわせて20人が乗る条件を作った。崩落が始まってからの30〜31刻みと34〜35刻みに、それぞれ別の1マスの判定を置いた。真上・斜めで前後に往復し、判定と通れる足場が同じ時刻に切り替わり、同じ時刻へ戻ると画素も一致した。保存先を移動して開き直し、ゲーム用に書き出した。

通常戦闘では53刻み目、攻め8人・守り13人が橋に乗ったところで一度だけ発動し、9000刻みで時間切れとなった。戦闘では崩落の絵を描画し、判定の囲いは登録しない。別の戦闘試験で、前後の判定の狭さと広さ、区域外の無傷、終了後に追加ダメージがないことを体力で確認した。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| ギミックのコマ表・帯・同梱シート | 22 | 0 |
| 空の地図から橋の崩落を制作して通常戦闘、1920×1080の真上と斜め | 27 | 0 |
| 見本の街の雨と木橋 | 14 | 0 |
| 戦闘演出の重ね順 | 16 | 0 |

既存の当たり判定トラックを使い、地図形式と戦闘計算は既存のまま。試験が地図の作者用パレットを生成したため作業枝から片づけた。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-666-bridge-frame-hazard.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/bridge-frame-hazard-preview.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/gimmick_frame_sheet.gd（許可：prototypes/09_strategy/scripts/editor/gimmick_frame_sheet.gd）
OK  prototypes/09_strategy/scripts/editor/gimmick_schema.gd（許可：prototypes/09_strategy/scripts/editor/gimmick_schema.gd）
OK  prototypes/09_strategy/scripts/editor/timeline_view.gd（許可：prototypes/09_strategy/scripts/editor/timeline_view.gd）
OK  prototypes/09_strategy/scripts/editor/tool_gimmick.gd（許可：prototypes/09_strategy/scripts/editor/tool_gimmick.gd）
OK  prototypes/09_strategy/scripts/gimmick_view.gd（許可：prototypes/09_strategy/scripts/gimmick_view.gd）
OK  prototypes/09_strategy/tests/check_town_bridge_event.gd（許可：prototypes/09_strategy/tests/check_town_bridge_event.gd）
OK  prototypes/09_strategy/tests/editor_bridge_from_empty.gd（許可：prototypes/09_strategy/tests/editor_bridge_from_empty.gd）
OK  prototypes/09_strategy/tests/editor_gimmick_timeline_modes.gd（許可：prototypes/09_strategy/tests/editor_gimmick_timeline_modes.gd）
結果：OK 10 件、NG 0 件
```
