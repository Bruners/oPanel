# Changelog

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
