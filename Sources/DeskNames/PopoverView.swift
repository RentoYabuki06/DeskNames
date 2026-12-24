import DeskNamesCore
import SwiftUI

extension Tint {
    var color: Color {
        switch self {
        case .blue:   Color(red: 0.14, green: 0.43, blue: 0.96)
        case .teal:   Color(red: 0.00, green: 0.61, blue: 0.64)
        case .green:  Color(red: 0.15, green: 0.65, blue: 0.35)
        case .orange: Color(red: 0.96, green: 0.49, blue: 0.12)
        case .pink:   Color(red: 0.91, green: 0.26, blue: 0.49)
        case .purple: Color(red: 0.56, green: 0.33, blue: 0.91)
        }
    }

    var label: String {
        switch self {
        case .blue: "ブルー"
        case .teal: "ティール"
        case .green: "グリーン"
        case .orange: "オレンジ"
        case .pink: "ピンク"
        case .purple: "パープル"
        }
    }
}

struct PopoverView: View {
    @ObservedObject var model: DeskModel
    @ObservedObject var overlay: MissionControlOverlay
    @AppStorage("openOnHover") private var openOnHover = true
    @AppStorage("showOnSwitch") private var showOnSwitch = true
    let maxListHeight: CGFloat
    let selectDesktop: (UUID) -> Void

    private var displays: [Display] { model.layout?.displays ?? [] }

    private var listHeight: CGFloat {
        let rowHeight = displays.reduce(0) { $0 + $1.desktops.count * 46 }
        let sectionHeight = displays.count > 1 ? displays.count * 30 : 0
        let extra = model.editingID == nil ? 0 : 56
        return min(maxListHeight, CGFloat(rowHeight + sectionHeight + extra))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 30, height: 30)
                Text("DeskNames").font(.system(size: 16, weight: .semibold))
                Spacer()
                Menu {
                    Toggle("ホバーで一覧を開く", isOn: $openOnHover)
                    Button("再読み込み") { model.refresh() }
                    Divider()
                    Button("DeskNamesを終了") { NSApp.terminate(nil) }
                        .keyboardShortcut("q")
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17)).foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("その他の操作")
            }
            .padding(.leading, 14).padding(.trailing, 18)
            .frame(height: 54)

            Divider()
            if displays.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "display.trianglebadge.exclamationmark").font(.title)
                    Text("デスクトップを取得できません")
                    Button("もう一度試す") { model.refresh() }
                }.frame(height: 154)
            } else {
                if model.needsAccessibility || (overlay.enabled && !overlay.trusted) {
                    notice("Mission Controlでの名前表示と移動には、「アクセシビリティ」でDeskNamesを許可してください。")
                    Button("アクセシビリティ設定を開く") {
                        MissionControl.openPermissionSettings()
                    }
                    .padding(.top, 6)
                } else if let warning = model.warning {
                    notice(warning)
                } else if displays.contains(where: { $0.skipped > 0 || $0.current == .unknown }) {
                    notice("一部のデスクトップを識別できません。確認できたものだけ編集できます。")
                } else if model.layout?.activeDisplay?.current == .fullScreen {
                    notice("フルスクリーン表示中です。通常のデスクトップに名前をつけられます。")
                }
                desktopList
            }
            Divider()

            VStack(spacing: 10) {
                setting("Mission Controlに名前を表示", isOn: $overlay.enabled)
                setting("切り替え時に名前を表示", isOn: $showOnSwitch)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 344)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func setting(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title).font(.system(size: 12))
            Spacer()
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func notice(_ text: String) -> some View {
        Label(text, systemImage: "info.circle")
            .font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18).padding(.top, 12)
    }

    private var desktopList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(displays) { display in
                        if displays.count > 1 {
                            Text(NSScreen.matching(display.id)?.localizedName ?? "ディスプレイ")
                                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10).frame(height: 30)
                        }
                        ForEach(display.desktops) { desktop in
                            row(desktop, isCurrent: display.currentID == desktop.id)
                        }
                    }
                }.padding(.horizontal, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: listHeight)
            .padding(.vertical, 8)
            .onAppear {
                if let id = model.layout?.activeDisplay?.currentID { proxy.scrollTo(id, anchor: .center) }
            }
            .onChange(of: model.editingID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    @ViewBuilder
    private func row(_ desktop: Desktop, isCurrent: Bool) -> some View {
        let name = model.names[desktop.id]
        if model.editingID == desktop.id {
            NameEditor(position: desktop.position, name: name) { updated in
                model.save(id: desktop.id, newName: updated)
            } cancel: {
                model.editingID = nil
            }
            .frame(height: 102)
        } else {
            DesktopRow(position: desktop.position, name: name, isCurrent: isCurrent) {
                selectDesktop(desktop.id)
            } edit: {
                model.warning = nil
                model.needsAccessibility = false
                model.editingID = desktop.id
            }
            .frame(height: 46)
        }
    }
}

