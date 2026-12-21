import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Timing at the recording's tempo (PLS-767 part 2, the approved plan): the chart's tempo only picks half, whole or double time of the recording's,
/// and a chart more than 25% from it is not timed. Praise You Anywhere's recording is 107.977 BPM (RecordingTempoTests), so 108 to the fit.
final class RecordingPaceTests: XCTestCase {
    private let praiseYouAnywhere = 107.977

    func testAChartCloseToTheRecordingIsTimedAtTheRecordingsWholeTempo() {
        for chart in [90, 96, 100, 104, 106, 108, 110, 112, 116, 120, 128, 135] {
            XCTAssertEqual(RecordingPace.choose(chart: chart, recording: praiseYouAnywhere), .use(108), "chart \(chart)")
        }
    }

    func testAChartMoreThanAQuarterFromTheRecordingIsNotTimed() {
        for chart in [72, 80, 136, 144, 160] {
            XCTAssertEqual(RecordingPace.choose(chart: chart, recording: praiseYouAnywhere), .far(chart: chart, recording: 108), "chart \(chart)")
        }
    }

    func testAChartAtHalfOrDoubleTimeIsTimedAtThatTime() {
        XCTAssertEqual(RecordingPace.choose(chart: 144, recording: 72), .use(144), "double")
        XCTAssertEqual(RecordingPace.choose(chart: 36, recording: 72), .use(36), "half")
        XCTAssertEqual(RecordingPace.choose(chart: 56, recording: 107.977), .use(54), "half of 108, a bar-fitting 54")
    }

    func testNoRecordingTempoLeavesTheChartsOwn() {
        XCTAssertEqual(RecordingPace.choose(chart: 72, recording: nil), .use(72))
        XCTAssertEqual(RecordingPace.choose(chart: 72, recording: 0), .use(72))
        XCTAssertEqual(RecordingPace.choose(chart: 72, recording: .nan), .use(72))
    }

    func testAChartWithNoTempoIsTimedAtTheRecordingsAsGiven() {
        XCTAssertEqual(RecordingPace.choose(chart: 0, recording: praiseYouAnywhere), .use(108))
    }
}
