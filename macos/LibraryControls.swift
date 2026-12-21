import SwiftUI

// Oz-prefixed entry points match the Onza AppKit renderer’s exact spelling.

// Use one full-width target for an icon, title and count. The Onza action
// handles both the mouse and the existing native shortcut.
extension oz_SidebarEntry {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzButton(
    _ title: String, _ classes: String, _ active: Bool, _ id: String, _ label: String,
    _ action: @escaping @MainActor () async -> Void
  ) -> some View {
    Button {
      Task { await action() }
    } label: {
      HStack(spacing: 9) {
        NidoUI.OzLabel("", "Text", classes).saturation(!active && !id.isEmpty ? 0.22 : 1)
        Text(verbatim: title).lineLimit(1).truncationMode(.tail)
        Spacer(minLength: 0)
        if oz_count > 0 {
          Text("\(oz_count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
      }.padding(.horizontal, 9).frame(height: 35).contentShape(Rectangle())
    }
    .buttonStyle(SidebarStyle(selected: active))
    .help(label).accessibilityLabel(label).accessibilityIdentifier(id)
    .accessibilityAddTraits(active ? .isSelected : [])
    .onReceive(NotificationCenter.default.publisher(for: OzUI.commandEvent)) { event in
      if !id.isEmpty && event.object as? String == id { Task { await action() } }
    }
  }
}

private struct SidebarStyle: ButtonStyle {
  let selected: Bool
  @State private var hovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 13, weight: selected ? .semibold : .medium))
      .foregroundStyle(selected ? OzUI.accent : Color.primary.opacity(0.88))
      .background(
        selected ? OzUI.accent.opacity(0.13) : .white.opacity(hovered ? 0.07 : 0),
        in: RoundedRectangle(cornerRadius: 9)
      )
      .opacity(configuration.isPressed ? 0.65 : 1)
      .onHover { hovered = $0 }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: selected)
  }
}

private struct SecondaryDelete: ViewModifier {
  @State private var hovered = false
  @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
  func body(content: Content) -> some View {
    content.opacity(hovered || differentiate ? 1 : 0.55).onHover { hovered = $0 }
  }
}

extension oz_ClipRow {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzStack<Content: View>(
    _ kind: String, _ classes: String, _ gap: Int, _ align: String,
    @ViewBuilder content: @escaping () -> Content
  ) -> some View {
    let selected = oz_chosen && classes.contains("swipe")
    return NidoUI.OzStack(kind, classes, gap, align, content: content)
      .overlay(
        RoundedRectangle(cornerRadius: 11)
          .strokeBorder(NidoStyle.mint.opacity(selected ? 0.83 : 0), lineWidth: 1.35)
          .allowsHitTesting(false))
  }

  // swift-format-ignore: AlwaysUseLowerCamelCase
  @ViewBuilder func OzButton(
    _ title: String, _ classes: String, _ active: Bool, _ id: String, _ label: String,
    _ action: @escaping @MainActor () async -> Void
  ) -> some View {
    let button = NidoUI.OzButton(title, classes, active, id, label, action)
    if oz_wide && classes.contains("reveal") {
      button.modifier(SecondaryDelete())
    } else {
      button.accessibilityAddTraits(oz_chosen && !id.isEmpty ? .isSelected : [])
    }
  }

  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzPicture(_ source: String, _ alt: String, _ classes: String) -> some View {
    NidoUI.OzPicture(source, alt, classes).onTapGesture {
      if oz_wide { Task { await oz_choose() } }
    }
  }

  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzLabel(_ text: String, _ tag: String, _ classes: String) -> some View {
    NidoUI.OzLabel(text, tag, classes).onTapGesture { if oz_wide { Task { await oz_choose() } } }
  }
}

// Use the existing local image resolver, but let previews grow with the
// window. The list continues to use the small thumbnail path.
private struct PreviewImage: View {
  let source: String
  let alt: String
  @Environment(\.libraryWidth) private var width
  @State private var image: NSImage?

  var body: some View {
    Group {
      if width == 0 {
        NidoUI.OzPicture(source, alt, "")
      } else {
        Group {
          if let image {
            Image(nsImage: image).resizable().scaledToFit().accessibilityLabel(alt)
          } else {
            Image(systemName: "photo").foregroundStyle(.secondary).frame(height: 120)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: min(680, width * 0.51))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .task(id: source) {
          image = nil
          let loaded = await OzUI.image(source)
          if !Task.isCancelled { image = loaded }
        }
      }
    }
  }
}

extension oz_ClipContent {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzPicture(_ source: String, _ alt: String, _ classes: String) -> some View {
    PreviewImage(source: source, alt: alt)
  }

  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzLabel(_ text: String, _ tag: String, _ classes: String) -> some View {
    ReadingText(value: text, code: false)
  }

  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzCode(_ code: String, _ classes: String) -> some View {
    ReadingText(value: code, code: true)
  }
}

private struct ReadingText: View {
  @Environment(\.libraryWidth) private var width
  let value: String
  let code: Bool

  @ViewBuilder var body: some View {
    if width == 0 {
      if code {
        NidoUI.OzCode(value, "")
      } else {
        NidoUI.OzLabel(value, "Text", "")
      }
    } else {
      Text(verbatim: value)
        .font(.system(size: code ? 14 : 15, design: code ? .monospaced : .default))
        .lineSpacing(code ? 4 : 5).textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(code ? 16 : 0)
        .background(.black.opacity(code ? 0.23 : 0), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(code ? 0.08 : 0)))
    }
  }
}
