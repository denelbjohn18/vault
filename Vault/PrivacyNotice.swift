import SwiftUI

struct PrivacyNotice: View {
    @Environment(\.dismiss) private var dismiss

    // Bundle the same text that people can read in the repository, including offline.
    private static let paragraphs: [String] = {
        guard let url = Bundle.main.url(forResource: "privacy", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n\n")
    }()

    var body: some View {
        VaultPage {
            RoundButton(name: "Close privacy notice", icon: "x") { dismiss() }
                .frame(maxWidth: .infinity, alignment: .trailing)
            VStack(alignment: .leading, spacing: 14) {
                if Self.paragraphs.isEmpty {
                    Text("The privacy notice is missing from this build. Keep your originals and use practice files only.")
                }
                ForEach(Self.paragraphs.indices, id: \.self) { index in
                    let line = Self.paragraphs[index]
                    if line.hasPrefix("#") {
                        Text(String(line.drop(while: { $0 == "#" || $0 == " " })))
                            .font(.dm(index == 0 ? 28 : 19, .bold))
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 6)
                    } else {
                        Text((try? AttributedString(markdown: line)) ?? AttributedString(line))
                            .font(.dm(16))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            Button("Done") { dismiss() }.buttonStyle(VaultActionStyle()).padding(.top, 24)
        }
        .foregroundStyle(Color.ink)
    }
}
