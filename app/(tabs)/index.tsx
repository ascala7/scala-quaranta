import { useCallback, useRef } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';

import { DeckArea } from '@/components/deck-area';
import { DraggablePlayerHand } from '@/components/draggable-player-hand';
import { PlayArea } from '@/components/play-area';
import { PlayerHand } from '@/components/player-hand';
import { useGameState } from '@/hooks/use-game-state';

type Rect = { x: number; y: number; width: number; height: number };

function hits(rect: Rect, ax: number, ay: number) {
  return ax >= rect.x && ax <= rect.x + rect.width && ay >= rect.y && ay <= rect.y + rect.height;
}

export default function CardTable() {
  const game = useGameState();

  // Refs for drop zone measurement
  const discardRef = useRef<View>(null);
  const playAreaRef = useRef<View>(null);
  const discardRect = useRef<Rect>({ x: 0, y: 0, width: 0, height: 0 });
  const playAreaRect = useRef<Rect>({ x: 0, y: 0, width: 0, height: 0 });

  const measureDiscard = useCallback(() => {
    discardRef.current?.measureInWindow((x, y, w, h) => {
      discardRect.current = { x, y, width: w, height: h };
    });
  }, []);

  const measurePlayArea = useCallback(() => {
    playAreaRef.current?.measureInWindow((x, y, w, h) => {
      playAreaRect.current = { x, y, width: w, height: h };
    });
  }, []);

  const handleDrop = useCallback(
    (cardId: string, absX: number, absY: number) => {
      if (hits(playAreaRect.current, absX, absY)) {
        game.stageCard(cardId);
      } else if (hits(discardRect.current, absX, absY)) {
        game.discardCard(cardId);
      }
      // Otherwise: card snaps back to hand (handled by draggable card animation)
    },
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [game.stageCard, game.discardCard],
  );

  const phaseLabel =
    game.currentPlayer === 'p1'
      ? game.phase === 'pick'
        ? 'Your turn — pick a card'
        : game.phase === 'play'
          ? 'Play sets or discard a card'
          : 'Discard a card to end your turn'
      : "Player 2's turn";

  return (
    <GestureHandlerRootView style={styles.root}>
      {/* Player 2 — top, face down */}
      <View style={styles.topHand}>
        <PlayerHand cards={game.player2Hand} faceDown flipped />
      </View>

      {/* Turn indicator */}
      <Text style={styles.phaseLabel}>{phaseLabel}</Text>

      {/* Center: deck area (left) + play area (right) */}
      <View style={styles.centerRow}>
        <DeckArea
          ref={discardRef}
          drawPileCount={game.drawPileCount}
          discardTopCard={game.discardTopCard}
          phase={game.phase}
          onPickFromDeck={game.pickFromDeck}
          onPickFromDiscard={game.pickFromDiscard}
          onLayout={measureDiscard}
        />
        <PlayArea
          ref={playAreaRef}
          stagedCards={game.stagedCards}
          committedSets={game.committedSets}
          onUnstageTap={game.unstageCard}
          onLayout={measurePlayArea}
        />
      </View>

      {/* Player 1 — bottom, draggable */}
      <View style={styles.bottomHand}>
        <DraggablePlayerHand
          cards={game.player1Hand}
          onDrop={handleDrop}
        />
      </View>
    </GestureHandlerRootView>
  );
}

const styles = StyleSheet.create({
  root: {
    flex: 1,
    backgroundColor: '#2d6a4f',
  },
  topHand: {
    alignItems: 'center',
    paddingTop: 16,
  },
  phaseLabel: {
    color: 'rgba(255,255,255,0.75)',
    fontSize: 13,
    textAlign: 'center',
    marginTop: 6,
    fontWeight: '500',
  },
  centerRow: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'stretch',
    paddingHorizontal: 12,
    paddingVertical: 10,
    gap: 12,
  },
  bottomHand: {
    alignItems: 'center',
    paddingBottom: 20,
    overflow: 'visible',
  },
});
