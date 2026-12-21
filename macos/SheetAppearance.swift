import SwiftUI

enum NidoStyle {
  static let ink = Color(red: 0.054, green: 0.081, blue: 0.117)
  static let panel = Color(red: 0.079, green: 0.116, blue: 0.153)
  static let mint = Color(red: 0.40, green: 0.91, blue: 0.79)
  static let detail = Color(red: 0.68, green: 0.75, blue: 0.83)
  static let line = Color.white.opacity(0.14)
  static let canvas = LinearGradient(
    colors: [Color(red: 0.063, green: 0.098, blue: 0.135), ink],
    startPoint: .topLeading, endPoint: .bottomTrailing)
  static let accent = LinearGradient(
    colors: [
      Color(red: 0.58, green: 0.99, blue: 0.86), mint, Color(red: 0.29, green: 0.81, blue: 0.72),
    ],
    startPoint: .topLeading, endPoint: .bottomTrailing)
}

private struct PanelHeight: EnvironmentKey {
  static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
  var panelHeight: CGFloat {
    get { self[PanelHeight.self] }
    set { self[PanelHeight.self] = newValue }
  }
}

// Onza chooses the screen and its controls. Fit the native surfaces to the
// actual window including the smallest Library and short menu-bar displays.
private struct SheetSurface: ViewModifier {
  @Environment(\.libraryWidth) private var width
  @Environment(\.panelHeight) private var height
  let style: String
  private var compact: Bool { width == 0 }
  private var tight: Bool { compact || height < 620 }
  private var spacing: CGFloat { tight ? 9 : 16 }

  private var limit: CGFloat {
    switch style {
    case "editor-sheet": return 1080
    case "project-sheet": return 630
    case "dialog-sheet": return 490
    case "wide-sheet": return 960
    default: return 800
    }
  }

  @ViewBuilder func body(content: Content) -> some View {
    switch style {
    case "editor-sheet", "project-sheet", "wide-sheet", "sheet", "dialog-sheet":
      content
        .padding(.horizontal, compact ? 0 : width < 900 ? 26 : 40)
        .padding(.vertical, compact ? 0 : tight ? 12 : 26)
        .frame(
          maxWidth: limit,
          maxHeight: style == "dialog-sheet" ? 350 : style == "project-sheet" ? 730 : .infinity,
          alignment: .topLeading
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    case "sheet-heading":
      content.padding(.bottom, spacing)
        .overlay(alignment: .bottom) { NidoStyle.line.frame(height: 1) }
        .padding(.bottom, spacing - 6)
    case "sheet-actions":
      content.padding(.top, spacing)
        .overlay(alignment: .top) { NidoStyle.line.frame(height: 1) }
        .padding(.top, spacing - 6)
    case "field-shell":
      content.padding(.horizontal, 11).frame(maxWidth: .infinity, minHeight: tight ? 38 : 44)
        .modifier(FieldBorder())
    case "segments":
      content.padding(3).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(NidoStyle.line))
    case "section-card", "project-preview", "project-card", "selected-card":
      let active = style == "selected-card"
      let shape = RoundedRectangle(cornerRadius: 12)
      content.padding(style == "project-preview" ? 18 : compact ? 11 : 14)
        .frame(maxWidth: .infinity, alignment: style == "project-preview" ? .center : .leading)
        .background(active ? NidoStyle.mint.opacity(0.12) : .white.opacity(0.041), in: shape)
        .overlay(
          shape.strokeBorder(
            active ? NidoStyle.mint.opacity(0.83) : NidoStyle.line, lineWidth: active ? 1.5 : 1))
    case "ruled":
      content.padding(.top, 10).overlay(alignment: .top) { NidoStyle.line.frame(height: 1) }
    case "latest-item":
      content.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18)
        .overlay(alignment: .leading) { NidoStyle.line.frame(width: 1) }
    case "shortcut":
      content.frame(minHeight: height < 720 ? 27 : 32).overlay(alignment: .top) {
        NidoStyle.line.frame(height: 0.5)
      }
    default: content
    }
  }
}

