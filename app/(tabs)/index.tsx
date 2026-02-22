import { useCallback, useRef } from 'react';
import { StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';

import { DeckArea } from '@/components/deck-area';
import { DraggablePlayerHand } from '@/components/draggable-player-hand';
import { PlayArea } from '@/components/play-area';
import { PlayerHand } from '@/components/player-hand';
import { HAND_FAN_SPREAD } from '@/constants/cards';
import { useGameState } from '@/hooks/use-game-state';

type Rect = { x: number; y: number; width: number; height: number };

function hits(rect: Rect, ax: number, ay: number, padding = 0) {
  return (
    ax >= rect.x - padding &&
    ax <= rect.x + rect.width + padding &&
    ay >= rect.y - padding &&
    ay <= rect.y + rect.height + padding
  );
}

export default function CardTable() {
  const game = useGameState();

  const discardRef = useRef<View>(null);
  const playAreaRef = useRef<View>(null);
  const handRef = useRef<View>(null);
  const discardRect = useRef<Rect>({ x: 0, y: 0, width: 0, height: 0 });
  const playAreaRect = useRef<Rect>({ x: 0, y: 0, width: 0, height: 0 });
  const handRect = useRef<Rect>({ x: 0, y: 0, width: 0, height: 0 });

  const measureDiscard = useCallback(() => {
    setTimeout(() => {
      discardRef.current?.measureInWindow((x, y, w, h) => {
        discardRect.current = { x, y, width: w, height: h };
      });
    }, 50);
  }, []);

  const measurePlayArea = useCallback(() => {
    setTimeout(() => {
      playAreaRef.current?.measureInWindow((x, y, w, h) => {
        playAreaRect.current = { x, y, width: w, height: h };
      });
    }, 50);
  }, []);

  const measureHand = useCallback(() => {
    setTimeout(() => {
      handRef.current?.measureInWindow((x, y, w, h) => {
        handRect.current = { x, y, width: w, height: h };
      });
    }, 50);
  }, []);

  const handleDrop = useCallback(
    (cardId: string, absX: number, absY: number) => {
      if (hits(playAreaRect.current, absX, absY)) {
        game.stageCard(cardId);
      } else if (hits(discardRect.current, absX, absY, 20)) {
        game.discardCard(cardId);
      } else {
        // Reorder within hand based on drop X position
        const toIndex = Math.max(
          0,
          Math.round((absX - handRect.current.x) / HAND_FAN_SPREAD),
        );
        game.reorderHand(cardId, toIndex);
      }
    },
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [game.stageCard, game.discardCard, game.reorderHand],
  );

  const phaseLabel =
    game.currentPlayer === 'p1'
      ? game.phase === 'pick'
        ? 'Your turn — pick a card'
        : 'Play sets or discard a card'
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
          hasGoneDown={game.player1HasGoneDown}
          onUnstageTap={game.unstageCard}
          onAttachToSet={game.attachCardToSet}
          onLayout={measurePlayArea}
        />
      </View>

      {/* Sort button + Player 1 hand */}
      <View style={styles.bottomArea}>
        <TouchableOpacity onPress={game.sortHand} style={styles.sortButton} activeOpacity={0.7}>
          <Text style={styles.sortLabel}>Sort</Text>
        </TouchableOpacity>
        <DraggablePlayerHand
          ref={handRef}
          cards={game.player1Hand}
          onDrop={handleDrop}
          onLayout={measureHand}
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
  bottomArea: {
    alignItems: 'center',
    paddingBottom: 20,
    gap: 8,
    overflow: 'visible',
  },
  sortButton: {
    paddingHorizontal: 20,
    paddingVertical: 5,
    borderRadius: 14,
    backgroundColor: 'rgba(255,255,255,0.15)',
  },
  sortLabel: {
    color: '#fff',
    fontSize: 13,
    fontWeight: '600',
  },
});
