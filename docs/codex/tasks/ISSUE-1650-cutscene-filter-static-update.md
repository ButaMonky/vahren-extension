# #1650 B 静止した縁取りの描画を変化時の1回に抑える

- 担当：Dot 3番。[正式担当・起点・4ファイル](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7833079031)
- 起点 `cc897f816229d3d6691342916162df8ab7c26ae6`（[起点追補](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7833783336)）。起点追補前の実測は `5a966f97b2d01c4cddf927e1aa253c76225dc906`。#2420 の終了資源対策は別で統合済み。作業枝 `dot/1650-cutscene-filter-static-update`。
- 本ファイルだけを先にコミット。普通の立ち絵・既存UIからの接続と実ゲーム、保存済み旧ONの扱いは後段C。

## 入口と動かし方

既存FilterStackの `setup/update` の既定はこれまでどおり連続描画。静止画像の明示入口 `submit_static(source, filter, source_revision)` は、通常画像のTexture2D・有効な単独 `border` ・正の有限幅・既定意味の有限ぼかし・正規色・キーなしだけを受理する。結果は `dirty`（新しい入力を受付）、`same`（同じ）、`unsupported`（処理不要／非対象）。OFF・幅0・キー付きやキーなしでも時間で動く他効果は、この入口で割当・値書込をしない。既存の動的呼出では以前と同じ式、素材、キー、画面を使う。余白上限512を越す要求を静かに削らず非対象とする。UI・他帯・保存・他効果の既定は変更しない。

静止入口が所有する5面（元、輪郭、横、縦、合成）は全て初期待機。元Textureの内容世代・寸法、サイズ、ぼかし、色のsnapshotで変更だけを検出し、全入力セット後に一世代一回全5面をONCE。ぼかし・色・同寸法の画像変更は余白が同じなら面を再確保せず、寸法／余白が変わる場合だけ再構成する。変更がなければ再構成、uniform、再アームなし。既存の通常入口で戻した時は静止所有を解放して正常な通常描画へ戻れ、再選択で古い出力を出さない。既存のshader、全体描画の負荷判定、字幕を変えない。

## 実証の区分

同一試験の旧REDから開始。headlessの部品入口／型／割当の実結果は、窓・実RenderingServer・画素の証明にしない。通常窓の同postで、旧ALWAYSの実対照と初回5面・描画後待機、同値350（画素は300/350の抜き取り）、色だけ、画像内容世代だけ、幅と寸法、解除と再入場を照合。既存動的はキー4時点RGBA旧新一致と、キーが無くても時刻で流れる既存放射筋経路。半透明元絵を通常背景の黒／白両方、外縁・穴・遠い透明を別々に照合。rootの実ROIとstageの透明度は意味が違う。GPU性能値や本物の普通PNG作者試遊は未測のままなら明記。既存試験・runnerは変更しない。

```scope
allow: docs/codex/tasks/ISSUE-1650-cutscene-filter-static-update.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_filters.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_filter_static_update.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1650-cutscene-filter-static-update.md
```
