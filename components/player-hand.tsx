import { Image } from 'expo-image';
import { StyleSheet, View } from 'react-native';

import { CARD_BACK, CARD_HEIGHT, CARD_WIDTH, getCardImage } from '@/constants/cards';

const FAN_SPREAD = 25; // horizontal px between each card's left edge
const MAX_ROTATION = 18; // degrees at outermost cards
const ARC_LIFT = 14; // px — center cards raised above edges

interface Props {
  cards: string[];
  faceDown?: boolean;
  // Pass true to flip the whole hand upside-down (Player 2 at top of screen)
  flipped?: boolean;
}

export function PlayerHand({ cards, faceDown = false, flipped = false }: Props) {
  const count = cards.length;
  const containerWidth = (count - 1) * FAN_SPREAD + CARD_WIDTH;
  const containerHeight = CARD_HEIGHT + ARC_LIFT;

  return (
    <View
      style={[
        styles.container,
        { width: containerWidth, height: containerHeight },
        flipped && styles.flipped,
      ]}
    >
      {cards.map((id, i) => {
        const ratio = count > 1 ? i / (count - 1) : 0.5;
        const rotation = (ratio - 0.5) * MAX_ROTATION * 2;
        // Center cards lifted: 0 at edges, ARC_LIFT at center
        const lift = ARC_LIFT * (1 - (2 * ratio - 1) ** 2);
        const image = faceDown ? CARD_BACK : getCardImage(id);

        return (
          <View
            key={id}
            style={[
              styles.card,
              {
                left: i * FAN_SPREAD,
                top: ARC_LIFT - lift,
                transform: [{ rotate: `${rotation}deg` }],
              },
            ]}
          >
            <Image source={image} style={styles.cardImage} contentFit="fill" />
          </View>
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    overflow: 'visible',
  },
  flipped: {
    transform: [{ rotate: '180deg' }],
  },
  card: {
    position: 'absolute',
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 2 },
    shadowOpacity: 0.4,
    shadowRadius: 3,
    elevation: 4,
  },
  cardImage: {
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    borderRadius: 6,
  },
});
