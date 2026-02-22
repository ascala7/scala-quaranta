export const RANK_ORDER: Record<string, number> = {
  A: 1, '2': 2, '3': 3, '4': 4, '5': 5, '6': 6, '7': 7,
  '8': 8, '9': 9, '10': 10, Jack: 11, Queen: 12, King: 13,
};

export function parseCard(id: string): { suit: string; rank: string } | null {
  const base = id.replace(/_d[12]$/, '');
  if (base.startsWith('joker')) return null;
  const sep = base.indexOf('_');
  if (sep === -1) return null;
  return { suit: base.slice(0, sep), rank: base.slice(sep + 1) };
}

export function isValidGroup(cardIds: string[]): boolean {
  if (cardIds.length < 3) return false;
  const parsed = cardIds.map(parseCard);
  if (parsed.some((c) => c === null)) return false;
  const ranks = (parsed as { suit: string; rank: string }[]).map((c) => c.rank);
  return ranks.every((r) => r === ranks[0]);
}

export function isValidRun(cardIds: string[]): boolean {
  if (cardIds.length < 3) return false;
  const parsed = cardIds.map(parseCard);
  if (parsed.some((c) => c === null)) return false;
  const cards = parsed as { suit: string; rank: string }[];
  if (!cards.every((c) => c.suit === cards[0].suit)) return false;
  const values = cards.map((c) => RANK_ORDER[c.rank]).filter((v) => v !== undefined);
  if (values.length !== cards.length) return false;
  values.sort((a, b) => a - b);
  for (let i = 1; i < values.length; i++) {
    if (values[i] !== values[i - 1] + 1) return false;
  }
  return true;
}

export function isValidSet(cardIds: string[]): boolean {
  return isValidGroup(cardIds) || isValidRun(cardIds);
}

// Greedy: find groups first, then runs. Returns valid sets and cards that didn't fit.
export function findValidSets(cardIds: string[]): { sets: string[][]; leftovers: string[] } {
  const sets: string[][] = [];
  const remaining = [...cardIds];

  // Groups: same rank, 3+
  const byRank = new Map<string, string[]>();
  for (const id of remaining) {
    const card = parseCard(id);
    if (!card) continue;
    const bucket = byRank.get(card.rank) ?? [];
    bucket.push(id);
    byRank.set(card.rank, bucket);
  }
  for (const cards of byRank.values()) {
    if (cards.length >= 3) {
      sets.push(cards);
      for (const id of cards) {
        const idx = remaining.indexOf(id);
        if (idx !== -1) remaining.splice(idx, 1);
      }
    }
  }

  // Runs: same suit, consecutive ranks, 3+
  const bySuit = new Map<string, string[]>();
  for (const id of remaining) {
    const card = parseCard(id);
    if (!card) continue;
    const bucket = bySuit.get(card.suit) ?? [];
    bucket.push(id);
    bySuit.set(card.suit, bucket);
  }
  for (const cards of bySuit.values()) {
    const sorted = [...cards].sort(
      (a, b) => (RANK_ORDER[parseCard(a)!.rank] ?? 0) - (RANK_ORDER[parseCard(b)!.rank] ?? 0),
    );
    let seq = [sorted[0]];
    const commitSeq = () => {
      if (seq.length >= 3) {
        sets.push(seq);
        for (const id of seq) {
          const idx = remaining.indexOf(id);
          if (idx !== -1) remaining.splice(idx, 1);
        }
      }
    };
    for (let i = 1; i < sorted.length; i++) {
      const prev = RANK_ORDER[parseCard(sorted[i - 1])!.rank] ?? 0;
      const curr = RANK_ORDER[parseCard(sorted[i])!.rank] ?? 0;
      if (curr === prev + 1) {
        seq.push(sorted[i]);
      } else {
        commitSeq();
        seq = [sorted[i]];
      }
    }
    commitSeq();
  }

  return { sets, leftovers: remaining };
}
