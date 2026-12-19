import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Turns a picked picture into the one the server keeps (PLS-569): the square the person framed, 512 x 512 pixels, a JPEG of at most
/// 150 KB that holds no place or camera details.
enum ProfilePhotoCrop {
    static let side = 512
    static let maxBytes = 150 * 1024

    /// How the person framed the picture inside the circle: `zoom` 1 fills it, and `offset` moves the picture, in points of the framing square.
    struct Frame: Equatable {
        var zoom: CGFloat = 1
        var offset: CGSize = .zero
        static let maxZoom: CGFloat = 5

        /// The frame kept legal for a picture and a square of `square` points: zoomed between 1 and the most, and moved no further than keeps the square covered.
        func clamped(imageSize: CGSize, square: CGFloat) -> Frame {
            let zoom = min(max(self.zoom, 1), Self.maxZoom)
            let shown = Self.shownSize(imageSize, square: square, zoom: zoom)
            let room = CGSize(width: max(0, (shown.width - square) / 2), height: max(0, (shown.height - square) / 2))
            return Frame(
                zoom: zoom, offset: CGSize(width: min(max(offset.width, -room.width), room.width), height: min(max(offset.height, -room.height), room.height)))
        }

        /// The picture's size as drawn: its short side fills the square at zoom 1.
        static func shownSize(_ imageSize: CGSize, square: CGFloat, zoom: CGFloat) -> CGSize {
            let fill = square / max(1, min(imageSize.width, imageSize.height))
            return CGSize(width: imageSize.width * fill * zoom, height: imageSize.height * fill * zoom)
        }
    }

    /// The framed square at 512 x 512 pixels. The picture is drawn upright, whatever way the phone held it.
    static func render(_ image: UIImage, frame: Frame, square: CGFloat) -> UIImage {
        let frame = frame.clamped(imageSize: image.size, square: square)
        let shown = Frame.shownSize(image.size, square: square, zoom: frame.zoom)
        let k = CGFloat(side) / square
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let target = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: target))
            let size = CGSize(width: shown.width * k, height: shown.height * k)
            image.draw(
                in: CGRect(
                    x: (target.width - size.width) / 2 + frame.offset.width * k, y: (target.height - size.height) / 2 + frame.offset.height * k,
                    width: size.width, height: size.height))
        }
    }

    /// A JPEG of the picture with no metadata (no location, no camera, no orientation), as good as fits 150 KB; nil if even the lowest quality does not fit.
    static func jpeg(_ image: UIImage, limit: Int = maxBytes) -> Data? {
        guard let cg = image.cgImage else { return nil }
        for quality in stride(from: 0.85, through: 0.25, by: -0.1) {
            let out = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(destination, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { return nil }
            let clean = strippingMetadata(out as Data)
            if clean.count <= limit { return clean }
        }
        return nil
    }

    /// The JPEG with every segment that can carry a place or a camera removed, the way the server reads them: ImageIO writes an Exif block
    /// and a Photoshop block of its own. What stays is the JFIF header, a colour profile and Adobe's colour tag, and the picture itself.
    static func strippingMetadata(_ jpeg: Data) -> Data {
        let bytes = [UInt8](jpeg)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return jpeg }
        var out: [UInt8] = [0xFF, 0xD8]
        var i = 2
        while i + 3 < bytes.count, bytes[i] == 0xFF {
            let marker = bytes[i + 1]
            if marker == 0xDA { break }  // the picture data follows, copied as it is
            let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            guard length >= 2, i + 2 + length <= bytes.count else { return jpeg }
            let isColourProfile = marker == 0xE2 && length >= 14 && Array(bytes[(i + 4)..<(i + 16)]) == Array("ICC_PROFILE\0".utf8)
            let carriesMetadata = marker == 0xFE || marker == 0xE1 || (0xE3...0xED).contains(marker) || marker == 0xEF || (marker == 0xE2 && !isColourProfile)
            if !carriesMetadata { out += bytes[i..<(i + 2 + length)] }
            i += 2 + length
        }
        out += bytes[i...]
        return Data(out)
    }

    /// The picture the server keeps, for a framed picture.
    static func upload(_ image: UIImage, frame: Frame, square: CGFloat) -> Data? { jpeg(render(image, frame: frame, square: square)) }
}
