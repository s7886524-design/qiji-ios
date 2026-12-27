import Foundation
import Vision
import UIKit
import ImageIO

enum OrderOCRService {
    static func recognize(in imageData: Data) async throws -> [DeliveryOrder] {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw NSError(domain: "QijiOCR", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法读取这张图片，请重新选择原始截图。"])
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let orientationValue = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        let orientation = CGImagePropertyOrientation(rawValue: orientationValue) ?? .up

        let observations: [VNRecognizedTextObservation] = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["zh-Hans", "en-US"]
                request.minimumTextHeight = 0.003
                do {
                    try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])
                    continuation.resume(returning: request.results ?? [])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }

        let lines = observations
            .sorted {
                if abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.012 {
                    return $0.boundingBox.midY > $1.boundingBox.midY
                }
                return $0.boundingBox.minX < $1.boundingBox.minX
            }
            .compactMap { $0.topCandidates(1).first?.string }
        return parse(lines: lines)
    }

    private static func parse(lines: [String]) -> [DeliveryOrder] {
        // 只保留订单号和完整收货地址，不解析收件人、电话、楼栋、房号或备注。
        let pattern = #"(?i)(?<![A-Z0-9])[A-Z][A-Z0-9-]*(?![A-Z0-9])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var found: [(number: String, lineIndex: Int)] = []
        for (index, line) in lines.enumerated() {
            let nsLine = line as NSString
            for match in regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                let candidate = nsLine.substring(with: match.range).trimmingCharacters(in: .punctuationCharacters)
                guard candidate.rangeOfCharacter(from: .letters) != nil,
                      candidate.rangeOfCharacter(from: .decimalDigits) != nil,
                      !found.contains(where: { $0.number.caseInsensitiveCompare(candidate) == .orderedSame }) else { continue }
                found.append((candidate, index))
            }
        }

        return found.enumerated().compactMap { position, item in
            let nextStart = position + 1 < found.count ? found[position + 1].lineIndex : lines.count
            let end = max(item.lineIndex + 1, nextStart)
            let segment = Array(lines[item.lineIndex..<min(end, lines.count)])
            let address = segment.first(where: isLikelyAddress) ?? segment.first(where: { $0.rangeOfCharacter(from: .decimalDigits) != nil && $0.count >= 8 }) ?? ""
            guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return DeliveryOrder(orderNumber: item.number, address: address, needsReview: false)
        }
    }

    private static func captureFirstGroup(_ pattern: String, in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return "" }
        for index in 1..<match.numberOfRanges {
            guard let range = Range(match.range(at: index), in: text) else { continue }
            let value = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { return value }
        }
        return ""
    }

    private static func isLikelyAddress(_ line: String) -> Bool {
        line.range(of: #"(?:省|市|区|县|路|街|巷|小区|花园|家园|公寓|苑|号楼|栋|幢|单元|室)"#, options: .regularExpression) != nil
    }
}
