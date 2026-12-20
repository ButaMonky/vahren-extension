# Specification: #2443 / #1650 attached outline width zero

Existing registration: #228 comment-7858700979; existing candidate: #2502, b69428ddf3b71c9a2b5e0f9d4a715a10dcb7b690. Separate management files approved in #2443 comment-7882709587 and #228 comment-7882709948. The product/test scope remains exactly two paths. Baseline for the Windows comparison: ff3ab30c2c619d9de1e1975692ea3e1e84867ed2. The later 38b05e5e changes no source in this rendering path.

```scope
allow: prototypes/09_strategy/shaders/cutscene_object_filter_stroke.gdshader
allow: prototypes/09_strategy/tests/acceptance/author_attached_outline_zero_identity.gd
```

When the attached outline's sampled radius is zero, its coverage must stay zero even for partially transparent source pixels with alpha above one half. Preserve the current positive-width stroke, tint/options, original drawing, and other objects. Test width zero/positive/disabled with a synthetic PNG on the standard game and preview canvases. Verify that opaque, alpha=.4, transparent and neighboring independent art stay unchanged. Keep all existing tests and their fixtures protected; no change to canvas(s), shadow, intrinsic outline, color control, runtime save, deployment or the existing shared pipeline. The inherited protected test must not be overridden in any public branch; a private Workbench comparison is supplemental evidence, not a request to add another code/test path.
