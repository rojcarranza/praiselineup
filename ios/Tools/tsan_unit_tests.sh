#!/bin/sh
# The unit tests under the Thread Sanitizer, for the nightly run: tsan_unit_tests.sh
#
# Same simulator copy and sleep assertion as the gate's run (gate_unit_tests.sh), with -enableThreadSanitizer YES. The app and its unit tests
# build in Swift 6 language mode, so the compiler already refuses data races it can see; this run catches the ones it cannot, at run time.
# It is slower than the gate's run and is not part of the gate. A reported race fails the run.
cd "$(dirname "$0")/../.." || exit 1
exec sh ios/Tools/gate_unit_tests.sh -enableThreadSanitizer YES
