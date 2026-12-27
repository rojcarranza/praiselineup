import CoreGraphics
import Foundation
import PDFKit

/// Pages of a sheet that hold writing no reader read. A PDF can carry some pages as text and others as pictures of the sheet: its text layer
/// alone reads as a whole song, and the chords on the picture pages would be missing with nothing said. A file with such a page is named in
/// the review and never saved (PRD section 6.6 rule 26).
enum UnreadPages {
    /// Marks on a page, each about a word, from which it counts as writing. A line of a song has at least this many words or chords; a page with
    /// only a logo, a rule or the specks of a scan has fewer.
    static let leastMarks = 4

    /// Those of `pages` (from 0) that hold writing outside their text layer, or that cannot be opened or drawn.
    static func among(_ pages: [Int], of url: URL) -> [Int] {
        guard !pages.isEmpty, let document = PDFDocument(url: url) else { return pages }
        return pages.filter { index in
            autoreleasepool {
                // Text boxes are in the page's own space, so a turned page is drawn unturned.
                guard let page = document.page(at: index)?.copy() as? PDFPage else { return true }
                page.rotation = 0
                guard let image = PictureSheet.render(page) else { return true }
                return holdsWriting(image, outside: textBoxes(on: page, scale: CGFloat(image.width) / page.bounds(for: .mediaBox).width))
            }
        }
    }

    static func holdsWriting(_ image: CGImage, outside read: [CGRect]) -> Bool { Ink(image).unreadClusters(covered: read).count >= leastMarks }

    /// The text layer's lines in pixels of the drawn page, y from the top.
    private static func textBoxes(on page: PDFPage, scale: CGFloat) -> [CGRect] {
        let bounds = page.bounds(for: .mediaBox)
        return (page.selection(for: bounds)?.selectionsByLine() ?? []).map { line in
            let box = line.bounds(for: page)
            return CGRect(
                x: (box.minX - bounds.minX) * scale, y: (bounds.maxY - box.maxY) * scale, width: box.width * scale, height: box.height * scale)
        }
    }
}

extension ImportCandidate {
    /// The candidate without its song when pages of the file (from 0) were left unread, which it names.
    func leavingOut(pages: [Int]) -> ImportCandidate {
        guard !pages.isEmpty else { return self }
        var left = self
        left.song = nil
        left.picture = nil
        let numbers = pages.map { String($0 + 1) }.joined(separator: ", ")
        left.problems.append(
            pages.count == 1 ? String(localized: "Page \(numbers) could not be read") : String(localized: "Pages \(numbers) could not be read"))
        return left
    }
}
