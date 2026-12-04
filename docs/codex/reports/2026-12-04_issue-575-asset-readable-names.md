# #575 素材を名前で選び、必要なときにIDを使う

素材の一覧では作者が付けた名前を読み、同名の素材にだけ区別用のIDを添えます。検索で一件に絞っても、この区別は維持します。どの素材でも説明に全IDを表示し、選んだ素材の設定から「IDをコピー」を押せます。名前とIDどちらの検索も今まで通りです。

![1366×768で同名素材を区別して選び、IDをコピーする画面](images/2026-12-04_asset-readable-names.png)

## 確認

- 変更前は名前が一意の素材にもIDが出ており、設定にも名前主体の見出しとIDのコピーがありませんでした。追加試験は成功27、失敗2でした。
- 修正後は画面なしで成功29、失敗0。Windowsの1920×1080と1366×768の各実画面で、検索・同名からの選択・クリップボードへのコピー・選んだ素材だけの設定変更を確認し、それぞれ成功31、失敗0。
- 同名の照合は現在のタブ内で、大文字と小文字を区別せずに行います。名前が空の場合は素材IDを表示します。素材データ、ファイル形式と履歴の保存処理は変更していません。

1. 素材モードで異なる名前と、同じ名前の素材を表示する。
2. 同名の一方をIDで絞り込み、その行をクリックする。
3. 右欄の「IDをコピー」を押す。貼り付けると選んだ素材のIDが出る。
4. 解除で一覧に戻り、選択が保たれることを確認する。

開始 `9e8de18`、枝 `codex/asset-shelf-readable-names`。作業中に `07d7c9d` の本線へ更新しました。範囲は素材の一覧・詳細とその既存試験です。

07d7c9d との統合後にも、目盛り18、粒子9、戦略の作品設定10、素材検索29、素材履歴26の合計92件が成功しました。

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-575-asset-readable-names.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_asset-readable-names.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/tool_assets.gd（許可：prototypes/09_strategy/scripts/editor/tool_assets.gd）
OK  prototypes/09_strategy/tests/editor_asset_search.gd（許可：prototypes/09_strategy/tests/editor_asset_search.gd）
結果：OK 4 件、NG 0 件
~~~
