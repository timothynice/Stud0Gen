import XCTest
@testable import H3Core

final class RuntimeProgressTests: XCTestCase {
    func testRecognizesInferenceCountersWithoutUsingOverallTerminalPercentage() {
        let sampling = RuntimeProgress.sampling("Sampling... 12 / 25 [ ] 43 %")
        XCTAssertEqual(sampling?.completed, 12)
        XCTAssertEqual(sampling?.total, 25)
        XCTAssertEqual(sampling?.fraction, 0.48)
        XCTAssertEqual(RuntimeProgress.sampling("DiT 4/4 129.89 s")?.fraction, 1)
        XCTAssertEqual(RuntimeProgress.sampling("step=2/8")?.fraction, 0.25)
    }

    func testRejectsUnrelatedAndInvalidCounters() {
        for line in ["canvas 512/320", "Processing... 3 %", "Sampling... 2 / 0", "DiT 5/4", "DiT -1/4", "Finishing... 100 %"] {
            XCTAssertNil(RuntimeProgress.sampling(line), line)
        }
    }
}
