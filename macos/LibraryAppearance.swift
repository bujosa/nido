import SwiftUI

// Oz-prefixed entry points match the Onza AppKit renderer’s exact spelling.

// The same Onza view stays mounted when moving between the popover and window.
// Use the available width for presentation, never for navigation or clip state.
private enum LibraryWidth: EnvironmentKey {
  static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
  var libraryWidth: CGFloat {
    get { self[LibraryWidth.self] }
    set { self[LibraryWidth.self] = newValue }
  }
}

private struct LibrarySurface: ViewModifier {
  @Environment(\.libraryWidth) private var width
  let style: String
  private let line = Color.white.opacity(0.08)
  private let panel = NidoStyle.panel
  private let ink = NidoStyle.ink
  private var inset: CGFloat { width < 960 ? 12 : 20 }
  private var browserWidth: CGFloat { min(460, max(277, width * 0.334)) }
  private var browserInset: CGFloat { width < 960 ? 10 : 16 }

  @ViewBuilder func body(content: Content) -> some View {
    switch style {
    case "sidebar":
      content
        .padding(.horizontal, width < 960 ? 9 : 14).padding(.vertical, 16)
        .frame(width: min(242, max(176, width * 0.19))).frame(maxHeight: .infinity)
        .background(
          LinearGradient(
            colors: [Color(red: 0.084, green: 0.147, blue: 0.187), ink],
            startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .trailing) { line.frame(width: 1) }
    case "brand":
      content.padding(.horizontal, 5).frame(height: 42)
    case "sidebar-footer":
      content.padding(.horizontal, 4).padding(.top, 10)
        .overlay(alignment: .top) { line.frame(height: 1) }
    case "browser", "browser-empty":
      content
        .padding(.horizontal, browserInset).padding(.top, 16).padding(.bottom, 10)
        .frame(width: style == "browser" ? browserWidth : nil)
        .frame(
          maxWidth: style == "browser-empty" ? .infinity : nil, maxHeight: .infinity,
          alignment: .topLeading
        )
        .background(panel)
        .overlay(alignment: .trailing) { line.frame(width: 1) }
    case "browser-tools":
      content.padding(.horizontal, 3).frame(width: browserWidth - 2 * browserInset, height: 42)
    case "search-tools":
      content.frame(width: browserWidth - 2 * browserInset)
    case "list-footer":
      content.padding(.top, 6).overlay(alignment: .top) { line.frame(height: 1) }
    case "empty-area":
      ScrollView {
        content.frame(maxWidth: .infinity)
      }
      .defaultScrollAnchor(.center)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    case "library-empty":
      content.multilineTextAlignment(.center).padding(.vertical, 22).frame(maxWidth: 390)
    case "inspector":
      content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
          LinearGradient(
            colors: [Color(red: 0.071, green: 0.103, blue: 0.146), ink],
            startPoint: .topLeading, endPoint: .bottomTrailing))
    case "inspector-tools":
      content.padding(.horizontal, inset).frame(height: 74)
        .overlay(alignment: .bottom) { line.frame(height: 1) }
    case "reading":
      content.frame(maxWidth: 820, alignment: .leading)
        .padding(.horizontal, inset + 2).padding(.vertical, 24).frame(maxWidth: .infinity)
    case "metadata":
      content.padding(.horizontal, inset).padding(.vertical, 12)
        .overlay(alignment: .top) { line.frame(height: 1) }
    case "related":
      content.padding(.top, 12).overlay(alignment: .top) { line.frame(height: 1) }
    default: content
    }
  }
}

// Only these Onza views opt into the host's library layout. Keep the standard
// stack implementation for scrolling, keyboard focus, swipes and alignment.
@MainActor protocol LibraryLayout: View {}
extension oz_Nido: LibraryLayout {}
extension oz_LibrarySidebar: LibraryLayout {}
extension oz_Inspector: LibraryLayout {}
extension oz_EmptyResults: LibraryLayout {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  @ViewBuilder func OzLabel(_ text: String, _ tag: String, _ classes: String) -> some View {
    if !oz_data.oz_wide {
      NidoUI.OzLabel(text, tag, classes)
    } else if classes.hasPrefix("tile ") {
      ZStack {
        ForEach([-1.0, 1.0], id: \.self) { direction in
          RoundedRectangle(cornerRadius: 16)
            .fill(OzUI.accent.opacity(0.055))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(OzUI.accent.opacity(0.19)))
            .frame(width: 56, height: 64)
            .rotationEffect(.degrees(direction * 16)).offset(x: direction * 23, y: 6)
        }
        NidoUI.OzLabel(text, tag, classes)
          .background(
            Color(red: 0.087, green: 0.159, blue: 0.20), in: RoundedRectangle(cornerRadius: 9)
          )
          .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(OzUI.accent.opacity(0.34)))
          .scaleEffect(1.65)
      }.padding(.bottom, 18)
    } else if tag == "Subheading" {
      Text(verbatim: text).font(.title.bold())
    } else {
      Text(verbatim: text).font(.body).foregroundStyle(.secondary).padding(.bottom, 6)
    }
  }
}

extension LibraryLayout {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzStack<Content: View>(
    _ kind: String, _ classes: String, _ gap: Int, _ align: String,
    @ViewBuilder content: @escaping () -> Content
  ) -> some View {
    NidoUI.OzStack(kind, classes, gap, align, content: content)
      .modifier(LibrarySurface(style: classes))
  }

  // swift-format-ignore: AlwaysUseLowerCamelCase
  @ViewBuilder func OzLabel(_ text: String, _ tag: String, _ classes: String) -> some View {
    switch classes {
    case "section":
      Text(verbatim: text.uppercased()).font(.system(size: 10.5, weight: .semibold))
        .tracking(1.2).foregroundStyle(.secondary).padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
    case "browser-title":
      Text(verbatim: text).font(.title2.bold()).lineLimit(1)
    case "count":
      Text(verbatim: text).font(.callout.monospacedDigit().weight(.medium))
        .foregroundStyle(.secondary).padding(.horizontal, 7).padding(.vertical, 3)
        .background(.white.opacity(0.06), in: Capsule())
        .frame(maxWidth: .infinity, alignment: .leading)
    case "reading-title":
      Text(verbatim: text).font(.system(size: 23, weight: .bold))
        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
    default: NidoUI.OzLabel(text, tag, classes)
    }
  }
}
