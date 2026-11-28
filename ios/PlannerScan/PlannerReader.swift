import UIKit

/// Sends planner page photos to the Anthropic Messages API and gets structured entries back.
struct PlannerReader {
    enum ReaderError: LocalizedError {
        case api(String)
        case badResponse

        var errorDescription: String? {
            switch self {
            case .api(let message): return message
            case .badResponse: return "Couldn't understand the response. Try scanning again with better light."
            }
        }
    }

    let apiKey: String
    let model: String

    func read(images: [UIImage], month: Int, year: Int) async throws -> ExtractionResult {
        var content: [[String: Any]] = images.prefix(4).compactMap { image in
            guard let data = Self.jpeg(image) else { return nil }
            return [
                "type": "image",
                "source": ["type": "base64", "media_type": "image/jpeg", "data": data.base64EncodedString()]
            ]
        }
        content.append(["type": "text", "text": Self.prompt(month: month, year: year)])

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 8192,
            "messages": [["role": "user", "content": content]]
        ]

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ReaderError.badResponse
        }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            let message = (json["error"] as? [String: Any])?["message"] as? String
            throw ReaderError.api(message ?? "Request failed (HTTP \(http.statusCode)).")
        }

        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks.compactMap { $0["text"] as? String }.joined()
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close,
              let payload = String(text[open...close]).data(using: .utf8),
              let result = try? JSONDecoder().decode(ExtractionResult.self, from: payload)
        else { throw ReaderError.badResponse }
        return result
    }

    /// Downscales to a long edge of 1568 px, which keeps handwriting legible and uploads small.
    private static func jpeg(_ image: UIImage) -> Data? {
        let maxEdge: CGFloat = 1568
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxEdge / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }

    private static func prompt(month: Int, year: Int) -> String {
        let monthName = Calendar.current.monthSymbols[month - 1]
        return """
        These photos show a handwritten paper planner laid out as a monthly calendar grid. \
        The user says the page is \(monthName) \(year). Each box is one day, labelled with its printed day number.

        Read every handwritten entry and return ONLY a JSON object, with no other text, in this shape:
        {"month": <month number printed on the page, or null>, "year": <year printed on the page, or null>,
         "events": [{"day": <day of month>, "title": "<entry text>", "start": "<HH:mm 24-hour or null>",
                     "end": "<HH:mm 24-hour or null>", "confidence": "high" or "low", "raw": "<text exactly as written>"}]}

        Rules:
        - One object per entry. If a box holds several entries, split them.
        - Skip boxes that belong to the previous or next month (leading and trailing days of the grid).
        - Put a written time in "start" (and "end" if a range is given) and leave it out of "title". \
        With no written time, use null for both. Treat a bare hour such as "at 3" as afternoon unless the entry \
        is clearly a morning activity, and mark it low confidence.
        - Write the title in clean, normal capitalization, but do not expand abbreviations or add details that are not on the page.
        - An entry drawn across several days (an arrow or line) becomes one entry per day covered.
        - Use confidence "low" whenever the handwriting, the day box, or the time is uncertain.
        - Ignore printed text such as holidays, moon phases, and mini calendars. Ignore crossed-out entries.
        - If nothing is handwritten, return an empty "events" array.
        """
    }
}
