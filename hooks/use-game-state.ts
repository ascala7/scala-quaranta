import { useState } from 'react';

import { DOUBLE_DECK_IDS } from '@/constants/cards';

function shuffle(arr: string[]): string[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

function dealInitialState() {
  const deck = shuffle(DOUBLE_DECK_IDS);
  return {
    player1Hand: deck.slice(0, 13),
    player2Hand: deck.slice(13, 26),
    drawPile: deck.slice(26),
  };
}

export function useGameState() {
  const [state, setState] = useState(dealInitialState);

  function redeal() {
    setState(dealInitialState());
  }

  return {
    player1Hand: state.player1Hand,
    player2Hand: state.player2Hand,
    drawPileCount: state.drawPile.length,
    redeal,
  };
}
