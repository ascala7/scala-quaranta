import { useState } from 'react';

import { DOUBLE_DECK_IDS } from '@/constants/cards';
import { RANK_ORDER, findValidSets, parseCard } from '@/utils/card-utils';

const SUIT_ORDER: Record<string, number> = { Hearts: 0, Diamonds: 1, Clubs: 2, Spades: 3 };

export type Phase = 'pick' | 'play' | 'discard';
export type Player = 'p1' | 'p2';

interface State {
  player1Hand: string[];
  player2Hand: string[];
  drawPile: string[];
  discardPile: string[];
  currentPlayer: Player;
  phase: Phase;
  stagedCards: string[];
  committedSets: string[][];
}

function shuffle(arr: string[]): string[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

function dealInitialState(): State {
  const deck = shuffle(DOUBLE_DECK_IDS);
  return {
    player1Hand: deck.slice(0, 13),
    player2Hand: deck.slice(13, 26),
    discardPile: [deck[26]],
    drawPile: deck.slice(27),
    currentPlayer: 'p1',
    phase: 'pick',
    stagedCards: [],
    committedSets: [],
  };
}

export function useGameState() {
  const [state, setState] = useState<State>(dealInitialState);

  function pickFromDeck() {
    setState((s) => {
      if (s.phase !== 'pick' || s.currentPlayer !== 'p1') return s;
      if (s.drawPile.length === 0) return s;
      const [card, ...rest] = s.drawPile;
      return {
        ...s,
        player1Hand: [...s.player1Hand, card],
        drawPile: rest,
        phase: 'play',
      };
    });
  }

  function pickFromDiscard() {
    setState((s) => {
      if (s.phase !== 'pick' || s.currentPlayer !== 'p1') return s;
      if (s.discardPile.length === 0) return s;
      const [card, ...rest] = s.discardPile;
      return {
        ...s,
        player1Hand: [...s.player1Hand, card],
        discardPile: rest,
        phase: 'play',
      };
    });
  }

  function stageCard(id: string) {
    setState((s) => {
      if (s.phase !== 'play' || s.currentPlayer !== 'p1') return s;
      if (!s.player1Hand.includes(id)) return s;
      return {
        ...s,
        player1Hand: s.player1Hand.filter((c) => c !== id),
        stagedCards: [...s.stagedCards, id],
      };
    });
  }

  // Called when card is dropped back from staged area to hand
  function unstageCard(id: string) {
    setState((s) => {
      if (!s.stagedCards.includes(id)) return s;
      const remaining = s.stagedCards.filter((c) => c !== id);
      return {
        ...s,
        stagedCards: remaining,
        player1Hand: [...s.player1Hand, id],
      };
    });
  }

  function discardCard(id: string) {
    setState((s) => {
      if (s.currentPlayer !== 'p1') return s;
      if (s.phase !== 'play' && s.phase !== 'discard') return s;
      if (!s.player1Hand.includes(id)) return s;

      // Auto-commit valid sets from staged cards; return leftovers to p1 hand
      const { sets, leftovers } = findValidSets(s.stagedCards);

      return {
        ...s,
        player1Hand: [...s.player1Hand.filter((c) => c !== id), ...leftovers],
        discardPile: [id, ...s.discardPile],
        stagedCards: [],
        committedSets: [...s.committedSets, ...sets],
        currentPlayer: 'p2',
        phase: 'pick',
      };
    });
  }

  function sortHand() {
    setState((s) => {
      const sorted = [...s.player1Hand].sort((a, b) => {
        const ca = parseCard(a);
        const cb = parseCard(b);
        if (!ca && !cb) return 0;
        if (!ca) return 1; // jokers last
        if (!cb) return -1;
        const suitDiff = (SUIT_ORDER[ca.suit] ?? 4) - (SUIT_ORDER[cb.suit] ?? 4);
        if (suitDiff !== 0) return suitDiff;
        return (RANK_ORDER[ca.rank] ?? 0) - (RANK_ORDER[cb.rank] ?? 0);
      });
      return { ...s, player1Hand: sorted };
    });
  }

  function reorderHand(cardId: string, toIndex: number) {
    setState((s) => {
      const from = s.player1Hand.indexOf(cardId);
      if (from === -1) return s;
      const newHand = [...s.player1Hand];
      newHand.splice(from, 1);
      newHand.splice(Math.max(0, Math.min(newHand.length, toIndex)), 0, cardId);
      return { ...s, player1Hand: newHand };
    });
  }

  function redeal() {
    setState(dealInitialState());
  }

  return {
    player1Hand: state.player1Hand,
    player2Hand: state.player2Hand,
    drawPileCount: state.drawPile.length,
    discardTopCard: state.discardPile[0] ?? null,
    currentPlayer: state.currentPlayer,
    phase: state.phase,
    stagedCards: state.stagedCards,
    committedSets: state.committedSets,
    pickFromDeck,
    pickFromDiscard,
    stageCard,
    unstageCard,
    discardCard,
    sortHand,
    reorderHand,
    redeal,
  };
}
