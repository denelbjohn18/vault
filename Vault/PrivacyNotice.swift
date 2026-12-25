import SwiftUI

struct PrivacyNotice: View {
    @Environment(\.dismiss) private var dismiss
    @State private var page: Document = .privacy

    private enum Document: String {
        case privacy = "privacy.md", terms = "terms.md", license = "LICENSE", branding = "BRANDING.md"

        var sections: [String] {
            guard let url = Bundle.main.url(forResource: rawValue, withExtension: nil),
                  let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
            return text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n\n")
        }
    }

    var body: some View {
        let sections = page.sections
        VaultPage {
            HStack {
                switch page {
                case .privacy: Button("View terms") { page = .terms }
                case .terms: Button("Back to privacy") { page = .privacy }
                case .license, .branding: Button("Back to terms") { page = .terms }
                }
                Spacer()
                RoundButton(name: "Close privacy notice", icon: "x") { dismiss() }
            }
            .font(.dm(16, .semibold))
            .frame(minHeight: 44)
            VStack(alignment: .leading, spacing: 14) {
                if sections.isEmpty {
                    Text("This document is missing from the build. Keep your originals and use practice files only.")
                }
                if page == .license {
                    Text("Apache License 2.0").font(.dm(24, .bold)).accessibilityAddTraits(.isHeader)
                }
                ForEach(sections.indices, id: \.self) { index in
                    let line = sections[index]
                    if page == .license {
                        Text(verbatim: line).font(.dm(15))
                    } else if line.hasPrefix("#") {
                        let heading = String(line.drop(while: { $0 == "#" || $0 == " " }))
                        Text(heading)
                            .accessibilityIdentifier(index == 0 ? "notice.\(page.rawValue)" : heading)
                            .font(.dm(index == 0 ? 28 : 19, .bold))
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 6)
                    } else {
                        let paragraph = Self.bodyText(line)
                        Text(paragraph.body).font(.dm(16))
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
                }
                if page == .terms {
                    Button("Code license") { page = .license }.frame(minHeight: 44)
                    Button("Branding policy") { page = .branding }.frame(minHeight: 44)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            Button("Done") { dismiss() }.buttonStyle(VaultActionStyle()).padding(.top, 24)
        }
        .id(page)
        .foregroundStyle(Color.ink)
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
