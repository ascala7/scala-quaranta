import { StyleSheet, View } from 'react-native';

import { DrawPile } from '@/components/draw-pile';
import { PlayerHand } from '@/components/player-hand';
import { useGameState } from '@/hooks/use-game-state';

export default function CardTable() {
  const { player1Hand, player2Hand, drawPileCount } = useGameState();

  return (
    <View style={styles.table}>
      {/* Player 2 — top of screen, cards face down, hand flipped upside-down */}
      <View style={styles.topHand}>
        <PlayerHand cards={player2Hand} faceDown flipped />
      </View>

      {/* Draw pile — center */}
      <View style={styles.center}>
        <DrawPile count={drawPileCount} />
      </View>

      {/* Player 1 — bottom of screen, cards face up */}
      <View style={styles.bottomHand}>
        <PlayerHand cards={player1Hand} />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  table: {
    flex: 1,
    backgroundColor: '#2d6a4f',
  },
  topHand: {
    alignItems: 'center',
    paddingTop: 16,
  },
  center: {
    flex: 1,
    justifyContent: 'center',
    alignItems: 'center',
  },
  bottomHand: {
    alignItems: 'center',
    paddingBottom: 20,
  },
});
