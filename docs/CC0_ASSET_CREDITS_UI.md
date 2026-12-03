# UI Typography & Icon Asset Credits (`M_REMASTER_UI`)

This document records the licensing, provenance, and cryptographic integrity of all bundled UI typography (`assets/fonts/*.ttf`) and UI silhouette icon assets (`assets/textures/ui/*.png`) used by *Protocol: Boilermaker — The Bell Tower Singularity* under the Track 4 (`M_REMASTER_UI`) *GTA VI* × *Control* Editorial Minimalism design system.

---

## 1. Bundled Static Typography (`assets/fonts/*.ttf` — 6 Files, SIL OFL 1.1)

All 6 bundled TrueType fonts are verified non-variable static `.ttf` binaries licensed under the **SIL Open Font License, Version 1.1 (`OFL-1.1`)**, permitting unrestricted bundling, redistribution, and commercial/non-commercial embedding in standalone builds (`build/ProtocolBoilermaker.exe`).

### 1.1 Bundled Font Inventory

| Bundled Path | Family | Weight | Version | UI Role (`UIThemeFactory.gd`) | License | Size (Bytes) | SHA-256 |
|---|---|---|---|---|---|---:|---|
| `assets/fonts/SpaceGrotesk-Bold.ttf` | Space Grotesk | Bold (700) | Version 2.000 (Google Fonts v22 static) | `&"display_bold"` (`&"display"`, `&"heading"`) | SIL OFL 1.1 | 86,516 | `8fb63865c6afd083723dc1775548306b7751f20397bebcb79646032c598c81b9` |
| `assets/fonts/SpaceGrotesk-SemiBold.ttf` | Space Grotesk | SemiBold (600) | Version 2.000 (Google Fonts v22 static) | `&"display_semibold"` | SIL OFL 1.1 | 86,572 | `279a5d22b8ab377f41706af566610667db3941b069b50187b98af09ca3b08f91` |
| `assets/fonts/Inter-Medium.ttf` | Inter | Medium (500) | Version 4.001 (`v4.1`, `git-9221beed3`) | `&"body_medium"` (`&"ui"`) | SIL OFL 1.1 | 417,300 | `97ad806f526e41546d46365bb3a393145f75b7b1568913db74549ad8b8dba872` |
| `assets/fonts/Inter-Regular.ttf` | Inter | Regular (400) | Version 4.001 (`v4.1`, `git-9221beed3`) | `&"body_regular"` (`&"body"`, `&"caption"` + fallback for `★`/`☆`) | SIL OFL 1.1 | 411,640 | `40d692fce188e4471e2b3cba937be967878f631ad3ebbbdcd587687c7ebe0c82` |
| `assets/fonts/IBMPlexMono-Bold.ttf` | IBM Plex Mono | Bold (700) | Version 2.005 (`@ibm/plex-mono@2.5.0`) | `&"mono_bold"` (`&"mono"`, `&"numeral"`) | SIL OFL 1.1 | 175,096 | `74e5eedcfa4596497d34e19023cabdabd3a8c852b903007a5654a59591a72ffb` |
| `assets/fonts/IBMPlexMono-Regular.ttf` | IBM Plex Mono | Regular (400) | Version 2.005 (`@ibm/plex-mono@2.5.0`) | `&"mono_regular"` & base of `&"micro"` | SIL OFL 1.1 | 173,052 | `7c6fbddca4b700be918f5f6183d9bd4464fa427fe435f0b480d77fe2bb8c5a43` |

### 1.2 Upstream Provenance & Copyright Notices

1. **Space Grotesk (Version 2.000 — Bold & SemiBold)**
   - **Copyright:** `Copyright 2020 The Space Grotesk Project Authors (https://github.com/floriankarsten/space-grotesk)`
   - **License:** SIL Open Font License, Version 1.1 (`https://raw.githubusercontent.com/floriankarsten/space-grotesk/03507d024a01282884232081fc6011c09ff4e849/OFL.txt`, SHA-256 `564ce565c371c5e5bbf286006565a7c9aa55a9f56e7ca58d56e05d649dd61a72`)
   - **Upstream Repository:** `https://github.com/floriankarsten/space-grotesk` (mirror: `https://github.com/google/fonts/tree/main/ofl/spacegrotesk`)
   - **Exact Download URLs:**
     - `SpaceGrotesk-Bold.ttf`: `https://fonts.gstatic.com/s/spacegrotesk/v22/V8mQoQDjQSkFtoMM3T6r8E7mF71Q-gOoraIAEj4PVksjNsFjTDJK.ttf`
     - `SpaceGrotesk-SemiBold.ttf`: `https://fonts.gstatic.com/s/spacegrotesk/v22/V8mQoQDjQSkFtoMM3T6r8E7mF71Q-gOoraIAEj42VksjNsFjTDJK.ttf`

