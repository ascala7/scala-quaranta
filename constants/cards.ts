export const CARD_WIDTH = 70;
export const CARD_HEIGHT = 100;
export const HAND_FAN_SPREAD = 25; // px between each card's left edge in the fan

export const CARD_BACK = require('@/assets/cards/card_back.png');

// Metro bundler requires static require() calls — no dynamic imports
// eslint-disable-next-line @typescript-eslint/no-explicit-any
export const CARD_IMAGES: Record<string, any> = {
  Hearts_2: require('@/assets/cards/Hearts_2_black.png'),
  Hearts_3: require('@/assets/cards/Hearts_3_black.png'),
  Hearts_4: require('@/assets/cards/Hearts_4_black.png'),
  Hearts_5: require('@/assets/cards/Hearts_5_black.png'),
  Hearts_6: require('@/assets/cards/Hearts_6_black.png'),
  Hearts_7: require('@/assets/cards/Hearts_7_black.png'),
  Hearts_8: require('@/assets/cards/Hearts_8_black.png'),
  Hearts_9: require('@/assets/cards/Hearts_9_black.png'),
  Hearts_10: require('@/assets/cards/Hearts_10_black.png'),
  Hearts_A: require('@/assets/cards/Hearts_A_black.png'),
  Hearts_Jack: require('@/assets/cards/Hearts_Jack_black.png'),
  Hearts_Queen: require('@/assets/cards/Hearts_Queen_black.png'),
  Hearts_King: require('@/assets/cards/Hearts_King_black.png'),

  Clubs_2: require('@/assets/cards/Clubs_2_black.png'),
  Clubs_3: require('@/assets/cards/Clubs_3_black.png'),
  Clubs_4: require('@/assets/cards/Clubs_4_black.png'),
  Clubs_5: require('@/assets/cards/Clubs_5_black.png'),
  Clubs_6: require('@/assets/cards/Clubs_6_black.png'),
  Clubs_7: require('@/assets/cards/Clubs_7_black.png'),
  Clubs_8: require('@/assets/cards/Clubs_8_black.png'),
  Clubs_9: require('@/assets/cards/Clubs_9_black.png'),
  Clubs_10: require('@/assets/cards/Clubs_10_black.png'),
  Clubs_A: require('@/assets/cards/Clubs_A_black.png'),
  Clubs_Jack: require('@/assets/cards/Clubs_Jack_black.png'),
  Clubs_Queen: require('@/assets/cards/Clubs_Queen_black.png'),
  Clubs_King: require('@/assets/cards/Clubs_King_black.png'),

  Spades_2: require('@/assets/cards/Spades_2_black.png'),
  Spades_3: require('@/assets/cards/Spades_3_black.png'),
  Spades_4: require('@/assets/cards/Spades_4_black.png'),
  Spades_5: require('@/assets/cards/Spades_5_black.png'),
  Spades_6: require('@/assets/cards/Spades_6_black.png'),
  Spades_7: require('@/assets/cards/Spades_7_black.png'),
  Spades_8: require('@/assets/cards/Spades_8_black.png'),
  Spades_9: require('@/assets/cards/Spades_9_black.png'),
  Spades_10: require('@/assets/cards/Spades_10_black.png'),
  Spades_A: require('@/assets/cards/Spades_A_black.png'),
  Spades_Jack: require('@/assets/cards/Spades_Jack_black.png'),
  Spades_Queen: require('@/assets/cards/Spades_Queen_black.png'),
  Spades_King: require('@/assets/cards/Spades_King_black.png'),

  Diamonds_2: require('@/assets/cards/Diamonds_2_black.png'),
  Diamonds_3: require('@/assets/cards/Diamonds_3_black.png'),
  Diamonds_4: require('@/assets/cards/Diamonds_4_black.png'),
  Diamonds_5: require('@/assets/cards/Diamonds_5_black.png'),
  Diamonds_6: require('@/assets/cards/Diamonds_6_black.png'),
  Diamonds_7: require('@/assets/cards/Diamonds_7_black.png'),
  Diamonds_8: require('@/assets/cards/Diamonds_8_black.png'),
  Diamonds_9: require('@/assets/cards/Diamonds_9_black.png'),
  Diamonds_10: require('@/assets/cards/Diamonds_10_black.png'),
  Diamonds_A: require('@/assets/cards/Diamonds_A_black.png'),
  Diamonds_Jack: require('@/assets/cards/Diamonds_Jack_black.png'),
  Diamonds_Queen: require('@/assets/cards/Diamonds_Queen_black.png'),
  Diamonds_King: require('@/assets/cards/Diamonds_King_black.png'),

  joker1: require('@/assets/cards/joker.png'),
  joker2: require('@/assets/cards/joker.png'),
};

// Single deck (54 unique IDs)
export const DECK_IDS: string[] = Object.keys(CARD_IMAGES);

// Double deck (108 unique IDs) — each card suffixed _d1 or _d2
export const DOUBLE_DECK_IDS: string[] = [
  ...DECK_IDS.map((id) => `${id}_d1`),
  ...DECK_IDS.map((id) => `${id}_d2`),
];

// Resolve a double-deck ID (e.g. "Hearts_A_d1") back to its image
// eslint-disable-next-line @typescript-eslint/no-explicit-any
export function getCardImage(id: string): any {
  const base = id.replace(/_d[12]$/, '');
  return CARD_IMAGES[base];
}
