/// What a player can deduce from public history: which cards are still unseen (in the stock
/// or hidden in opponents' hands) and which cards opponents are known to hold because they
/// took them from the discard pile.
public struct Knowledge: Sendable {
    /// Cards I can't see and can't place: stock + unknown parts of opponents' hands.
    public let unseen: [Card]
    /// Unseen copies per face index 0..<52; index 52 counts jokers.
    public let unseenCount: [Int]
    /// Cards each opponent is known to hold (seat → cards).
    public let known: [Int: [Card]]
    /// Every card each opponent has ever taken from the discard pile (seat → cards).
    public let pickedUp: [Int: [Card]]

    public init(_ view: PlayerView) {
        var known: [Int: [Card]] = [:]
        var picked: [Int: [Card]] = [:]
        func drop(_ c: Card, _ p: Int) { known[p]?.removeAll { $0 == c } }
        for event in view.history {
            switch event {
            case .drewDiscard(let p, let c) where p != view.seat:
                known[p, default: []].append(c)
                picked[p, default: []].append(c)
            case .melded(let p, let melds, _) where p != view.seat:
                for c in melds.flatMap(\.cards) { drop(c, p) }
            case .extended(let p, _, let c) where p != view.seat:
                drop(c, p)
            case .swappedJoker(let p, _, let c, let joker) where p != view.seat:
                drop(c, p)
                known[p, default: []].append(joker)
            case .discarded(let p, let c) where p != view.seat:
                drop(c, p)
            default:
                break
            }
        }
        let visible = Set(view.hand + view.table.flatMap(\.cards) + view.discardPile + known.values.flatMap { $0 })
        unseen = Card.fullDeck.filter { !visible.contains($0) }
        var counts = [Int](repeating: 0, count: 53)
        for c in unseen { counts[c.face?.index ?? 52] += 1 }
        unseenCount = counts
        self.known = known
        pickedUp = picked
    }

    /// Unseen copies of a face.
    public func unseen(_ face: Face) -> Int { unseenCount[face.index] }
    public var unseenJokers: Int { unseenCount[52] }
}
