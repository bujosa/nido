import SwiftUI

// Keep only app-specific decoration here. Onza owns field behavior, focus,
// native selection and the source editor.
extension oz_ItemEditor {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  @ViewBuilder func OzInput(
    _ value: Binding<String>, _ multi: Bool, _ id: String, _ label: String,
    _ hint: String, _ classes: String, _ submit: @escaping @MainActor () async -> Void
  ) -> some View {
    if multi {
      // Keep the Onza renderer's text and source editors, including the ruler,
      // syntax highlighting, native undo and input-method handling.
      NidoUI.OzInput(value, multi, id, label, hint, classes, submit)
        .frame(maxHeight: .infinity)
        .background(
          Color(red: 0.012, green: 0.038, blue: 0.064), in: RoundedRectangle(cornerRadius: 9)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.10)).allowsHitTesting(
            false))
    } else {
      NidoUI.OzInput(value, multi, id, label, hint, classes, submit)
    }
  }
}

extension SheetLayout {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  @ViewBuilder func OzButton(
    _ title: String, _ classes: String, _ active: Bool, _ id: String, _ label: String,
    _ action: @escaping @MainActor () async -> Void
  ) -> some View {
    if classes == "commit" || classes == "cancel" {
      SheetAction(
        title: title, label: label, command: id, primary: classes == "commit", action: action)
    } else if classes.hasPrefix("icon-option ") {
      Button {
        Task { await action() }
      } label: {
        NidoUI.OzLabel("", "Text", classes).scaleEffect(1.25)
          .frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
      }
      .buttonStyle(IconChoiceStyle(selected: active))
      .accessibilityAddTraits(active ? .isSelected : []).accessibilityLabel(label).help(label)
    } else {
      NidoUI.OzButton(title, classes, active, id, label, action)
    }
  }
}

private struct IconChoiceStyle: ButtonStyle {
  @Environment(\.panelHeight) private var height
  let selected: Bool
  @State private var hovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: 11)
    configuration.label
      .padding(.vertical, height < 590 ? 0 : height < 650 ? 10 : 14)
      .background(
        selected ? NidoStyle.mint.opacity(0.14) : .white.opacity(hovered ? 0.11 : 0.055), in: shape
      )
      .overlay(
        shape.strokeBorder(
          selected ? NidoStyle.mint : NidoStyle.line, lineWidth: selected ? 1.8 : 1)
      )
      .opacity(configuration.isPressed ? 0.63 : 1)
      .onHover { hovered = $0 }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selected)
  }
}

private struct SheetAction: View {
  @Environment(\.isEnabled) private var enabled
  @Environment(\.libraryWidth) private var width
  @State private var hovered = false
  let title: String
  let label: String
  let command: String
  let primary: Bool
  let action: @MainActor () async -> Void

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 10)
    let name = label.isEmpty ? title : label
    Button {
      Task { await action() }
    } label: {
      Text(verbatim: title)
        .font(.system(size: width == 0 ? 13 : 14, weight: primary ? .semibold : .medium))
        .lineLimit(1).fixedSize()
        .foregroundStyle(primary ? NidoStyle.ink : .white)
        .padding(.horizontal, width == 0 ? 13 : 20)
        .frame(height: width == 0 ? 34 : 40)
        .background {
          if primary {
            shape.fill(NidoStyle.accent).opacity(enabled ? 1 : 0.70)
          } else {
            shape.fill(.white.opacity(0.075)).overlay(shape.strokeBorder(.white.opacity(0.18)))
          }
        }
        .brightness(hovered && enabled ? 0.055 : 0)
        .contentShape(shape)
    }
    .buttonStyle(SheetActionStyle())
    .accessibilityLabel(name).accessibilityIdentifier(command).help(name)
    .onHover { hovered = $0 }
    .onReceive(NotificationCenter.default.publisher(for: OzUI.commandEvent)) { event in
      if enabled && !command.isEmpty && event.object as? String == command {
        Task { await action() }
      }
    }
  }
}

private struct SheetActionStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.78 : 1)
  }
}
