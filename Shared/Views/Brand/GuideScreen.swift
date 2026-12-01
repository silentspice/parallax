//
//  GuideScreen.swift
//  Parallax
//
//  The pieces the reading screens share: Credits and How To Play. A header
//  with Back and a title, a chip button for the jump bar, prose that wraps
//  (and on Apple TV takes focus, so the remote can scroll through it), and
//  the Markdown helpers. Section bodies are Markdown with links; Apple TV
//  can't open web pages, so there links read as plain text with their
//  address after them.
//

import SwiftUI

/// One section of a reading screen: a card that opens and closes.
struct GuideSection: Hashable, Identifiable {
    let id: String
    let title: String
    /// One line, shown while the section is closed.
    let summary: String
    /// Markdown. Links go to the web, or with the screen's own scheme to
    /// another section on the same screen.
    let body: String
}

enum GuideText {
    /// A body as plain text: links become their words, or with showAddresses
    /// their words and web address (Apple TV, which can't open them). Links
    /// within the screen just become their words.
    static func plain(_ markdown: String, showAddresses: Bool = false) -> String {
        let link = /\[([^\]]+)\]\(([^)]+)\)/
        var text = markdown.replacing(link) { match in
            let words = String(match.output.1)
            let target = String(match.output.2)
            guard showAddresses, target.hasPrefix("http") else { return words }
            let bare = target.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "www.", with: "")
            var address = bare.split(separator: "?").first.map(String.init) ?? bare
            if address.hasSuffix("/") { address.removeLast() }
            // Words that already are the address need no repeat.
            let wordsAddress = words.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "www.", with: "")
            return wordsAddress.hasPrefix(address) || words == target ? address : "\(words) (\(address))"
        }
        text = text.replacingOccurrences(of: "`", with: "")
        return text
    }

    /// Blank-line-separated paragraphs, so Apple TV can move focus through
    /// a long body one paragraph at a time.
    static func paragraphs(_ body: String) -> [String] {
        body.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// The section a link with the screen's own scheme points at, if it is one.
    static func sectionID(for url: URL, scheme: String) -> String? {
        guard url.scheme == scheme else { return nil }
        return url.host()
    }
}

extension View {
    /// The Mac's scroll view can come up a little way down the page, past
    /// the first card, when the prose lays out after the first pass. This
    /// puts it back at the top once the screen is on the glass.
    func scrollsToTopOnAppear(_ proxy: ScrollViewProxy, id: String) -> some View {
        #if os(macOS)
        onAppear {
            DispatchQueue.main.async { proxy.scrollTo(id, anchor: .top) }
        }
        #else
        self
        #endif
    }
}

/// Back and the screen's title. Apple TV has no Back: Menu on the remote
/// returns.
struct GuideHeader: View {
    let title: String
    let back: () -> Void

    var body: some View {
        HStack {
            #if !os(tvOS)
            Button(action: back) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Back")
                }
            }
            .buttonStyle(.plain)
            #endif
            Spacer()
            Text(title)
                .font(.largeTitle)
                .fontWeight(.bold)
            Spacer()
            #if !os(tvOS)
            Text("Back").opacity(0)
            #endif
        }
    }
}

/// One Markdown paragraph as it reads on this platform: with its links on
/// Mac and iPad, as plain words and addresses on Apple TV.
struct GuideProse: View {
    let markdown: String

    var body: some View {
        text.modifier(ReadableParagraph())
    }

    private var text: Text {
        #if os(tvOS)
        Text(verbatim: GuideText.plain(markdown, showAddresses: true))
        #else
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let text = (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
        return Text(text)
        #endif
    }
}

/// Text that wraps, and on Apple TV takes focus so the remote can scroll
/// through it.
struct ReadableParagraph: ViewModifier {
    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            #if os(tvOS)
            .focusable()
            #else
            .textSelection(.enabled)
            #endif
    }
}

/// A section's row: a chevron, the title, and the summary while closed.
struct GuideSectionRow: View {
    let title: String
    let summary: String
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { toggle() }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(BrandColors.cyan)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    if !isOpen {
                        Text(summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .buttonStyle(.cockpitCard)
        .accessibilityValue(isOpen ? "Open" : "Closed")
        .accessibilityHint(isOpen ? "Closes this section" : "Opens this section")
    }
}

/// A group's heading above its rows.
struct GuideGroupTitle: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption)
            .fontWeight(.semibold)
            .tracking(1.2)
            .foregroundStyle(BrandColors.cyan)
            .accessibilityAddTraits(.isHeader)
    }
}

#if !os(tvOS)
/// A small capsule button for the jump bar and a card's links.
struct ChipStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        ChipBody(configuration: configuration, prominent: prominent)
    }

    private struct ChipBody: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.callout.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(prominent ? BrandColors.navyDeep : BrandColors.white)
                .background {
                    Capsule().fill(prominent ? BrandColors.cyan : BrandColors.navy.opacity(0.85))
                    Capsule().strokeBorder(BrandColors.cyan.opacity(isHovered || configuration.isPressed ? 1 : 0.45))
                }
                .opacity(configuration.isPressed ? 0.8 : 1)
                .contentShape(Capsule())
                .onHover { isHovered = $0 }
        }
    }
}

/// The jump bar: a chip per group that scrolls to it, and Open All / Close
/// All at the end, which stays put while the chips scroll sideways in a
/// narrow window.
struct GuideJumpBar: View {
    let chips: [(id: String, title: String)]
    let allOpen: Bool
    let jump: (String) -> Void
    let toggleAll: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(chips, id: \.id) { chip in
                        Button(chip.title) { jump(chip.id) }
                            .buttonStyle(ChipStyle())
                    }
                }
            }
            Button(allOpen ? "Close All" : "Open All", action: toggleAll)
                .buttonStyle(ChipStyle(prominent: true))
                .fixedSize()
        }
    }
}
#endif
