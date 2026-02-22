import { Image } from 'expo-image';
import { forwardRef } from 'react';
import { StyleSheet, Text, TouchableOpacity, View } from 'react-native';

import { CARD_BACK, CARD_HEIGHT, CARD_WIDTH, getCardImage } from '@/constants/cards';
import { Phase } from '@/hooks/use-game-state';

interface Props {
  drawPileCount: number;
  discardTopCard: string | null;
  phase: Phase;
  onPickFromDeck: () => void;
  onPickFromDiscard: () => void;
  onLayout?: () => void;
}

// forwardRef so the parent can measureInWindow the discard pile for drop detection
export const DeckArea = forwardRef<View, Props>(function DeckArea(
  { drawPileCount, discardTopCard, phase, onPickFromDeck, onPickFromDiscard, onLayout },
  discardRef,
) {
  const canPick = phase === 'pick';

  return (
    <View style={styles.row} onLayout={onLayout}>
      {/* Draw pile */}
      <TouchableOpacity
        onPress={onPickFromDeck}
        disabled={!canPick}
        activeOpacity={canPick ? 0.7 : 1}
      >
        <View style={styles.pileWrapper}>
          <View style={styles.stack}>
            {[{ x: -2, y: 2 }, { x: -1, y: 1 }, { x: 0, y: 0 }].map((o, i) => (
              <Image
                key={i}
                source={CARD_BACK}
                style={[styles.card, { transform: [{ translateX: o.x }, { translateY: o.y }] }]}
                contentFit="fill"
              />
            ))}
          </View>
          <Text style={styles.label}>{drawPileCount}</Text>
        </View>
      </TouchableOpacity>

      {/* Discard pile — ref on the wrapper View for measureInWindow */}
      <View ref={discardRef} collapsable={false}>
        <TouchableOpacity
          onPress={onPickFromDiscard}
          disabled={!canPick || !discardTopCard}
          activeOpacity={canPick ? 0.7 : 1}
        >
          <View style={styles.pileWrapper}>
            {discardTopCard ? (
              <Image source={getCardImage(discardTopCard)} style={styles.card} contentFit="fill" />
            ) : (
              <View style={[styles.card, styles.emptySlot]} />
            )}
            <Text style={styles.label}>discard</Text>
          </View>
        </TouchableOpacity>
      </View>
    </View>
  );
});

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    gap: 16,
    alignItems: 'flex-start',
  },
  pileWrapper: {
    alignItems: 'center',
    gap: 6,
  },
  stack: {
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
  },
  card: {
    position: 'absolute',
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    borderRadius: 6,
  },
  emptySlot: {
    position: 'relative',
    borderRadius: 6,
    borderWidth: 2,
    borderColor: 'rgba(255,255,255,0.3)',
    borderStyle: 'dashed',
    backgroundColor: 'rgba(0,0,0,0.15)',
  },
  label: {
    color: '#fff',
    fontSize: 13,
    fontWeight: '600',
    textShadowColor: 'rgba(0,0,0,0.6)',
    textShadowOffset: { width: 0, height: 1 },
    textShadowRadius: 3,
    marginTop: CARD_HEIGHT + 4,
  },
});
