import Darwin

/// Whether this run watches for data races, which makes the app several times slower and larger (`ios/Tools/tsan_unit_tests.sh`).
enum ThreadSanitizer {
    /// Asked of the loaded process (the handle is `RTLD_DEFAULT`, which Swift does not import), so no setting can turn it on in an ordinary run.
    static let isOn = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "__tsan_init") != nil
}
