import SwiftUI
import ScalaEngine

/// Card height / width, matching the artwork (2.5 × 3.5 in poker size; SVG viewBox 240×336).
let cardAspect: CGFloat = 336.0 / 240.0

extension Card {
    var assetName: String {
        guard let f = face else { return "joker" }
        let suit = ["Clubs", "Diamonds", "Hearts", "Spades"][f.suit.rawValue]
        let rank = switch f.rank {
        case .ace: "A"
        case .jack: "Jack"
        case .queen: "Queen"
        case .king: "King"
        default: String(f.rank.rawValue)
        }
        return "\(suit)_\(rank)"
    }

    var accessibilityName: String {
        guard let f = face else { return String(localized: "Joker") }
        let rank = switch f.rank {
        case .ace: String(localized: "Ace")
        case .jack: String(localized: "Jack")
        case .queen: String(localized: "Queen")
        case .king: String(localized: "King")
        default: String(f.rank.rawValue)
        }
        return switch f.suit {
        case .clubs: String(localized: "\(rank) of Clubs")
        case .diamonds: String(localized: "\(rank) of Diamonds")
        case .hearts: String(localized: "\(rank) of Hearts")
        case .spades: String(localized: "\(rank) of Spades")
        }
    }
}

extension EnvironmentValues {
    /// Shared namespace so a card animates between wherever it was and wherever it is now
    /// (hand, piles, table, opponents' fans).
    @Entry var cardNamespace: Namespace.ID?
}

struct CardView: View {
    /// The physical card, if known. Face-down cards may still carry their identity (stock top,
    /// opponents' hands) so they can fly to where they're revealed; the face is never drawn.
    var card: Card?
    var faceUp = true
    var width: CGFloat
    var selected = false
    /// For a joker on the table: the card it stands for.
    var represents: Face?

    @Environment(\.cardNamespace) private var namespace

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.05, style: .continuous)   // the art's own rx 12/240
        let shown = faceUp ? card : nil
        // The image fills whatever frame it gets, so a card in flight scales smoothly between
        // sizes; the fixed outer frame sets its resting size.
        Image(shown?.assetName ?? "card_back")
            .resizable()
            .scaledToFill()
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .clipShape(shape)
            .overlay(shape.strokeBorder(selected ? Color.yellow : .black.opacity(0.35),
                                        lineWidth: selected ? max(2, width * 0.04) : 0.5))
            .overlay(alignment: .bottomLeading) {
                // Stacked in the left strip, which stays visible when cards overlap in a meld.
                // Written like the card's own corner index (red or black, condensed lettering on
                // white), framed in yellow so it reads as the joker's label, not a real card.
                if let represents {
                    VStack(spacing: 0) {
                        Text(represents.rank.symbol)
                        Text(represents.suit.symbol)
                    }
                    .font(.system(size: max(9, width * 0.2), weight: .bold).width(.condensed))
                    .foregroundStyle(represents.suit.cardColor)
                    .frame(width: max(14, width * 0.27))
                    .padding(.vertical, 2)
                    .background(.white, in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.yellow, lineWidth: max(1.5, width * 0.025)))
                    .padding([.leading, .bottom], width * 0.05)
                }
            }
            .shadow(color: .black.opacity(0.35), radius: width * 0.04, y: width * 0.02)
            .matchedCard(card, in: namespace)
            .frame(width: width, height: width * cardAspect)
            .accessibilityElement()
            .accessibilityLabel(shown?.accessibilityName ?? String(localized: "Face-down card"))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Suit {
    /// The ink the card art uses: pure red for hearts and diamonds, black for clubs and spades.
    var cardColor: Color {
        switch self {
        case .hearts, .diamonds: Color(red: 1, green: 0, blue: 0)
        case .clubs, .spades: .black
        }
    }
}

private extension View {
    @ViewBuilder
    func matchedCard(_ card: Card?, in namespace: Namespace.ID?) -> some View {
        if let card, let namespace {
            matchedGeometryEffect(id: card.id, in: namespace)
        } else {
            self
        }
    }
}

/// A soft yellow glow that slowly brightens and fades, so what to do next (draw here, this set
/// or run takes your card) catches the eye. It holds still with Reduce Motion. The view keeps
/// one structure whether it's on or off, so a card under it keeps its identity (and its flight).
private struct PulsingGlow: ViewModifier {
    var on: Bool
    var radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bright = false

    func body(content: Content) -> some View {
        content
            .shadow(color: .yellow.opacity(on ? (bright || reduceMotion ? 0.95 : 0.25) : 0), radius: on ? radius : 0)
            .onChange(of: on, initial: true) { _, now in
                if now && !reduceMotion {
                    bright = false
                    withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { bright = true }
                } else {
                    withAnimation(.easeOut(duration: 0.2)) { bright = false }   // ends the repeat
                }
            }
    }
}

extension View {
    /// See `PulsingGlow`.
    func pulsingGlow(_ on: Bool = true, radius: CGFloat = 8) -> some View {
        modifier(PulsingGlow(on: on, radius: radius))
    }
}

/// Green baize with a soft vignette.
struct FeltBackground: View {
    var body: some View {
        RadialGradient(colors: [Color(red: 0.10, green: 0.47, blue: 0.24), Color(red: 0.02, green: 0.25, blue: 0.11)],
                       center: .center, startRadius: 40, endRadius: 700)
            .overlay(
                Image(systemName: "suit.diamond.fill")
                    .resizable(resizingMode: .tile)
                    .foregroundStyle(.black.opacity(0.06))
                    .blendMode(.multiply)
            )
            .ignoresSafeArea()
    }
}

/// A meld as an overlapping fan, like cards laid on the table.
struct MeldView: View {
    let meld: Meld
    var cardWidth: CGFloat
    var dashed = false
    /// Cards to outline (e.g. those played on the winning turn).
    var highlighted: Set<Card> = []

    var body: some View {
        HStack(spacing: -cardWidth * 0.64) {
            ForEach(Array(zip(meld.cards, meld.represents).enumerated()), id: \.offset) { _, pair in
                CardView(card: pair.0, width: cardWidth, selected: highlighted.contains(pair.0),
                         represents: pair.0.isJoker ? pair.1 : nil)
            }
        }
        .padding(3)
        .overlay {
            if dashed {
                RoundedRectangle(cornerRadius: 6).strokeBorder(.yellow, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                    .pulsingGlow(radius: 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Localized.noun(meld) + ": " + meld.description)
    }
}
