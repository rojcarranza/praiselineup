import PDFKit
import SwiftUI
import UIKit
import VisionKit

/// Scan with the camera, in Import a chord sheet: Apple's document camera, which finds the page, flattens and straightens it, and takes one or more pages.
/// The pages come back upright, in the order scanned, held in memory only; they are read as one song and never saved.
struct DocumentScanner: UIViewControllerRepresentable {
    var onScanned: ([CGImage]) -> Void
    var onCancel: () -> Void

    /// The camera scan exists on an iPhone or iPad with a camera; the simulator has none unless `-plScan` stands in for it.
    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported || standInPages != nil }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScanner
        init(_ parent: DocumentScanner) { self.parent = parent }

        func documentCameraViewController(_ camera: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            parent.onScanned((0..<scan.pageCount).compactMap { DocumentScanner.upright(scan.imageOfPage(at: $0)) })
        }

        func documentCameraViewControllerDidCancel(_ camera: VNDocumentCameraViewController) { parent.onCancel() }

        func documentCameraViewController(_ camera: VNDocumentCameraViewController, didFailWithError error: Error) { parent.onCancel() }
    }

    /// The page as pixels the right way up, whatever orientation the camera gave it.
    static func upright(_ image: UIImage) -> CGImage? {
        if image.imageOrientation == .up, let pixels = image.cgImage { return pixels }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }.cgImage
    }

    /// `-plScan /path/page.png|/path/sheet.pdf` stands in for the camera where there is none (the simulator): Add song takes
    /// those pictures, or each page of a PDF, as the pages of one scan. Debug builds only.
    static var standInPages: [URL]? {
        #if DEBUG
            guard let raw = UserDefaults.standard.string(forKey: "plScan"), !raw.isEmpty else { return nil }
            return raw.split(separator: "|").map { URL(fileURLWithPath: String($0)) }
        #else
            return nil
        #endif
    }

    /// The stand-in's pages, drawn as the camera would hand them over: a picture as it is, a PDF page at about 300 dots an inch.
    static func standInScan(_ urls: [URL]) -> [CGImage] {
        urls.flatMap { url -> [CGImage] in
            if let document = PDFDocument(url: url) {
                return (0..<document.pageCount).compactMap { index in
                    guard let page = document.page(at: index) else { return nil }
                    let box = page.bounds(for: .mediaBox)
                    let dots: CGFloat = 300 / 72
                    let size = CGSize(width: box.width * dots, height: box.height * dots)
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    return UIGraphicsImageRenderer(size: size, format: format).image { context in
                        UIColor.white.setFill()
                        context.fill(CGRect(origin: .zero, size: size))
                        // A PDF draws from the bottom left.
                        context.cgContext.translateBy(x: 0, y: size.height)
                        context.cgContext.scaleBy(x: dots, y: -dots)
                        context.cgContext.translateBy(x: -box.minX, y: -box.minY)
                        page.draw(with: .mediaBox, to: context.cgContext)
                    }.cgImage
                }
            }
            return UIImage(contentsOfFile: url.path).flatMap(upright).map { [$0] } ?? []
        }
    }
}
