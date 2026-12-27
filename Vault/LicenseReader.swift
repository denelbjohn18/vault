import SwiftUI

struct LicenseReader: View {
    let sections: [String]

    // Preserve the license verbatim apart from the line wrapping and indentation
    // in the original plain-text file. Fall back to the whole file if its format changes.
    struct Outline {
        let header: [String]
        let scope: String
        var topics: [PrivacyNotice.Outline.Topic] = []

        init?(_ sections: [String]) {
            guard sections.count >= 3 else { return nil }
            header = sections[0].components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            scope = sections[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard header.first == "Apache License" else { return nil }
            for section in sections.dropFirst(2) {
                var text = section.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                if let match = text.prefixMatch(of: #/(\d+\. [^.]+\.|APPENDIX:)(?: |$)/#) {
                    topics.append(.init(title: String(match.1)))
                    text = String(text[match.range.upperBound...])
                }
                guard !topics.isEmpty else { return nil }
                if !text.isEmpty { topics[topics.count - 1].paragraphs.append(text) }
            }
            guard topics.count == 10, topics.last?.title == "APPENDIX:" else { return nil }
        }
    }

    static let credits = [
        (name: "Vault attribution", file: "NOTICE"),
        (name: "Phosphor Icons", file: "Phosphor-LICENSE.txt"),
        (name: "DM Sans", file: "dm-sans-LICENSE.txt"),
        (name: "Manrope", file: "manrope-LICENSE.txt"),
        (name: "Plus Jakarta Sans", file: "plus-jakarta-sans-LICENSE.txt"),
        (name: "EFF Long Wordlist", file: "EFF-LICENSE.txt")
    ]

    var body: some View {
        if let outline = Outline(sections) {
            PageTitle(text: "apache license.", face: "looking-up")
                .accessibilityLabel("Apache License 2.0")
                .accessibilityIdentifier("notice.LICENSE")
            VStack(alignment: .leading, spacing: 4) {
                ForEach(outline.header.indices.dropFirst(), id: \.self) { index in
                    Text(verbatim: outline.header[index])
                        .font(.dm(index == 1 ? 16 : 14, index == 1 ? .medium : .regular))
                        .foregroundStyle(index == 1 ? Color.ink : Color.secondaryInk)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)

            Text(verbatim: outline.scope).font(.dm(14, .semibold))
                .foregroundStyle(Color.secondaryInk).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4).padding(.top, 22).padding(.bottom, 10)
            settingsGroup {
                ForEach(outline.topics.indices, id: \.self) { index in
                    let topic = outline.topics[index]
                    if index > 0 { Divider().padding(.leading, 16) }
                    ReadingTopic(title: topic.title == "APPENDIX:" ? "Appendix" : String(topic.title.dropLast())) {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(topic.paragraphs.indices, id: \.self) { line in
                                Text(verbatim: topic.paragraphs[line])
                                    .font(.dm(16)).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
        } else {
            Text(verbatim: sections.joined(separator: "\n\n")).font(.dm(16)).textSelection(.enabled)
        }
        settingsSection("Credits & licenses")
        settingsGroup {
            ForEach(Self.credits, id: \.file) { credit in
                if credit.file != "NOTICE" { Divider().padding(.leading, 16) }
                ReadingTopic(title: credit.name) {
                    Text(verbatim: PrivacyNotice.bundledText(credit.file) ?? "This notice is missing from the build.")
                        .font(.dm(15)).textSelection(.enabled)
                }
            }
        }
    }
}
