# 作業報告：#1650 汎用フィルタの置き換え・終了時の描画資源解放

- 作業した人：Dot 3番／日付：2026-12-18
- ブランチ：`dot/1650-cutscene-filter-pass-lifetime`（元：`prototypes-02-09`）
- 仕様書：`docs/codex/tasks/ISSUE-1650-cutscene-filter-pass-lifetime.md`
- 作業場所：独立作業木。試験はWindows標準ランナーの隔離先。
- 提出起点：`32799cc44cf597888fdaccbd2aeb1d8087a5fdef`。実測起点：`bb13c05b30d6168788dced9175647a1325ac07a7`。
- プルリクエスト：作成前。[担当と範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7817263247)・[起点更新](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7831014596)。

## 1. まとめ

フィルタを取り替えたときやその場面を閉じたときに、使い終えた描画素材への自己参照が残る問題を直した。試験では修正前に4経路で残っていた素材が、修正後はすべて解放された。使っている間の設定と動きは同じ専用試験で保護した。

## 2. 仕様の項目ごとの結果（実測はbb13）

| 項目 | 修正前 | 修正後 |
| --- | --- | --- |
| Windows標準ランナーの専用試験 | 17成功・想定した4失敗、実終了1 | 21成功・0失敗、実終了0 |
| 退出したmaterial（ぼかし→反転、反転→素材のみ、free、queue_free） | 2／1／2／1 | 全経路0 |
| 退出したviewport | 全経路0 | 全経路0 |
| 現役uniform・キー・出力・余白・再入場 | 専用試験の既存動作確認は成功 | 同じ確認が成功 |

## 3. 変えた・作ったファイル

| ファイル | 新規／変更 | 内容 |
| --- | --- | --- |
| `docs/codex/tasks/ISSUE-1650-cutscene-filter-pass-lifetime.md` | 新規 | 許可4葉と合否を先行固定 |
| `prototypes/09_strategy/scripts/strategy/cutscene_filters.gd` | 変更 | コールバックが辞書自身を保持しない一箇所。製品結果Git blob `6447be17462268f20c2194f23e9951ef6f5d79c7` |
| `prototypes/09_strategy/tests/check_cutscene_filter_pass_lifetime.gd` | 新規 | 4経路のviewport/material と利用中の値の判定。同一試験Git blob `5777fbfb74346abfdda3adbe664d0493ce5d361a` |
| 本報告 | 新規 | 実測と未測の区分 |

## 4. 増やした公開関数

なし。

## 5. 実行した試験と結果

Windows 4.7.2 stable official・PowerShell標準ランナーで `tools/run_tests.ps1 -Tests check_cutscene_filter_pass_lifetime`。構文確認は同じ比較用試験で終了0・診断0。最初の試験原稿の構文失敗（型推論2箇所、判定0）は比較から除外した。解除の実比較では同じ専用試験を旧新各1回、終了後に自分の対象と所有プロセスがないことを確認した。

```text
（旧）フィルタ描画部品の再入場・解放：成功 17 件、失敗 4 件
（新）フィルタ描画部品の再入場・解放：成功 21 件、失敗 0 件
```

旧872 B・SHA-256 `401b4d591d5dcbcae77da0b438f03a4a4aa672f47ecec57a34fddaebcf62c234`。新154 B・SHA-256 `2cffa7a09c415c9ac518e918cc7344222de6134077b387a13c6249d4d832918d`。旧末尾の描画資源の残留診断は新では消失。両方のimport生217,205 B・SHA-256 `7a4f1f1070e0cfa34c7438e7bd4eca22b686184cb0e524c12ff994c4d0d1af52` は一致し、Lua初期化警告は既存のまま。既存の画面あり回帰 `tests/cutscene_filters.gd` は未再走。

## 6. 手で確かめる方法

ユーザー向けの新しいメニューはない。上の標準ランナーで対象試験を選び、修正版では21成功・0失敗と解放後残留0を確認する。

## 7. やり残し

`32799cc44cf597888fdaccbd2aeb1d8087a5fdef` で対象・直接確認した保護・標準ランナーのblobは同じだが、これは静的照合。最新起点での実走/CI、GPU画素・ゲーム表示・縁取り・シャドーの接続は未確認。描画パス生成/静止時の最適化を含まない。

## 8. 判断

製品の既存APIや既定値を変えず、自己参照を断つ一箇所の変更に限定した。影響の範囲を広げずに、同じ入力の旧新比較で確認できるため。

## 9. 別件

既存フィルタ部品から普通PNGの縁取りを接続する作業は別。

## 10. コミットの区分

実測用の私有履歴は仕様 `710588ff` → 専用試験 `27521f7d` → 試験型注釈 `4640d855` → 製品 `6e7e0c50`。提出用の最新起点のコミット（この報告の直前まで）は次のとおり。

```text
8ad93e6e フィルタ描画部品の終了時解放を仕様化
cb99aa52 描画資源の置換と終了を確認する専用試験を追加
d34c3ba9 フィルタ描画部品が終了後に素材を保持しないようにする
```
