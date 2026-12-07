# Changelog

## v2.0.3
### Added
- **Experience Bar — Completed Quest XP & Text Options**:
  - Added a completed quest XP bar overlay (**Show Completed Quest XP**, **Quest XP Color**, **Quest XP Opacity**) and hover tooltip count/XP summary for quests ready to turn in.
  - Added individual toggles for XP bar text segments (**Include Level**, **Include Current / Max XP**, **Include Percentage**, **Include Remaining XP**, **Include Rested XP**, **Include Completed Quest XP**).
  - Added color options for rested and completed quest XP text (**Match Rested & Quest Bar Colors** enabled by default, plus custom **Rested Text Color** and **Quest Text Color** pickers).
- **Panel Background Fill & Tiling (`Options -> AddOns -> oPanel -> Styling`)**:
  - Added **Background Fill Mode** (`Stretch`, `Tile (Repeat)`, `Tile (Mirrored)`, `Tile Horizontal`, `Tile Vertical`) with live hover preview and **Background Tile Size** (`Auto (Native)` or `8–512 px`).

### Changed & Optimized
- Reordered **Background Color** right before **Background Texture** in Panel Styling and stopped texture changes from automatically overwriting pure black colors to white.
- Cached panel background/gradient texture state, border inset anchoring, and custom tile UV coordinates in `core/panel.lua` to avoid redundant updates while adjusting styling controls.
- Coalesced bursty quest-log events in `core/xpbar.lua` with `C_Timer.After(0, ...)` so completed quest XP is scanned once per frame.

### Fixed
- Fixed the game viewport (`WorldFrame`) not scrolling with oPanel during animated expand/collapse transitions.
- Fixed `Bindings.xml` so **oPanel: Toggle Panel** appears cleanly under **Keybindings → AddOns** (`category="ADDONS"`) without a bogus `HEADER_OPANEL` row under **Other**.

## v2.0.2
### Added
- **Experience Bar (`Options -> AddOns -> oPanel -> Experience Bar`)**:
  - Centered or full-width experience bar attached to oPanel's top border with hover tooltip (level, current/max XP, remaining XP, and rested XP).
  - Configurable width, height (`1–16 px`), horizontal/vertical offsets, statusbar texture (`LibSharedMedia-3.0`), independent **Show Border** (`Border Color`, `Border Opacity`, `Border Size`) and **Show 10% Ticks** (`Tick Color`, `Tick Opacity`), fill/rested/background colors & opacities, optional small-font XP numbers (font, size, color), and **Hide at Max Level**.
- **Damage Meter Compact Bars**:
  - Optional **Compact Bars (Fit 3 Lines)** scaling for the attached Blizzard Damage Meter so 3 rows fit cleanly when collapsed and stay consistent when expanded.
- **Automated Packaging**:
  - Added GitHub Actions release workflow (`.github/workflows/release.yml`) using `BigWigsMods/packager` and `@project-version@` auto-versioning in `oPanel.toc`.

### Changed & Optimized
- Expanded the `oPanel` Settings category by default so subcategories (`Styling`, `Damage Meter`, `Experience Bar`) are immediately visible.
- Decoupled Experience Bar option updates from panel styling, cached `WorldFrame` scale during slide animation, added Damage Meter region/header dirty checks and `ScrollBox` anchor/scale guards, lazy-created Experience Bar frames with update caching, and eliminated per-call table/closure allocations in `core/tabs.lua` and `core/panel.lua`.

### Fixed
- Ensured the docked Blizzard Damage Meter expands safely when its minimize button is hidden (with a Forever `1.60.1` secret `specIconID` guard to avoid taint errors).
- Improved **Skada** and **Details!** docking: inset title bars cleanly below oPanel tabs, suppressed `BackdropTemplate` borders/backgrounds and resize/close handles, and hid external headers cleanly when collapsed.
- Locked managed chat frames (`ChatFrame1`, `ChatFrame2` Combat Log, `ChatFrame4`) and docked Damage Meters (Blizzard, Details!, Skada, Recount) against accidental mouse dragging while preserving tab clicks and context menus.

## v2.0.1
### Added
- **Damage Meter Integration (`Options -> AddOns -> oPanel -> Damage Meter`)**:
  - Dock Blizzard's built-in Damage Meter (or third-party meters via the extensible provider registry: Auto-Detect, Blizzard, Details!, Skada, Recount) into the Left, Center, or Right slot, automatically tabbed alongside Combat Log or other frames in the same slot.
  - Built-in **Enable Blizzard Damage Meter** toggle synced with the `damageMeterEnabled` CVar.
  - **Hide Damage Meter Background** option (enabled by default) to blend the docked meter seamlessly into oPanel.
  - **Header Text & Button Color** option to tint the docked Damage Meter header title (`Damage Done`, `Healing Done`, etc.) and header buttons.
  - Automatic collapsed-mode layout: hides the Damage Meter header, buttons, and scrollbar and removes top padding when oPanel is collapsed so damage bars remain readable, restoring them when expanded.
- **Options Subcategories**:
  - Split **Panel Styling** and **Chat Tab Styling** into a dedicated `Options -> AddOns -> oPanel -> Styling` subcategory alongside `Damage Meter`.
- **Addon Icon & Packaging**:
  - Added custom `oPanel` icon (`media/icon.tga`, wired via `## IconTexture`), `.pkgmeta`, and `## X-Curse-Project-ID: 1846393`.

### Changed & Optimized
- Split `core/damagemeter.lua` and `core/tabs.lua` into dedicated modules for cleaner architecture and Lua 5.1 local-variable headroom.
- Reduced memory and GC footprint with weak-keyed frame/region caches, hoisted hook callbacks, reusable scratch tables, cached hex color parsing, single-pass `GetRegions()`/`GetChildren()` traversal, and coalesced chat-window layout events.

### Fixed
- Hidden floating minimize (`-`) buttons on docked Combat Log, ChatFrame4, and Damage Meter windows.
- Fixed clicking **Defaults** turning `panelBorderColor` white instead of preserving the default black tooltip border.
- Fixed Combat Log and ChatFrame4 overlapping when assigned to the same Center or Right slot (now automatically enters tabbed mode).
- Fixed Combat Log tab opacity mismatch, docked tab vertical alignment, and text centering inside rounded tab backgrounds.

## v2.0.0
- Updated and ported **oPanel** with **Fane** chat tab styling integrated for **WoW Forever** (`Interface: 16001`).
- Added collapsible bottom panel with smooth cosine slide animation, screen-relative `WorldFrame` viewport resizing, and in-combat double-click toggling.
- Added native WoW Forever Settings panel (`/opanel`) with live hover previews, `LibSharedMedia-3.0` support, custom panel/gradient/border/tab styling, rounded tab shapes, and tab background width control.
- Added Chat EditBox on Top (with Combat Log EditBox redirect guard), optional Blizzard Art Bar hiding, and flexible Left/Center/Right chat slot anchoring.
