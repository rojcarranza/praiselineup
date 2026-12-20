import SwiftUI

/// What a SwiftUI view draws, as a picture drawn on the CPU into a bitmap of the test's own.
///
/// `ImageRenderer.cgImage` draws on the GPU. On the simulator the first GPU drawing of a test run waits for a Metal pipeline the Mac
/// builds; on a loaded Mac that build took from 7 to 325 seconds, `cgImage` gave up after 6 and returned a clear picture, and the test
/// that drew first failed (IconTests, on "a-arrow-down", the first name it sorts). Tests that read what a view draws use this
/// instead, so a slow GPU cannot hand them a clear picture.
@MainActor func cpuPicture(of view: some View, scale: CGFloat) -> CGImage? {
    var picture: CGImage?
    ImageRenderer(content: view).render(rasterizationScale: scale) { size, draw in
        let width = Int((size.width * scale).rounded(.up))
        let height = Int((size.height * scale).rounded(.up))
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return }
        context.scaleBy(x: scale, y: scale)
        draw(context)
        picture = context.makeImage()
    }
    return picture
}
