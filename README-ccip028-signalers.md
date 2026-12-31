# CCIP-028 for signalers

**[See the outcome on stxer](https://stxer.xyz/simulations/mainnet/6a8b90a663e838d265975b515b1c5450)**: a copy of mainnet
(block 9,871,893, 2026-12-31) on which three approvers signal and the first week plays out. It calls the deployed
contracts and patches nothing. No real signal was given and no real funds moved.

## The call to sign

```text
contract: SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd001-direct-execute
function: direct-execute
argument: SP28C2FPGX6QXP828163SCNH67965APA2GATSHM1A.ccip028-activate-mia-fair-redemption
```

- **Check that the argument starts with `SP28C2…`.** An older version at `SP287ZS…` has the same contract names and must not be signed.
  A signal for it does not count for this one.
- The third signal runs the proposal. A signal can't be taken back.
- The third signal has to come before about 14 March 2027, when Direct Execute ends.

## What the simulation shows

| Step | Result |
| --- | --- |
| Third signal | The vault is enabled and the book opens at a par of 2,042.49 STX per 1M MIA. The old burn-to-exit and the earlier deployment are off. No funds move. |
| Three example holders offer 10M MIA each | At 60%, 75% and 90% of par |
| `forward-rewards`, `fund-from-treasury` | The 1.0738 sBTC of staking rewards goes to the treasury and into the vault |
| `jing-place`, and an example buyer | The vault sells the sBTC on Jing at the oracle price + 0.01%, for 297,556 STX |
| One week later, `clear` | The book buys all 30M MIA for 55,147 STX. All three sellers get the same price: 90% of par |
| The MIA it bought | The first 20M go to the developer pay, locked until about mid-June 2027. The other 10M are burned |
| `claim-for` | Each seller has 18,382.40 STX |
| Left in the book | 242,408 STX, for the auctions of the next weeks |

Anyone can make the calls after the third signal. They need no approver.

**Real in this run:** the contracts, the approvers, the sBTC rewards, the prices and the STX behind par.
**Assumed:** the three sellers, their amounts and prices, and one buyer who takes all the sBTC at once. On mainnet the
sale depends on the market. After two days the vault can also sell in steps of 0.01 sBTC, at most 1% under the oracle price.
If holders offer more MIA than the STX can buy, the cheapest offers are bought first.

## The deployed contracts

Deployed in Stacks block 9,871,847. The code on chain equals this repository's and the hashes in the CCIP
(`node deploy/check.mjs SP28C2FPGX6QXP828163SCNH67965APA2GATSHM1A` checks it).

| Contract | SHA-256 | Transaction |
| --- | --- | --- |
| `ccd015-dev-pay-mia` | `04b3dd3733f798ffb6542d36fe214735a7c51665ecd2440ad3c43e92c5cf5fc2` | [0x2dbeb4d8…](https://explorer.hiro.so/txid/0x2dbeb4d80adcdeaf3a71f5cd408ea08fe9f77a450a1a9e179896532e896d0b89?chain=mainnet) |
| `ccd016-swap-vault-mia-v2` | `ebb88f4e2d65d57b3ff7d26ed219426a1908c098950713c42014d1c658d4050c` | [0xad1a9798…](https://explorer.hiro.so/txid/0xad1a9798899c65ed13e29471e7732b7def3d5c71f1e1d44beb30bfd2f3cc40bb?chain=mainnet) |
| `ccd015-redemption-book-mia-stx` | `1ed608076ed17a8830e1b498451b13521fef487590e41e665b480badfcaea094` | [0x71ba0ce3…](https://explorer.hiro.so/txid/0x71ba0ce3ef3ac5fb669645ed776d540e7671a8172b64d44f6934e41648f10c36?chain=mainnet) |
| `ccip028-activate-mia-fair-redemption` | `c18713895a5a14ca12e34c3c058ed6015fff09583b832dbdcf102143dc85f72e` | [0x4a4065e3…](https://explorer.hiro.so/txid/0x4a4065e3a33f7125f1ab4608dc2313a1e69914fb8391175b1a50a57c6055c575?chain=mainnet) |

To run it again, with today's state: `npm ci && node simulations/stxer-ccip028-deployed.mjs` (until the real activation).
