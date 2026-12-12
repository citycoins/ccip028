# CCIP-028

MiamiCoin STX redemption book (`ccd015-redemption-book-mia-stx`), sBTC swap vault
(`ccd016-swap-vault-mia-v2`) and the Direct Execute activation proposal
(`ccip028-activate-mia-fair-redemption`), with local tests and mainnet-fork simulations.

Extracted from [citycoins/protocol#92](https://github.com/citycoins/protocol/pull/92)
at `4447af819ba4f426df9b7deea9a325b8a3215c79` (branch `review/ccip028-direct-activation`).
This repository holds the final sources only; their review history (bounties, findings,
earlier revisions and runs) stays in that PR.

See [README-ccip028-activation.md](README-ccip028-activation.md) for the mainnet deployment and activation, and
`simulations/README-ccip028-simulations.md` for the stxer runs.

## Layout

| Path | Content |
| --- | --- |
| `contracts/extensions/ccd015-*.clar`, `ccd016-*.clar`, `contracts/proposals/ccip028-*.clar` | The CCIP-028 contracts |
| `tests` | Clarinet SDK suites and Rendezvous fuzzing, all on the current sources: see [tests/README.md](tests/README.md) |
| `simulations` | stxer mainnet-fork simulations (`npm run sim`), saved reports, trace coverage |
| `Clarinet.toml` | The three contracts against the live mainnet contracts they call (`clarinet check`) |
| `deploy/check.mjs` | Read-only mainnet checks before deploy, after deploy and after activation |
| `settings/Mainnet.example.toml` | Template for the gitignored deployer settings |

```sh
npm ci && npm test
```

## Mainnet requirements

The contracts need nothing from the citycoins/protocol repository. On mainnet they call
deployed contracts only (base-dao, ccd001, ccd002 treasuries, MIA tokens,
ccd014-pox5-staking-mia, Jing, sBTC, DIA).

The local activation suite ([`tests/activation/build.py`](tests/activation/build.py)) loads the DAO contracts from mainnet
as Clarinet `[[project.requirements]]` at their mainnet principals (with their dependencies
such as `proposal-trait` and `extension-trait`):

- `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao`
- `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd001-direct-execute`
- `SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3`

The book and vault are rebound to these instead of local stand-ins; sBTC, MIA, Jing and the
oracles stay local fixtures. `settings/Devnet.toml` (simnet accounts) is copied from
citycoins/protocol `main` (`1f72c8d`).

## Design note: same-price ties are first come, first served

The book sorts offers by price per MIA. Two offers at exactly the same price
keep their arrival order: the one placed first fills first. Any change to an
offer (a deposit into a rung, a `change-offer`, a reprice) re-inserts it behind
existing offers at the same price.

So a seller can step ahead of a rung that ties with it, for example by sending
a small deposit into that rung so it re-queues behind them. We keep first come,
first served anyway:

- An exact tie needs the same price to the µSTX per MIA, which is rare: each
  rung sits at its own discount below par.
- Anyone can already get strictly ahead by asking 1 µSTX less, so tie order
  cannot be defended by any rule.
- The DAO pays the same price whichever offer fills first, so the order of a
  tie moves no value from the DAO or from holders.
- Size priority would let the biggest seller always win a tie over smaller
  ones, which is the opposite of what the rungs are for, and it adds code to
  the sorted insert for a case that almost never happens.

The rung minimum deposit is 1k MIA (it was 100 µMIA), so re-queuing a rung
with dust deposits is no longer free. Regular offers still need 100k MIA.

## Status

Ready for mainnet deployment (pending the deployer choice and the governance discussion):

- `npm test`: the local suites on the pinned sources (vault `c300ab4a…`, book `06d81b88…`,
  proposal `bd21cc2c…`), compiled as Clarity 7 in Epoch 4.1: from Bitcoin block 979,500
  mainnet deploys every new contract as Clarity 7. The sources needed no change for it.
- `clarinet check`: the three contracts compile as Clarity 7 against the live mainnet contracts.
- `npm run sim`: 21 mainnet-fork runs, 1,566/1,566 checks against the live Jing market v6-5
  and router v6-1, with expression and branch coverage from their traces (vault: every
  function-body line). [simulations/README-ccip028-simulations.md](simulations/README-ccip028-simulations.md)
  also lists what today's mainnet state means for keepers (Zest pool 3 is still empty).
- `node deploy/check.mjs <DEPLOYER>`: the live preconditions (DAO threshold, approvers,
  sunset, Jing bytes) pass today.
