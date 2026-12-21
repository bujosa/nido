import SwiftUI

private struct FieldFocus: PreferenceKey {
  static let defaultValue = false
  static func reduce(value: inout Bool, nextValue: () -> Bool) {
    value = value || nextValue()
  }
}

struct FieldBorder: ViewModifier {
  @State private var focused = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  func body(content: Content) -> some View {
    let outline = RoundedRectangle(cornerRadius: 9)
    content.onPreferenceChange(FieldFocus.self) { focused = $0 }
      .background(.white.opacity(0.052), in: outline)
      .overlay(
        outline.strokeBorder(
          focused ? NidoStyle.mint : .white.opacity(0.19), lineWidth: focused ? 1.5 : 1)
      )
      .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: focused)
  }
}

private struct EntryField: View {
  @Environment(\.libraryWidth) private var width
  @Environment(\.panelHeight) private var height
  @FocusState private var focused: Bool
  @Binding var text: String
  let id: String
  let label: String
  let hint: String
  let style: String
  let submit: @MainActor () async -> Void

  private var search: Bool { id == "search" || id.hasSuffix("-search") }
  private var title: Bool { style == "title-input" }
  private var tight: Bool { width == 0 || height < 620 }

  private var field: some View {
    TextField(
      "", text: $text, prompt: Text(verbatim: hint).foregroundStyle(NidoStyle.detail.opacity(0.83))
    )
    .textFieldStyle(.plain)
    .font(.system(size: title ? (tight ? 16 : 18) : 14, weight: title ? .medium : .regular))
    .focused($focused)
    .preference(key: FieldFocus.self, value: focused)
    .accessibilityIdentifier(id).accessibilityLabel(label)
    .onSubmit { Task { await submit() } }
    .onAppear { OzUI.mount(id) }
    .onDisappear { OzUI.unmount(id) }
    .onReceive(NotificationCenter.default.publisher(for: OzUI.focusEvent)) { note in
      if note.object as? String == id { focused = true }
    }
  }

  @ViewBuilder var body: some View {
    if style == "embedded" {
      field
    } else {
      HStack(spacing: 8) {
        if search {
          Image(systemName: "magnifyingglass").foregroundStyle(NidoStyle.detail)
            .accessibilityHidden(true)
        }
        field
        if id == "search" && text.isEmpty && (width == 0 || width > 940) {
          Text("⌘ F").font(.caption.weight(.medium)).foregroundStyle(NidoStyle.detail)
            .padding(.horizontal, 5).padding(.vertical, 3)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
            .accessibilityHidden(true)
        }
      }
      .padding(.horizontal, title ? 15 : 11)
      .frame(height: title ? (tight ? 43 : 51) : 38)
      .modifier(FieldBorder())
      .contentShape(Rectangle()).onTapGesture { focused = true }
    }
  }
}

@MainActor protocol EntryControls: View {}
extension oz_Nido: EntryControls {}
extension oz_Projects: EntryControls {}
extension oz_RelatedItems: EntryControls {}
extension oz_HistoryPicker: EntryControls {}
extension oz_ItemEditor: EntryControls {}

extension EntryControls {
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
      EntryField(text: value, id: id, label: label, hint: hint, style: classes, submit: submit)
    }
  }
}

extension oz_ItemEditor {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  func OzSelect(_ value: Binding<String>, _ options: [String], _ label: String) -> some View {
    Menu {
      Picker(label, selection: value) {
        ForEach(options, id: \.self) { Text(verbatim: $0).tag($0) }
      }.pickerStyle(.inline).labelsHidden()
    } label: {
      HStack {
        Text(verbatim: value.wrappedValue).font(.system(size: 14)).lineLimit(1)
        Spacer(minLength: 0)
        Image(systemName: "chevron.down").font(.system(size: 13, weight: .medium))
          .accessibilityHidden(true)
      }.frame(maxWidth: .infinity, minHeight: 36).contentShape(Rectangle())
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityLabel(label).accessibilityValue(value.wrappedValue)
  }
}

extension SheetLayout {
  // swift-format-ignore: AlwaysUseLowerCamelCase
  @ViewBuilder func OzButton(
    _ title: String, _ classes: String, _ active: Bool, _ id: String, _ label: String,
    _ action: @escaping @MainActor () async -> Void
  ) -> some View {
    if classes == "toggle" {
      Toggle(
        label,
        isOn: Binding(
          get: { active },
          set: { next in
            if next != active { Task { await action() } }
          })
      ).labelsHidden().toggleStyle(.switch).accessibilityLabel(label)
    } else if classes == "commit" || classes == "cancel" {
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
      let style = classes == "tab" && active ? "tab primary" : classes
      NidoUI.OzButton(title, style, active, id, label, action)
        .accessibilityAddTraits(classes == "tab" && active ? .isSelected : [])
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
