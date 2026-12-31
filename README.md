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
| `Clarinet.toml` | The four contracts against the live mainnet contracts they call (`clarinet check`) |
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

## Status

**Deployed on 2026-12-31** from `SP28C2FPGX6QXP828163SCNH67965APA2GATSHM1A` (Stacks block 9,871,847), with the code of this repository.
It is not active yet: it needs three approver signals, before about 14 March 2027.

**Signalers: [what to sign, and what happens then](README-ccip028-signalers.md).** Don't sign for the earlier deployment at `SP287ZS…`.

Rapha has reviewed the book's accounting, which keeps one record per fill ([#16](https://github.com/citycoins/ccip028/pull/16)).
The CCIP text is [governance#57](https://github.com/citycoins/governance/pull/57).

Checked so far:

- `npm test`: the local suites on the pinned sources (vault `ebb88f4e…`, book `1ed60807…`,
  developer pay `04b3dd37…`, proposal `c1871389…`), compiled as Clarity 7 in Epoch 4.1: from Bitcoin block 979,500
  mainnet deploys every new contract as Clarity 7. The sources needed no change for it.
- `clarinet check` (Clarinet 4.3.0 or later): the four contracts compile as Clarity 7 against the live mainnet contracts.
- `npm run sim` (2026-12-31): 23 mainnet-fork runs, 1,843/1,844 checks (22 runs pass; the Zest leg fails
  on live pool liquidity, not on the sources) against the live Jing market v6-5
  and router v6-1, with expression and branch coverage from their traces (vault: every
  function-body line). [simulations/README-ccip028-simulations.md](simulations/README-ccip028-simulations.md)
  also lists what today's mainnet state means for keepers (Zest pool 3 still has no STX at the market price).
- `node deploy/check.mjs <DEPLOYER>`: the live preconditions (DAO threshold, approvers,
  sunset, Jing bytes) pass today.
