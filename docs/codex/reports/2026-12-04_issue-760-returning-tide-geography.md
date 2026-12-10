# 作業報告：空の作品から「返し潮の灯台」の戦略地図を作る

- 担当：Codex。仕様：Issue #760（親 #758・#643）。
- 作業枝：`codex/returning-tide-geography`。起点：`7f84209`。
- 作業場所：`C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

## 1. まとめ

戦略地図の拠点に「月ごとの収入」を追加した。横が1920の背景で、1500を超える位置にも拠点を配置して動かせる。空の作品で「返し潮の灯台」の地図と10拠点、初期非公開の城、道・開通待ち・退却路を再現した。作業用に保存して開き直し、書き出した作品を別フォルダーへ移して地図を読み直した。

![見本と同じ地図の構成を空の作品から作った状態。山明かり台の月収20金](images/2026-12-04_issue-760-returning-tide-geography.png)

| 確認 | 結果 |
|---|---|
| 拠点と勢力 | 10拠点の名前、座標、種類、持ち主、月収。四勢力の初期資金・行動順・色・本拠地・中立を照合 |
| 道と城 | 通常の道6本、うち開通待ち2本。方向つき退却路4本。灯台城は初期非公開 |
| 戦闘への設定 | 10拠点の地図参照を確認。野戦の180秒を含め、戦闘の制限時間を保持 |
| 保存と作品の移動 | 作業文書を開き直し、作品を別フォルダーへ移して照合。背景PNG、各戦場、通常プレイ側の四勢力の月収計算を確認 |

## 2. 変更と試験

- `strategy_map_editor.gd`：既存の `income` への入力欄と、大きな背景での表示・配置・ドラッグの範囲を追加した。小さい背景で使う従来の1500×1080の範囲は保持する。
- `editor_returning_tide_geography.gd`：見本の素材と値を参照し、ボタン、選択欄、地図へのクリックとドラッグで再制作する。画面が生成するIDに対応表を使って接続を比較する。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 地理の再制作・保存・移動（画面なし） | 68 | 0 |
| 同じ試験、Windows・1920×1080、画面記録込み | 69 | 0 |
| 戦略地図の履歴 | 19 | 0 |
| 作品設定と戦場の下見 | 10 | 0 |
| 戦略の作業文書 | 16 | 0 |

変更前は月収の入力欄とX=1600の新規配置で失敗した。戦闘本体、地図の読み書き、保存形式は変更していないため、照合値7本の個別実行は対象外。

## 3. 手で確かめる方法

1. 「戦略地図を作る」で新規を選び、「ツール」の「背景画像…」から幅1920の画像を選ぶ。
2. 画像の東側に拠点を置き、右の「月ごとの収入」を設定する。拠点をドラッグして位置を調整する。
3. 保存、開き直し、作品の書き出しを順に行い、拠点位置と月収が保持されることを確認する。

## 4. 残る確認

通常プレイでの横長地図のクリックは #762。人材・技と台本を同じ空作品につないで両勢力の結末へ進む確認は #758 で継続する。

## 5. 範囲検査

```
OK  docs/codex/reports/2026-12-04_issue-760-returning-tide-geography.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-760-returning-tide-geography.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd）
OK  prototypes/09_strategy/tests/editor_returning_tide_geography.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_geography.gd）
結果：OK 4 件、NG 0 件
```
