;; Title: CCD016 - MiamiCoin One-Way Swap Vault v2 (sBTC -> STX), keeperless
;; Version: 1.0.0
;; Summary: Converts the DAO's sBTC rewards to STX at an oracle-bound price; anyone
;; can drive it. Full description:
;; contracts/extensions/README-ccd016-swap-vault-v2.md
;;
;; Price: never from a caller. The Jing market verifies a signed Pyth Lazer update,
;; and its mid must be within dia-band-bps of DIA's STX/BTC rate (0 = off). The DAO's
;; emergency split prices from DIA, or from the RFQ's native price when DIA fails.
;;
;; Clock: funding starts a window of window-blocks when the vault is empty or has no
;; clock, when an elapsed window holds only dust, or when the new amount is at least
;; MIN_RESTART_SATS and at least what is held.
;;
;; Window open: jing-place rests the whole balance as an ask at mid +
;; maker-spread-bps, off below mid * (1 - leeway). Nothing sells under the mid.
;;
;; Window elapsed: jing-reclaim brings the ask home, and router-swap sells one chunk
;; (max-chunk-sats) per cooldown at mid * (1 - slippage) or better. A sandwich pays
;; the venue's fee twice, so it gains nothing while slippage <= 2 x fee (XYK and DLMM
;; 50 bps a side, Velar 30). The DAO also has jing-take, router-swap-split and
;; router-swap-split-dia.
;;
;; Exits: STX goes to the ccd015 book (fuel-fair-book, anyone), sBTC to the rewards
;; treasury (dao-recall-sbtc). The DAO's `sweep` sends both to the rewards treasury.
;; Vault and book are deployed from the same address, vault first.

;; TRAITS

(impl-trait 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.extension-trait.extension-trait)

;; CONSTANTS

;; error codes
(define-constant ERR_UNAUTHORIZED (err u16000))
(define-constant ERR_NO_FUNDS (err u16006))
(define-constant ERR_NO_BUDGET (err u16010))
(define-constant ERR_INVALID_PRICE (err u16013))
(define-constant ERR_WINDOW_CLOSED (err u16030))
(define-constant ERR_WINDOW_OPEN (err u16031))
(define-constant ERR_NO_CLOCK (err u16032))
(define-constant ERR_OUT_OF_RANGE (err u16033))
(define-constant ERR_NOTHING_RESTING (err u16034))
(define-constant ERR_ORACLE_DIA (err u16035))
(define-constant ERR_ORACLE_STALE (err u16036))
(define-constant ERR_ORACLE_DIVERGED (err u16037))
(define-constant ERR_NO_BLOCK_TIME (err u16038))
(define-constant ERR_CHUNK_TOO_BIG (err u16039))
(define-constant ERR_SPLIT_MISMATCH (err u16040))
(define-constant ERR_SOME_FUNDS (err u16043))
(define-constant ERR_COOLDOWN (err u16044))
(define-constant ERR_BELOW_FLOOR (err u16047))
(define-constant ERR_NOTHING_SOLD (err u16050))
(define-constant ERR_TOP_UP_TOO_SMALL (err u16051))
;; what a router sale may lose to rounding: 2 sats on each of 4 legs, and 2 on each
;; of up to 32 Zest bins. Also the dust line: so little cannot be sold, so it counts
;; as empty and joins the next batch.
(define-constant ROUTER_SLACK_SATS u72)
;; least a fund must bring to restart a window that still holds sBTC
(define-constant MIN_RESTART_SATS u500000)
;; least jing-place adds to an ask: each call can cost an oracle fee, so a top-up has
;; to bring more than that. The largest fee budget, 10 STX, was worth about 3,600 sats
;; in December 2026.
(define-constant MIN_TOP_UP_SATS u10000)
(define-constant ERR_UPDATE_REQUIRED (err u16045))
;; the update is older than the market's 30 s grace, which raises the rebate the
;; vault pays
(define-constant ERR_STALE_UPDATE (err u16048))
;; the market's taker rebate for a fresh update (TAKER_REBATE_BPS)
(define-constant JING_BASE_REBATE_BPS u20)

(define-constant PRICE_PRECISION u100000000)
(define-constant DECIMAL_FACTOR u100)
(define-constant BPS_PRECISION u10000)

(define-constant SBTC_TOKEN 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token)
(define-constant ASSET_SBTC "sbtc-token")

;; the only account sBTC is returned to
(define-constant REWARDS_TREASURY 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3)

;; where fuel-fair-book sends STX. Relative, so it is the book deployed from this
;; vault's address.
(define-constant STX_FAIR_BOOK .ccd015-redemption-book-mia-stx)

