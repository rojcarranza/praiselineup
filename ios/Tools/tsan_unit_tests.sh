#!/bin/sh
# The unit tests under the Thread Sanitizer, for the nightly run: tsan_unit_tests.sh
#
# Same simulator copy and sleep assertion as the gate's run (gate_unit_tests.sh), with -enableThreadSanitizer YES. The app and its unit
# tests build in Swift 6 language mode, so the compiler already refuses data races it can see; this run catches the ones it cannot, at run
# time, such as in state marked nonisolated(unsafe) or @unchecked Sendable. It is slower than the gate's run and is not part of the gate.
# A reported race fails the run. Each test may run ten minutes here, against one in the gate's run.
# Extra arguments go to xcodebuild: the nightly run passes -resultBundlePath, so its summary counts every test, those a race report crashed too.
cd "$(dirname "$0")/../.." || exit 1
export PL_TEST_TIME_ALLOWANCE="${PL_TEST_TIME_ALLOWANCE:-600}"
exec sh ios/Tools/gate_unit_tests.sh -enableThreadSanitizer YES "$@"
