import SwiftUI

struct PrivacyNotice: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Document] = []
    private let initialPage: Document
    private let lock: (() -> Void)?

    init(page: Document = .privacy, lock: (() -> Void)? = nil) {
        initialPage = page
        self.lock = lock
    }

    enum Document: String, Identifiable {
        case privacy = "privacy.md", terms = "terms.md", license = "LICENSE", branding = "BRANDING.md"

        var id: String { rawValue }

        var sections: [String] {
            guard let text = PrivacyNotice.bundledText(rawValue) else { return [] }
            return text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n\n")
        }
    }

    // Derive the outline from the bundled policy. New sections appear without a UI edit.
    struct Outline {
        struct Topic {
            let title: String
            var paragraphs: [String] = []
        }

        var introduction: [String] = []
        var topics: [Topic] = []
        var closing: [String] = []

        // The rights paragraph refers to "the address above" even when support is collapsed.
        var supportAddress: String? {
            let support = topics.first { $0.title == "If you email support" }
            let text = support?.paragraphs.joined(separator: " ") ?? ""
            return text.firstMatch(of: #/[\w.+-]+@[\w.-]+\.\w+/#).map { String($0.output) }
        }

        init(_ paragraphs: [String]) {
            for line in paragraphs {
                if line.hasPrefix("**Effective date:**") || !closing.isEmpty {
                    closing.append(line)
                } else if line.hasPrefix("## ") {
                    topics.append(Topic(title: String(line.dropFirst(3))))
                } else if topics.isEmpty {
                    introduction.append(line)
                } else {
                    topics[topics.count - 1].paragraphs.append(line)
                }
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            reader(initialPage)
                .navigationDestination(for: Document.self) { reader($0) }
        }
        .foregroundStyle(Color.ink)
    }

    private func reader(_ page: Document) -> some View {
        let sections = page.sections
        return VStack(spacing: 0) {
            VaultToolbar {
                if page != initialPage {
                    RoundButton(name: page == .terms ? "Back to privacy" : "Back to terms",
                                icon: "caret-left") { _ = path.popLast() }
                } else if lock != nil {
                    RoundButton(name: "Back", icon: "caret-left") { dismiss() }
                } else if page == .terms {
                    Button("View privacy") { path.append(.privacy) }
                        .buttonStyle(VaultTextActionStyle(size: 16))
                }
                Spacer()
                if let lock {
                    RoundButton(name: "Lock now", icon: "lock-simple", action: lock)
                } else {
                    RoundButton(name: page == .terms ? "Close terms and conditions" : "Close privacy notice",
                                icon: "x") { dismiss() }
                }
            }
            .zIndex(1)
            VaultPage {
                if sections.isEmpty {
                    Text("This document is missing from the build. Keep your originals and use practice files only.")
                } else if page == .license {
                    LicenseReader(sections: sections)
                } else if let heading = sections.first, heading.hasPrefix("# ") {
                    policy(page, title: String(heading.dropFirst(2)), outline: Outline(Array(sections.dropFirst())))
                } else {
                    paragraphs(sections)
                }
                if page == .privacy && initialPage == .privacy {
                    Button("View terms") { path.append(.terms) }
                        .buttonStyle(VaultTextActionStyle(size: 15))
                        .padding(.top, 8)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    nonisolated static func bundledText(_ name: String) -> String? {
        guard let url = Bundle.main.url(forResource: name, withExtension: nil) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    @ViewBuilder private func policy(_ page: Document, title: String, outline: Outline) -> some View {
        let heading = page == .branding ? "branding policy" : title.lowercased().replacingOccurrences(of: " and ", with: " & ")
        let face = page == .privacy ? "eyes-closed" : (page == .terms ? "focused" : "proud")
        PageTitle(text: heading + ".", face: face)
            .accessibilityLabel(title)
            .accessibilityIdentifier("notice.\(page.rawValue)")
        paragraphs(outline.introduction)
            .padding(.top, 16)

        let deletion = outline.topics.firstIndex { $0.title == "How to delete your files" }
        if let deletion {
            settingsGroup { topic(outline.topics[deletion]) }
                .padding(.top, 22)
        }
        let remaining = outline.topics.indices.filter { $0 != deletion }
        if !remaining.isEmpty {
            if page == .privacy { settingsSection("Privacy notice") }
            let address = outline.supportAddress
            settingsGroup {
                ForEach(remaining, id: \.self) { index in
                    if index != remaining.first { Divider().padding(.leading, 16) }
                    topic(outline.topics[index], supportAddress: address,
                          initiallyExpanded: page == .branding && index == remaining.first)
                }
            }
            .padding(.top, page == .privacy ? 0 : 20)
        }
        if page == .terms {
            settingsGroup {
                settingsLink("file", "Code license") { path.append(.license) }
                Divider().padding(.leading, 54)
                settingsLink("shield-check", "Branding policy") { path.append(.branding) }
            }
            .buttonStyle(.plain)
            .padding(.top, 16)
        }
        if !outline.closing.isEmpty {
            paragraphs(outline.closing, size: 14, spacing: 5)
                .foregroundStyle(Color.secondaryInk)
                .padding(.horizontal, 4).padding(.top, 18)
        }
    }

    private func topic(_ section: Outline.Topic, supportAddress: String? = nil, initiallyExpanded: Bool = false) -> some View {
        ReadingTopic(title: section.title, initiallyExpanded: initiallyExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                if section.title == "Your privacy rights", let supportAddress {
                    Text(verbatim: supportAddress).font(.dm(16, .medium)).textSelection(.enabled)
                }
                paragraphs(section.paragraphs)
                    .textSelection(.enabled)
            }
        }
    }

    private func paragraphs(_ lines: [String], size: CGFloat = 16, spacing: CGFloat = 12) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(lines.indices, id: \.self) { index in
                paragraph(lines[index], size: size)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func paragraph(_ line: String, size: CGFloat) -> some View {
        let paragraph = Self.bodyText(line)
        Text(paragraph.body).font(.dm(size))
        if !paragraph.addresses.isEmpty {
            Text("Select an address to copy it. Opening a policy in your browser requires a connection.")
                .font(.dm(14)).foregroundStyle(Color.secondaryInk)
            ForEach(paragraph.addresses, id: \.self) { address in
                Text(verbatim: address)
                    .font(.dm(16, .medium))
                    .textSelection(.enabled)
            }
        }
    }

    static func bodyText(_ paragraph: String) -> (body: AttributedString, addresses: [String]) {
        let string = paragraph.split(separator: "\n").map { line in
            line.hasPrefix("- ") ? "• " + line.dropFirst(2) : String(line)
        }.joined(separator: "\n\n")
        var text = (try? AttributedString(markdown: string,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(string)
        // Keep bundled navigation local and show external policies as selectable, inert text.
        var addresses: [String] = []
        for run in text.runs {
            guard let url = run.link, url.scheme == "https", url.host != nil,
                  url.user == nil, url.password == nil, !addresses.contains(url.absoluteString) else { continue }
            addresses.append(url.absoluteString)
        }
        text.link = nil
        return (text, addresses)
    }
}
