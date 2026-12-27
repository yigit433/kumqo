import XCTest
@testable import KumqoCore

final class ShakeDetectorTests:XCTestCase {
    /// Straight strokes between the given positions, sampled every 25 ms like the drag monitor.
    private func shakes(_ stops:[Double],strokeTime:Double)->Int {
        var detector=ShakeDetector(),now=100.0,count=0
        for (from,to) in zip(stops,stops.dropFirst()) {
            let steps=max(1,Int((strokeTime/0.025).rounded()))
            for step in 1...steps { now+=0.025;if detector.add(x:from+(to-from)*Double(step)/Double(steps),at:now) { count+=1 } }
        }
        return count
    }
    func testQuickShakeIsRecognizedOnce() {
        XCTAssertEqual(shakes([0,120,0,120,0],strokeTime:0.15),1)
        XCTAssertEqual(shakes([500,380,500,380,500],strokeTime:0.15),1)
    }
    func testOrdinaryDragsAreNotShakes() {
        XCTAssertEqual(shakes([0,900],strokeTime:0.5),0)
        XCTAssertEqual(shakes([0,600,450,520],strokeTime:0.2),0,"Overshooting a target and correcting")
    }
    func testSlowBackAndForthIsNotAShake() {
        XCTAssertEqual(shakes([0,300,0,300,0,300],strokeTime:0.6),0)
    }
    func testTremblingIsNotAShake() {
        XCTAssertEqual(shakes([0,20,0,20,0,20,0,20,0],strokeTime:0.05),0)
    }
}
