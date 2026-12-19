import SwiftUI

/// Crew: everyone saved. Add, rename (tap a name), archive (swipe left).
struct CrewView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var newName = ""
    @State private var renaming: CrewMember?
    @State private var renameText = ""
    @State private var showArchived = false
    @FocusState private var addFocused: Bool

    var body: some View {
        let crew = store.crew
        let archived = store.archivedCrew
        let activity = store.crewActivity
        VStack(alignment: .leading, spacing: 0) {
            BackHomeButton()
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 4)
            Text("Your group")
                .themeText(.title)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 8)

            Text(crew.isEmpty ? "No one yet. Add the people you play with."
                              : "\(crew.count) player\(crew.count == 1 ? "" : "s") \u{00B7} swipe left to archive")
                .themeText(.label)
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 2)

            addField
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 20)

            List {
                ForEach(crew) { member in
                    row(member, activity[member.id])
                        .swipeActions(edge: .trailing) {
                            Button("Archive") { store.setArchived(true, for: member.id) }
                                .tint(Theme.rackEdge)
                        }
                }
                if !archived.isEmpty {
                    Button(showArchived ? "Hide archived" : "Archived (\(archived.count))") {
                        withAnimation { showArchived.toggle() }
                    }
                    .buttonStyle(BrassLinkStyle())
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    if showArchived {
                        ForEach(archived) { member in
                            HStack {
                                Text(member.name).themeText(.name, color: Theme.softText)
                                Spacer()
                                Button("Restore") { store.setArchived(false, for: member.id) }
                                    .buttonStyle(BrassLinkStyle())
                            }
                            .listRowBackground(Color.clear)
                            .listRowSeparatorTint(Theme.brassLine)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .padding(.top, 8)
        }
        .tableScreen()
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Save") {
                if let renaming { store.renameCrewMember(renaming.id, to: renameText) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    // MARK: Add a name

    private var addField: some View {
        HStack(spacing: 8) {
            TextField("", text: $newName, prompt: Text("Add a name").foregroundColor(Theme.softText.opacity(0.6)))
                .themeText(.name)
                .nameFieldTraits()
                .submitLabel(.done)
                .focused($addFocused)
                .onSubmit(add)
                .padding(.leading, 14)
                .frame(minHeight: Theme.minTouch)
            Button("Add", action: add)
                .buttonStyle(AddTileStyle())
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(6)
        .background { GrooveTrack() }
    }

    private func add() {
        if store.addCrewMember(name: newName) != nil { newName = "" }
    }

    // MARK: Rows

    private func row(_ member: CrewMember, _ activity: CrewActivity?) -> some View {
        Button {
            renameText = member.name
            renaming = member
        } label: {
            HStack(spacing: 16) {
                TileSurface(corner: 12, edge: 6) {
                    Text(String(member.name.prefix(1)).uppercased())
                        .themeText(.money, color: Theme.navy)
                        .frame(width: 56, height: 58)
                }
                .frame(width: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(member.name).themeText(.lettering)
                        .font(AppFonts.marcellus(28, relativeTo: .title2))
                    Text(activityText(activity)).themeText(.label)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Rename")
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(Theme.brassLine)
    }

    private func activityText(_ activity: CrewActivity?) -> String {
        guard let activity, let last = activity.lastPlayed else { return "Not played yet" }
        return "Last played \(Dates.lastPlayed(last, now: store.now())) \u{00B7} \(activity.sessions) session\(activity.sessions == 1 ? "" : "s")"
    }
}

/// The small ivory "Add" tile in the add-a-name field.
struct AddTileStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        TileSurface(corner: 14, edge: 6, pressed: configuration.isPressed) {
            configuration.label
                .themeText(.option, color: Theme.navy)
                .padding(.horizontal, 22)
                .frame(minHeight: Theme.minTouch)
        }
        .opacity(isEnabled ? 1 : 0.55)
    }
}

extension GameStore {
    /// A crew of three with a little history, for previews.
    static var sampleCrew: GameStore {
        let store = GameStore.sample
        for name in ["Linda", "Priya", "Joan", "Bev", "Ruth", "Carol"] { store.addCrewMember(name: name) }
        store.setArchived(true, for: store.crew.last!.id)
        return store
    }
}

#Preview("Crew") {
    NavigationStack { CrewView() }
        .environment(GameStore.sampleCrew)
        .phonePreview()
}
