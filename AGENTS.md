# AGENTS.md

This file provides coding guidelines and development commands for AI coding agents working in the HemuLock repository.

## Project Overview
HemuLock is a macOS menu bar application (Swift 5, macOS 14+) that monitors system events (lock/unlock, sleep/wake) and triggers notifications or scripts. It follows an event-driven, layered architecture with clear separation of concerns.

## Build, Lint, and Test Commands

### Building
```bash
# Open project in Xcode
open HemuLock.xcodeproj

# Command-line build (Release)
xcodebuild -project HemuLock.xcodeproj -scheme HemuLock -configuration Release build

# Command-line build (Debug)
xcodebuild -project HemuLock.xcodeproj -scheme HemuLock -configuration Debug build

# Clean build
xcodebuild -project HemuLock.xcodeproj -scheme HemuLock clean

# Build and archive for distribution
xcodebuild -project HemuLock.xcodeproj -scheme HemuLock archive -archivePath HemuLock.xcarchive
```

**Important**: Use the "HemuLock" scheme, NOT "HemuLockHelper".

### Testing
- No test targets are currently configured in this project.
- Manual testing requires running the app in Xcode (Cmd+R) or building and running the .app bundle.

### Linting
- No SwiftLint configuration (`.swiftlint.yml`) exists.
- No formal linting is currently enforced.
- Follow the code style guidelines below to maintain consistency.

### Code Signing (Local Development)
If you encounter signature issues when running locally:
```bash
xcode-select --install
sudo codesign --force --deep --sign - /Applications/HemuLock.app/
```

## Code Style Guidelines

### File Header Comments
All Swift files begin with a standard header:
```swift
//
//  FileName.swift
//  HemuLock
//
//  Created by [author] on [date].
//
```

### Imports
- Group imports alphabetically.
- Foundation/AppKit/Cocoa imports come first, followed by third-party frameworks.
- Use specific imports when possible (e.g., `import Foundation` not `import Cocoa` if only Foundation is needed).
- Common imports: `Foundation`, `AppKit`, `Cocoa`, `SwiftUI`, `Logging`, `SQLite`, `Observation`, `ServiceManagement`.

Example:
```swift
import AppKit
import Foundation
import Logging
import UserNotifications
```

### Formatting
- **Indentation**: 4 spaces (no tabs).
- **Line Length**: No strict limit, but aim for readability (~120 chars when practical).
- **Braces**: Opening brace on same line as declaration.
- **Spacing**: Single blank line between methods/sections; two lines between major sections.
- **MARK Comments**: Use `// MARK: - Section Name` to organize code within files.

### Types
- **Type Inference**: Use Swift's type inference where unambiguous.
- **Explicit Types**: Declare types when it improves clarity or is required (e.g., enum raw values, protocol conformance).
- **Structs vs Classes**: Use `struct` for models/value types (e.g., `AppConfig`, `Record`). Use `class` for reference types, managers, singletons, and objects with lifecycle (e.g., `EventObserver`, `NotifyManager`).
- **Enums**: Use for type-safe constants (e.g., `Event`, `Notify`, `MenuItem`). Enums should have `rawValue` and/or `tag` properties for persistence/identification.

### Naming Conventions
- **Types/Classes/Structs/Enums**: PascalCase (e.g., `EventObserver`, `AppConfig`, `NotifyError`).
- **Functions/Variables/Properties**: camelCase (e.g., `handleEvent`, `isExecScript`, `mainMenu`).
- **Constants**: camelCase for local/instance constants, PascalCase for global/static (rare).
- **Singletons**: Use `static let shared = ClassName()` pattern.
- **Booleans**: Prefix with `is`, `has`, `should`, or `can` (e.g., `isLaunchAtLogin`, `isRecordEvent`).
- **Manager Classes**: Suffix with `Manager` (e.g., `NotifyManager`, `ScriptManager`, `WebhookManager`).
- **Enums**: Use descriptive case names. Raw values are UPPERCASE_SNAKE_CASE for localization keys (e.g., `"SYSTEM_LOCK"`).

### Documentation Comments
Use triple-slash (`///`) or block doc comments (`/** ... */`) for public APIs and complex logic:
```swift
/**
 Brief description.
 
 Detailed explanation (optional).
 
 - Parameters:
   - param1: Description
   - param2: Description
   
 - Returns: Description
 - Throws: Description of errors thrown
 */
func exampleMethod(param1: String, param2: Int) throws -> Bool {
    // Implementation
}
```

Use inline comments (`//`) sparingly for clarifications:
```swift
// Screen sleep observer
NSWorkspace.shared.notificationCenter.addObserver(...)
```

### Error Handling
- **Custom Errors**: Define domain-specific error enums (e.g., `NotifyError`, `DatabaseError`).
- **Throwing**: Use `throws` for expected, recoverable errors.
- **Try?**: Use `try?` for non-critical operations where failure can be safely ignored (e.g., optional script execution, DB writes).
- **Try!**: Avoid `try!` except for truly fatal errors or during initialization where failure is unrecoverable.
- **Catching**: Catch errors at boundaries (e.g., in `EventDispatcher.dispatch`) and provide fallback behavior (e.g., system notifications).

