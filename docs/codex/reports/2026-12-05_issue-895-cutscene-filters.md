# #895 演出のフィルタ効果の部品（第1段）

- 担当：Claude ／ 起点：eb72af1（prototypes-02-09）／ ブランチ：claude/cutscene-filters
- 作者の依頼（12/5 00:36）：演出のエフェクトは Codex に振らず Claude が作る。目標の一覧は Projects の claude/effect-targets.md。

## 作ったもの
- `scripts/strategy/cutscene_filters.gd`：物の絵に `filters`（TASK-118 と同じ形）を上から順にかける部品。
  - 子画面（SubViewport）を1段ずつつなぎ、後の段ほど外側に入れ子にする（同じコマで内側＝前の段から描かれるので、1コマ遅れが出ない）。
  - `setup(絵, filters)` で組み立て、`update(帯の中の時刻)` でキーの値を入れる。`output` が仕上がりの絵、`padding` が外へ広がる分の余白（キーで一番大きい時に合わせる）。
  - `validate(filters)`：知らない種類・無い項目・範囲の外・17個以上を弾く。`enabled: false` はかけない。
- フィルタ（AviUtl の呼び名と項目）：
  | type | 呼び名 | 項目 |
  |---|---|---|
  | blur | ぼかし | range・aspect |
  | color_correct | 色調補正 | brightness・contrast・hue・luminance・saturation（100 で変化なし） |
  | monochrome | 単色化 | color・strength・keep_luminance |
  | glow | グロー | strength・range・threshold・color（空なら元の色） |
  | border | 縁取り | size・blur（size に対する %）・color。**重ねれば多重の縁取り**（テロップ） |
  | shadow | シャドー | x・y・density・diffusion・color・shadow_only |
- シェーダー：`cutscene_filter_blur`（一方向のガウス、透明度を掛けて混ぜるのでふちが黒ずまない）・`cutscene_filter_color`（色調補正と単色化）・`cutscene_filter_silhouette`（広げる・ずらす・明るい所を取り出す）・`cutscene_filter_composite`（下に敷く・影のみ・光として足す）。

## まだ繋いでいない所（わざと）
- `cutscene_canvas.gd`・`cutscene_editor.gd` には繋いでいない。TASK-114〜117（PR #635、Codex 向け）と同じファイルなので、重ならないように部品だけ先に作った。帯に `filters` を持たせて描く所と画面は TASK-118 で、この部品を使う。

## 試験
- `tests/cutscene_filters.gd`（画面あり：`xvfb-run ... godot --path . --script res://tests/cutscene_filters.gd`）：28/0。
  - フィルタ無し＝元のまま、ぼかしのにじみと黒ずみ無し、明るさ0・彩度0、単色化、グローの広がりとしきい値、縁取りの幅と外の透明、**3重の縁取り（黄→赤→青、各3px）**、シャドーのずれ・下に敷く・影のみ、無効、順番で結果が変わる、キーで値が変わる、余白、検査5種。
- `tests/cutscene_filters_demo.gd`：見本の絵を書き出す（下の画像）。

![見本](images/2026-12-05_issue-895-filters-demo.png)
![各フィルタ](images/2026-12-05_issue-895-filters-sheet.png)

## 気づいたこと・残り
- 縁取りは円く広げる点の取り方なので、斜めで幅が ±1px ほど揺れる。太い縁ではぼかし（blur）を少し足すと目立たない。
- 次の段：生成する光（放射の筋・光芒・レンズフレア）、衝撃波 #868、作者の見本「衝撃波テクスチャ」に要る 極座標変換・タービュレントディスプレイス・波形ワープ・放射ブラー・レベル補正・ルミナンスキー。
