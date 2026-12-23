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
                let handler = VNImageRequestHandler(cgImage: image)
                do {
                    try handler.perform([request])
                    continuation.resume(returning: request.results ?? [])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }

        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        return parse(lines: lines)
    }

    private static func parse(lines: [String]) -> [DeliveryOrder] {
        // 订单号长度不固定，也不限定 S 前缀；只把包含字母和数字的独立编号候选提出来。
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

        return found.enumerated().map { position, item in
            let nextStart = position + 1 < found.count ? found[position + 1].lineIndex : lines.count
            let end = max(item.lineIndex + 1, nextStart)
            let segment = Array(lines[item.lineIndex..<min(end, lines.count)]).joined(separator: "\n")
            return DeliveryOrder(orderNumber: item.number, rawText: segment)
        }
    }
}
