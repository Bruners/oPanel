# Changelog

## v2.3.1
### Added
- **Top of Screen Panel Position (`panelPosition`)**: Added option under `oPanel -> Panel & Layout` to attach oPanel to the top or bottom edge of the screen, mirroring expand/collapse direction, vertical gradient, `WorldFrame` viewport resizing (including secure combat toggles), XP bar, LDB feed bar & tooltips, Glass Forever docking, Damage/Threat meter slots, downward-hanging chat/meter tabs, tab background masks, hover-fade padding, and EditBox placement.
- **Screen Edge Offset (`panelEdgeOffset`) & Inner Content Padding (`panelContentPadding`)**: Added sliders under `oPanel -> Panel & Layout` (`0–100 px` and `0–40 px`) to clear top/bottom bars (such as Bazooka or Titan Panel) and add extra top/bottom breathing room inside the panel, plus automatic Top-mode screen-bleed clearance when `panelEdgeOffset == 0`.

### Fixed
- **Temporary Whisper Tab Styling & Alert Visibility**:
  - Applied chat chrome hiding, scrollbar hiding, chat font, and deferred tab styling on `FCF_OpenTemporaryWindow` (and flushed them on `PLAYER_REGEN_ENABLED`).
  - Fixed docked tab selection (`FCFDock_GetSelectedWindow` before `SELECTED_CHAT_FRAME`) and added `FCF_SelectDockFrame` color refresh; guarded `PanelTemplates_TabResize` for secret whisper tabs; prevented negative `tabToFrame` caching before `ChatFrameN` exists.
  - Kept unread/alerting whisper tabs at full opacity (`alpha = 1`) immediately on `FCF_StartAlertFlash`/`FCF_FlashTab`, extended `isTabAlerting` to check `FlashAnim:IsPlaying()`, refreshed alert colors immediately on `FCF_StopAlertFlash`, and kept `GeneralDockManager` visible in Glass mode when a meter owns `Left 1` and a docked chat tab is alerting.
- **Docked Tab ScrollFrame Alignment**: Replaced cumulative `GetBottom()` / `shiftFrameAnchorsY()` math in `core/tabs.lua` with safe in-place `BOTTOMRIGHT` Y and first-dynamic-tab `LEFT` Y alignment (no `scrollFrame:ClearAllPoints()` or conflicting `BOTTOMLEFT` anchor), and anchored both `TOPLEFT` and `TOPRIGHT` of `GENERAL_CHAT_DOCK` in Top mode.
- **Gradient Bleed & Top-Mode LDB Overlap**: Clamped `fade` overlay outer edges to `±inset` when `panelEdgeOffset > 0` (fixing bleed and border-size reset), and fixed Top-mode LDB strip overlap on Damage/Threat meter slots.

### Changed & Optimized
- Deduplicated root panel anchoring and viewport `edgeAdj` computation with anchor caching in `core/panel.lua`, cached container geometry in `core/ldb.lua` and `core/xpbar.lua`, cached tab mask geometry in `core/tabs.lua`, and removed per-hover tooltip closure allocation in `core/ldb.lua`.

## v2.3.0
### Added
- **Launcher Button (Minimap, LDB & Addon Compartment)**:
  - Added `core\launcher.lua` with live toggles for **Show Minimap Button** (uses `LibDBIcon-1.0` when available, or a built-in draggable button supporting round/square minimaps), **Show in Addon Compartment** (`AddonCompartmentFrame`), and **Register LDB Launcher** (`LibDataBroker-1.1`).
  - Left-click opens Settings; right-click/middle-click toggles oPanel; tooltip displays expanded/collapsed state.
- **Chat Side Buttons & Glass Auto-Inset**:
  - Added **Chat Side Buttons** (`Hidden` / `Left of Chat` / `Right of Chat`) under `Chat & Tabs`, reserving space inside `Left 1` so Blizzard/Prat 3.0 side buttons stay cleanly on-screen.
  - Added automatic left/right `GlassFrame` insetting when Glass Forever's side chat buttons are enabled in `/glass`.
