# Issue #569 港の野戦後にLuaで次章を選ぶ

## 変更

「潮を越えて、石の砦へ」の東西の野戦で、勝利と敗北の行き先を同じLua条件に接続した。例として西は次の本文を使う。

```lua
return battle_result() == 'win' and base_owner('west_field') == faction_id()
```

真なら石砦へ向かう章、偽なら港への帰還章を開く。勝利記録だけでは開かず、野戦の結果が拠点の領有へ反映されたことも確認する。作者は既存の戦略イベントの条件欄から本文と行き先を編集できる。

## 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 修正前、東西の野戦に作者のLua場面があるか | 2 | 2 |
| 西の主力、野戦勝利→攻城勝利→結末。Windows 1920×1080 | 40 | 0 |
| 東の先触れ、野戦敗北→帰還の結末。Windows 1920×1080 | 25 | 0 |
| 既存の同梱作品のタイトル入口 | 8 | 0 |
| 既存の戦略イベントLua条件エディター | 13 | 0 |
| 変更の範囲 | 4ファイル | 0 |

通常タイトルの「潮を越えて、石の砦へ」を遊ぶから、それぞれ新しいプロフィールで開始した。野戦は西の主力34人対21人、東の先触れ1人対21人。通常の戦闘画面でF5、保存してタイトルへ、通常ロードを操作した。西の野戦は32刻みで保存し1099刻みで勝利。石砦は傷んだ門の状態を496刻みで保存し、再開後715刻みで門を壊して723刻みで入城、1357刻みで勝利した。東は30刻みで保存し289刻みで敗北した。決着の保存枠からLuaを通ってそれぞれの章へ進み、結末後の再ロードでも領地と経験値を重複させなかった。

両勢力で、勝利でも領有が違えば偽、敗北なら領有が一致しても偽になることを確認した。実戦は前述の二経路、反対の組み合わせには従来の #465 と #471 の実戦確認がある。今回の開始点は 41b6f71f2358d473e6acb675a84ddbefb24a80b2。地図の形式・戦闘の計算は変更していない。この試験では同梱の作品を使い、作品フォルダーの移設やOSをまたぐ検証を含めていない。

## 画面で確認する

1. タイトルの「潮を越えて、石の砦へ」を遊ぶを押し、勢力を選ぶ。
2. 西の主力で勝ち、保存枠を開き直して赤礁の石砦へ進む。
3. 東の先触れだけで敗れた保存枠では、北岬へ向かわず帰還の章が開く。
4. Windowsの実画面で自動確認する場合は editor_harbor_lua_chapters.gd に case=west または case=east をユーザー引数で渡す。経路ごとに空のAPPDATAを使う。

作業枝 codex/harbor-lua-chapters。変更は同梱の作品、専用の通し試験、既存試験の戦場の照合部分、この報告に限る。

```
text
OK  docs/codex/reports/2026-12-04_issue-569-harbor-lua-chapters.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/data/strategy/harbor_field_and_siege.json（許可：prototypes/09_strategy/data/strategy/harbor_field_and_siege.json）
OK  prototypes/09_strategy/tests/editor_harbor_field_and_siege.gd（許可：prototypes/09_strategy/tests/editor_harbor_field_and_siege.gd）
OK  prototypes/09_strategy/tests/editor_harbor_lua_chapters.gd（許可：prototypes/09_strategy/tests/editor_harbor_lua_chapters.gd）
結果：OK 4 件、NG 0 件
```
