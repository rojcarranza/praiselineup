@_exported import Foundation
@_exported import Observation

/// The keys `StageSession` reads from a pedal, for a Mac, which has no UIKit. No case presses one.
public enum UIKeyboardHIDUsage {
    case keyboardRightArrow, keyboardDownArrow, keyboardPageDown, keyboardSpacebar, keyboardLeftArrow, keyboardUpArrow, keyboardPageUp
    case other
}
