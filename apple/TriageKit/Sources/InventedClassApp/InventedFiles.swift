#if DEBUG
    import AVFoundation
    import CoreGraphics
    import CoreText
    import Foundation
    import ImageIO
    import UniformTypeIdentifiers

    /// The pictures, documents, sound and video of the invented messages. They are drawn when they are asked
    /// for.
    enum InventedFiles {
        static func data(for name: String) async -> Data? {
            switch name {
            case "flyer.png": picture(width: 900, height: 520, title: "Passeio ao parque", hue: 0.36, type: .png)
            case "photo-park.jpg": picture(width: 1280, height: 860, hue: 0.33, type: .jpeg)
            case "photo-garden.jpg": picture(width: 1280, height: 860, hue: 0.12, type: .jpeg)
            case "photo-library.jpg": picture(width: 860, height: 1280, hue: 0.62, type: .jpeg)
            case "small-photo-park.jpg": picture(width: 320, height: 215, hue: 0.33, type: .jpeg)
            case "small-photo-garden.jpg": picture(width: 320, height: 215, hue: 0.12, type: .jpeg)
            case "small-photo-library.jpg": picture(width: 215, height: 320, hue: 0.62, type: .jpeg)
            case "person-office.png": picture(width: 160, height: 160, hue: 0.55, type: .png)
            case "person-teacher.png": picture(width: 160, height: 160, hue: 0.9, type: .png)
            case "authorization.pdf": document(title: "Autorização do passeio")
            case "greeting.wav": sound()
            case "clip.mp4": await video()
            default: nil
            }
        }

        private static func color(_ hue: Double, _ saturation: Double, _ brightness: Double) -> CGColor {
            func channel(_ offset: Double) -> Double {
                let k = (offset + hue * 6).truncatingRemainder(dividingBy: 6)
                return brightness * (1 - saturation * max(0, min(k, 4 - k, 1)))
            }
            return CGColor(srgbRed: channel(5), green: channel(3), blue: channel(1), alpha: 1)
        }

        /// A landscape with a sun, at a moment between 0 and 1.
        private static func draw(in context: CGContext, _ size: CGSize, hue: Double, moment: Double = 0.3) {
            context.setFillColor(color(0.56, 0.25, 0.98))
            context.fill(CGRect(origin: .zero, size: size))
            let radius = min(size.width, size.height) * 0.12
            context.setFillColor(color(0.13, 0.7, 1))
            context.fillEllipse(
                in: CGRect(
                    x: size.width * (0.1 + 0.7 * moment), y: size.height * 0.66, width: radius * 2, height: radius * 2))
            for (index, height) in [0.52, 0.4, 0.26].enumerated() {
                context.setFillColor(color(hue, 0.35 + 0.15 * Double(index), 0.85 - 0.16 * Double(index)))
                let shift = Double(index) * size.width * 0.23
                context.fillEllipse(
                    in: CGRect(
                        x: -size.width * 0.4 + shift, y: size.height * (height - 1.1), width: size.width * 1.3,
                        height: size.height * 1.1))
            }
        }

        private static func write(_ text: String, in context: CGContext, at point: CGPoint, size: CGFloat) {
            let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)!
            let attributes: [CFString: Any] = [
                kCTFontAttributeName: font, kCTForegroundColorAttributeName: color(0.6, 0.6, 0.25),
            ]
            let line = CTLineCreateWithAttributedString(
                CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary))
            context.textPosition = point
            CTLineDraw(line, context)
        }

        private static func bitmap(width: Int, height: Int) -> CGContext {
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        }

        private static func picture(width: Int, height: Int, title: String? = nil, hue: Double, type: UTType) -> Data {
            let context = bitmap(width: width, height: height)
            draw(in: context, CGSize(width: width, height: height), hue: hue)
            if let title { write(title, in: context, at: CGPoint(x: 60, y: height - 110), size: 64) }
            let data = NSMutableData()
            let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(destination, context.makeImage()!, nil)
            CGImageDestinationFinalize(destination)
            return data as Data
        }

        private static func document(title: String) -> Data {
            let data = NSMutableData()
            var page = CGRect(x: 0, y: 0, width: 595, height: 842)
            let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &page, nil)!
            context.beginPDFPage(nil)
            write(title, in: context, at: CGPoint(x: 60, y: 740), size: 26)
            for line in 0..<8 {
                context.setFillColor(color(0, 0, 0.8))
                context.fill(CGRect(x: 60, y: 660 - Double(line) * 34, width: line == 7 ? 240 : 475, height: 2))
            }
            context.endPDFPage()
            context.closePDF()
            return data as Data
        }

        /// One second of a soft tone, as a WAV file.
        private static func sound() -> Data {
            let rate = 22_050
            var samples = Data()
            for index in 0..<rate {
                let time = Double(index) / Double(rate)
                let sample = Int16(sin(time * 2 * .pi * 440) * 8000 * min(1, (1 - time) * 4))
                withUnsafeBytes(of: sample.littleEndian) { samples.append(contentsOf: $0) }
            }
            var data = Data()
            func add(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
            func add(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
            data += Data("RIFF".utf8)
            add(UInt32(36 + samples.count))
            data += Data("WAVEfmt ".utf8)
            add(UInt32(16))
            add(UInt16(1))
            add(UInt16(1))
            add(UInt32(rate))
            add(UInt32(rate * 2))
            add(UInt16(2))
            add(UInt16(16))
            data += Data("data".utf8)
            add(UInt32(samples.count))
            return data + samples
        }

        /// Two seconds of a rising sun.
        private static func video() async -> Data? {
            let size = CGSize(width: 640, height: 360)
            let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mp4")
            defer { try? FileManager.default.removeItem(at: file) }
            guard let writer = try? AVAssetWriter(outputURL: file, fileType: .mp4) else { return nil }
            let input = AVAssetWriterInput(
                mediaType: .video,
                outputSettings: [
                    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
                ])
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: input,
                sourcePixelBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                    kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
                ])
            writer.add(input)
            guard writer.startWriting() else { return nil }
            writer.startSession(atSourceTime: .zero)
            let frames = 48
            for frame in 0..<frames {
                while !input.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(5)) }
                guard let pool = adaptor.pixelBufferPool else { return nil }
                var buffer: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                guard let buffer else { return nil }
                CVPixelBufferLockBaseAddress(buffer, [])
                if let context = CGContext(
                    data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                    bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)
                {
                    draw(in: context, size, hue: 0.4, moment: Double(frame) / Double(frames))
                }
                CVPixelBufferUnlockBaseAddress(buffer, [])
                adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 24))
            }
            input.markAsFinished()
            await writer.finishWriting()
            return try? Data(contentsOf: file)
        }
    }
#endif
