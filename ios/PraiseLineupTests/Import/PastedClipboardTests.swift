// what Paste in Add song takes from the clipboard: text, a picture or a PDF (`PastedClipboardTests`)

import Foundation
import Testing
import UIKit
import UniformTypeIdentifiers

@testable import PraiseLineup

/// Intent (PLS-1190's plan, "Paste takes the clipboard: text opens a new editor with the text already read; a picture or PDF starts an
/// import"): the providers the system Paste button hands over become one of the three, and nothing readable becomes nothing.
struct PastedClipboardTests {
    static let sheet = "Verse 1\nG       G7         C         G\nAmazing grace, how sweet the sound\n"

    @Test(
        "what a clipboard holds decides the way in, a PDF before a picture before text",
        arguments: [
            ([UTType.plainText], PastedClipboard.Kind.text), ([.utf8PlainText], .text), ([.png], .picture), ([.jpeg, .plainText], .picture),
            ([.pdf, .png, .plainText], .pdf),
        ])
    func theKindFollowsTheTypesHeld(types: [UTType], kind: PastedClipboard.Kind) {
        #expect(PastedClipboard.kind(of: types) == kind)
    }

    @Test("a clipboard with only a web link or a file the app cannot read gives nothing", arguments: [[UTType.url], [.zip], []])
    func nothingReadable(types: [UTType]) {
        #expect(PastedClipboard.kind(of: types) == nil)
    }

    @Test("copied text comes back whole")
    func text() async {
        let read = await PastedClipboard.read(.init([NSItemProvider(object: Self.sheet as NSString)]))
        #expect(read == .text(Self.sheet))
    }

    @Test("a blank copy gives nothing")
    func blank() async {
        let read = await PastedClipboard.read(.init([NSItemProvider(object: "  \n " as NSString)]))
        #expect(read == nil)
    }

    @Test("a copied picture comes back as its bytes")
    func picture() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }
        let data = try #require(image.pngData())
        let provider = NSItemProvider(item: data as NSData, typeIdentifier: UTType.png.identifier)
        #expect(await PastedClipboard.read(.init([provider])) == .picture(data))
    }

    @Test("a copied PDF comes back as a file the import can read after the clipboard's own copy is gone")
    func pdf() async throws {
        // A folder of its own: a launch in another test deletes the pasted copies left in the shared one.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-clipboard-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("sheet.pdf")
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200)).pdfData { $0.beginPage() }
        try data.write(to: source)
        let provider = try #require(NSItemProvider(contentsOf: source))
        guard case .pdf(let copy)? = await PastedClipboard.read(.init([provider]), copyingInto: folder) else {
            Issue.record("no PDF was read")
            return
        }
        #expect(copy != source)
        #expect(try Data(contentsOf: copy) == data)
    }
}