2. **Inter (v4.1 / Version 4.001 — Medium & Regular)**
   - **Copyright:** `Copyright (c) 2016 The Inter Project Authors (https://github.com/rsms/inter)`
   - **License:** SIL Open Font License, Version 1.1 (`https://github.com/rsms/inter/releases/download/v4.1/Inter-4.1.zip#LICENSE.txt`, SHA-256 `262481e844521b326f5ecd053e59b98c8b2da78c8ee1bdbb6e8174305e54935a`)
   - **Upstream Repository:** `https://github.com/rsms/inter` (Release `v4.1`, archive SHA-256 `9883fdd4a49d4fb66bd8177ba6625ef9a64aa45899767dde3d36aa425756b11e`)
   - **Exact Download URLs:**
     - `Inter-Medium.ttf`: `https://github.com/rsms/inter/releases/download/v4.1/Inter-4.1.zip#extras/ttf/Inter-Medium.ttf`
     - `Inter-Regular.ttf`: `https://github.com/rsms/inter/releases/download/v4.1/Inter-4.1.zip#extras/ttf/Inter-Regular.ttf`
   - **Glyph Coverage Note:** Native coverage of `U+00B7` (`·`), `U+2014` (`—`), `U+2605` (`★`), and `U+2606` (`☆`); attached as `FontFile.fallbacks` on Space Grotesk and IBM Plex Mono roles in `ui/UIThemeFactory.gd`.

3. **IBM Plex Mono (`@ibm/plex-mono@2.5.0` / Version 2.005 — Bold & Regular)**
   - **Copyright:** `Copyright © 2017 IBM Corp. with Reserved Font Name "Plex"`
   - **License:** SIL Open Font License, Version 1.1 (`https://raw.githubusercontent.com/IBM/plex/017181e320cd0bea18f798d9ceb27a11c885c618/LICENSE.txt`, SHA-256 `7e6b2818edbd8f6a01ae80641cc8f16a51080d08fb4e532be3a0b6f74adb07da`)
   - **Upstream Repository:** `https://github.com/IBM/plex` (commit `017181e320cd0bea18f798d9ceb27a11c885c618`)
   - **Exact Download URLs:**
     - `IBMPlexMono-Bold.ttf`: `https://raw.githubusercontent.com/IBM/plex/017181e320cd0bea18f798d9ceb27a11c885c618/packages/plex-mono/fonts/complete/ttf/IBMPlexMono-Bold.ttf`
     - `IBMPlexMono-Regular.ttf`: `https://raw.githubusercontent.com/IBM/plex/017181e320cd0bea18f798d9ceb27a11c885c618/packages/plex-mono/fonts/complete/ttf/IBMPlexMono-Regular.ttf`
   - **Glyph Coverage Note:** Strictly fixed-pitch tabular numerals (`0`–`9`) for jitter-free HUD ammo, speed, timer, and hex-matrix alignment.

---

## 2. Original Monochrome UI Silhouette Icons (`assets/textures/ui/*.png` — 16 Files)

All 16 UI icons are original monochrome pure-white (`#FFFFFF` RGB, anti-aliased RGBA alpha mask, zero baked color tint) silhouettes authored specifically for *Protocol: Boilermaker* (with `icon_hack_optic_blind.png` refined in `M_REMASTER_UI` to strip its four outer corner viewfinder brackets into a clean slashed-eye silhouette). All runtime colorization is applied via `Control.modulate` using the Editorial Minimalism palette in `ui/UIThemeFactory.gd`.

