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

    func testLTXDenoisingProgressAndStages() {
        let line = " 12%|█▎        | 1/8 [01:45<12:16, 105.15s/it]"
        XCTAssertEqual(RuntimeProgress.sampling(line)?.fraction, 0.125)
        XCTAssertEqual(RuntimeProgress.sampling("100%|████| 4/4 [00:10<00:00]")?.fraction, 1)
        XCTAssertNil(RuntimeProgress.sampling("12%|██| 9/8 [00:01]"))
        XCTAssertNil(RuntimeProgress.sampling("frame 1/8 [00:01]"))
        XCTAssertEqual(RuntimeProgress.stage("INFO: Running denoising loop (8 steps)"), "Sampling video & audio")
        XCTAssertEqual(RuntimeProgress.stage("INFO: Building transformer (streaming)"), "Loading video model")
        XCTAssertEqual(RuntimeProgress.stage("INFO: Prompt encoding complete"), "Preparing video")
    }
}
