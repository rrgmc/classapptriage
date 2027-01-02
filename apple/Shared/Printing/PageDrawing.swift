import Foundation

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

/// What `MessagePages` needs from the system to draw.
nonisolated enum PageDrawing {
    /// Runs `draw` with the drawing functions of the system. The origin of `context` is at the top left.
    static func draw(in context: CGContext, _ draw: () -> Void) {
        #if os(macOS)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            draw()
            NSGraphicsContext.restoreGraphicsState()
        #else
            UIGraphicsPushContext(context)
            draw()
            UIGraphicsPopContext()
        #endif
    }

    static func draw(_ image: CGImage, in frame: CGRect) {
        #if os(macOS)
            NSImage(cgImage: image, size: frame.size).draw(
                in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                hints: [.interpolation: NSImageInterpolation.high.rawValue])
        #else
            UIGraphicsGetCurrentContext()?.interpolationQuality = .high
            UIImage(cgImage: image).draw(in: frame)
        #endif
    }

    static func fill(_ frame: CGRect, with color: PlatformColor) {
        color.setFill()
        #if os(macOS)
            frame.fill()
        #else
            UIRectFill(frame)
        #endif
    }

    /// The size of the paper that the person prints on, in points.
    static var paperSize: CGSize {
        #if os(macOS)
            NSPrintInfo.shared.paperSize
        #else
            // An iPhone only knows the paper once a printer is chosen. These regions use Letter, and the others A4.
            letterRegions.contains(Locale.current.region?.identifier ?? "")
                ? CGSize(width: 612, height: 792) : CGSize(width: 595, height: 842)
        #endif
    }

    #if os(iOS)
        private static let letterRegions: Set<String> = [
            "BZ", "CA", "CL", "CO", "CR", "GT", "MX", "NI", "PA", "PH", "PR", "SV", "US", "VE",
        ]
    #endif
}

#if os(iOS)
    extension UIColor {
        nonisolated convenience init(srgbRed red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
            self.init(red: red, green: green, blue: blue, alpha: alpha)
        }
    }
#endif
