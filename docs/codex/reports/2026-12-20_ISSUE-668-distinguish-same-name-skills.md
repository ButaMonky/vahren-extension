# #668 戦闘技一覧の同名識別

- #668 comment-7883113697 / #228 comment-7883113999。着手 bbb30d1d、20f00f4e を通常同期。#711 の同名人材・往復とは別で、人材から開く戦闘技主一覧だけ。

- Review of the first candidate found a real regression: Godot ItemList searches the visible text, so a "[1] " prefix prevented T from finding "Twin strike". At 1920×1080 the revised fixture failed on the old candidate (20 passed, 3 failed, including the actual T key event).
- The editor keeps the plain name as row text, uses a small separate LEFT number badge for duplicate names, and still exposes the full stable skill ID in the tooltip. Renaming refreshes only the old and new groups. The cached number textures are created from a local bitmap; no new image file or theme dependency.
- The synchronized aea48ed6 baseline plus this patch: Windows AMD OpenGL 1920×1080 25/25 (viewport T key, then reset to a distinct ID before clicking), 1366×768 26/26 (viewport T key, long Japanese names, and left-badge GPU pixels present on both duplicate rows but absent on the unique row; explicit selection for the second route), headless 23/23; related person editor 26/26 and passive assignment 9/9. Tested exact IDs, stable order and badges after reload, natural name search, badge removal/restoration on rename, assignment and person Undo/Redo. No OS keyboard/mouse input or use of an existing project file; no saves or other screens modified.
