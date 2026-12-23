import Foundation
import Vision
import UIKit

enum OrderOCRService {
    static func recognize(in imageData: Data) async throws -> [DeliveryOrder] {
        guard let image = UIImage(data: imageData)?.cgImage else {
            throw NSError(domain: "QijiOCR", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法读取这张图片"])
        }

        let observations: [VNRecognizedTextObservation] = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["zh-Hans", "en-US"]
                request.minimumTextHeight = 0.004
                do {
                    try VNImageRequestHandler(cgImage: image).perform([request])
                    continuation.resume(returning: request.results ?? [])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }

        // Vision 返回的是带坐标的文本块，先按屏幕阅读顺序排列，再进行订单分段。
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
        // 单号长度不固定，也不限定 S 前缀；只提取同时含字母和数字的候选编号。
        let pattern = #"(?i)(?<![A-Z0-9])[A-Z][A-Z0-9-]*(?![A-Z0-9])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var found: [(number: String, lineIndex: Int)] = []
        for (index, line) in lines.enumerated() {
            let nsLine = line as NSString
            let matches = regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
            for match in matches {
                let candidate = nsLine.substring(with: match.range).trimmingCharacters(in: .punctuationCharacters)
                guard candidate.rangeOfCharacter(from: .letters) != nil,
                      candidate.rangeOfCharacter(from: .decimalDigits) != nil,
                      !found.contains(where: { $0.number.caseInsensitiveCompare(candidate) == .orderedSame }) else { continue }
                found.append((candidate, index))
            }
        }

        guard !found.isEmpty else {\n            let text = lines.joined(separator: "\\n")\n            return text.isEmpty ? [] : [DeliveryOrder(orderNumber: "", rawText: text)]\n        }\n\n        return found.enumerated().map { position, item in
            let nextStart = position + 1 < found.count ? found[position + 1].lineIndex : lines.count
            let end = max(item.lineIndex + 1, nextStart)
            let segmentLines = Array(lines[item.lineIndex..<min(end, lines.count)])
            let rawText = segmentLines.joined(separator: "\n")
            let addressLine = segmentLines.first(where: isLikelyAddress) ?? ""
            let community = capture(#"([^，,。；;]{2,24}(?:小区|花园|家园|公寓|苑|府|城))"#, in: rawText)
            let building = capture(#"([0-9一二三四五六七八九十百]+\s*(?:号楼|栋|幢|座))"#, in: rawText)
            let room = capture(#"([0-9一二三四五六七八九十百]+\s*单元\s*[0-9一二三四五六七八九十百]+\s*(?:室|号))|([0-9一二三四五六七八九十百]+\s*室)"#, in: rawText)

            return DeliveryOrder(
                orderNumber: item.number,
                address: addressLine,
                community: community,
                building: building,
                room: room,
                rawText: rawText,
                needsReview: true
            )
        }
    }

    private static func captureFirstGroup(_ pattern: String, in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return "" }
        for index in 1..<match.numberOfRanges {
            if let range = Range(match.range(at: index), in: text) {
                let value = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { return value }
            }
        }
        return ""
    }

    private static func isLikelyAddress(_ line: String) -> Bool {
        line.range(of: #"(?:省|市|区|县|路|街|巷|小区|花园|家园|公寓|苑|号楼|栋|幢|单元|室)"#, options: .regularExpression) != nil
    }

    private static func capture(_ pattern: String, in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return "" }
        return String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
