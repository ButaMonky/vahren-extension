# ISSUE-830：組み替えて使える農村の等角ドット絵素材セット

親 #654。担当 Dot。起点は prototypes-02-09 の b5911390e7a0df6bec31a0b93a89f44c5e433642。仕様書のみの枝は codex/830-dot-rural-scope、制作枝は codex/830-dot-rural-kit。作者は 2026-12-12 に本仕様書1枚の追加と、下記範囲の農村素材制作を承認した。担当記録は #228。

## 成果・品質基準

- 既存の畑素材と破損する木柵を確認し、使えるものは再利用。農家および風車の壁・角・屋根・入口、畑の境界と端、小物と家畜を同じグリッドで組み合わせられるようにする。風車の羽根、家畜の待機と走り、必要な破損差分を揃える。挙動の追加は本作業に混ぜず、別のIssueで扱う。
- 透過PNGと固有ID、ピクセルの足元、占有マスを素材単位で記録。必要な高さ・通行・向き・コマ順も一覧化する。道具・自作方法・出所を同梱し、参考画像の絵柄・配置・資産を転用しない。
- 量産前に代表の建物、木、小物、床境界を既存のユニット・地形と並べ、実際の倍率で斜めと真上を確認。形が黒くつぶれないこと、木・家の判別、足元・境界の継ぎ目、隣接時の占有を先に確かめる。
- 同じ部品で配置の異なる見本を2つ作る。既存マップエディターで取り込み、配置、保存、再読込を確認し、両配置の確認画像、一覧、再開手順を報告する。ヘッドレスのみで確認した項目と実描画・実操作は区別する。
- 共有素材定義、既存地図、ゲーム本体・エディター実装は変更しない。現代街は別セット。範囲外の問題は再現・期待値・影響を切り分ける。

## 変更範囲

```scope
allow: prototypes/09_strategy/assets/author_kits/rural_830/**
allow: docs/codex/reports/issue-830-rural-kit/**
deny: prototypes/09_strategy/scripts/**
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```

本仕様書1枚の追加は作者が指定した保護文書保守として別PRにし、標準範囲検査の結果と個別確認をそのPRに記録する。実装のPRを別にし、本線へ直接push・マージしない。

[#830](https://github.com/ButaMonky/vahren-extension/issues/830) · [#654](https://github.com/ButaMonky/vahren-extension/issues/654) · [#228 担当記録](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7630980393)
