import SwiftUI

struct ExclusionPerson: Identifiable, Hashable {
    let id: String
    let name: String
}

struct ExclusionChip: Identifiable, Hashable {
    let id: String
    let a: String
    let b: String
}

/// "Keep apart" card: the organizer picks two people who must not draw each other.
struct ExclusionsCard: View {
    let people: [ExclusionPerson]
    let chips: [ExclusionChip]
    let feasible: Bool
    var busy = false
    var disabled = false
    let onAdd: (String, String) -> Void
    let onRemove: (String) -> Void

    @Environment(\.strings) private var t
    @State private var open: Bool
    @State private var first: String?
    @State private var second: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.spring(duration: 0.3)) { open.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Text("💑")
                        .font(.system(size: 20))
                        .frame(width: 40, height: 40)
                        .background(Palette.cranberryDark, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.exclusionsTitle).font(AppFont.display(17)).foregroundStyle(Palette.brandText)
                        Text(chips.isEmpty ? t.exclusionsSubtitle : t.exclusionsCount(chips.count))
                            .font(AppFont.body(13, .semibold))
                            .foregroundStyle(Palette.sub)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.brandText)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("exclusions.toggle")

            if open {
                Text(t.exclusionsHint)
                    .font(AppFont.body(13, .medium))
                    .foregroundStyle(Palette.sub)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(chips) { chip in
                    HStack(spacing: 8) {
                        Text("\(name(chip.a))  ✕  \(name(chip.b))")
                            .font(AppFont.body(14, .heavy))
                            .foregroundStyle(Palette.brandText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        if !disabled {
                            Button { onRemove(chip.id) } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 12, weight: .heavy))
                                    .foregroundStyle(Palette.brandText)
                                    .frame(width: 28, height: 28)
                                    .background(Palette.card, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                            .accessibilityLabel(t.exclusionsRemove(name(chip.a), name(chip.b)))
                        }
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 6)
                    .frame(minHeight: 40)
                    .background(Palette.chip, in: Capsule())
                }

                if !disabled {
                    HStack(spacing: 8) {
                        picker(selection: $first, excluding: second)
                        Text("✕").font(AppFont.body(15, .black)).foregroundStyle(Palette.brandText)
                        picker(selection: $second, excluding: first)
                    }
                    Button {
                        guard let a = first, let b = second else { return }
                        onAdd(a, b)
                        first = nil
                        second = nil
                    } label: {
                        Text(t.exclusionsAdd)
                            .font(AppFont.body(15, .heavy))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Palette.pine.opacity(canAdd ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canAdd || busy)
                    .accessibilityIdentifier("exclusions.add")
                }

                if !chips.isEmpty && !feasible {
                    Label(t.exclusionsImpossible, systemImage: "exclamationmark.triangle.fill")
                        .font(AppFont.body(13, .bold))
                        .foregroundStyle(Palette.amberText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.amberSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .padding(16)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.cardBorder, lineWidth: 2))
        .onChange(of: chips.count) { old, count in if count > old { open = true } }
    }

    init(
        people: [ExclusionPerson], chips: [ExclusionChip], feasible: Bool, busy: Bool = false, disabled: Bool = false,
        onAdd: @escaping (String, String) -> Void, onRemove: @escaping (String) -> Void
    ) {
        self.people = people
        self.chips = chips
        self.feasible = feasible
        self.busy = busy
        self.disabled = disabled
        self.onAdd = onAdd
        self.onRemove = onRemove
        // Set here rather than in onAppear: a List re-measuring the row must not flip it.
        _open = State(initialValue: !chips.isEmpty)
    }

    private var canAdd: Bool {
        guard let a = first, let b = second, a != b else { return false }
        return !chips.contains { ($0.a == a && $0.b == b) || ($0.a == b && $0.b == a) }
    }

    private func name(_ id: String) -> String {
        people.first { $0.id == id }?.name ?? "?"
    }

    private func picker(selection: Binding<String?>, excluding other: String?) -> some View {
        Menu {
            ForEach(people.filter { $0.id != other }) { person in
                Button(person.name) { selection.wrappedValue = person.id }
            }
        } label: {
            HStack {
                Text(selection.wrappedValue.map(name) ?? t.exclusionsPick)
                    .font(AppFont.body(14, .bold))
                    .foregroundStyle(selection.wrappedValue == nil ? Palette.ter : Palette.text)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.sub)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Palette.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.fieldBorder, lineWidth: 2))
        }
    }
}
