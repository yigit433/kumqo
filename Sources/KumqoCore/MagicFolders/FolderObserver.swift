import CoreServices
import Foundation

public protocol FolderObserving:AnyObject {
    /// Replaces the watched folders. `onChange` arrives on the main queue.
    func observe(_ folders:[URL],onChange:@escaping ()->Void)
    func stop()
}

/// Watches by path, so a folder that disappears and comes back is still watched.
public final class FSEventsFolderObserver:FolderObserving {
    private final class Box { let action:()->Void;init(_ action:@escaping ()->Void) { self.action=action } }
    private var stream:FSEventStreamRef?
    public init() {}
    deinit { stop() }
    public func observe(_ folders:[URL],onChange:@escaping ()->Void) {
        stop()
        guard !folders.isEmpty else { return }
        // The stream owns the box, so a late callback never meets a freed object.
        let box=Box(onChange)
        var context=FSEventStreamContext(version:0,info:Unmanaged.passUnretained(box).toOpaque(),retain:{ info in
            info.map{UnsafeRawPointer(Unmanaged<Box>.fromOpaque($0).retain().toOpaque())}
        },release:{ info in if let info { Unmanaged<Box>.fromOpaque(info).release() } },copyDescription:nil)
        let created=withExtendedLifetime(box) {
            FSEventStreamCreate(nil,{ _,info,_,_,_,_ in if let info { Unmanaged<Box>.fromOpaque(info).takeUnretainedValue().action() } },&context,folders.map(\.path) as CFArray,FSEventStreamEventId(kFSEventStreamEventIdSinceNow),0.5,FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot))
        }
        guard let created else { return }
        FSEventStreamSetDispatchQueue(created,.main);FSEventStreamStart(created);stream=created
    }
    public func stop() {
        guard let old=stream else { return }
        stream=nil;FSEventStreamStop(old);FSEventStreamInvalidate(old);FSEventStreamRelease(old)
    }
}
