# #971 描き方を Forward+ に変える

- 担当：Claude ／ ブランチ：claude/forward-plus
- 作者の決定（12/5 12:00）：面光源・線光源の影を出すため Forward+ に。設計は Projects の claude/mmd-3d-layer-design.md。

## 変えたこと（project.godot）
- `renderer/rendering_method`：gl_compatibility → **forward_plus**（パソコン）。スマホ向けの設定（.mobile）は今のまま。
- `rendering_device/fallback_to_opengl3=true`・`fallback_to_d3d12=true` を明記：Vulkan が使えない PC では D3D12、それも無ければ OpenGL（Compatibility）で自動で起動する。この作業環境で Vulkan が無い状態のとき、自動で OpenGL に切り替わって起動することを確かめた。

## 2D の見た目が変わらないこと
- マップエディター（斜め画面、1920×1080）：Compatibility と Forward+ で、色の差が 8 を超える画素は 207 万画素中 19 画素（文字のふち）。
- 戦闘画面（城の地図、同じ場面）：左が Compatibility、右が Forward+。差は HUD の数字（FPS・経過時間）と動きのずれだけで、絵は同じ。
![戦闘画面の比べ](images/2026-12-05_forward-plus-battle.png)

## 試験
- `editor_region_workflow`（xvfb、Forward+）47/0。
- 作業環境：Vulkan のソフト描画（mesa の lavapipe）を入れたので、xvfb の試験は Forward+ で動く。Vulkan が無い環境では自動で OpenGL で動く。

## 動く PC の目安
- Forward+：Vulkan 1.0 か D3D12 の内蔵グラフィックス（Intel HD 510＝Skylake／AMD Radeon R5＝Kaveri 以降）。それより古い PC は自動で Compatibility（面・線光源の影が出ないだけ）。