private struct DesktopRow: View {
    let position: Int
    let name: DesktopName?
    let isCurrent: Bool
    let select: () -> Void
    let edit: () -> Void
    @State private var hovered = false
    @State private var editingHovered = false

    var body: some View {
        let color = name?.tint.color ?? (isCurrent ? Tint.blue.color :
            Color(red: 0.45, green: 0.50, blue: 0.58))
        let label = name?.title ?? "デスクトップ \(position)"
        HStack(spacing: 0) {
            Button(action: select) {
                HStack(spacing: 12) {
                    DesktopGlyph(position: position, color: color)
                    Text(label)
                        .foregroundStyle(name != nil || isCurrent ? Color.primary : Color.secondary)
                        .font(.system(size: 13, weight: name == nil ? .regular : .medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if isCurrent {
                        Text("表示中").font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 3)
                            .background(color, in: Capsule())
                    }
                }
                .padding(.leading, 10)
                .frame(height: 43)
                .contentShape(Rectangle())
            }
            .onHover { hovered = $0 }
            .help(isCurrent ? "表示中のデスクトップ" : "\(label) に移動")
            .accessibilityLabel(isCurrent ? "\(label)、表示中。一覧を閉じる" : "\(label) に移動")

            Button(action: edit) {
                Image(systemName: "pencil").font(.system(size: 13))
                    .foregroundStyle(editingHovered ? .primary : .secondary)
                    .frame(width: 28, height: 28)
                    .background(Color.primary.opacity(editingHovered ? 0.1 : 0), in: Circle())
                    .frame(width: 38, height: 43)
                    .contentShape(Rectangle())
            }
            .onHover { editingHovered = $0 }
            .help("名前と色を編集")
            .accessibilityLabel("\(label) の名前と色を編集")
        }
        .buttonStyle(.plain)
        .background(isCurrent ? color.opacity(hovered ? 0.2 : 0.11)
                      : Color.primary.opacity(hovered ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct DesktopGlyph: View {
    let position: Int
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(color.gradient)
            Image(systemName: "mountain.2.fill")
                .font(.system(size: 27)).foregroundStyle(.white.opacity(0.18))
                .offset(x: 6, y: 7)
            Text("\(position)").font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white).shadow(color: .black.opacity(0.18), radius: 1, y: 1)
        }
        .frame(width: 39, height: 26)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
    }
}

private struct NameEditor: View {
    let position: Int
    let name: DesktopName?
    let save: (DesktopName?) -> Void
    let cancel: () -> Void
    @State private var draft: String
    @State private var tint: Tint
    @FocusState private var focused: Bool

    init(position: Int, name: DesktopName?, save: @escaping (DesktopName?) -> Void,
         cancel: @escaping () -> Void) {
        self.position = position
        self.name = name
        self.save = save
        self.cancel = cancel
        _draft = State(initialValue: name?.title ?? "")
        _tint = State(initialValue: name?.tint ?? .blue)
    }

    var body: some View {
        let updated = DesktopName(draft, tint: tint)
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                DesktopGlyph(position: position, color: tint.color)
                HStack(spacing: 5) {
                    TextField("デスクトップ名を入力", text: $draft)
                        .textFieldStyle(.plain)
                        .focused($focused)
                        .onSubmit { save(updated) }
                    if !draft.isEmpty {
                        Button {
                            draft = ""
                            focused = true
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }.buttonStyle(.plain).accessibilityLabel("入力を消去")
                    }
                }
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(tint.color.opacity(0.65), lineWidth: 1.5))
            }
            HStack(spacing: 5) {
                ForEach(Tint.allCases, id: \.self) { option in
                    Button {
                        tint = option
                        focused = true
                    } label: {
                        Circle().fill(option.color)
                            .frame(width: 18, height: 18)
                            .overlay {
                                if option == tint {
                                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                    }.buttonStyle(.plain)
                        .accessibilityLabel(option.label)
                        .accessibilityAddTraits(option == tint ? .isSelected : [])
                }
                Spacer(minLength: 0)
                Button("キャンセル", action: cancel).keyboardShortcut(.cancelAction)
                Button(name != nil && updated == nil ? "解除" : "保存") { save(updated) }
                    .buttonStyle(.borderedProminent)
                    .disabled(updated == name)
            }.controlSize(.regular)
        }
        .padding(12)
        .background(tint.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .onAppear { focused = true }
    }
}
