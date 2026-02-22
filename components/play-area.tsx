import { Image } from 'expo-image';
import { forwardRef, useState } from 'react';
import { ScrollView, StyleSheet, Text, TouchableOpacity, View } from 'react-native';

import { CARD_HEIGHT, CARD_WIDTH, getCardImage } from '@/constants/cards';
import { canExtendSet, isValidSet, totalPoints } from '@/utils/card-utils';

const MIN_POINTS = 40;

interface Props {
  stagedCards: string[];
  committedSets: string[][];
  hasGoneDown: boolean;
  onUnstageTap: (id: string) => void;
  onAttachToSet: (setIndex: number, cardId: string) => void;
  onLayout?: () => void;
}

export const PlayArea = forwardRef<View, Props>(function PlayArea(
  { stagedCards, committedSets, hasGoneDown, onUnstageTap, onAttachToSet, onLayout },
  ref,
) {
  const [selectedId, setSelectedId] = useState<string | null>(null);

  const stagedValid = isValidSet(stagedCards);
  const stagedPts = totalPoints(stagedCards);
  const meetsMinimum = stagedPts >= MIN_POINTS;

  function handleStagedTap(id: string) {
    if (!hasGoneDown) {
      // Before going down, tap just returns card to hand
      onUnstageTap(id);
      return;
    }
    setSelectedId((prev) => (prev === id ? null : id));
  }

  function handleSetTap(si: number) {
    if (!selectedId) return;
    if (canExtendSet(committedSets[si], selectedId)) {
      onAttachToSet(si, selectedId);
      setSelectedId(null);
    }
  }

  return (
    <View ref={ref} collapsable={false} style={styles.container} onLayout={onLayout}>
      {/* Committed sets */}
      {committedSets.length > 0 && (
        <ScrollView horizontal showsHorizontalScrollIndicator={false} style={styles.setsScroll}>
          {committedSets.map((set, si) => {
            const attachable = selectedId !== null && canExtendSet(set, selectedId);
            return (
              <TouchableOpacity
                key={si}
                onPress={() => handleSetTap(si)}
                activeOpacity={attachable ? 0.7 : 1}
                style={[styles.committedSet, attachable && styles.committedSetAttachable]}
              >
                {set.map((id, ci) => (
                  <Image
                    key={`${id}-${ci}`}
                    source={getCardImage(id)}
                    style={styles.committedCard}
                    contentFit="fill"
                  />
                ))}
                {attachable && <Text style={styles.attachLabel}>＋</Text>}
              </TouchableOpacity>
            );
          })}
        </ScrollView>
      )}

      {/* Staging zone */}
      <View style={[styles.stagingZone, stagedValid && (meetsMinimum || hasGoneDown) && styles.stagingValid]}>
        {stagedCards.length === 0 ? (
          <Text style={styles.hint}>drag cards here to play a set</Text>
        ) : (
          <>
            <View style={styles.stagedRow}>
              {stagedCards.map((id) => {
                const isSelected = selectedId === id;
                return (
                  <TouchableOpacity
                    key={id}
                    onPress={() => handleStagedTap(id)}
                    activeOpacity={0.7}
                  >
                    <View style={[styles.stagedCardWrapper, isSelected && styles.stagedSelected]}>
                      <Image source={getCardImage(id)} style={styles.stagedCard} contentFit="fill" />
                    </View>
                  </TouchableOpacity>
                );
              })}
            </View>
            {/* Point total — shown when player hasn't gone down yet */}
            {!hasGoneDown && (
              <Text style={[styles.pointsLabel, meetsMinimum ? styles.pointsOk : styles.pointsLow]}>
                {stagedPts} pts {meetsMinimum ? '✓ ready to go down' : `(need ${MIN_POINTS})`}
              </Text>
            )}
            {hasGoneDown && selectedId && (
              <Text style={styles.hint}>tap a highlighted set to attach</Text>
            )}
          </>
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
    alignItems: 'center',
    borderRadius: 6,
    borderWidth: 2,
    borderColor: 'rgba(255,255,255,0.5)',
    padding: 4,
    marginRight: 8,
    gap: 2,
  },
  committedSetAttachable: {
    borderColor: '#facc15',
    backgroundColor: 'rgba(250,204,21,0.12)',
  },
  committedCard: {
    width: CARD_WIDTH * 0.6,
    height: CARD_HEIGHT * 0.6,
    borderRadius: 4,
  },
  attachLabel: {
    color: '#facc15',
    fontSize: 18,
    fontWeight: '700',
    paddingHorizontal: 4,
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
    gap: 6,
  },
  stagingValid: {
    borderColor: '#4ade80',
    borderStyle: 'solid',
    backgroundColor: 'rgba(74,222,128,0.08)',
  },
  hint: {
    color: 'rgba(255,255,255,0.45)',
    fontSize: 12,
    textAlign: 'center',
  },
  stagedRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 4,
    justifyContent: 'center',
  },
  stagedCardWrapper: {
    borderRadius: 7,
    borderWidth: 2,
    borderColor: 'transparent',
  },
  stagedSelected: {
    borderColor: '#facc15',
  },
  stagedCard: {
    width: CARD_WIDTH,
    height: CARD_HEIGHT,
    borderRadius: 5,
  },
  pointsLabel: {
    fontSize: 12,
    fontWeight: '600',
  },
  pointsOk: {
    color: '#4ade80',
  },
  pointsLow: {
    color: '#fb923c',
  },
});
