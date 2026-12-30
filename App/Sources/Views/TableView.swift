import SwiftUI
import ScalaEngine

/// The game table: piles and controls on top, opponents around the edges, melds in the middle,
/// your hand fanned along the bottom.
struct TableView: View {
    @Bindable var game: GameViewModel
    var onNewGame: () -> Void
    var onHome: () -> Void
    @Namespace private var cardSpace
    @State private var confirmNewDeal = false
    @State private var tableScroll = ScrollPosition(edge: .top)
    /// Sets and runs hidden below the visible part of the table (scroll to see them).
    @State private var moreBelow = false
    /// The white "what to do next" line under the table (status lines always show).
    @AppStorage(Settings.showTipsKey) private var showTips = true
    @AppStorage(Settings.showTurnSummariesKey) private var showTurnSummaries = true
    @AppStorage(Settings.developerModeKey) private var developerMode = false
    private var developer: Bool { Settings.isDebugBuild && developerMode }
    @AppStorage(Settings.tableCardSizeKey) private var tableCardSize = Settings.defaultTableCardSize
    @AppStorage(Settings.handCardSizeKey) private var handCardSize = Settings.defaultHandCardSize

    /// Opponent seats by screen position, clockwise from the human at the bottom.
    private var seats: (left: Int?, top: Int?, right: Int?) {
        switch game.config.playerCount {
        case 2: (nil, 1, nil)
        case 3: (1, nil, 2)
        default: (1, 2, 3)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            // Card sizes follow one length: the width on a phone held upright, but no more than
            // about half the height, so a wide or short window (iPad, iPhone Duo's outer screen,
            // landscape) gets cards that fit top to bottom; the extra width goes to the table.
            let base = Self.sizeBasis(geo.size)
            let sideInset: CGFloat = seats.left == nil ? 12 : 34
            ZStack {
                FeltBackground()

                VStack(spacing: 6) {
                    topBar(width: base)
                        .padding(.horizontal, 12)
                    // A wide table (iPad, landscape) shows the players' groups in two columns.
                    tableArea(cardWidth: (base * 0.135 * tableCardSize.scale).rounded(),
                              columns: w >= base * 1.5 ? 2 : 1)
                        .padding(.horizontal, sideInset)
                    controls
                        .padding(.horizontal, 12)
                    let handWidth = (base / 4.6 * handCardSize.scale).rounded()
                    HandView(game: game, cardWidth: handWidth)
                        .frame(height: handWidth * cardAspect + 20)
                }
                .frame(width: w)   // nothing (long text, a wide badge) may widen the table past the screen

                if let left = seats.left {
                    SideOpponent(game: game, seat: left, edge: .leading, cardWidth: base * 0.11)
                }
                if let right = seats.right {
                    SideOpponent(game: game, seat: right, edge: .trailing, cardWidth: base * 0.11)
                }
                if let a = game.announcement {
                    AnnouncementBanner(announcement: a, color: seatColor(a.seat)) { game.dismissAnnouncement() }
                        .id(a.id)
                }
                if let message = game.message {
                    Toast(text: message) { game.dismissMessage() }
                }
                if let choice = game.pendingChoice {
                    MeldChoicePicker(choice: choice,
                                     cardWidth: MeldChoicePicker.cardWidth(for: choice, in: geo.size,
                                                                           scale: tableCardSize.scale)) { meld in
                        withAnimation(.snappy) {
                            if let meld { game.resolve(choice, with: meld) } else { game.pendingChoice = nil }
                        }
                    }
                    .transition(.opacity)
                }
                if game.state.isFinished && game.resultsPanel == .shown {
                    GameOverView(game: game, onNewGame: onNewGame, onHome: onHome)
                }
            }
        }
        .environment(\.cardNamespace, cardSpace)
        // The table is laid out edge to edge around fixed-size cards: text follows the iPhone's
        // Text Size up to the largest standard size, not the accessibility sizes, which would
        // crowd the cards out. Home and the rules scale fully.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .task(id: game.state.isFinished) {
            // Let the final play land before covering the table with the results.
            guard game.state.isFinished, game.resultsPanel == .pending else { return }
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation { game.resultsPanel = .shown }
        }
        // Alerts, not confirmation dialogs: see HomeView (a dialog dismissed by tapping outside
        // could swallow the next request).
        .alert("Start a new deal?", isPresented: $confirmNewDeal) {
            Button("New deal", role: .destructive, action: onNewGame)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This game will be counted as a loss. (Home keeps it saved to resume later.)")
        }
        .onAppear { game.start() }
        .onDisappear { game.stop() }
        .sheet(isPresented: $game.showReasoningLog) {
            ReasoningView(entries: game.aiLog)
                .presentationDetents([.medium, .large])
        }
    }

    /// The length card sizes are worked out from (see `body`). A large window (iPad, the iPhone
    /// Duo unfolded) has room to spare top to bottom, so its cards may grow further before the
    /// height stops them; on a phone the table needs that height.
    static func sizeBasis(_ size: CGSize) -> CGFloat {
        let large = min(size.width, size.height) >= 600
        return min(size.width, size.height * (large ? 0.75 : 0.52))
    }

    /// One player's melds on the table, with their table indices.
    private struct OwnerGroup {
        let seat: Int
        let melds: [(offset: Int, element: Meld)]
    }

    /// The players who have melds on the table, in seat order, split into rows of `columns`.
    private func ownerRows(columns: Int) -> [[OwnerGroup]] {
        let owners = game.meldOwners
        let table = Array(game.state.table.enumerated())
        let groups: [OwnerGroup] = game.state.players.indices.compactMap { seat in
            let mine = table.filter { owners.indices.contains($0.offset) && owners[$0.offset] == seat }
            return mine.isEmpty ? nil : OwnerGroup(seat: seat, melds: mine)
        }
        return stride(from: 0, to: groups.count, by: columns).map { Array(groups[$0..<min($0 + columns, groups.count)]) }
    }

    private func ownerRow(_ row: [OwnerGroup], columns: Int, selectedCard: Card?, cardWidth: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(row, id: \.seat) { group in
                ownerGroup(group.seat, group.melds, selectedCard: selectedCard, cardWidth: cardWidth)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            // A short last row keeps the columns' widths.
            ForEach(0..<(columns - row.count), id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
            }
        }
    }

    private func ownerGroup(_ seat: Int, _ melds: [(offset: Int, element: Meld)], selectedCard: Card?,
                            cardWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            OwnerTag(name: game.name(of: seat), color: seatColor(seat))
            FlowLayout(spacing: 10) {
                ForEach(melds, id: \.offset) { i, meld in
                    tableMeld(i, meld, selectedCard: selectedCard, cardWidth: cardWidth)
                }
            }
        }
        .padding(.leading, 8)
        .overlay(alignment: .leading) {
            Capsule().fill(seatColor(seat).opacity(0.85)).frame(width: 3)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("table.owner.\(seat)")
    }

    // MARK: Top bar: piles · top opponent · buttons

    private func topBar(width: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 10) {
            // Follows the table card size; capped so two opponents' fan and the buttons still fit.
            Piles(game: game, cardWidth: (width * min(0.16 * tableCardSize.scale, 0.21)).rounded())
                .fixedSize()
            Spacer(minLength: 0)
            if let top = seats.top {
                TopOpponent(game: game, seat: top, cardWidth: (width * 0.075).rounded())
                Spacer(minLength: 0)
            }
            VStack(spacing: 8) {
                IconButton(symbol: game.handSort == .suit ? "suit.club.fill" : "number",
                           label: game.handSort == .suit ? String(localized: "Sort hand by rank")
                                                          : String(localized: "Sort hand by suit")) {
                    withAnimation(.snappy) { game.sortHand() }
                }
                .accessibilityIdentifier("button.sort")
                IconButton(symbol: "arrow.uturn.backward", label: String(localized: "Undo")) {
                    withAnimation(.snappy) { game.undo() }
                }
                .disabled(!game.canUndo)
                .opacity(game.canUndo ? 1 : 0.4)
                .accessibilityIdentifier("button.undo")
                Menu {
                    Toggle("Tips", systemImage: "lightbulb", isOn: $showTips)
                    Toggle("Turn summaries", systemImage: "text.alignleft", isOn: $showTurnSummaries)
                    Picker("Table cards", systemImage: "rectangle.grid.2x2", selection: $tableCardSize) {
                        ForEach(CardSize.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    Picker("Hand cards", systemImage: "hand.raised", selection: $handCardSize) {
                        ForEach(CardSize.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    if developer {
                        Toggle("AI reasoning ticker", isOn: $game.showReasoning)
                        Button("AI reasoning log", systemImage: "brain") { game.showReasoningLog = true }
                    }
                    Button("New deal", systemImage: "arrow.clockwise") {
                        if game.state.isFinished { onNewGame() } else { confirmNewDeal = true }
                    }
                    Button("Home", systemImage: "house", action: onHome)
                } label: {
                    IconButton.face(symbol: "ellipsis")
                }
                .accessibilityLabel("Menu")
                .accessibilityIdentifier("button.menu")
            }
        }
    }

    // MARK: Melds on the table (plus staged melds)

    private func tableArea(cardWidth: CGFloat, columns: Int) -> some View {
        let selectedCard = game.selected.count == 1 ? game.selected.first : nil
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if !game.staged.isEmpty {
                    Text(game.me.hasOpened ? String(localized: "Ready to lay down")
                         : String(localized: "Opening · \(game.stagedPoints)/\(Rules.openingMinimum) pts"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(game.me.hasOpened || game.stagedPoints >= Rules.openingMinimum ? .yellow : .orange)
                    FlowLayout(spacing: 10) {
                        ForEach(Array(game.staged.enumerated()), id: \.offset) { _, meld in
                            MeldView(meld: meld, cardWidth: cardWidth, dashed: true)
                        }
                    }
                    Divider().overlay(.white.opacity(0.3))
                }
                // Grouped by who laid them (anyone may add to any meld), in rows of `columns`.
                let rows = ownerRows(columns: columns)
                ForEach(rows.indices, id: \.self) { r in
                    ownerRow(rows[r], columns: columns, selectedCard: selectedCard, cardWidth: cardWidth)
                }
                if game.state.table.isEmpty && game.staged.isEmpty {
                    Text("No sets or runs on the table yet")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .scrollPosition($tableScroll)
        .onScrollGeometryChange(for: Bool.self) { g in
            g.contentSize.height - (g.contentOffset.y + g.containerSize.height) > 12
        } action: { _, hidden in
            withAnimation(.easeOut(duration: 0.2)) { moreBelow = hidden }
        }
        .overlay(alignment: .bottomTrailing) {   // in the corner, clear of most cards
            if moreBelow {
                Button {
                    withAnimation(.snappy) { tableScroll.scrollTo(edge: .bottom) }
                } label: {
                    Label("More", systemImage: "chevron.down")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                }
                .padding(.bottom, 4)
                .transition(.opacity)
                .accessibilityLabel("More sets and runs below")
                .accessibilityIdentifier("table.more")
            }
        }
        .frame(maxHeight: .infinity)
    }

    /// Takes the meld by value: during an undo the table can shrink before stale rows go away.
    private func tableMeld(_ i: Int, _ meld: Meld, selectedCard: Card?, cardWidth: CGFloat) -> some View {
        let fits = selectedCard.map { game.me.hasOpened && (meld.accepts($0) || meld.replacingJoker(with: $0) != nil) } ?? false
        return MeldView(meld: meld, cardWidth: cardWidth, highlighted: game.closingCards)
            .overlay {
                if fits {
                    // A pulsing glow, so "your card goes here" stands out among the cards.
                    RoundedRectangle(cornerRadius: 6).strokeBorder(.yellow, lineWidth: 2)
                        .pulsingGlow(radius: 6)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy) { game.tapTableMeld(i) } }
            .accessibilityIdentifier("table.meld.\(i)")
            .accessibilityAddTraits(.isButton)
    }

    // MARK: Prompt + contextual buttons

    private var controls: some View {
        VStack(spacing: 8) {
            if developer, game.showReasoning, let last = game.aiLog.last {
                Button { game.showReasoningLog = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(last.player).font(.caption2.weight(.bold)).foregroundStyle(.yellow)
                        ForEach(Array(last.lines.suffix(4).enumerated()), id: \.offset) { _, line in
                            Text(line).lineLimit(1)
                        }
                    }
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("reasoning.ticker")
            }
            if showTurnSummaries && !game.turnSummaries.isEmpty && !game.state.isFinished {
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(game.turnSummaries.suffix(3)) { s in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Circle().fill(seatColor(s.seat)).frame(width: 7, height: 7)
                                Text(s.text)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.9))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("turnSummaries")
                    // Hides these lines; the next computer turn starts a new summary.
                    Button {
                        withAnimation(.easeOut) { game.dismissTurnSummaries() }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .padding(.top, -3)
                    .padding(.trailing, -4)
                    .accessibilityLabel("Dismiss turn summaries")
                    .accessibilityIdentifier("turnSummaries.dismiss")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, seats.left == nil ? 0 : 22)   // clear of the side seats' cards
                .animation(.easeOut, value: game.turnSummaries)
                .transition(.opacity)
            }
            // Easy to miss after a run of computer turns: a badge that stays until you draw.
            let yourDraw = game.isHumanTurn && game.state.phase == .draw && game.thinkingSeat == nil
            if yourDraw {
                Text("Your turn")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 5)
                    .background(.yellow, in: Capsule())
                    .shadow(color: .yellow.opacity(0.7), radius: 10)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                    .accessibilityIdentifier("yourTurn")
            }
            HStack(spacing: 6) {
                if let seat = game.thinkingSeat {
                    ProgressView().controlSize(.small).tint(.white)
                    Text("\(game.name(of: seat)) is thinking…")
                } else if showTips || !game.prompt.isTip {
                    Text(game.prompt.text)
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .accessibilityIdentifier("prompt")

            if showTips && game.state.isFinished && game.resultsPanel == .hidden {
                Text("Outlined: the cards played on the winning turn")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }

            HStack(spacing: 8) {
                if game.state.isFinished && game.resultsPanel == .hidden {
                    PillButton(title: String(localized: "Results"), symbol: "list.number", id: "button.results") {
                        withAnimation { game.resultsPanel = .shown }
                    }
                    PillButton(title: String(localized: "Deal again"), symbol: "arrow.clockwise", prominent: true, id: "button.dealAgain",
                               action: onNewGame)
                }
                if game.isHumanTurn && game.state.phase == .play {
                    if game.selected.count >= 3 {
                        PillButton(title: game.groupButtonTitle, symbol: "rectangle.stack.badge.plus", id: "button.meld") {
                            withAnimation(.snappy) { game.stageSelection() }
                        }
                    }
                    if !game.staged.isEmpty {
                        PillButton(title: game.me.hasOpened ? String(localized: "Lay down")
                                                       : String(localized: "Open (\(game.stagedPoints))"),
                                   symbol: "arrow.down.to.line", prominent: true, id: "button.layDown") {
                            withAnimation(.snappy) { game.layDown() }
                        }
                        PillButton(title: String(localized: "Cancel"), symbol: "xmark", id: "button.cancel") {
                            withAnimation(.snappy) { game.cancelStaged() }
                        }
                    }
                    if game.selected.count == 1 && game.staged.isEmpty {
                        PillButton(title: String(localized: "Discard"), symbol: "arrow.up.right", prominent: true, id: "button.discard") {
                            withAnimation(.snappy) { game.discardSelected() }
                        }
                    }
                }
            }
            // No reserved height: an empty row collapses, so the tips sit right above the hand.
            // When buttons appear the table area above gives up the room, not the hand.
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.55), value: game.isHumanTurn && game.state.phase == .draw)
        .sensoryFeedback(.impact(weight: .medium), trigger: game.isHumanTurn && game.state.phase == .draw) { _, mine in mine }
    }
}

// MARK: - Piles

private struct Piles: View {
    let game: GameViewModel
    let cardWidth: CGFloat

    var body: some View {
        let drawing = game.isHumanTurn && game.state.phase == .draw
        // Before opening, taking it is allowed even if it can't open: the player finds out and undoes.
        let canTakeDiscard = drawing && game.state.topDiscard != nil
        let canDiscard = game.isHumanTurn && game.state.phase == .play && game.selected.count == 1 && game.staged.isEmpty
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 4) {
                CardView(card: game.state.stock.last, faceUp: false, width: cardWidth)
                    .pulsingGlow(drawing)
                    .onTapGesture { withAnimation(.snappy) { game.tapStock() } }
                    .accessibilityIdentifier("stock")
                    .accessibilityLabel("Stock, \(game.state.stock.count) cards")
                    .accessibilityAddTraits(.isButton)
                Text(verbatim: "\(game.state.stock.count)").font(.caption2.monospacedDigit()).foregroundStyle(.white.opacity(0.7))
            }
            VStack(spacing: 4) {
                Group {
                    if let top = game.state.topDiscard {
                        ZStack {
                            let pile = game.state.discardPile
                            if pile.count >= 2 { CardView(card: pile[pile.count - 2], width: cardWidth) }
                            CardView(card: top, width: cardWidth, selected: game.closingCards.contains(top))
                        }
                    } else {
                        RoundedRectangle(cornerRadius: cardWidth * 0.05)
                            .strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            .frame(width: cardWidth, height: cardWidth * cardAspect)
                    }
                }
                .pulsingGlow(canTakeDiscard || canDiscard)
                .onTapGesture { withAnimation(.snappy) { game.tapDiscardPile() } }
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("discardPile")
                .accessibilityLabel(game.state.topDiscard.map { String(localized: "Discard pile, top card \($0.accessibilityName)") }
                                    ?? String(localized: "Discard pile, empty"))
                .accessibilityAddTraits(.isButton)
                Text("discard").font(.caption2).foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

// MARK: - Hand

struct HandView: View {
    let game: GameViewModel
    let cardWidth: CGFloat
    @State private var dragging: Card?
    @State private var dragX: CGFloat = 0
    @State private var grabOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let cards = game.hand
            let n = cards.count
            let step = n > 1 ? min(cardWidth * 0.62, (geo.size.width - cardWidth - 16) / CGFloat(n - 1)) : 0
            let total = cardWidth + step * CGFloat(max(n - 1, 0))
            let start = (geo.size.width - total) / 2
            let height = cardWidth * cardAspect
            let center = { (i: Int) in start + step * CGFloat(i) + cardWidth / 2 }
            ZStack(alignment: .topLeading) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
                    let selected = game.selected.contains(card)
                    let lifted = dragging == card
                    CardView(card: card, width: cardWidth, selected: selected)
                        .shadow(color: lifted ? .yellow.opacity(0.9) : .clear, radius: lifted ? 8 : 0)
                        .accessibilityIdentifier("hand.card.\(card.id)")
                        .accessibilityAddTraits(.isButton)
                        .onTapGesture { withAnimation(.snappy(duration: 0.2)) { game.toggle(card) } }
                        .gesture(
                            DragGesture(minimumDistance: 8, coordinateSpace: .named("hand"))
                                .onChanged { v in
                                    if dragging == nil {
                                        dragging = card
                                        grabOffset = v.startLocation.x - center(i)
                                    }
                                    dragX = v.location.x - grabOffset
                                    guard step > 0 else { return }
                                    let target = Int(((dragX - cardWidth / 2 - start) / step).rounded())
                                    withAnimation(.snappy(duration: 0.18)) { game.moveCard(card, to: target) }
                                }
                                .onEnded { _ in withAnimation(.snappy) { dragging = nil } }
                        )
                        .position(x: lifted ? dragX : center(i), y: height / 2 + (selected || lifted ? 0 : 18))
                        // The dragged card keeps the depth of the slot it's in, like any card in
                        // the fan: dragging right it slides behind the cards to its right, dragging
                        // left it passes in front of those to its left, so every corner stays visible.
                        .zIndex(Double(i))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .coordinateSpace(.named("hand"))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hand")
    }
}

// MARK: - Opponents

/// Opponents' cards in an order that reveals nothing about rank or suit (their hands are kept
/// sorted internally), capped for display.
private func fanOrder(_ hand: [Card]) -> [Card] {
    Array(hand.sorted { ($0.id &* 7919) % 109 < ($1.id &* 7919) % 109 }.prefix(16))
}

private struct OpponentBadge: View {
    let game: GameViewModel
    let seat: Int

    var body: some View {
        let player = game.state.players[seat]
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                if game.thinkingSeat == seat {
                    ProgressView().controlSize(.mini).tint(.white)
                } else if game.state.current == seat {
                    Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(.yellow)
                }
                Circle().fill(seatColor(seat)).frame(width: 7, height: 7)
                Text(game.name(of: seat)).font(.caption2.weight(.bold))
                Text(verbatim: "\(player.hand.count)")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .padding(.horizontal, 5)
                    .background(.white.opacity(0.2), in: Capsule())
                if player.hasOpened {
                    Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(.green)
                        .accessibilityLabel("opened")
                }
            }
            // Never wrap the name or the card count; at large text sizes shrink rather than push
            // the top bar off the screen.
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // No "last move" line: side seats have no room for one, so no seat shows it (the
            // table, the discard pile and the pickup banner show what happened).
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("opponent.\(seat)")
    }
}

private struct TopOpponent: View {
    let game: GameViewModel
    let seat: Int
    let cardWidth: CGFloat

    var body: some View {
        let hand = game.state.players[seat].hand
        // Face down during play (order reveals nothing); face up and sorted once the deal is over.
        let cards = game.state.isFinished ? hand.sorted() : fanOrder(hand)
        VStack(spacing: 4) {
            // Tighter while face down (only the count matters), so the bigger piles fit beside it.
            HStack(spacing: -cardWidth * (game.state.isFinished ? 0.72 : 0.8)) {
                ForEach(cards) { CardView(card: $0, faceUp: game.state.isFinished, width: cardWidth) }
            }
            OpponentBadge(game: game, seat: seat)
        }
    }
}

private struct SideOpponent: View {
    let game: GameViewModel
    let seat: Int
    let edge: HorizontalEdge
    let cardWidth: CGFloat

    var body: some View {
        let hand = game.state.players[seat].hand
        // Face down during play (order reveals nothing); face up and sorted once the deal is over.
        let cards = game.state.isFinished ? hand.sorted() : fanOrder(hand)
        let cardHeight = cardWidth * cardAspect
        HStack {
            if edge == .trailing { Spacer() }
            ZStack(alignment: edge == .leading ? .leading : .trailing) {
                VStack(spacing: -cardHeight * 0.8) {
                    ForEach(cards) { CardView(card: $0, faceUp: game.state.isFinished, width: cardWidth) }
                }
                .offset(x: edge == .leading ? -cardWidth * 0.55 : cardWidth * 0.55)
                CompactBadge(game: game, seat: seat)
                    .offset(y: -cardHeight * 1.15)
            }
            if edge == .leading { Spacer() }
        }
        .frame(maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}

/// Narrow vertical badge for side seats, fitting inside the table's edge margin.
private struct CompactBadge: View {
    let game: GameViewModel
    let seat: Int

    var body: some View {
        let player = game.state.players[seat]
        VStack(spacing: 3) {
            if game.thinkingSeat == seat {
                ProgressView().controlSize(.mini).tint(.white)
            } else if game.state.current == seat {
                Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(.yellow)
            }
            Circle().fill(seatColor(seat)).frame(width: 7, height: 7)
            // The name runs vertically to fit the narrow edge margin.
            Text(game.name(of: seat))
                .font(.system(size: 10, weight: .heavy))
                .fixedSize()
                .rotationEffect(.degrees(-90))
                .frame(width: 14, height: CGFloat(game.name(of: seat).count) * 6.5 + 4)
            Text(verbatim: "\(player.hand.count)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .frame(minWidth: 18)
                .background(.white.opacity(0.2), in: Capsule())
            if player.hasOpened {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 10)).foregroundStyle(.green)
            }
        }
        .foregroundStyle(.white)
        .frame(width: 28)
        .padding(.vertical, 5)
        .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(player.hasOpened
                            ? String(localized: "\(game.name(of: seat)), \(player.hand.count) cards, opened")
                            : String(localized: "\(game.name(of: seat)), \(player.hand.count) cards"))
        .accessibilityIdentifier("opponent.\(seat)")
    }
}

// MARK: - Seats

/// Each seat's colour, used for its badge and the melds it laid.
func seatColor(_ seat: Int) -> Color {
    switch seat {
    case 0: Color(red: 0.98, green: 0.96, blue: 0.88)
    case 1: Color(red: 0.35, green: 0.82, blue: 1.0)
    case 2: Color(red: 1.0, green: 0.62, blue: 0.25)
    default: Color(red: 1.0, green: 0.5, blue: 0.75)
    }
}

private struct OwnerTag: View {
    let name: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(name).font(.caption2.weight(.bold)).foregroundStyle(color)
        }
    }
}

// MARK: - Overlays

/// A computer's notable move (taking the discard), with the card, under the top bar.
private struct AnnouncementBanner: View {
    let announcement: Announcement
    let color: Color
    var onTap: () -> Void

    var body: some View {
        VStack {
            HStack(spacing: 10) {
                if let card = announcement.card {
                    CardView(card: card, width: 30)
                        .environment(\.cardNamespace, nil)
                }
                Text(announcement.text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(color, lineWidth: 2))
            .shadow(radius: 6)
            .onTapGesture(perform: onTap)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("announcement")
            Spacer()
        }
        .padding(.top, 150)
        .padding(.horizontal, 24)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// Shows each way a joker (or ace) could be placed as real cards; tap one to choose.
private struct MeldChoicePicker: View {
    let choice: MeldChoice
    let cardWidth: CGFloat
    var onPick: (Meld?) -> Void

    /// Big enough to read the joker's label: a step above the table cards (they follow the table
    /// size setting), but never wider than the panel. Height doesn't shrink them: when there are
    /// too many options to fit, the list scrolls instead.
    static func cardWidth(for choice: MeldChoice, in size: CGSize, scale: CGFloat) -> CGFloat {
        let wanted = TableView.sizeBasis(size) * 0.2 * scale
        let longest = CGFloat(choice.options.map(\.cards.count).max() ?? 3)
        let panel = min(size.width - 2 * 24, 500)                 // screen padding; the panel's widest
        let inner = panel - 2 * 18 - 2 * 10                       // panel and option padding
        let fitsWidth = inner / (1 + 0.36 * (longest - 1))        // MeldView overlaps cards by 64%
        return max(40, min(wanted, fitsWidth)).rounded()
    }

    /// How many options are still below the visible part of the list (0 once you reach the end).
    @State private var hiddenBelow = 0

    private var options: some View {
        VStack(spacing: 14) {
            ForEach(Array(choice.options.enumerated()), id: \.offset) { i, meld in
                Button { onPick(meld) } label: {
                    VStack(spacing: 4) {
                        MeldView(meld: meld, cardWidth: cardWidth)
                        Text("\(meld.points) points")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.25)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(MeldChoice.label(meld))
                .accessibilityIdentifier("choice.\(i)")
            }
        }
    }

    /// The options in a scroll view, with a fade and a "more below" chip until you reach the end.
    private var scrollingOptions: some View {
        ScrollView {
            options
        }
        .scrollIndicators(.visible)
        .onScrollGeometryChange(for: Int.self) { geo in
            let below = geo.contentSize.height - (geo.contentOffset.y + geo.containerSize.height)
            guard below > 8, !choice.options.isEmpty else { return 0 }
            let perOption = geo.contentSize.height / CGFloat(choice.options.count)
            return max(1, Int((below / perOption).rounded(.up)))
        } action: { _, n in
            withAnimation(.easeOut(duration: 0.2)) { hiddenBelow = n }
        }
        .overlay(alignment: .bottom) {
            if hiddenBelow > 0 {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, Color(red: 0.05, green: 0.22, blue: 0.11)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 36)
                    Label(String(localized: "\(hiddenBelow) more below"), systemImage: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.yellow, in: Capsule())
                        .padding(.bottom, 6)
                        .frame(maxWidth: .infinity)
                        .background(Color(red: 0.05, green: 0.22, blue: 0.11))
                }
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("choice.more")
            }
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
                .onTapGesture { onPick(nil) }
            VStack(spacing: 14) {
                Text(choice.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                // All options at full size if they fit; otherwise they scroll.
                ViewThatFits(in: .vertical) {
                    options
                    scrollingOptions
                }
                Button("Cancel") { onPick(nil) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("choice.cancel")
            }
            .padding(18)
            .frame(maxWidth: 500)
            .background(Color(red: 0.05, green: 0.22, blue: 0.11).opacity(0.97), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.15)))
            .shadow(radius: 16)
            .padding(24)
            // Previews aren't the real cards: keep them out of the card-flight animations.
            .environment(\.cardNamespace, nil)
        }
    }
}

private struct Toast: View {
    let text: String
    var onTap: () -> Void

    var body: some View {
        VStack {
            HStack(alignment: .top, spacing: 8) {
                Text(text)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("toast")
                Button(action: onTap) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(0.2), in: Circle())
                }
                .accessibilityLabel("Dismiss")
                .accessibilityIdentifier("toast.dismiss")
            }
            .foregroundStyle(.white)
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .padding(.vertical, 10)
            .background(Color(red: 0.7, green: 0.12, blue: 0.12).opacity(0.95),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(radius: 6)
            Spacer()
        }
        .padding(.top, 150)
        .padding(.horizontal, 24)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

private struct GameOverView: View {
    let game: GameViewModel
    var onNewGame: () -> Void
    var onHome: () -> Void

    var body: some View {
        let winner = game.state.winner
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: winner == game.human ? "crown.fill" : "flag.checkered")
                    .font(.system(size: 44))
                    .foregroundStyle(winner == game.human ? .yellow : .white)
                Text(winner == game.human ? String(localized: "You win!")
                     : winner.map { String(localized: "\(game.name(of: $0)) wins") } ?? String(localized: "Stalemate"))
                    .font(.system(size: 32, weight: .heavy, design: .serif))
                    .accessibilityIdentifier("gameover.title")
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(game.state.players.indices, id: \.self) { seat in
                        HStack {
                            Text(game.name(of: seat))
                            Spacer()
                            Text(seat == winner ? String(localized: "closed")
                                 : Localized.cards(game.state.players[seat].hand.count) + " · "
                                   + String(localized: "\(game.state.handValue(of: seat)) pts"))
                                .monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
                .frame(width: 240)
                Button {
                    withAnimation { game.resultsPanel = .hidden }
                } label: {
                    Label("View table", systemImage: "eye")
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .accessibilityIdentifier("gameover.viewTable")
                HStack {
                    Button("Home", systemImage: "house", action: onHome).buttonStyle(.bordered)
                        .accessibilityIdentifier("gameover.home")
                    Button("Deal again", action: onNewGame).buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("gameover.again")
                }
                .tint(Color(red: 0.75, green: 0.1, blue: 0.15))
            }
            .foregroundStyle(.white)
            .padding(28)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .transition(.opacity)
    }
}

struct ReasoningView: View {
    let entries: [AILogEntry]

    var body: some View {
        NavigationStack {
            List {
                if entries.isEmpty {
                    Text("The computers haven't played yet.").foregroundStyle(.secondary)
                }
                ForEach(entries.reversed()) { entry in
                    Section(entry.player) {
                        ForEach(Array(entry.lines.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.system(.footnote, design: .monospaced))
                        }
                    }
                }
            }
            .navigationTitle("AI reasoning")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Small components

private struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Self.face(symbol: symbol) }
            .accessibilityLabel(label)
    }

    static func face(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 42, height: 38)
            .background(
                LinearGradient(colors: [Color(white: 0.28), Color(white: 0.08)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.15)))
            .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
    }
}

private struct PillButton: View {
    let title: String
    let symbol: String
    var prominent = false
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .foregroundStyle(prominent ? .black : .white)
                .background(prominent ? AnyShapeStyle(.yellow) : AnyShapeStyle(.black.opacity(0.5)), in: Capsule())
        }
        .accessibilityIdentifier(id)
    }
}


/// Left-aligned wrapping layout for melds of varying width.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            if !row.items.isEmpty, row.width + spacing + size.width > width {
                rows.append(row)
                row = Row(y: row.y + row.height + spacing)
            }
            row.width += (row.items.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.items.append(i)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}
