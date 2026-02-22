import { Image } from 'expo-image';
import { forwardRef } from 'react';
import { ScrollView, StyleSheet, Text, TouchableOpacity, View } from 'react-native';

import { CARD_HEIGHT, CARD_WIDTH, getCardImage } from '@/constants/cards';
import { isValidSet } from '@/utils/card-utils';

interface Props {
  stagedCards: string[];
  committedSets: string[][];
  onUnstageTap: (id: string) => void; // tap a staged card to return it to hand
  onLayout?: () => void;
}

export const PlayArea = forwardRef<View, Props>(function PlayArea(
  { stagedCards, committedSets, onUnstageTap, onLayout },
  ref,
) {
  const stagedValid = isValidSet(stagedCards);

  return (
    <View ref={ref} collapsable={false} style={styles.container} onLayout={onLayout}>
      {/* Committed sets — scroll horizontally */}
      {committedSets.length > 0 && (
        <ScrollView horizontal showsHorizontalScrollIndicator={false} style={styles.setsScroll}>
          {committedSets.map((set, si) => (
            <View key={si} style={styles.committedSet}>
              {set.map((id) => (
                <Image
                  key={id}
                  source={getCardImage(id)}
                  style={styles.committedCard}
                  contentFit="fill"
                />
              ))}
            </View>
          ))}
        </ScrollView>
      )}

      {/* Staged drop zone */}
      <View
        style={[styles.stagingZone, stagedValid && styles.stagingValid]}
      >
        {stagedCards.length === 0 ? (
          <Text style={styles.hint}>drag cards here to play a set</Text>
        ) : (
          <View style={styles.stagedRow}>
            {stagedCards.map((id) => (
              <TouchableOpacity key={id} onPress={() => onUnstageTap(id)} activeOpacity={0.7}>
                <Image source={getCardImage(id)} style={styles.stagedCard} contentFit="fill" />
              </TouchableOpacity>
            ))}
          </View>
        )}
      </View>
    </View>
  );
});

const styles = StyleSheet.create({
  container: {
    flex: 1,
    gap: 8,
    paddingHorizontal: 8,
  },
  setsScroll: {
    flexGrow: 0,
  },
  committedSet: {
    flexDirection: 'row',
    borderRadius: 6,
    borderWidth: 2,
    borderColor: 'rgba(255,255,255,0.5)',
    padding: 4,
    marginRight: 8,
    gap: 2,
  },
  committedCard: {
    width: CARD_WIDTH * 0.6,
    height: CARD_HEIGHT * 0.6,
    borderRadius: 4,
  },
  stagingZone: {
    flex: 1,
    borderRadius: 10,
    borderWidth: 2,
    borderColor: 'rgba(255,255,255,0.25)',
    borderStyle: 'dashed',
    justifyContent: 'center',
    alignItems: 'center',
    padding: 8,
    minHeight: CARD_HEIGHT + 20,
  },
  stagingValid: {
    borderColor: '#4ade80',
    borderStyle: 'solid',
    backgroundColor: 'rgba(74,222,128,0.08)',
  },
  hint: {
    color: 'rgba(255,255,255,0.45)',
    fontSize: 13,
    textAlign: 'center',
  },
  stagedRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 4,
    justifyContent: 'center',
  },
  stagedCard: {
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    borderRadius: 6,
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 2 },
    shadowOpacity: 0.4,
    shadowRadius: 3,
  },
});
