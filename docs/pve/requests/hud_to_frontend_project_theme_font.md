# HUD -> Frontend (cc Foundation, Shop, Cinematics): one typographic identity

The in-match PveHUD now draws every string with FeStyle.font() (Chakra Petch, the same FontFile instances). If QA still sees Godot's default font during a match, it comes from non-HUD UI:
- world/ui CutsceneOverlay.gd:687,723 explicitly uses ThemeDB.fallback_font as base_font (cutscene title + subtitles).
- ui/shop/*, ui/AureliusBanner.gd, ui/GraphicsMenu.gd create Labels with no font override, and project.godot has no gui/theme/custom, so they get the default font.

Suggested fix (owner: Frontend/Foundation): save FeStyle's theme as a .tres (or a tiny theme with default_font = ChakraPetch-Medium) and set project setting gui/theme/custom to it. Every un-themed Control then picks up Chakra Petch for free. Cinematics: swap the fallback_font base for FeStyle.font(&"bold"/&"medium").

STATUS: done (frontend). ui/frontend/ProjectTheme.tres (default_font + Label/Button/LineEdit/RichTextLabel/PopupMenu/Tooltip/etc -> Chakra Petch; no stylebox or font-size changes so layouts don't shift) set as gui/theme/custom in project.godot. UIThemeFactory display/body roles remapped to Chakra Petch (mono stays IBM Plex Mono) -> AureliusBanner now Chakra. ShopMenu uses its own root theme with SystemFont (Segoe UI/Bahnschrift), not themeable from project level -> filed frontend_to_shop_chakra_font.md. CutsceneOverlay fallback_font swap is Cinematics' file. Verified: tests/pve/frontend/test_theme.gd 13 PASS, check_only OK, headless boot OK.
