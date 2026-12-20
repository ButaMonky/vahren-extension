# #658: Default foot for newly imported horizontal square-frame PNGs

Confirmed in an isolated Windows Godot 4.7.2 OpenGL Compatibility session, 1920×1080, using generated assets only. The test clicked the two normal Materials → Animation import buttons by GUI coordinates and supplied the selected files through the real FileDialog signal. It did not use the physical mouse or type into the operating-system picker.

- On `45f24fe2`, the two 8×8 numbered frames and the equivalent 16×8 sheet had identical full RGBA data, numeric order, transparency and default 12 fps loop. The sequence foot was (4,7) but the sheet foot was (4,6). Drawing each imported frame with its stored foot at screen Y=16 placed the bottom red pixel at Y=16 and Y=17. The dedicated test reported 12 matched results and the two expected mismatches.
- With the change, both registered feet are (4,7) and both GPU bottom pixels are at Y=16. Dedicated test: 14/14. A second import with the same basename creates a distinct ID; the already-registered image bytes and explicitly edited (2,3) foot are unchanged. The 8×8 single-frame PNG and the 17×8 strip keep the previous inferred counts and (4,6) foot.

The only product edit concerns the default written when a new eligible sheet is imported. Existing assets, renderer, battle logic, persistence format, and user installation are unchanged. The GPU fixture is an anchored clip draw, not a full-playthrough battle. Run the dedicated test in a disposable graphical checkout with an isolated user profile: `godot --path prototypes/09_strategy --script res://tests/editor_issue_658_import_foot.gd`.

Existing editor_png_animation.gd headless regression: 5/5 (stock sheet, both stock animations, natural-order numbered PNG import, mixed-dimension rejection).
