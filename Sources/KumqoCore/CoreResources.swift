import Foundation

/// SwiftPM's `Bundle.module` looks beside the .app and then in the builder's own folder, so a
/// packaged Mac app would stop on every other Mac and carry the builder's path.
enum CoreResources {
    #if os(macOS)
    private final class Marker {}
    private static let bundle:Bundle? = {
        let name="Kumqo_KumqoCore.bundle"
        // Packaged app, then command-line builds, then the test bundle's folder.
        let folders=[Bundle.main.resourceURL,Bundle.main.bundleURL,Bundle(for:Marker.self).bundleURL.deletingLastPathComponent()]
        return folders.compactMap { $0 }.lazy.compactMap { Bundle(url:$0.appendingPathComponent(name)) }.first
    }()
    #else
    private static let bundle:Bundle? = .module
    #endif
    static func json(_ name:String)->Data? {
        bundle?.url(forResource:name,withExtension:"json",subdirectory:"Resources").flatMap { try? Data(contentsOf:$0) }
    }
}