;; the Jing market: where the vault rests its ask, and its price oracle. The router
;; splits a sale across the market, Zest, Bitflow DLMM/XYK and Velar.
(define-constant JING_MARKET 'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5)
(define-constant JING_ROUTER 'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.swap-router-sbtc-stx-jing-v6-1)
(define-constant WSTX_TOKEN 'SM1793C4R5PZ4NS4VQ4WMP7SKKYVH8JZEWSZ9HCCR.token-stx-v-1-2)
(define-constant ASSET_WSTX "wstx")

;; limits for the DAO's settings
(define-constant MAX_WINDOW_BLOCKS u1008) ;; one week: rewards land weekly, a batch must clear before the next
(define-constant MAX_LEEWAY_BPS u1000) ;; 10% under the mid
(define-constant MAX_SLIPPAGE_BPS u1000) ;; -10%
(define-constant MAX_DIA_BAND_BPS u5000) ;; 50%
(define-constant MAX_CHUNK_SATS u100000000) ;; 1 BTC

(define-constant MAX_COOLDOWN_BLOCKS u144) ;; one day
;; Velar's own floor: twice its 30 bps fee
(define-constant VELAR_SLIPPAGE_BPS u60)
;; DIA updates every 10 to 50 minutes
(define-constant MAX_DIA_AGE u7200) ;; in seconds

;; DATA VARS

(define-constant MAX_NO_PYTH_SLIPPAGE_BPS u5000)
;; how far below DIA the emergency split may sell
(define-data-var no-pyth-slippage-bps uint u1000)

;; uSTX the vault may pay per price check, and keeps back from fuel-fair-book for it.
;; jing-take and the router sales check twice: set at least 2 x the fee. u0 while the
;; fee is u0.
(define-constant MAX_PYTH_FEE_BUDGET u10000000)
(define-data-var pyth-fee-budget uint u0)

(define-constant MAX_MAKER_SPREAD_BPS u50)

;; spread of the ask over mid; at 0 it would cross a spread-0 bid and be refunded
(define-data-var maker-spread-bps uint u1)

;; length of the window, in burn blocks
(define-data-var window-blocks uint u288)
;; how far below mid the resting ask stays on
(define-data-var leeway-bps uint u500)
;; how far below mid a sale may go once the window has elapsed
(define-data-var slippage-bps uint u100)
;; largest single router-swap, in sats: too small for a sandwich to earn back its
;; fees
(define-data-var max-chunk-sats uint u1000000)
;; how far the Pyth mid may be from DIA's rate; 0 = no check
(define-data-var dia-band-bps uint u1000)
;; least burn blocks between two router sales, so pools can recover in between;
;; 0 = off
(define-data-var router-cooldown-blocks uint u1)
(define-data-var last-router-swap uint u0)
;; burn height the current batch opened at; none while the vault is empty. Only
;; fund-from-treasury sets it. An exit that empties the vault or close-batch clears it.
(define-data-var batch-start (optional uint) none)

;; PUBLIC FUNCTIONS

(define-public (is-dao-or-extension)
  (ok (asserts!
    (or
      (is-eq tx-sender 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao)
      (contract-call? 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao
        is-extension contract-caller
      )
    )
    ERR_UNAUTHORIZED
  ))
)

(define-public (callback
    (sender principal)
    (memo (buff 34))
  )
  (ok true)
)

;; --- DAO configuration -----------------------------------------------------

(define-public (set-no-pyth-slippage-bps (bps uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (<= bps MAX_NO_PYTH_SLIPPAGE_BPS) ERR_OUT_OF_RANGE)
    (var-set no-pyth-slippage-bps bps)
    (print {
      notification: "set-no-pyth-slippage-bps",
      payload: { value: bps },
    })
    (ok true)
  )
)

(define-public (set-pyth-fee-budget (ustx uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (<= ustx MAX_PYTH_FEE_BUDGET) ERR_OUT_OF_RANGE)
    (var-set pyth-fee-budget ustx)
    (print {
      notification: "set-pyth-fee-budget",
      payload: { value: ustx },
    })
    (ok true)
  )
)

(define-public (set-maker-spread-bps (bps uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (<= bps MAX_MAKER_SPREAD_BPS) ERR_OUT_OF_RANGE)
    (var-set maker-spread-bps bps)
    (print {
      notification: "set-maker-spread-bps",
      payload: { value: bps },
    })
    (ok true)
  )
)

(define-public (set-window-blocks (blocks uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (<= blocks MAX_WINDOW_BLOCKS) ERR_OUT_OF_RANGE)
    (ok (var-set window-blocks blocks))
  )
)

(define-public (set-leeway-bps (bps uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (<= bps MAX_LEEWAY_BPS) ERR_OUT_OF_RANGE)
    (ok (var-set leeway-bps bps))
  )
)

(define-public (set-slippage-bps (bps uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (<= bps MAX_SLIPPAGE_BPS) ERR_OUT_OF_RANGE)
    (ok (var-set slippage-bps bps))
  )
)

(define-public (set-max-chunk-sats (sats uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (and (> sats u0) (<= sats MAX_CHUNK_SATS)) ERR_OUT_OF_RANGE)
    (ok (var-set max-chunk-sats sats))
  )
)

(define-public (set-dia-band-bps (bps uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (<= bps MAX_DIA_BAND_BPS) ERR_OUT_OF_RANGE)
    (ok (var-set dia-band-bps bps))
  )
)

(define-public (set-router-cooldown (blocks uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (<= blocks MAX_COOLDOWN_BLOCKS) ERR_OUT_OF_RANGE)
    (ok (var-set router-cooldown-blocks blocks))
  )
)

;; Return the vault's whole sBTC balance to the rewards treasury. `dao-reclaim` first
;; brings home what is on the market.
(define-public (dao-recall-sbtc)
  (let ((balance (unwrap-panic (contract-call? SBTC_TOKEN get-balance current-contract))))
    (try! (is-dao-or-extension))
    (asserts! (> balance u0) ERR_NO_FUNDS)
    (try! (as-contract? ((with-ft SBTC_TOKEN ASSET_SBTC balance))
      (try! (contract-call? SBTC_TOKEN transfer balance current-contract
        REWARDS_TREASURY none
      ))
    ))
    (close-if-empty)
    (ok (print {
      notification: "dao-recall-sbtc",
      payload: { amount: balance },
    }))
  )
)

(define-public (dao-reclaim (update (optional (buff 8192))))
  (begin
    (try! (is-dao-or-extension))
    (reclaim-core)
  )
)

;; --- funding (the pipe from the rewards treasury) ---------------------------

;; Pull in the rewards treasury's whole sBTC balance. Anyone. The vault must be an
;; extension and the treasury must allow sBTC (both set by the activation proposal).
(define-public (fund-from-treasury)
  (let (
      (amount (unwrap! (contract-call? SBTC_TOKEN get-balance REWARDS_TREASURY)
        ERR_NO_BUDGET
      ))
      ;; read before the pull: a tiny fund must not restart a window that holds real
      ;; sBTC, and a real one must not join a window that dust opened
      (can-open-window (or
        (is-empty)
        (is-none (var-get batch-start))
        (restarts-window amount)
      ))
    )
    (asserts! (> amount u0) ERR_NO_BUDGET)
    (try! (contract-call? REWARDS_TREASURY withdraw-ft
      'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token amount
      current-contract
    ))
    (and can-open-window (open-window))
    (ok (print {
      notification: "fund-from-treasury",
      payload: {
        amount: amount,
        opened: can-open-window,
        batch-start: (var-get batch-start),
      },
    }))
  )
)

;; what the vault has on the market: resting, parked and pending
(define-private (market-total)
  (let ((cycle (contract-call? JING_MARKET get-current-cycle)))
    (+ (contract-call? JING_MARKET get-token-x-deposit cycle current-contract)
      (contract-call? JING_MARKET get-token-x-parked current-contract)
      (default-to u0
        (get amount
          (contract-call? JING_MARKET get-token-x-pending-deposit
            current-contract
          ))
      ))
  )
)

;; true if an elapsed window holds only dust, or the new amount is at least
;; MIN_RESTART_SATS and at least what is held
(define-private (restarts-window (amount uint))
  (let (
      (elapsed (window-elapsed))
      (big (>= amount MIN_RESTART_SATS))
    )
    (and
      (or elapsed big)
      (let ((held (+ (sbtc-balance) (market-total))))
        (or
          (and elapsed (<= held ROUTER_SLACK_SATS))
          (and big (>= amount held))
        )
      )
    )
  )
)

;; Clear the clock of an empty vault, so the next funding opens a fresh window. Needed
;; when the market sold everything and no exit was called. Anyone. Dust on the market
;; is taken home first.
(define-public (close-batch)
  (let ((on-market (market-total)))
    (and
      (> on-market u0)
      (<= (+ on-market (sbtc-balance)) ROUTER_SLACK_SATS)
      (is-ok (reclaim-core))
    )
    (asserts! (is-empty) ERR_SOME_FUNDS)
    (asserts! (is-some (var-get batch-start)) ERR_NO_CLOCK)
    (var-set batch-start none)
    (ok (print {
      notification: "close-batch",
      payload: { burn-height: burn-block-height },
    }))
  )
)

;; --- exits (destinations hard-wired) ---------------------------------------

;; Send the vault's STX to the book, except pyth-fee-budget uSTX for the oracle fee.
;; Anyone.
(define-public (fuel-fair-book)
  (let (
      (balance (stx-get-balance current-contract))
      (reserve (var-get pyth-fee-budget))
      (amount (if (> balance reserve)
        (- balance reserve)
        u0
      ))
    )
    (asserts! (> amount u0) ERR_NO_FUNDS)
    (try! (as-contract? ((with-stx amount))
      (try! (stx-transfer? amount current-contract STX_FAIR_BOOK))
    ))
    ;; the market may have sold everything without an exit call; without a batch
    ;; there is nothing to close, so skip the market calls
    (and (is-some (var-get batch-start)) (close-if-empty))
    (ok (print {
      notification: "fuel-fair-book",
      payload: {
        amount: amount,
        book: STX_FAIR_BOOK,
      },
    }))
  )
)

;; --- patience phase: Jing maker-first (window open) -------------------------

;; Rest the whole sBTC balance on the Jing market at mid + spread, off while the mid is
;; under the current mid * (1 - leeway). Anyone. While bids rest, the market holds it as
;; pending until a later update settles it. Adds to a resting or parked ask and renews
;; its floor. Less than MIN_TOP_UP_SATS is not added: it waits for more sBTC or for the
;; end of the window.
(define-public (jing-place (update (buff 8192)))
  (let (
      (floor (ask-of (try! (vault-mid update (var-get pyth-fee-budget)))))
      ;; always all of it: the caller only chooses when
      (amount (sbtc-balance))
    )
    (asserts! (window-open) ERR_WINDOW_CLOSED)
    (try! (check-amount amount amount))
    (asserts! (or (>= amount MIN_TOP_UP_SATS) (is-eq (market-total) u0))
      ERR_TOP_UP_TOO_SMALL
    )
    (try! (as-contract? ((with-ft SBTC_TOKEN ASSET_SBTC amount))
      (try! (contract-call? JING_MARKET deposit-token-x amount floor
        (some (var-get maker-spread-bps)) SBTC_TOKEN ASSET_SBTC
      ))
    ))
    (ok (print {
      notification: "jing-place",
      payload: {
        amount: amount,
        floor: floor,
      },
    }))
  )
)

;; Set the floor of a resting or parked ask from a fresh mid, when the mid has fallen
;; under it: mid * (1 - leeway) in the window, mid * (1 - slippage) after. DAO only.
(define-public (jing-refloor (update (buff 8192)))
  (let (
      (floor (phase-limit (try! (vault-mid update (var-get pyth-fee-budget)))))
      (cycle (contract-call? JING_MARKET get-current-cycle))
      (resting (+ (contract-call? JING_MARKET get-token-x-deposit cycle current-contract)
        (contract-call? JING_MARKET get-token-x-parked current-contract)
      ))
    )
    (try! (is-dao-or-extension))
    (asserts! (> resting u0) ERR_NOTHING_RESTING)
    (try! (as-contract? ()
      (try! (contract-call? JING_MARKET set-token-x-limit floor
        (some (var-get maker-spread-bps))
      ))
    ))
    (ok (print {
      notification: "jing-refloor",
      payload: {
        resting: resting,
        floor: floor,
      },
    }))
  )
)

;; Sell to the Jing market's bids, all or nothing, at mid * (1 - slippage) or better.
;; DAO only, window elapsed. No chunk cap. The market refuses while the vault has an ask
;; there (u1018): reclaim first.
(define-public (jing-take
    (requested uint)
    (update (buff 8192))
  )
  (let (
      (balance (sbtc-balance))
      (amount (sweep-amount requested balance))
      (budget (var-get pyth-fee-budget))
      (limit (floor-of (try! (vault-mid update budget))))
    )
    (try! (is-dao-or-extension))
    (asserts! (window-elapsed) ERR_WINDOW_OPEN)
    (try! (check-amount amount balance))
    (let ((result (try! (as-contract? ((with-ft SBTC_TOKEN ASSET_SBTC amount) (with-stx budget))
        (try! (contract-call? JING_MARKET swap amount limit update SBTC_TOKEN
          ASSET_SBTC WSTX_TOKEN ASSET_WSTX true
        ))
      ))))
      (close-if-empty)
      (ok (print {
        notification: "jing-take",
        payload: {
          amount: amount,
          limit-price: limit,
          out: (get token-y-received result),
        },
      }))
    )
  )
)

;; --- liquidation phase: reclaim + any venue at the floor (window elapsed) ----

;; Bring all sBTC on the market home. Anyone once the window elapsed; the DAO any time
;; with `dao-reclaim`. `update` is not used.
(define-public (jing-reclaim (update (optional (buff 8192))))
  (begin
    (asserts! (window-elapsed) ERR_WINDOW_OPEN)
    (reclaim-core)
  )
)

;; Sell one chunk through the router at the floor or better. Anyone, window elapsed.
;; What no venue takes stays in the vault.
(define-public (router-swap (update (buff 8192)))
  (let (
      ;; never a caller-chosen amount: a tiny one would use up the cooldown
      (balance (sbtc-balance))
      (amount (chunk-amount balance))
      (budget (var-get pyth-fee-budget))
      (mid (try! (vault-mid update budget)))
      (limit (floor-of mid))
      (mins (contract-call? JING_MARKET get-min-deposits))
    )
    (asserts! (window-elapsed) ERR_WINDOW_OPEN)
    (asserts!
      (<= (contract-call? JING_MARKET get-taker-rebate-bps-for update)
        JING_BASE_REBATE_BPS
      )
      ERR_STALE_UPDATE
    )
    (try! (check-amount amount balance))
    (try! (cooldown-tick))
    (let ((result (try! (as-contract?
        ;; the router sells the market's refunds again: the unfilled rest (under min-x)
        ;; and the rebate on it (at most 0.7% of min-x and 51 sats). 2 x min-x covers
        ;; both.
        (
          (with-ft SBTC_TOKEN ASSET_SBTC (+ amount (* u2 (get min-token-x mins))))
          (with-stx budget)
        )
        (try! (contract-call? JING_ROUTER smart-swap-sbtc-for-stx amount limit
          (some update) mid u0
        ))
      ))))
      ;; part may stay unsold, so check the floor on what sold
      (let ((sold (- amount (get unsold result))))
        (asserts! (> sold ROUTER_SLACK_SATS) ERR_BELOW_FLOOR)
        (asserts!
          (>= (get out result) (floor-out (- sold ROUTER_SLACK_SATS) limit))
          ERR_BELOW_FLOOR
        )
      )
      (close-if-empty)
      (ok (print {
        notification: "router-swap",
        payload: {
          amount: amount,
          limit-price: limit,
          mid: mid,
          out: (get out result),
          unsold: (get unsold result),
        },
      }))
    )
  )
)

;; The Zest leg of a split. The price is Zest's "no limit"; the floor is
;; amm-mins.zest. No sBTC and no ticks skip the leg.
(define-private (zest-route (ticks (list 32 int)))
  {
    ticks: ticks,
    price: u295147905179352825856000000000000000000,
  }
)

;; router-swap with a split the DAO chooses (jing u0 while the vault has an ask on the
;; market). Each leg has its own floor from the oracle.
(define-public (router-swap-split
    (amount uint)
    (jing uint)
    (zest uint)
    (zest-ticks (list 32 int))
    (dlmm uint)
    (xyk uint)
    (velar uint)
    (update (buff 8192))
    (fallback (optional uint))
  )
  ;; guards first: the floors below multiply the legs by the price. Legs that add up
  ;; past the largest uint abort the call.
  (begin
    (try! (is-dao-or-extension))
    (asserts! (is-eq amount (+ jing zest dlmm xyk velar)) ERR_SPLIT_MISMATCH)
    (asserts! (window-elapsed) ERR_WINDOW_OPEN)
    (asserts! (<= amount (var-get max-chunk-sats)) ERR_CHUNK_TOO_BIG)
    (try! (check-amount amount (sbtc-balance)))
    (try! (cooldown-tick))
    (let (
        (budget (var-get pyth-fee-budget))
        (mid (try! (vault-mid update budget)))
        (limit (floor-of mid))
        (velar-limit (/ (* mid (- BPS_PRECISION VELAR_SLIPPAGE_BPS)) BPS_PRECISION))
        (mins {
          zest: (floor-out zest limit),
          dlmm: (floor-out dlmm limit),
          xyk: (floor-out xyk limit),
          velar: (floor-out velar velar-limit),
        })
        (market-mins (contract-call? JING_MARKET get-min-deposits))
      )
      (let ((result (try! (as-contract?
          ;; with a fallback, the router sells the market's refund again: 2 x min-x
          ;; covers it (see router-swap)
          ((with-ft SBTC_TOKEN ASSET_SBTC
            (+ amount (* u2 (get min-token-x market-mins)))
          ) (with-stx budget))
          (try! (contract-call? JING_ROUTER swap-sbtc-for-stx amount jing limit
            (some update) fallback {
            zest: zest,
            dlmm: dlmm,
            xyk: xyk,
            velar: velar,
          }
            mins
            (+ (floor-out (+ dlmm xyk) limit) (floor-out velar velar-limit))
            (zest-route zest-ticks)
          ))
        ))))
        ;; part may stay unsold, so check the floor on what sold. Selling nothing
        ;; fails, so it does not use up the cooldown.
        (asserts! (> (- amount (get unsold result)) u0) ERR_NOTHING_SOLD)
        (asserts!
          (>= (get out result)
            (+ (floor-out (- (+ jing zest dlmm xyk) (get unsold result)) limit)
              (floor-out velar velar-limit)
            ))
          ERR_BELOW_FLOOR
        )
        (close-if-empty)
        (ok (print {
          notification: "router-swap-split",
          payload: {
            amount: amount,
            jing: jing,
            zest: zest,
            dlmm: dlmm,
            xyk: xyk,
            velar: velar,
            limit-price: limit,
            velar-limit: velar-limit,
            mid: mid,
            out: (get out result),
            unsold: (get unsold result),
          },
        }))
      )
    )
  )
)

;; Emergency split without Pyth and without the Jing market. DAO only.
(define-public (router-swap-split-dia
    (amount uint)
    (zest uint)
    (zest-ticks (list 32 int))
    (dlmm uint)
    (xyk uint)
    (velar uint)
    (fallback (optional uint))
  )
  (begin
    (try! (is-dao-or-extension))
    (asserts! (is-eq amount (+ zest dlmm xyk velar)) ERR_SPLIT_MISMATCH)
    (asserts! (window-elapsed) ERR_WINDOW_OPEN)
    (asserts! (<= amount (var-get max-chunk-sats)) ERR_CHUNK_TOO_BIG)
    (try! (check-amount amount (sbtc-balance)))
    (try! (cooldown-tick))
    (let ((price (try! (get-no-pyth-price))))
      (let (
          (limit (get limit price))
          (mins {
            zest: (floor-out zest limit),
            dlmm: (floor-out dlmm limit),
            xyk: (floor-out xyk limit),
            velar: (floor-out velar limit),
          })
        )
        (let ((result (try! (as-contract? ((with-ft SBTC_TOKEN ASSET_SBTC amount))
            (try! (contract-call? JING_ROUTER swap-sbtc-for-stx amount u0 limit none
              fallback {
              zest: zest,
              dlmm: dlmm,
              xyk: xyk,
              velar: velar,
            }
              mins (floor-out (- amount zest) limit) (zest-route zest-ticks)
            ))
          ))))
          ;; part may stay unsold, so check the floor on what sold
          (asserts! (> (- amount (get unsold result)) u0) ERR_NOTHING_SOLD)
          (asserts!
            (>= (get out result) (floor-out (- amount (get unsold result)) limit))
            ERR_BELOW_FLOOR
          )
          (close-if-empty)
          (ok (print {
            notification: "router-swap-split-dia",
            payload: {
              amount: amount,
              zest: zest,
              dlmm: dlmm,
              xyk: xyk,
              velar: velar,
              mid: (get mid price),
              limit-price: limit,
              price-source: (get source price),
              dia-error: (get dia-error price),
              out: (get out result),
              unsold: (get unsold result),
            },
          }))
        )
      )
    )
  )
)

;; READ ONLY FUNCTIONS

(define-read-only (get-config)
  {
    window-blocks: (var-get window-blocks),
    leeway-bps: (var-get leeway-bps),
    slippage-bps: (var-get slippage-bps),
    no-pyth-slippage-bps: (var-get no-pyth-slippage-bps),
    pyth-fee-budget: (var-get pyth-fee-budget),
    maker-spread-bps: (var-get maker-spread-bps),
    dia-band-bps: (var-get dia-band-bps),
    max-chunk-sats: (var-get max-chunk-sats),
    router-cooldown-blocks: (var-get router-cooldown-blocks),
    last-router-swap: (var-get last-router-swap),
    jing-market: JING_MARKET,
    jing-router: JING_ROUTER,
    stx-destination: STX_FAIR_BOOK,
  }
)

(define-read-only (get-clock)
  (let ((start (var-get batch-start)))
    {
      batch-start: start,
      window-ends: (match start
        s (some (+ s (var-get window-blocks)))
        none
      ),
      window-open: (window-open),
      window-elapsed: (window-elapsed),
      burn-height: burn-block-height,
    }
  )
)

;; Read-only code needs literal principals: a call through a constant is refused.
(define-read-only (get-status)
  (let ((cycle (contract-call?
      'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5
      get-current-cycle
    )))
    {
      sbtc-balance: (sbtc-balance),
      stx-balance: (stx-get-balance current-contract),
      jing-resting: (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5
        get-token-x-deposit cycle current-contract
      ),
      jing-parked: (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5
        get-token-x-parked current-contract
      ),
      jing-escrowed: (default-to u0
        (get amount
          (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5
            get-token-x-pending-deposit current-contract
          ))
      ),
      empty: (is-empty),
      ;; waiting in the rewards treasury for fund-from-treasury
      pending-treasury-sats: (unwrap-panic (contract-call? 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token
        get-balance REWARDS_TREASURY
      )),
    }
  )
)

;; No more than dust in the wallet and nothing on the market.
(define-read-only (is-empty)
  ;; the wallet first: with sBTC there, the market calls are skipped
  (and
    (<= (sbtc-balance) ROUTER_SLACK_SATS)
    (let ((cycle (contract-call?
        'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5
        get-current-cycle
      )))
      (and
        (is-eq
          (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5
            get-token-x-deposit cycle current-contract
          )
          u0
        )
        (is-eq
          (contract-call?
            'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5
            get-token-x-parked current-contract
          )
          u0
        )
        (is-none (contract-call?
          'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5
          get-token-x-pending-deposit current-contract
        ))
      )
    )
  )
)

;; Price and floor of the emergency split: DIA less no-pyth-slippage-bps, or half the
;; RFQ's native price when DIA fails.
(define-read-only (get-no-pyth-price)
  (match (get-dia-price)
    mid (let ((limit (/ (* mid (- BPS_PRECISION (var-get no-pyth-slippage-bps))) BPS_PRECISION)))
      (asserts! (> limit u0) ERR_INVALID_PRICE)
      (ok {
        mid: mid,
        limit: limit,
        source: "dia",
        dia-error: none,
      })
    )
    dia-error (let (
        (mid (try! (contract-call?
          'SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.rfq-sbtc-stx-jing-v2-3
          get-native-price
        )))
        (limit (/ mid u2))
      )
      (asserts! (> limit u0) ERR_INVALID_PRICE)
      (ok {
        mid: mid,
        limit: limit,
        source: "native",
        dia-error: (some dia-error),
      })
    )
  )
)

(define-read-only (get-dia-value (key (string-ascii 32)))
  (let (
      (res (unwrap!
        (contract-call? 'SP1G48FZ4Y7JY8G2Z0N51QTCYGBQ6F4J43J77BQC0.dia-oracle
          get-value key
        )
        ERR_ORACLE_DIA
      ))
      ;; the previous block's time: the current one is not known yet
      (last-time (unwrap! (get-stacks-block-info? time (- stacks-block-height u1))
        ERR_NO_BLOCK_TIME
      ))
      (ts (/ (get timestamp res) u1000))
      (v (get value res))
    )
    (asserts! (> v u0) ERR_INVALID_PRICE)
    (asserts! (>= (+ ts MAX_DIA_AGE) last-time) ERR_ORACLE_STALE)
    (ok v)
  )
)

;; DIA's STX/BTC rate in the market's unit, uSTX per sat * 1e10:
;; BTC_USD * 1e8 / STX_USD.
(define-read-only (get-dia-price)
  (let (
      (stx-usd (try! (get-dia-value "STX/USD")))
      (btc-usd (try! (get-dia-value "BTC/USD")))
      (price (/ (* btc-usd PRICE_PRECISION) stx-usd))
    )
    (asserts! (> price u0) ERR_INVALID_PRICE)
    (ok price)
  )
)

(define-read-only (window-open)
  (match (var-get batch-start)
    s (< burn-block-height (+ s (var-get window-blocks)))
    false
  )
)

(define-read-only (window-elapsed)
  (match (var-get batch-start)
    s (>= burn-block-height (+ s (var-get window-blocks)))
    false
  )
)

;; PRIVATE FUNCTIONS

;; What jing-take sells: the whole balance if it fits in one chunk, so no remainder
;; keeps the batch open, else the requested amount.
(define-private (sweep-amount
    (amount uint)
    (balance uint)
  )
  (if (<= balance (var-get max-chunk-sats))
    balance
    amount
  )
)

;; what router-swap sells: the whole balance, or one chunk if that is less
(define-private (chunk-amount (balance uint))
  (let ((chunk (var-get max-chunk-sats)))
    (if (<= balance chunk)
      balance
      chunk
    )
  )
)

;; Send all sBTC and STX in the vault to the rewards treasury, to empty a retired vault.
;; DAO only.
(define-public (sweep)
  (let (
      (sbtc (sbtc-balance))
      (stx (stx-get-balance current-contract))
    )
    (try! (is-dao-or-extension))
    (and
      (> sbtc u0)
      (try! (as-contract? ((with-ft SBTC_TOKEN ASSET_SBTC sbtc))
        (try! (contract-call? SBTC_TOKEN transfer sbtc current-contract
          REWARDS_TREASURY none
        ))
      ))
    )
    (and
      (> stx u0)
      (try! (as-contract? ((with-stx stx))
        (try! (stx-transfer? stx current-contract REWARDS_TREASURY))
      ))
    )
    (ok (print {
      notification: "sweep",
      payload: {
        recipient: REWARDS_TREASURY,
        sbtc: sbtc,
        stx: stx,
      },
    }))
  )
)

(define-private (sbtc-balance)
  (unwrap-panic (contract-call? 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token
    get-balance current-contract
  ))
)

;; start the clock of a batch
(define-private (open-window)
  (var-set batch-start (some burn-block-height))
)

;; after an exit: an empty vault has no clock
(define-private (close-if-empty)
  (and (is-empty) (var-set batch-start none))
)

;; The market's verified mid, within the DIA band. Called only through vault-mid, so
;; the vault pays the oracle fee.
(define-private (current-mid (update (buff 8192)))
  (let (
      (mid (try! (contract-call? JING_MARKET refresh-mid update)))
      (band (var-get dia-band-bps))
    )
    (asserts! (> mid u0) ERR_INVALID_PRICE)
    (if (> band u0)
      (let ((dia (try! (get-dia-price))))
        (asserts! (>= (* mid BPS_PRECISION) (* dia (- BPS_PRECISION band)))
          ERR_ORACLE_DIVERGED
        )
        (asserts! (<= (* mid BPS_PRECISION) (* dia (+ BPS_PRECISION band)))
          ERR_ORACLE_DIVERGED
        )
        (ok mid)
      )
      (ok mid)
    )
  )
)

;; current-mid, paid by the vault: up to `budget` uSTX, more fails with (err u0)
(define-private (vault-mid
    (update (buff 8192))
    (budget uint)
  )
  (as-contract? ((with-stx budget)) (try! (current-mid update)))
)

(define-private (ask-of (mid uint))
  (/ (* mid (- BPS_PRECISION (var-get leeway-bps))) BPS_PRECISION)
)

(define-private (floor-of (mid uint))
  (/ (* mid (- BPS_PRECISION (var-get slippage-bps))) BPS_PRECISION)
)

(define-private (phase-limit (mid uint))
  (if (window-open)
    (ask-of mid)
    (floor-of mid)
  )
)

;; least uSTX for `amount` sats at `limit`
(define-private (floor-out
    (amount uint)
    (limit uint)
  )
  (/ (* amount limit) (* PRICE_PRECISION DECIMAL_FACTOR))
)

;; one router sale per cooldown
(define-private (cooldown-tick)
  (begin
    (asserts!
      (>= burn-block-height
        (+ (var-get last-router-swap) (var-get router-cooldown-blocks))
      )
      ERR_COOLDOWN
    )
    (ok (var-set last-router-swap burn-block-height))
  )
)

(define-private (check-amount
    (amount uint)
    (balance uint)
  )
  (begin
    (asserts! (> amount u0) ERR_NO_FUNDS)
    (asserts! (<= amount balance) ERR_NO_FUNDS)
    (ok true)
  )
)

(define-private (reclaim-core)
  (let (
      (cycle (contract-call? JING_MARKET get-current-cycle))
      (resting (contract-call? JING_MARKET get-token-x-deposit cycle current-contract))
      (parked (contract-call? JING_MARKET get-token-x-parked current-contract))
      (escrowed (default-to u0
        (get amount
          (contract-call? JING_MARKET get-token-x-pending-deposit
            current-contract
          ))
      ))
    )
    ;; returns pending, resting and parked sBTC in one call; needs no oracle
    (if (or
        (> escrowed u0)
        (> resting u0)
        (> parked u0)
      )
      (let ((refunded (try! (as-contract? ()
          (try! (contract-call? JING_MARKET cancel-token-x-deposit SBTC_TOKEN
            ASSET_SBTC
          ))
        ))))
        (ok (print {
          notification: "jing-reclaim",
          payload: { amount: refunded },
        }))
      )
      (ok (print {
        notification: "jing-reclaim",
        payload: { amount: u0 },
      }))
    )
  )
)
