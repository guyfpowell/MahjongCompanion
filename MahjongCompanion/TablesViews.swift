import SwiftUI
import CoreImage.CIFilterBuiltins
import Vision
import VisionKit

// MARK: - QR code

enum QRCode {
    /// A crisp QR image for `text`, or nil if it won't fit.
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let raw = filter.outputImage else { return nil }
        // Navy on cream, like the tile it sits on. Plenty of contrast to scan.
        let tint = CIFilter.falseColor()
        tint.inputImage = raw
        tint.color0 = CIColor(red: 0.10, green: 0.16, blue: 0.36)
        tint.color1 = CIColor(red: 0.99, green: 0.97, blue: 0.92)
        let output = tint.outputImage ?? raw
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - 13 Show this table's results

struct ShowResultsView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let session = store.session
        let payload = store.ownTablePayload()
        let number = 1
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Table \(number)").themeText(.title).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Done") { dismiss() }.buttonStyle(BrassLinkStyle())
                }
                .padding(.top, 28)
                if let payload {
                    Text(payload.p.map(\.n).joined(separator: " \u{00B7} ") + " \u{00B7} \(payload.h) hands")
                        .themeText(.label)
                        .padding(.top, 2)
                }

                if let payload, let text = TableShare.encode(payload), let image = QRCode.image(for: text) {
                    TileSurface(corner: 28, edge: 10) {
                        VStack(spacing: 18) {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .padding(.top, 28)
                                .padding(.horizontal, 28)
                                .accessibilityLabel("Code holding this table\u{2019}s results")
                            Text("\((session.map { Standings.date(of: $0) } ?? Date()).formatted(.dateTime.weekday(.wide))) \u{00B7} Table \(number)")
                                .themeText(.lettering, color: Theme.navy)
                                .minimumScaleFactor(0.6)
                                .lineLimit(1)
                                .padding(.bottom, 26)
                        }
                    }
                    .padding(.top, 30)
                    .padding(.horizontal, 16)
                } else {
                    Text("There are no hands to share yet.").themeText(.label).padding(.top, 30)
                }

                Text("Scan this from the phone settling up")
                    .themeText(.heading)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)
                Text("Both phones need the full version")
                    .themeText(.label)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 24)
        }
        .tableScreen()
    }
}

// MARK: - 14 Add a table

struct AddTableView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// A scanned table waiting for its names to be matched.
    @State private var pending: TablePayload?
    @State private var message: String?
    @State private var lastScan = ""

    var body: some View {
        if let pending {
            MatchPlayersView(payload: pending) { choices in
                finish(pending, choices: choices)
            } onSkip: {
                self.pending = nil
            }
        } else {
            scanner
        }
    }

    private var scanner: some View {
        let session = store.session
        let tables = session?.tableSummaries ?? []
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Add a table").themeText(.title).minimumScaleFactor(0.6).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button("Cancel") { dismiss() }.buttonStyle(BrassLinkStyle())
            }
            .padding(.top, 28)
            Text(message ?? "Point at the code on the other phone")
                .themeText(.label, color: message == nil ? Theme.text : Theme.brassLink)
                .padding(.top, 2)

            ScannerBox { text in handle(text) }
                .frame(height: 240)
                .padding(.top, 20)

            ScrollView {
                VStack(spacing: 0) {
                    HairLine()
                    ForEach(tables, id: \.number) { table in
                        tableRow(number: table.number,
                                 title: table.number == 1 ? "This phone" : "Table \(table.number)",
                                 names: table.names, added: true)
                        HairLine()
                    }
                    if (session?.canAddTable ?? false) {
                        tableRow(number: tables.count + 1, title: "Waiting for table \(tables.count + 1)",
                                 names: [], added: false)
                        HairLine()
                    }
                }
            }

            Button("Settle up \(tables.count) table\(tables.count == 1 ? "" : "s")") { dismiss() }
                .buttonStyle(LacquerButtonStyle())
                .padding(.top, 10)
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.bottom, 16)
        .tableScreen()
    }

    private func tableRow(number: Int, title: String, names: [String], added: Bool) -> some View {
        HStack(spacing: 14) {
            if added {
                TileSurface(corner: 10, edge: 5) {
                    Text("\(number)").themeText(.lettering, color: Theme.tileRed).frame(width: 44, height: 44)
                }
                .frame(width: 44)
            } else {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Theme.brassLink, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .overlay { Text("\(number)").themeText(.lettering, color: Theme.brassLink) }
                    .frame(width: 44, height: 50)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).themeText(.heading).minimumScaleFactor(0.7).lineLimit(1)
                if !names.isEmpty { Text(names.joined(separator: ", ")).themeText(.label).lineLimit(1).minimumScaleFactor(0.7) }
            }
            Spacer(minLength: 8)
            if added { Text("Added").themeText(.heading) }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    // MARK: Reading what was scanned

    private func handle(_ text: String) {
        guard text != lastScan, pending == nil else { return }
        lastScan = text
        do {
            let payload = try TableShare.decode(text)
            guard let session = store.session else { return }
            if session.hasTable(payload.t) || payload.t == session.id {
                message = "That table is already added."
                return
            }
            if !session.canAddTable {
                message = "A session can have four tables at most."
                return
            }
            let matching = store.matching(for: payload)
            if matching.unresolved.isEmpty {
                finish(payload, choices: [:])
            } else {
                pending = payload
            }
        } catch TableShareError.notFullVersion {
            message = "That phone needs the full version."
        } catch TableShareError.checksumFailed {
            message = "That code looks damaged. Try again."
        } catch {
            message = "That isn\u{2019}t a MahjTally table code."
        }
    }

    private func finish(_ payload: TablePayload, choices: [UUID: Player?]) {
        switch store.addTable(payload, choices: choices) {
        case .added: message = "Table added."
        case .alreadyAdded: message = "That table is already added."
        case .tooManyTables: message = "A session can have four tables at most."
        case .wrongSession: message = "That code is for another session."
        }
        pending = nil
    }
}

