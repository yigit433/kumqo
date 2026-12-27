import Foundation

/// Recognizes a quick side-to-side shake in sampled pointer positions.
/// Ordinary drags turn around once or twice; a shake turns three times in under a second.
public struct ShakeDetector {
    /// Points the pointer must travel back before a turn counts, so a trembling hand does not.
    public static let stroke=40.0
    public static let turns=3
    public static let window:TimeInterval=0.8
    private var extreme:Double?
    private var direction=0.0
    private var turnTimes:[TimeInterval]=[]
    public init() {}
    /// Returns true once per shake.
    public mutating func add(x:Double,at now:TimeInterval)->Bool {
        guard let extreme else { self.extreme=x;return false }
        let travel=x-extreme
        if direction != 0,travel*direction>0 { self.extreme=x;return false }
        guard abs(travel)>=Self.stroke else { return false }
        let turned=direction != 0
        direction=travel>0 ? 1:-1;self.extreme=x
        guard turned else { return false }
        turnTimes=turnTimes.filter{now-$0<=Self.window}+[now]
        guard turnTimes.count>=Self.turns else { return false }
        self=ShakeDetector();return true
    }
}
