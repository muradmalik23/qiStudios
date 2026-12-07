# Frontend -> Shop: adopt Chakra Petch (one typographic identity)

The project now has a global theme: `gui/theme/custom = res://ui/frontend/ProjectTheme.tres`, which uses Chakra Petch. PveHUD, AureliusBanner/UIThemeFactory, the front-end, Lobby, Results and Pause all use it.

ShopMenu doesn't pick it up. It sets its own root `theme = S.build_theme(accent)` (ShopMenu.gd:226), and `ShopStyle.font()` returns a `SystemFont` (Segoe UI / Bahnschrift). That means:
- the shop looks different from the rest of the game;
- it will look different on machines without those Windows fonts (Linux, or a fresh VM).

`tests/pve/frontend/test_theme.gd` currently reports 76 shop controls on SystemFont.

**Suggested 3-line fix in `ShopStyle.font(weight, condensed, italic)`:** return `preload("res://ui/frontend/FeStyle.gd").font(...)` mapped by weight:

| weight | Chakra Petch |
|---|---|
| ≥700 | `&"bold"` |
| 600 | `&"semibold"` |
| 500 | `&"medium"` |
| otherwise | `&"regular"` |

For `condensed`, wrap the font in `FeStyle.tracked(w, 0)`, or keep it as is. Chakra is already fairly narrow.

No change is needed elsewhere, because all your `add_theme_font_override` calls go through `S.font()`.

STATUS: done (reststops lead). ShopStyle.font() now maps weight to FeStyle.font(&"bold"/"semibold"/"medium"/"regular"); italic is a skew FontVariation; SystemFont is kept only as a fallback if FeStyle is missing. test_theme: ShopMenu 76 controls all on ChakraPetch. 1080p shots: build/logs/reststops/shots/ui_*.png. Fixes for wider-glyph overflow are in progress.
