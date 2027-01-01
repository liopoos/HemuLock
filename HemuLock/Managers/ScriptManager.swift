//
//  ScriptManager.swift
//  HemuLock
//
//  Created by hades on 2024/11/16.
//
import Foundation

/**
 ScriptManager handles user script management and execution.
 
 This manager manages the application script directory location and provides
 access to the user's custom script file. Scripts are stored in the
 application's designated scripts directory (~/Library/Application Scripts/com.cyberstack.HemuLock/)
 as required by macOS sandboxing.
 */
final class ScriptManager {
    static let shared = ScriptManager()

    /// The application scripts directory
    private let path: URL
    
    private var scriptFile: URL? {
        ["script.sh", "script"]
            .map { path.appendingPathComponent($0) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /**
     Initialize the script manager and locate the application's scripts directory.
     
     The sandbox grants access to this standard directory but does not grant
     permission to create it, so lookup must not request directory creation.
     */
    private init() {
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.cyberstack.HemuLock"
        path = FileManager.default.urls(for: .applicationScriptsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Scripts")
                .appendingPathComponent(bundleIdentifier, isDirectory: true)
    }

    // MARK: - Path Access
    
    /**
     Get the application scripts directory path.
     
     - Returns: The URL of the application scripts directory
     */
    func getPath() -> URL {
        return path
    }
    
    func run(_ event: Event) async throws {
        guard let file = scriptFile else {
            throw CocoaError(.fileNoSuchFile)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [file.path, event.rawValue]
        let status = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        if status != 0 { throw ScriptError(errorCode: Int(status)) }
    }

    private struct ScriptError: CustomNSError {
        let errorCode: Int
    }
}