- **Basic Chat Font Editing**:
  - Added opt-in **Chat Font** controls (**Custom Chat Font**, **Chat Font**, **Chat Font Size**, **Chat Font Outline**, **Chat Text Shadow**) with live hover preview and clean restore. Automatically yields when another chat styling addon (`Glass`, `Prat-3.0` Font module, `Chatter`, `BasicChatMods`, `ls_Glass`, `PhanxChat`, `Chattynator`, or `ElvUI` chat) is active.

### Changed & Optimized
- **Settings Cleanup**: Reorganized `/opanel` Settings into 6 focused pages (`oPanel`, `Chat & Tabs`, `Panel Styling`, `Meters`, `Experience Bar`, `LDB Feed`), removed the duplicate Fane checkbox, grouped LDB `Per-Slot Display` right beneath `Feed Slots`, and added clear section headers throughout.
- Cached launcher state in `core/launcher.lua` to skip redundant `LibDBIcon`/`AddonCompartment` updates, removed a duplicate `applyChatButtons()` call and temporary table allocation in `core/panel.lua`, and bypassed the font cache on Blizzard's `FCF_SetChatWindowFontSize` hook.

### Fixed
- Suppressed `GlassMoverFrame` and `GlassMoverDialog` while Glass Forever is docked so `/glass` Unlock and Blizzard Edit Mode do not display a floating mover box above docked chat (restored automatically on undock without overwriting `GlassDB` position).
- Hid ThreatClassic2's `win.edgeBackdrop` and `win.header.edgeBackdrop` so the thin black border around the `"Threat"` header stays hidden when **Hide Meter Background** is enabled.

## v2.2.2
### Added
- **Glass Forever Docking Support (`Options -> AddOns -> oPanel -> Chat & Tabs`)**:
  - Added `core\glass.lua` (loaded in `oPanel.toc`) and **Dock Glass Forever** (`dockGlass`) option to dock `GlassFrame` into `Left 1` with smooth expand/collapse height syncing, LDB bottom-inset awareness, `ChatFrame1EditBox` top anchoring, Damage Meter `Left 1` visibility toggling, and `PLAYER_LOGOUT` / undock `GlassDB` dimension restoration.
  - Mirrored Glass Forever's active tab styles (`minimal`, `framed`, `solid`, `underline`, `pill`, `glossy`, `classic`), font, accent/text colors, sizing, live `/glass` config updates, and tab fade-out settings onto non-Glass oPanel tabs (`Damage Meter`, `Threat Meter`, and undocked `Combat Log`/`ChatFrame4` slot tabs), including `GeneralDockManager` fade sync when a meter owns `Left 1`.
- **Optional Fane Tab Fading (`Options -> AddOns -> oPanel -> Styling -> Chat Tab Styling`)**:
  - Added **Fade Tabs on Idle**, **Faded Tab Opacity** (`0–80%`), **Tab Fade Delay** (`0–10s`), and **Tab Fade Duration** (`0–2s`) for Fane-styled chat and meter tabs across docked, slot-managed, grouped solo, and floating windows while keeping alerting tabs visible.
- **Complete Fane Disable / Blizzard Default Tabs**:
  - Added a synced **Minimal Chat Tabs (Fane)** toggle in `Styling -> Chat Tab Styling` and upgraded meter tabs (`oPanelDamageMeterTab` / `oPanelSecondaryMeterTab`) to inherit `ChatTabArtTemplate` so disabling Fane restores Blizzard's native chat tab appearance cleanly across chat and meter tabs.

### Changed & Optimized
- Cached tab/frame/flash lookups, font state, and resolved Blizzard tab texture lists in `core/tabs.lua`, coalesced `FCFDock_UpdateTabs` hooks, guarded `UIFrameFadeRemoveFrame`, removed `pcall` overhead from `IsMouseOver`, and backed off idle fade polling when no managed tabs are active.
- Cached `TabBridge` tab-to-frame lookups in `core/panel.lua`, guarded already-hidden native Glass layers in `core/glass.lua`, memoized `ns.ParseHexRGB` in `core/config.lua`, and removed Lua 5.2+ `table.unpack` fallback in `core/ldb.lua`.