| Bundled Path | Dims | Mode | Size (Bytes) | Authorship / License | SHA-256 |
|---|---|---|---:|---|---|
| `assets/textures/ui/icon_boss_crown.png` | `64×64` | RGBA | 2,182 | Original Project Asset (CC0 / Project Owned) | `4391d81572fd67367480d711f46c95b392c97552120837b84d40ab33fd67c99f` |
| `assets/textures/ui/icon_grenade_emp.png` | `64×64` | RGBA | 2,304 | Original Project Asset (CC0 / Project Owned) | `751288eba2da033a03c356a9191e156fda80faa8400963443fddd2870d41a39b` |
| `assets/textures/ui/icon_grenade_thermite.png` | `64×64` | RGBA | 1,867 | Original Project Asset (CC0 / Project Owned) | `edf14426c7d7a1ca56f6fa849c40b89570c0cd4310ca3e7f67e754bd29cba3b3` |
| `assets/textures/ui/icon_hack_can_hijack.png` | `64×64` | RGBA | 2,633 | Original Project Asset (CC0 / Project Owned) | `632c9d29b451fa0d35a2f16613632a30b0694dd01cbeb223431536556e966400` |
| `assets/textures/ui/icon_hack_iff_frenzy.png` | `64×64` | RGBA | 2,302 | Original Project Asset (CC0 / Project Owned) | `4617130249a1778098cf90be4ff5863d049c3fdcbdd2125eb52bd5a0bb99e497` |
| `assets/textures/ui/icon_hack_optic_blind.png` | `64×64` | RGBA | 1,426 | Original Project Asset — `M_REMASTER_UI` refined (CC0 / Project Owned) | `adcace5136b74dcde1ca19d94d06212f27d42f71597f064b8ba767fa35dc3f14` |
| `assets/textures/ui/icon_hack_short_circuit.png` | `64×64` | RGBA | 2,154 | Original Project Asset (CC0 / Project Owned) | `4ae14e822eea61e20b69ca98096a37402549be9d363f51280610b546a5fb8fd2` |
| `assets/textures/ui/icon_mentor_witt.png` | `64×64` | RGBA | 2,500 | Original Project Asset (CC0 / Project Owned) | `6a903c98b086eba2c1df1f7d388990537d39a61fe6952f720442494836013130` |
| `assets/textures/ui/icon_star_empty.png` | `64×64` | RGBA | 1,905 | Original Project Asset (CC0 / Project Owned) | `ab1b2a7c4395fca6c052561151b0c954999f932f2a7699f87185118cb008aec2` |
| `assets/textures/ui/icon_star_filled.png` | `64×64` | RGBA | 1,761 | Original Project Asset (CC0 / Project Owned) | `4b41bfbf8dd5e209458e3117c68d463b0bb49669c967de3e0eefb2743c2557eb` |
| `assets/textures/ui/icon_vital_armor.png` | `64×64` | RGBA | 2,449 | Original Project Asset (CC0 / Project Owned) | `ffbd0a539d6a0b433b527217dede6bf15715851132c24bb3026b390a17e86183` |
| `assets/textures/ui/icon_vital_hp.png` | `64×64` | RGBA | 1,523 | Original Project Asset (CC0 / Project Owned) | `fbf06c1b20d9ccda0db567cd511031618f11a4494579a561fb862b73393394ec` |
| `assets/textures/ui/icon_weapon_coil_nailer.png` | `128×64` | RGBA | 2,894 | Original Project Asset (CC0 / Project Owned) | `14daa1a04d9fb1ac3a8ffc676055c1692115df26db90d02777ac5573858b182e` |
| `assets/textures/ui/icon_weapon_cryo_scatter.png` | `128×64` | RGBA | 2,777 | Original Project Asset (CC0 / Project Owned) | `2ca1a624ab1ef1d35fe7d403f0f0ec024c0f3621f4ae2c31c4c32abcab88ac03` |
| `assets/textures/ui/icon_weapon_lorentz_railgun.png` | `128×64` | RGBA | 2,744 | Original Project Asset (CC0 / Project Owned) | `01890d9df1df2cd8c62e797750c4d43c2dd781f0927eda5c0a60a295c7ff3c3b` |
| `assets/textures/ui/icon_weapon_zucrow_carbine.png` | `128×64` | RGBA | 2,847 | Original Project Asset (CC0 / Project Owned) | `6f16e1dc825959c5a699f49105124a7a9e7706f29d45581686e8242287bc73f3` |