Example:
```swift
do {
    try await NotifyManager.shared.send(message: "Message", config: appState.appConfig)
} catch NotifyError.invalidConfig {
    logger.error("Invalid notification config")
    await SystemNotificationManager.shared.send("CONFIG_INVALID".localized)
} catch {
    logger.error("Notification failed: \(error)")
}
```

### State Management
- **Global State**: Use the single `appState` global variable (`AppStateContainer` instance).
- **Configuration Updates**: ALWAYS update config via `appState.appConfig.property = value` to trigger auto-persistence. NEVER call `DefaultsManager.shared.save(...)` directly.
- **Observation**: `AppStateContainer` uses `@MainActor @Observable`. Changes to `appConfig` automatically persist via `didSet`.
- **Environment**: Use `@Environment(AppStateContainer.self)` and local `@Bindable` for edits.

Correct:
```swift
appState.appConfig.isExecScript = true  // ✅ Triggers didSet, auto-saves
```

Incorrect:
```swift
DefaultsManager.shared.save(...)  // ❌ Bypasses observation
```

### Singletons and Managers
- All managers follow the singleton pattern: `static let shared = ManagerName()`.
- Managers are stateless business logic components (no mutable instance state beyond dependencies).
- Manager methods should be instance methods on `shared`, not static methods.

### Logging
- Use the `Logging` framework via `LogManager`.
- Each class should have a private logger: `private let logger = LogManager.shared.logger(for: "ClassName")`.
- Log levels: `trace`, `debug`, `info`, `notice`, `warning`, `error`, `critical`.
- Use structured logging: `logger.info("Event triggered: \(event.name)")`.

### Localization
- All user-facing strings use `.localized` extension: `"SYSTEM_LOCK".localized`.
- Localization keys are UPPERCASE_SNAKE_CASE.
- Keys defined in `en.lproj/Localizable.strings` and `zh-Hans.lproj/Localizable.strings`.

## Architecture Guidelines

### Event-Driven Core
- `EventObserver` is the central event handler using `NSWorkspace.notificationCenter` and `DistributedNotificationCenter`.
- All events defined in `Event` enum map to macOS notification names.
- Event flow: System → EventObserver → EventDispatcher → registered EventActions.

### Manager Pattern
- Isolate business logic in `Managers/` (e.g., `NotifyManager`, `ScriptManager`, `WebhookManager`).
- Managers are stateless and use singleton pattern.

### Repository Pattern
- `RecordRepository` is the single source for event history CRUD.
- Returns domain `Record` models, never raw SQLite types.

### Menu System
- `MenuController.createMenu()` builds static menu structure with enum-based tags.
- `MenuController.menuWillOpen()` updates dynamic state (checkmarks, history items).
- **Never cache `NSMenuItem` references**—always look up by tag: `menu.item(withTag:)`.

### SwiftUI Views
- Host the seven native SwiftUI panels in SettingsWindowController and inject `.environment(appState)`.
- Use `@Environment(AppStateContainer.self)` for shared state and `@State` for local drafts.

## Important Gotchas

1. **Typo Preserved**: `Event.screenSeeep` (typo in "sleep") is preserved for backward compatibility. Do not "fix" this.
2. **Notification Centers**: System lock/unlock use `DistributedNotificationCenter.default`; app boot uses `NotificationCenter.default` and the remaining events use `NSWorkspace.shared.notificationCenter`.
3. **Script Path**: In `~/Library/Application Scripts/com.cyberstack.HemuLock/`, `ScriptManager.run(_:)` prefers `script.sh` and falls back to `script` only when `script.sh` is missing. It runs one file via `/bin/bash` without requiring executable permissions. If both files are missing, the dispatcher logs the failure.
4. **History**: Menu shows 12 records. Settings query individual calendar days.
5. **Login item**: Query `SMAppService.mainApp.status`. Never restore system authorization from an imported preference.
6. **Credentials**: Only encode service credentials for local owner-only storage and explicitly confirmed exports. Keep them out of ordinary settings and logs.

## Dependencies (Swift Package Manager)
- `SQLite.swift` (database)
- `swift-log` (logging)

## Development Workflows

### Adding an Event Action
1. Register an `EventAction` in `EventActions.swift`. Specify `events` for a subset and `when` for an optional filter.
2. The default scope respects the user's selected events. Use `.all` for actions like history that must also see unselected events.
3. Use the supplied `EventContext` snapshot. Await completion and throw errors. Independent actions run concurrently with no guaranteed completion order.

### Adding a New Event
1. Add case to `Event` enum with `rawValue`, `tag`, and `notification` mapping.
2. Update localization files (`Localizable.strings` in `en.lproj` and `zh-Hans.lproj`).
3. No changes needed to `EventObserver`—automatically handled via `Event.allCases`.

### Adding a New Notification Service
1. Build the URLRequest in `NotifyAPI`.
2. Add config struct to `NotifyConfig` model with required API parameters.
3. Validate the service response in `NotifyManager.send()`.
4. Add entry to `Notify` enum with unique `tag`.
5. Update preference view to add UI for new service configuration.

### Config Updates
Always update via `appState.appConfig` for auto-persistence. Direct `DefaultsManager.save()` bypasses observation.

## References
- Additional architecture details: See `.github/copilot-instructions.md`.
- Project repo: https://github.com/liopoos/HemuLock
