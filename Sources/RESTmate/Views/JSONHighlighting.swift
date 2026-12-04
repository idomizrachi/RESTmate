import SwiftUI

enum JSONHighlighting {
    static func highlight(_ text: String, historyColors: Bool = false, colorScheme: ColorScheme) -> AttributedString {
        guard text.utf8.count < 32_768,
              let regex = try? NSRegularExpression(pattern: #""(?:\\.|[^"\\])*"(?=\s*:)|"(?:\\.|[^"\\])*"|-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b|\b(?:true|false|null)\b"#) else {
            return AttributedString(text)
        }
        let dark = colorScheme == .dark
        let red = dark ? Color(red: 1, green: 0.56, blue: 0.52) : Color(red: 0.67, green: 0.05, blue: 0.02)
        let blue = dark ? Color(red: 0.55, green: 0.73, blue: 1) : Color(red: 0.06, green: 0.22, blue: 0.78)
        let green = dark ? Color(red: 0.48, green: 0.84, blue: 0.55) : Color(red: 0.04, green: 0.4, blue: 0.1)
        var result = AttributedString()
        var start = text.startIndex
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            result += AttributedString(text[start..<range.lowerBound])
            let token = text[range]
            var colored = AttributedString(token)
            if token.first == "\"" {
                let follows = text[range.upperBound...].drop(while: \.isWhitespace)
                let isKey = follows.first == ":"
                colored.foregroundColor = isKey == historyColors ? blue : red
            } else {
                colored.foregroundColor = green
            }
            result += colored
            start = range.upperBound
        }
        result += AttributedString(text[start...])
        return result
    }
}
