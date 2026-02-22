import { Image } from 'expo-image';
import { StyleSheet, Text, View } from 'react-native';

import { CARD_BACK, CARD_HEIGHT, CARD_WIDTH } from '@/constants/cards';

// Offsets for the stacked depth effect (bottom card first)
const STACK_OFFSETS = [
  { x: -3, y: 3 },
  { x: -2, y: 2 },
  { x: -1, y: 1 },
  { x: 0, y: 0 },
];

interface Props {
  count: number;
}

export function DrawPile({ count }: Props) {
  return (
    <View style={styles.wrapper}>
      <View style={styles.stack}>
        {STACK_OFFSETS.map((offset, i) => (
          <Image
            key={i}
            source={CARD_BACK}
            style={[
              styles.card,
              { transform: [{ translateX: offset.x }, { translateY: offset.y }] },
            ]}
            contentFit="fill"
          />
        ))}
      </View>
      <Text style={styles.label}>{count} cards</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  wrapper: {
    alignItems: 'center',
    gap: 10,
  },
  stack: {
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 4 },
    shadowOpacity: 0.5,
    shadowRadius: 6,
    elevation: 8,
  },
  card: {
    position: 'absolute',
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    borderRadius: 6,
  },
  label: {
    color: '#fff',
    fontSize: 16,
    fontWeight: '600',
    textShadowColor: 'rgba(0,0,0,0.6)',
    textShadowOffset: { width: 0, height: 1 },
    textShadowRadius: 3,
  },
});