/// The camera, framed with brass corners. Falls back to a note where scanning isn't possible.
private struct ScannerBox: View {
    let onScan: (String) -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.black.opacity(0.85))
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                CodeScanner(onScan: onScan)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            } else {
                Text("The camera isn\u{2019}t available. Allow it in Settings to scan.")
                    .themeText(.label)
                    .multilineTextAlignment(.center)
                    .padding(40)
            }
            Corners().stroke(Theme.brassLink, style: StrokeStyle(lineWidth: 4, lineCap: .round)).padding(48)
                .allowsHitTesting(false)
        }
        .accessibilityLabel("Camera. Point it at the code on the other phone.")
    }

    private struct Corners: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            let l: CGFloat = 36
            for (x, y, dx, dy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0),
                                   (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] {
                p.move(to: CGPoint(x: x + dx * l, y: y))
                p.addLine(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x, y: y + dy * l))
            }
            return p
        }
    }
}

private struct CodeScanner: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                                qualityLevel: .balanced, recognizesMultipleItems: false,
                                                isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: false,
                                                isGuidanceEnabled: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.onScan = onScan
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (String) -> Void
        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for case .barcode(let code) in items {
                if let text = code.payloadStringValue { onScan(text) }
            }
        }
    }
}

// MARK: - 15 Match a player

/// Asks who each unmatched name on a scanned table is, one at a time.
struct MatchPlayersView: View {
    @Environment(GameStore.self) private var store

    let payload: TablePayload
    let onFinish: ([UUID: Player?]) -> Void
    let onSkip: () -> Void

    @State private var index = 0
    @State private var choices: [UUID: Player?] = [:]
    @State private var picked: UUID?          // nil = "New player"

    private var matching: TableShare.Matching { store.matching(for: payload) }

    var body: some View {
        let unresolved = matching.unresolved
        let entry = unresolved[min(index, max(unresolved.count - 1, 0))]
        let local = candidates(excluding: Set(matching.resolved.values.map(\.id)))
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Who is \u{201C}\(entry.n)\u{201D}?").themeText(.title).minimumScaleFactor(0.5)
                    .lineLimit(2).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button("Skip") { onSkip() }.buttonStyle(BrassLinkStyle())
            }
            .padding(.top, 28)
            Text("From another table. Pick who that is on this phone.").themeText(.label).padding(.top, 2)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(local) { player in
                    let on = picked == player.id
                    Button { picked = player.id } label: {
                        Text(player.name).themeText(.name, color: on ? Theme.navy : Theme.text)
                            .minimumScaleFactor(0.6).lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background { if on { RoundedRectangle(cornerRadius: 12).fill(Theme.tileFace) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.black.opacity(0.25)))
            .padding(.top, 20)

            Button("New player") { picked = nil }
                .buttonStyle(BrassLinkStyle())
                .padding(.top, 14)
                .accessibilityAddTraits(picked == nil ? .isSelected : [])

            HairLine().padding(.top, 14)
            HStack(spacing: 14) {
                TileSurface(corner: 10, edge: 5) {
                    Text(String((local.first { $0.id == picked }?.name ?? entry.n).prefix(1)).uppercased())
                        .themeText(.lettering, color: Theme.navy).frame(width: 44, height: 44)
                }
                .frame(width: 44)
                Text(picked == nil
                     ? "\(entry.n) will be added as a new player"
                     : "\(local.first { $0.id == picked }?.name ?? entry.n)\u{2019}s results from both tables will be added together")
                    .themeText(.body)
            }
            .padding(.top, 14)

            Spacer(minLength: 20)

            Button("Match") { advance(entry, count: unresolved.count) }
                .buttonStyle(LacquerButtonStyle())
            Text("\(index + 1) of \(unresolved.count) names to match")
                .themeText(.label).frame(maxWidth: .infinity).padding(.top, 6)
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.bottom, 16)
        .tableScreen()
    }

    private func candidates(excluding taken: Set<UUID>) -> [Player] {
        guard let session = store.session else { return [] }
        let chosenAlready = Set(choices.values.compactMap { $0?.id })
        return store.crewAndSessionPlayers(in: session).filter { !taken.contains($0.id) && !chosenAlready.contains($0.id) }
    }

    private func advance(_ entry: TablePayload.Entry, count: Int) {
        let chosen = picked.flatMap { id in store.session.flatMap { store.crewAndSessionPlayers(in: $0).first { $0.id == id } } }
        choices[entry.i] = chosen
        picked = nil
        if index + 1 >= count {
            onFinish(choices)
        } else {
            index += 1
        }
    }
}

// MARK: - 16 The tables on Settle up

/// One tile per table: "1 / 14 hands".
struct TableTiles: View {
    let tables: [(number: Int, names: [String], hands: Int)]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(tables, id: \.number) { table in
                TileSurface(corner: 16, edge: 7) {
                    VStack(spacing: 6) {
                        Text("\(table.number)").themeText(.hero, color: Theme.tileRed).minimumScaleFactor(0.6)
                        Text("\(table.hands) hand\(table.hands == 1 ? "" : "s")")
                            .themeText(.name, color: Theme.navy).minimumScaleFactor(0.6).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 96)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Table \(table.number), \(table.names.joined(separator: ", ")), \(table.hands) hands")
            }
        }
    }
}
