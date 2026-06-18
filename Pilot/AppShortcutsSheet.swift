import SwiftUI

struct AppShortcutsSheet: View {
    @Bindable var store: AppShortcutsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Atalhos de apps").font(.title3).bold()
                Text("Clica em um atalho no popover para abrir o app na TV.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)

            Divider()

            List {
                ForEach(store.shortcuts) { shortcut in
                    ShortcutRow(
                        shortcut: shortcut,
                        onUpdate: store.update,
                        onDelete: { store.remove(id: shortcut.id) }
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.visible)
                }
                .onMove { from, to in store.move(from: from, to: to) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            HStack(spacing: 12) {
                Menu {
                    ForEach(AppShortcut.presets) { preset in
                        Button {
                            store.add(AppShortcut(
                                name: preset.name,
                                link: preset.link,
                                colorHex: preset.colorHex,
                                symbol: preset.symbol
                            ))
                        } label: {
                            Label {
                                Text(preset.name)
                            } icon: {
                                Circle().fill(preset.color).frame(width: 12, height: 12)
                            }
                        }
                    }
                } label: {
                    Label("Adicionar conhecido", systemImage: "plus.circle.fill")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button {
                    store.add(AppShortcut(
                        name: "Novo atalho",
                        link: "https://",
                        colorHex: "#4A4A4A",
                        symbol: "app.fill"
                    ))
                } label: {
                    Label("Personalizado", systemImage: "plus.app")
                }
                .buttonStyle(.borderless)

                Spacer()

                Button("Restaurar padrões") { store.restoreDefaults() }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
            }
            .padding(16)
        }
        .frame(minWidth: 560, idealWidth: 600, minHeight: 440, idealHeight: 540)
    }
}

private struct ShortcutRow: View {
    let shortcut: AppShortcut
    let onUpdate: (AppShortcut) -> Void
    let onDelete: () -> Void

    @State private var name: String
    @State private var link: String
    @State private var showingChipPicker: Bool = false

    init(
        shortcut: AppShortcut,
        onUpdate: @escaping (AppShortcut) -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.shortcut = shortcut
        self.onUpdate = onUpdate
        self.onDelete = onDelete
        _name = State(initialValue: shortcut.name)
        _link = State(initialValue: shortcut.link)
    }

    var body: some View {
        HStack(spacing: 12) {
            Button { showingChipPicker = true } label: {
                AppChip(shortcut: shortcut)
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.white, .black.opacity(0.6))
                            .offset(x: 3, y: 3)
                    }
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showingChipPicker, arrowEdge: .leading) {
                ChipStylePicker(
                    selectedColorHex: shortcut.colorHex,
                    selectedSymbol: shortcut.symbol,
                    onChange: { newColorHex, newSymbol in
                        var updated = shortcut
                        updated.colorHex = newColorHex
                        updated.symbol = newSymbol
                        updated.name = name
                        updated.link = link
                        onUpdate(updated)
                    }
                )
            }

            VStack(alignment: .leading, spacing: 2) {
                TextField("Nome", text: $name, onCommit: commit)
                    .textFieldStyle(.plain)
                    .font(.callout.weight(.semibold))
                TextField("https://…", text: $link, onCommit: commit)
                    .textFieldStyle(.plain)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            Button(role: .destructive) { onDelete() } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.red.opacity(0.85))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .onChange(of: name) { _, _ in commit() }
        .onChange(of: link) { _, _ in commit() }
    }

    private func commit() {
        var updated = shortcut
        updated.name = name
        updated.link = link
        onUpdate(updated)
    }
}

private struct ChipStylePicker: View {
    let selectedColorHex: String
    let selectedSymbol: String
    let onChange: (_ colorHex: String, _ symbol: String) -> Void

    @State private var workingColorHex: String
    @State private var workingSymbol: String

    init(
        selectedColorHex: String,
        selectedSymbol: String,
        onChange: @escaping (String, String) -> Void
    ) {
        self.selectedColorHex = selectedColorHex
        self.selectedSymbol = selectedSymbol
        self.onChange = onChange
        _workingColorHex = State(initialValue: selectedColorHex)
        _workingSymbol = State(initialValue: selectedSymbol)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                preview
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Cor").font(.caption).foregroundStyle(.secondary)
                    colorSwatches
                }
            }

            customColorRow

            Divider()

            Text("Ícone").font(.caption).foregroundStyle(.secondary)
            iconGrid
                .frame(maxHeight: 220)
        }
        .padding(14)
        .frame(width: 380)
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill((Color(hex: workingColorHex) ?? .gray).gradient)
            if workingSymbol.isEmpty {
                Text("Aa")
                    .foregroundStyle(.white)
                    .font(.system(size: 14, weight: .bold))
            } else {
                Image(systemName: workingSymbol)
                    .foregroundStyle(.white)
                    .font(.system(size: 22, weight: .semibold))
            }
        }
    }

    private var colorSwatches: some View {
        let columns = Array(repeating: GridItem(.fixed(22), spacing: 6), count: 10)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(AppShortcut.colorChoices, id: \.self) { hex in
                Button {
                    workingColorHex = hex
                    onChange(workingColorHex, workingSymbol)
                } label: {
                    Circle()
                        .fill(Color(hex: hex) ?? .gray)
                        .frame(width: 22, height: 22)
                        .overlay(
                            Circle()
                                .stroke(Color.primary.opacity(hex == workingColorHex ? 0.9 : 0.0), lineWidth: 2)
                        )
                        .overlay(
                            Circle()
                                .stroke(Color.gray.opacity(0.25), lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var customColorRow: some View {
        HStack(spacing: 8) {
            Text("Personalizada").font(.caption).foregroundStyle(.secondary)
            Spacer()
            ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                .labelsHidden()
        }
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { Color(hex: workingColorHex) ?? .gray },
            set: { c in
                workingColorHex = c.hexString
                onChange(workingColorHex, workingSymbol)
            }
        )
    }

    private var iconGrid: some View {
        let columns = Array(repeating: GridItem(.fixed(36), spacing: 6), count: 8)
        return ScrollView {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(AppShortcut.iconChoices, id: \.self) { symbol in
                    Button {
                        workingSymbol = symbol
                        onChange(workingColorHex, workingSymbol)
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7)
                                .fill(symbol == workingSymbol
                                      ? (Color(hex: workingColorHex) ?? .gray).opacity(0.30)
                                      : Color.gray.opacity(0.12))
                            if symbol.isEmpty {
                                Text("Aa")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.primary)
                            } else {
                                Image(systemName: symbol)
                                    .font(.system(size: 14))
                                    .foregroundStyle(.primary)
                            }
                        }
                        .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct AppChip: View {
    let shortcut: AppShortcut

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(shortcut.color.gradient)
            if shortcut.symbol.isEmpty {
                Text(shortcut.initials)
                    .foregroundStyle(.white)
                    .font(.system(size: 11, weight: .bold))
            } else {
                Image(systemName: shortcut.symbol)
                    .foregroundStyle(.white)
                    .font(.system(size: 16, weight: .semibold))
            }
        }
    }
}
