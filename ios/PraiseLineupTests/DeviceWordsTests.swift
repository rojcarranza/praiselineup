import Testing
import UIKit

@testable import PraiseLineup

/// Intent (PLS-1119, "I want you to start fixing praise lineup from my mac desktop"): a sentence that names the device says Mac on a
/// Mac, which reports the iPad idiom, and keeps its words on an iPad and an iPhone (PLS-612, PLS-618).
struct DeviceWordsTests {
    @Test(arguments: [
        (UIUserInterfaceIdiom.pad, true, "Mac", "Mac"),
        (UIUserInterfaceIdiom.pad, false, "iPad", "iPad"),
        (UIUserInterfaceIdiom.phone, false, "iPhone", "phone"),
    ])
    func theDeviceIsCalledWhatItIs(idiom: UIUserInterfaceIdiom, onMac: Bool, name: String, word: String) {
        let words = PLDeviceWords(idiom: idiom, onMac: onMac)
        #expect(words.name == name)
        #expect(words.word == word)
    }
}
