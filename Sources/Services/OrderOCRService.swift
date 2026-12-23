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
        let fullText = lines.joined(separator: "\n")
        let pattern = #"(?i)(?<![A-Z0-9])[A-Z][A-Z0-9-]{5,}(?![A-Z0-9])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsText = fullText as NSString
        let matches = regex.matches(in: fullText, range: NSRange(location: 0, length: nsText.length))
        var identifiers: [String] = []
        for match in matches {
            let value = nsText.substring(with: match.range).trimmingCharacters(in: .punctuationCharacters)
            if !value.isEmpty && !identifiers.contains(where: { $0.caseInsensitiveCompare(value) == .orderedSame }) {
                identifiers.append(value)
            }
        }
        return identifiers.map { number in
            let related = lines.filter { $0.localizedCaseInsensitiveContains(number) }
            return DeliveryOrder(orderNumber: number, rawText: related.isEmpty ? fullText : related.joined(separator: " "))
        }
    }
}
