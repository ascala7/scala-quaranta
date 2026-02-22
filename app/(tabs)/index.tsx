import { useCallback, useMemo, useState } from "react";
import { StyleSheet, useWindowDimensions, View } from "react-native";

import { DraggableCard } from "@/components/draggable-card";
import {
  CARD_HEIGHT,
  CARD_IMAGES,
  CARD_WIDTH,
  DECK_IDS,
} from "@/constants/cards";
import { GestureHandlerRootView } from "react-native-gesture-handler";

// Deterministic rotation per card: -14 to +14 degrees
const ROTATIONS = DECK_IDS.map((_, i) => ((i * 13 + 5) % 29) - 14);

// Stable index lookup to avoid O(n) indexOf on every render
const ID_TO_INDEX: Record<string, number> = {};
DECK_IDS.forEach((id, i) => {
  ID_TO_INDEX[id] = i;
});

export default function CardTable() {
  const { width, height } = useWindowDimensions();

  // All cards start in a spiralling pile at the screen center
  const initialPositions = useMemo(() => {
    const cx = (width - CARD_WIDTH) / 2;
    const cy = (height - CARD_HEIGHT) / 2;
    return DECK_IDS.map((_, i) => ({
      x: Math.round(cx + Math.cos(i * 0.85) * Math.min(i * 0.6, 18)),
      y: Math.round(cy + Math.sin(i * 0.85) * Math.min(i * 0.6, 18)),
    }));
  }, [width, height]);

  // Render order — last element is on top; move a card to end to bring it to front
  const [cardOrder, setCardOrder] = useState<string[]>(() => [...DECK_IDS]);

  const bringToFront = useCallback((id: string) => {
    setCardOrder((prev) => {
      if (prev[prev.length - 1] === id) return prev;
      return [...prev.filter((c) => c !== id), id];
    });
  }, []);

  return (
    <View style={styles.table}>
      <GestureHandlerRootView>
        {cardOrder.map((id) => {
          const idx = ID_TO_INDEX[id];
          return (
            <DraggableCard
              key={id}
              id={id}
              image={CARD_IMAGES[id]}
              initialX={initialPositions[idx].x}
              initialY={initialPositions[idx].y}
              rotation={ROTATIONS[idx]}
              bringToFront={bringToFront}
            />
          );
        })}
      </GestureHandlerRootView>
    </View>
  );
}

const styles = StyleSheet.create({
  table: {
    flex: 1,
    backgroundColor: "#2d6a4f",
  },
});
