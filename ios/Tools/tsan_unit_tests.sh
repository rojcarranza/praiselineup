#!/bin/sh
# The unit tests under the Thread Sanitizer, for the nightly run: tsan_unit_tests.sh
#
# Same simulator copy and sleep assertion as the gate's run (gate_unit_tests.sh), with -enableThreadSanitizer YES. The app target
# builds in Swift 6 language mode, so the compiler already refuses data races it can see; this run catches the ones it cannot, at run time.
# The unit tests themselves build in Swift 5 mode. It is slower than the gate's run and is not part of the gate. A reported race fails the run.
# Extra arguments go to xcodebuild: the nightly run passes -resultBundlePath, so its summary counts every test, those a race report crashed too.
cd "$(dirname "$0")/../.." || exit 1
exec sh ios/Tools/gate_unit_tests.sh -enableThreadSanitizer YES "$@"