@MainActor protocol SheetLayout: View {}
extension oz_Sheet: SheetLayout {}
extension oz_ItemEditor: SheetLayout {}
extension oz_Projects: SheetLayout {}
extension oz_ProjectRow: SheetLayout {}
extension oz_ProjectFormPreview: SheetLayout {}
extension oz_HistoryPicker: SheetLayout {}
extension oz_Settings: SheetLayout {}
extension oz_BackupSettings: SheetLayout {}
extension oz_BackupLayout: SheetLayout {}
extension oz_BackupToggle: SheetLayout {}
extension oz_Detail: SheetLayout {}
extension oz_RelatedItems: SheetLayout {}
extension oz_Confirmation: SheetLayout {}
extension oz_Navigation: SheetLayout {}
extension oz_CaptureBar: SheetLayout {}
extension oz_RelatedRow: SheetLayout {}
extension oz_LinkCard: SheetLayout {}

extension SheetLayout {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  @ViewBuilder func OzStack<Content: View>(
    _ kind: String, _ classes: String, _ gap: Int, _ align: String,
    @ViewBuilder content: @escaping () -> Content
  ) -> some View {
    if classes == "writing-area" {
      // Keep a single mounted set of fields and a single focus target as the
      // window resizes. Scroll the form only if its minimum height won't fit.
      GeometryReader { bounds in
        let height = bounds.size.height
        ScrollView {
          VStack(alignment: .leading, spacing: height < 365 ? 7 : CGFloat(gap), content: content)
            .frame(maxWidth: .infinity, idealHeight: height, alignment: .topLeading)
        }.scrollBounceBehavior(.basedOnSize)
      }
    } else if classes == "field-pair" {
      HStack(alignment: .top, spacing: CGFloat(gap), content: content)
    } else {
      NidoUI.OzStack(kind, classes, gap, align, content: content)
        .modifier(SheetSurface(style: classes))
    }
  }

  // swift-format-ignore: AlwaysUseLowerCamelCase
  @ViewBuilder func OzLabel(_ text: String, _ tag: String, _ classes: String) -> some View {
    if classes.hasPrefix("emblem ") || classes.hasPrefix("project-emblem ") {
      SheetEmblem(
        symbol: String(classes.split(separator: " ")[1]), large: classes.hasPrefix("project-"))
    } else if classes == "sheet-title" || classes == "sheet-hint" {
      SheetHeading(text: text, hint: classes == "sheet-hint")
    } else if classes == "eyebrow" {
      Text(verbatim: text.uppercased()).font(.system(size: 10.5, weight: .medium))
        .tracking(0.75).foregroundStyle(NidoStyle.detail)
    } else if classes == "project-title" {
      Text(verbatim: text).font(.title2.bold()).lineLimit(1)
    } else if classes == "keycap" {
      Text(verbatim: text).font(.system(size: 12, weight: .medium)).monospacedDigit()
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
    } else if classes == "field-label" || classes == "counter" || classes == "helper"
      || classes == "helper stretch"
    {
      Text(verbatim: text).font(
        .system(size: 12.5, weight: classes == "field-label" ? .medium : .regular)
      )
      .monospacedDigit().foregroundStyle(NidoStyle.detail)
      .frame(maxWidth: classes == "helper stretch" ? .infinity : nil, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
    } else {
      NidoUI.OzLabel(text, tag, classes)
    }
  }
}

private struct SheetEmblem: View {
  @Environment(\.libraryWidth) private var width
  @Environment(\.panelHeight) private var height
  let symbol: String
  let large: Bool
  private var size: CGFloat {
    let tight = width == 0 || height < 620
    return large ? (height < 590 ? 48 : 78) : (tight ? 36 : 48)
  }
  var body: some View {
    Image(systemName: symbol.replacingOccurrences(of: "symbol:", with: ""))
      .font(.system(size: size * 0.52, weight: .medium)).foregroundStyle(NidoStyle.ink)
      .frame(width: size, height: size)
      .background(NidoStyle.accent, in: RoundedRectangle(cornerRadius: size * 0.24))
      .accessibilityHidden(true)
  }
}

private struct SheetHeading: View {
  @Environment(\.libraryWidth) private var width
  @Environment(\.panelHeight) private var height
  let text: String
  let hint: Bool
  @ViewBuilder var body: some View {
    if hint {
      if height > 540 {
        Text(verbatim: text).font(.system(size: width == 0 ? 12 : 14))
          .foregroundStyle(NidoStyle.detail).lineLimit(2)
      }
    } else {
      Text(verbatim: text).font(.system(size: width == 0 || height < 620 ? 18 : 25, weight: .bold))
        .lineLimit(1).accessibilityAddTraits(.isHeader)
    }
  }
}
