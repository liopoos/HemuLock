# HemuLock AI Coding Instructions

## Project Overview
HemuLock is a macOS menu bar application that monitors system events (lock/unlock, sleep/wake) and triggers notifications or scripts. Built with Swift 5, targeting macOS 14+.

## Architecture

Use [AGENTS.md](../AGENTS.md) for build commands, coding conventions, configuration migration and extension workflows.

- EventObserver maps eight events to an EventContext. EventDispatcher runs matching actions concurrently and isolates failures. Register new actions in EventActions.swift.
- The menu and the seven native settings panels share one observable AppStateContainer. Update preferences through appState.appConfig.
- RecordRepository owns history access. Keep credentials out of regular exports and logs. Await actual HTTP and script results.
- Use SQLite.swift and swift-log through SPM. Networking uses URLSession.

## Key Technical Details

### C/Swift Bridge
- `sleep.c/h` exposed via `HemuLock-Bridging-Header.h`
- Used for IOKit power management calls (`sleepNow()`)

### Menu System
- `MenuController.createMenu()` builds static menu structure with enum-based tags
- `MenuController.menuWillOpen()` updates dynamic state (checkmarks, history items) before display
- Tags from `MenuItem` & `Event` enums used for `item.tag` identification
- History records inserted/removed dynamically via `updateRecordsMenu()` at runtime
- Menu items located by tag using `menu.item(withTag:)` - never cache references

### Localization
- All user-facing strings use `.localized` extension on String
- Keys like `"SYSTEM_LOCK"` map to the English and Simplified Chinese localization files
- Event names stored as raw values (e.g., "SYSTEM_LOCK") - these are localization keys

### Sandboxing
- Scripts must be at `~/Library/Application Scripts/com.cyberstack.HemuLock/script`
- This is a **file**, not a directory (common mistake in documentation)
- Script receives event name as first argument (e.g., `$1 = "SYSTEM_LOCK"`)
- Configured via `ScriptManager.swift` with entitlement restrictions
