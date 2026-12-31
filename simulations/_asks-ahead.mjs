// The vault asks for mid + 1 bp. Other live asks on Jing at that price or under it are
// matched first, so a taker sized for the vault's ask would not reach it. This buys them
// before the vault places its ask, as any taker could.
const PRICE_PRECISION = 10_000_000_000n; // sats * price / this = uSTX
const REBATE_BPS = 20n; // the market takes the taker's rebate on top of the net amount

// read(code) evaluates on the market, swap(ustx) sends a taker's swap with `price` as limit.
// Returns the sats bought.
export async function buyAsksAhead({ price, mid, read, swap }) {
  const cycle = "(get-current-cycle)";
  const makers = String(await read(`(get-token-x-depositors ${cycle})`)).match(/S[A-Z0-9]{38,}(\.[A-Za-z0-9-]+)?/g) ?? [];
  let net = 0n, sats = 0n;
  for (const who of makers) {
    const [amount, ask] = String(await read(`(list (get-token-x-deposit ${cycle} '${who}) (token-x-limit-at '${who} u${mid}))`)).match(/\d+/g).map(BigInt);
    if (amount === 0n || ask > price) continue;
    net += (amount * ask + PRICE_PRECISION - 1n) / PRICE_PRECISION;
    sats += amount;
  }
  if (net > 0n) await swap((net * (10_000n + REBATE_BPS) + 9_999n) / 10_000n, sats);
  return sats;
}