## v2.1.1
### Fixed
- **Omen / Omen Forever Docking**:
  - Suppressed `OmenResizeGrip`, `OmenVResizeGrip1`, and `OmenVResizeGrip2` while docked, locked Omen against accidental dragging/resizing, and prevented `OmenAnchor:SetUserPlaced(): Frame is not movable or resizable` errors during `PLAYER_LOGIN` / `Omen:SetAnchors()`.
  - Eliminated top dead space in both expanded and collapsed states by adjusting `getTopInset` (`6 px` expanded / `4 px` collapsed) and anchoring `OmenBarList` directly to `OmenAnchor` when collapsed or when Omen's title bar is disabled.
  - Added proportional column-grip (`VGrip1`/`VGrip2`) scaling and bar/label width syncing, child clipping, title text clamping and header color styling, anchor-drift protection hooks, and full state restoration on undock.
- **LDB Feed Bar**:
  - Centered the `Center Only` LDB feed bar directly on the screen rather than the asymmetric gap between left and right slots when inner slots (such as Threat Meter in `Right 2`) are occupied.

## v2.1.0
### Added
- **LDB Feed Bar (`Options -> AddOns -> oPanel -> LDB Feed`)**:
  - Optional bottom LibDataBroker-1.1 feed bar (disabled by default) with 6 configurable feed slots, **Feed Bar Span** (`Center Only`, `Full Width`, `Left + Center`, `Center + Right`, `Left Only`, `Right Only`), and **Preserve Chat / Meter Height** panel-height compensation.
  - Compact sizing down to `6 px` height/font/icon with customizable font, text color, strip background, global **Show Plugin Icons** / **Show Plugin Labels**, and per-slot display overrides (**Use Bar Defaults**, **Icon Only**, **Icon + Value**, **Icon + Label**, **Label / Text Only**) via Settings or **Shift + Right-Click**.
  - Built-in **oPanel: Currencies**, **oPanel: Gold**, and **oPanel: Currencies & Gold** feeds tracking WoW's "Show on Backpack" currencies and character money, with selectable **Gold Format** (`Coins`, `Decimal Gold + Icon`, `Compact Decimal`).
- **5-Slot Panel Layout & Secondary / Threat Meter**:
  - Added inner **Left 2** and **Right 2** slots alongside **Left 1**, **Center**, and **Right 1**, each with independent pixel width sliders (`140–900 px`).
  - Added **Secondary Meter** support (`Auto-Detect`, `Blizzard Window 2`, `Details! Window 2`, `Skada Window 2`, `ThreatClassic2`, `Omen Threat Meter`, `Details! Tiny Threat`) with automatic `Threat Meter` tab labeling and full **ThreatClassic2** docking polish (background/backdrop suppression, resize-grip hiding, drag/size locking, dynamic bar width syncing, safe clipping, and header styling).
- **Tab Visibility & Side-Grouping (`Options -> AddOns -> oPanel -> Styling -> Tab Visibility`)**:
  - Added **Solo Tab Behavior** (`Show Above Slot`, `Hide Solo Tabs`, `Group Inner Tabs on Side`) and per-tab solo visibility overrides (`Primary Meter`, `Secondary / Threat Meter`, `Combat Log`, `ChatFrame4`).
  - Clicking a grouped solo inner-slot tab toggles its frame visible/hidden and dims the tab while hidden.

### Changed & Optimized
- Cached LDB button font/color/icon/anchor state, memoized gold coin icons, reused currency/slot scratch tables, and replaced `assignedSlotsByName` sub-tables with a flat 6-slot array in `core/ldb.lua`.
- Replaced hot-hook provider-discovery scans with O(1) active-window/SavedVariables checks in `core/damagemeter.lua`, skipped unchanged ThreatClassic2 bar widths, and removed per-call scratch allocations in `core/panel.lua`.

### Fixed
- Fixed a stale `leftDamageMeterActive` reference in `core/panel.lua`'s Combat Log visibility check.
- Fixed a `C stack overflow` recursion in `core/damagemeter.lua` when resizing a docked ThreatClassic2 slot width.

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
