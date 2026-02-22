import { Image } from 'expo-image';
import { memo } from 'react';
import { StyleSheet, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, {
  runOnJS,
  useAnimatedStyle,
  useSharedValue,
  withSpring,
} from 'react-native-reanimated';

import { CARD_BACK, CARD_HEIGHT, CARD_WIDTH, getCardImage } from '@/constants/cards';

const FAN_SPREAD = 25;
const MAX_ROTATION = 18;
const ARC_LIFT = 14;

interface CardProps {
  id: string;
  image: ReturnType<typeof require>;
  fanLeft: number;
  fanTop: number;
  rotation: number;
  zBase: number;
  onDrop: (id: string, absX: number, absY: number) => void;
}

const DraggableCard = memo(function DraggableCard({
  id,
  image,
  fanLeft,
  fanTop,
  rotation,
  zBase,
  onDrop,
}: CardProps) {
  const tx = useSharedValue(0);
  const ty = useSharedValue(0);
  const startTx = useSharedValue(0);
  const startTy = useSharedValue(0);
  const dragging = useSharedValue(false);
  const scale = useSharedValue(1);

  const pan = Gesture.Pan()
    .onStart((e) => {
      startTx.value = tx.value;
      startTy.value = ty.value;
      dragging.value = true;
      scale.value = withSpring(1.12, { damping: 15 });
      // Offset so finger is near top-center of card
      tx.value = startTx.value + e.translationX;
      ty.value = startTy.value + e.translationY;
    })
    .onUpdate((e) => {
      tx.value = startTx.value + e.translationX;
      ty.value = startTy.value + e.translationY;
    })
    .onEnd((e) => {
      dragging.value = false;
      scale.value = withSpring(1, { damping: 15 });
      tx.value = withSpring(0, { damping: 20 });
      ty.value = withSpring(0, { damping: 20 });
      runOnJS(onDrop)(id, e.absoluteX, e.absoluteY);
    });

  const animStyle = useAnimatedStyle(() => ({
    transform: [
      { translateX: tx.value },
      { translateY: ty.value },
      { rotate: `${rotation}deg` },
      { scale: scale.value },
    ],
    zIndex: dragging.value ? 999 : zBase,
    elevation: dragging.value ? 20 : 4,
    opacity: 1,
  }));

  return (
    <GestureDetector gesture={pan}>
      <Animated.View style={[styles.card, { left: fanLeft, top: fanTop }, animStyle]}>
        <Image source={image} style={styles.cardImage} contentFit="fill" />
      </Animated.View>
    </GestureDetector>
  );
});

interface HandProps {
  cards: string[];
  faceDown?: boolean;
  onDrop: (cardId: string, absX: number, absY: number) => void;
}

export function DraggablePlayerHand({ cards, faceDown = false, onDrop }: HandProps) {
  const count = cards.length;
  if (count === 0) return null;
  const containerWidth = (count - 1) * FAN_SPREAD + CARD_WIDTH;
  const containerHeight = CARD_HEIGHT + ARC_LIFT;

  return (
    <View style={[styles.container, { width: containerWidth, height: containerHeight }]}>
      {cards.map((id, i) => {
        const ratio = count > 1 ? i / (count - 1) : 0.5;
        const rotation = (ratio - 0.5) * MAX_ROTATION * 2;
        const lift = ARC_LIFT * (1 - (2 * ratio - 1) ** 2);
        const image = faceDown ? CARD_BACK : getCardImage(id);
        return (
          <DraggableCard
            key={id}
            id={id}
            image={image}
            fanLeft={i * FAN_SPREAD}
            fanTop={ARC_LIFT - lift}
            rotation={rotation}
            zBase={i}
            onDrop={onDrop}
          />
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    overflow: 'visible',
  },
  card: {
    position: 'absolute',
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 2 },
    shadowOpacity: 0.4,
    shadowRadius: 3,
  },
  cardImage: {
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    borderRadius: 6,
  },
});
