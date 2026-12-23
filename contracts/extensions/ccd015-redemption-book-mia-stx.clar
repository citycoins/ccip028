;; Title: CCD015 - MiamiCoin Redemption Book, STX-denominated (MIA)
;; Version: 3.0.0 (pool book, prototype)
;; Summary: STX from the ccd016 vault buys MIA at or below par once per epoch,
;; in one batch at one uniform price; the MIA bought is burned, except the
;; first 20M MIA, which go to the developer-pay contract. Sellers join
;; price pools with no capacity limit, so nobody can be evicted or crowded
;; out. Spec: SPEC-ccd015-pool-book.md.
;;
;; Pools: POOL_COUNT price steps relative to par. Pool t asks
;;   par * (BPS - t * STEP_BPS) / BPS
;; (pool 0 = par, pool 49 = 51% of par). Any number of sellers share a pool;
;; their MIA is filled pro-rata by size.
;;
;; Epoch (burn blocks): the first update-par opens epoch 1, closing
;; EPOCH_LENGTH later. In the last FREEZE_LENGTH blocks before the close (and
;; after it, until `clear`), MIA can still be deposited and moved to a cheaper
;; pool, but not withdrawn or moved to a more expensive pool: what is in the
;; pools when the freeze starts is committed to the auction.
;;
;; Clearing (anyone, once per epoch, after the close): the budget is the
;; book's STX minus what sellers have not claimed yet. Pools fill cheapest
;; first; the clearing pool is the most expensive one reached, and it may fill
;; partly (pro-rata). Every filled seller is paid the clearing pool's price, so
;; asking your real minimum is the best strategy and the timing of a deposit
;; does not matter. Proceeds are credited to the pools; sellers claim them.
;;
;; Accounting per pool (the Liquity stability-pool product/sum scheme): P
;; tracks the fraction of a deposit still unsold, S the STX earned per unit,
;; both scaled. A full fill starts a new generation; P is rescaled by
;; SCALE_FACTOR when it gets small. P rounds down, so a fill leaves a little MIA
;; that no seller owns: it is taken out of the pool and burned by the same
;; clear. What stays is crumbs: each position is rounded down on its own, and the
;; pool cannot know the sum, so it keeps the most they can add up to. That leaves
;; at most 1 micro-MIA per fill, less than 1 each time a seller's position is
;; settled after a fill, and under 1e-9 of a position two rescales old (it counts
;; as 0). To add up to the 1 MIA a clear skips takes about a million roundings, or
;; about 1 billion MIA in such old positions, in one pool that never runs out of
;; sellers. Offering 1 MIA in that pool has the same effect, so nobody gains by it.
;;
;; Par (T = treasury STX, S = combined MIA supply) and the burn:
;;   par_before = T / S, par_after = T / (S - burned)

;; TRAITS

;; Every principal is a fully qualified mainnet address, except the developer-pay
;; contract, which is deployed alongside the book from the same address.

(impl-trait 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.extension-trait.extension-trait)

;; CONSTANTS

;; error codes
(define-constant ERR_UNAUTHORIZED (err u15000))
(define-constant ERR_INVALID_AMOUNT (err u15001))
(define-constant ERR_NO_POSITION (err u15002))
(define-constant ERR_BELOW_MIN_DEPOSIT (err u15005))
(define-constant ERR_PAUSED (err u15007))
(define-constant ERR_NO_BUDGET (err u15010))
(define-constant ERR_PAR_NOT_SET (err u15011))
(define-constant ERR_PAR_CALCULATION (err u15012))
(define-constant ERR_INVALID_POOL (err u15030))
(define-constant ERR_FROZEN (err u15031))
(define-constant ERR_WINDOW_OPEN (err u15032))
(define-constant ERR_OTHER_POOL (err u15033))
(define-constant ERR_SAME_POOL (err u15034))

(define-constant MICRO_CITYCOINS (pow u10 u6)) ;; MIA v2 carries 6 decimals
(define-constant ONE_MILLION_MIA (* u1000000 MICRO_CITYCOINS))
;; per-deposit ceiling: keeps every product in the pool accounting far inside uint128
(define-constant MAX_PER_TRANSACTION (* u10000000 MICRO_CITYCOINS)) ;; 10M MIA

;; Deposits, burns and transfers are MIA v2 only; v1 counts only in par's supply
;; (combined v1 + v2, as ratified for ccd013).
(define-constant MIA_TOKEN_V2 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2)

;; STX backing the par formula counts, alongside the pox5 stake
(define-constant MINING_TREASURY 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-mining-v3)
;; the pox5 staking contract CCIP-027 moved the mining treasury into
(define-constant POX5_STAKING 'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X.ccd014-pox5-staking-mia)
;; where dao-recall-stx returns the unspent STX budget: it is converted yield,
;; so it goes back to the rewards side. The book only reads the mining
;; treasury and never sends it anything.
(define-constant REWARDS_TREASURY 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3)

;; --- par -------------------------------------------------------------------
;; update-par (DAO) commits the formula: STX backing over combined v1 + v2
;; supply, scaled by PAR_SCALE. u0 until then: no deposits, no clearing.
(define-constant PAR_SCALE (pow u10 u8))

;; --- pools -----------------------------------------------------------------
(define-constant POOL_COUNT u50)
(define-constant STEP_BPS u100) ;; 1% of par per pool
(define-constant BPS u10000)
;; clearing order: cheapest pool (highest index) first
(define-constant POOLS_CHEAPEST_FIRST (list
  u49 u48 u47 u46 u45 u44 u43 u42 u41 u40 u39 u38 u37 u36 u35 u34 u33 u32
  u31 u30 u29 u28 u27 u26 u25 u24 u23 u22 u21 u20 u19 u18 u17 u16 u15 u14
  u13 u12 u11 u10 u9 u8 u7 u6 u5 u4 u3 u2 u1 u0
))
;; P starts at PRECISION; below SCALE_FACTOR it is multiplied by SCALE_FACTOR
(define-constant PRECISION u1000000000000000000) ;; 1e18
(define-constant SCALE_FACTOR u1000000000) ;; 1e9
;; a clear skips pools under 1 MIA: rounding can leave a few micro-MIA in a pool
;; that nobody owns, and they must not set the price everyone is paid. Fills and
;; the last seller out take ownerless MIA out of the pool, so it does not add up.
(define-constant MIN_POOL_MIA MICRO_CITYCOINS)
;; a clear with less budget than 1 STX buys nothing
(define-constant MIN_CLEAR_USTX u1000000)
(define-constant EMPTY_POOL {
  mia: u0,
  p: PRECISION,
  gen: u0,
  scale: u0,
  sellers: u0,
  owed: u0,
})

;; --- epochs (burn blocks) --------------------------------------------------
(define-constant EPOCH_LENGTH u1008) ;; about a week
(define-constant FREEZE_LENGTH u144) ;; about a day
;; after an unpause the close is at least this far away (a day open, a day frozen)
(define-constant UNPAUSE_NOTICE u288)

;; --- developer pay ---------------------------------------------------------
;; The first 20M MIA the book buys are not burned: `clear` sends them to the
;; developer-pay contract (ccd015-dev-pay-mia), which pays them out. The STX
;; spent on sellers is the same either way. The book keeps no state for it:
;; what went to the developers follows from total-bought-mia.
(define-constant DEV_PAY .ccd015-dev-pay-mia)
(define-constant DEV_MIA_TOTAL u20000000000000) ;; 20M MIA

;; DATA VARS

(define-data-var paused bool false)
(define-data-var min-deposit uint (* u100000 MICRO_CITYCOINS))

(define-data-var par-scaled uint u0)

;; u0 until the first update-par
(define-data-var epoch uint u0)
(define-data-var closes-at uint u0)

;; STX credited to pools by `clear` and not yet claimed: sellers' money, never
;; part of the budget and never recalled
(define-data-var owed-ustx uint u0)

(define-data-var total-bought-mia uint u0) ;; developer pay first, then burned
(define-data-var total-spent-ustx uint u0)

;; MIA rounding left to nobody. `unowned-mia` was in a pool when its last seller
;; left; the next clear burns it, so a seller's transaction only ever moves
;; that seller's MIA. The total also counts what each clear's fills left over.
(define-data-var unowned-mia uint u0)
(define-data-var total-unowned-burned uint u0)

;; DATA MAPS

;; per pool: unsold MIA, product P, generation, scale, how many sellers it
;; has, and the STX credited to it and not claimed yet. The last seller out
;; leaves only rounding crumbs: `owed` goes back to the budget, `mia` to
;; `unowned-mia`, so a pool without sellers is empty.
(define-map pools
  uint
  {
    mia: uint,
    p: uint,
    gen: uint,
    scale: uint,
    sellers: uint,
    owed: uint,
  }
)

;; per pool, generation and scale: the running sum S of STX earned per unit
(define-map sums
  {
    pool: uint,
    gen: uint,
    scale: uint,
  }
  uint
)

;; one position per owner, with the pool snapshot taken when it last changed
(define-map positions
  principal
  {
    pool: uint,
    amount: uint,
    p: uint,
    s: uint,
    gen: uint,
    scale: uint,
  }
)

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

(define-public (set-paused (pause bool))
  (begin
    (try! (is-dao-or-extension))
    (var-set paused pause)
    ;; nobody can deposit while paused: after an unpause the close is at
    ;; least a day open plus the freeze away
    (and
      (not pause)
      (> (var-get epoch) u0)
      (var-set closes-at
        (max-of (var-get closes-at) (+ burn-block-height UNPAUSE_NOTICE))
      )
    )
    (ok (print {
      notification: "set-paused",
      payload: {
        paused: pause,
        closes-at: (var-get closes-at),
      },
    }))
  )
)

;; DAO exit for the unspent STX budget: back to the rewards treasury it was
;; converted from. Sellers' unclaimed proceeds stay. The mining treasury (par's
;; backing) never changes.
(define-public (dao-recall-stx)
  (let ((amount (get-budget)))
    (try! (is-dao-or-extension))
    (asserts! (> amount u0) ERR_NO_BUDGET)
    (try! (as-contract? ((with-stx amount))
      (try! (stx-transfer? amount current-contract REWARDS_TREASURY))
    ))
    (ok (print {
      notification: "dao-recall-stx",
      payload: {
        amount: amount,
        to: REWARDS_TREASURY,
      },
    }))
  )
)

(define-public (set-min-deposit (amount uint))
  (begin
    (try! (is-dao-or-extension))
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (var-set min-deposit amount)
    (ok (print {
      notification: "set-min-deposit",
      payload: { min-deposit: amount },
    }))
  )
)

;; Commit the formula's current output as par (initialization and refresh).
;; Pools are priced relative to par, so a new par reprices every pool.
(define-public (update-par)
  (let ((snapshot (unwrap! (calculate-par) ERR_PAR_CALCULATION)))
    (try! (is-dao-or-extension))
    ;; at a par of 1, pools 1 to 49 would price at 0 (from 2 on, none does)
    (asserts! (> snapshot u1) ERR_PAR_CALCULATION)
    ;; the first par opens epoch 1: a full epoch to deposit before the first clear
    (and
      (is-eq (var-get epoch) u0)
      (begin
        (var-set epoch u1)
        (var-set closes-at (+ burn-block-height EPOCH_LENGTH))
      )
    )
    (var-set par-scaled snapshot)
    (ok (print {
      notification: "update-par",
      payload: {
        par-scaled: snapshot,
        treasury-ustx: (get-treasury-balance),
        supply: (get-mia-total-supply),
        epoch: (var-get epoch),
        closes-at: (var-get closes-at),
      },
    }))
  )
)

;; --- sellers ---------------------------------------------------------------

;; Add MIA to pool `pool`. Allowed in the freeze too: more MIA only helps the
;; buyer. A seller's position stays in one pool; use `move` to change it.
(define-public (deposit
    (pool uint)
    (amount uint)
  )
  (let ((owner tx-sender))
    (asserts! (not (var-get paused)) ERR_PAUSED)
    (asserts! (> (var-get par-scaled) u0) ERR_PAR_NOT_SET)
    (asserts! (< pool POOL_COUNT) ERR_INVALID_POOL)
    (asserts! (and (> amount u0) (<= amount MAX_PER_TRANSACTION))
      ERR_INVALID_AMOUNT
    )
    (let (
        (held (try! (settle owner)))
        (total (+ (get mia held) amount))
      )
      (asserts!
        (or (is-eq (get mia held) u0) (is-eq (get from held) (some pool)))
        ERR_OTHER_POOL
      )
      (asserts! (>= total (var-get min-deposit)) ERR_BELOW_MIN_DEPOSIT)
      (try! (contract-call? MIA_TOKEN_V2 transfer amount owner current-contract none))
      (finish owner held u0 pool amount total)
      (release (get ustx held))
      (print {
        notification: "deposit",
        payload: {
          owner: owner,
          pool: pool,
          amount: amount,
          unsold-mia: total,
          claimed-ustx: (get ustx held),
        },
      })
      (ok total)
    )
  )
)

;; Take unsold MIA out. Not in the freeze (what is in the pools then is
;; committed), except while the book is paused.
(define-public (withdraw (amount uint))
  (let ((owner tx-sender))
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (let (
        (held (try! (settle owner)))
        (pool (default-to u0 (get from held)))
      )
      (asserts! (is-some (get from held)) ERR_NO_POSITION)
      (asserts! (or (var-get paused) (not (is-frozen))) ERR_FROZEN)
      (asserts! (<= amount (get mia held)) ERR_INVALID_AMOUNT)
      (let ((total (- (get mia held) amount)))
        ;; nothing or at least min-deposit stays: no stub position
        (asserts! (or (is-eq total u0) (>= total (var-get min-deposit))) ERR_BELOW_MIN_DEPOSIT)
        (try! (as-contract? ((with-ft MIA_TOKEN_V2 "miamicoin" amount))
          (try! (contract-call? MIA_TOKEN_V2 transfer amount current-contract owner
            none
          ))
        ))
        (finish owner held amount pool u0 total)
        (release (get ustx held))
        (print {
          notification: "withdraw",
          payload: {
            owner: owner,
            pool: pool,
            amount: amount,
            unsold-mia: total,
            claimed-ustx: (get ustx held),
          },
        })
        (ok total)
      )
    )
  )
)

;; Move the whole unsold position to another pool. In the freeze only to a
;; cheaper pool (a higher index).
(define-public (move (pool uint))
  (let ((owner tx-sender))
    (asserts! (not (var-get paused)) ERR_PAUSED)
    (asserts! (< pool POOL_COUNT) ERR_INVALID_POOL)
    (let (
        (held (try! (settle owner)))
        (from (default-to u0 (get from held)))
        (mia (get mia held))
      )
      (asserts! (is-some (get from held)) ERR_NO_POSITION)
      (asserts! (> mia u0) ERR_NO_POSITION)
      (asserts! (not (is-eq pool from)) ERR_SAME_POOL)
      (asserts! (or (not (is-frozen)) (> pool from)) ERR_FROZEN)
      ;; The MIA goes to the owner and straight back, so a move needs the
      ;; owner's post-condition on MIA, as `deposit` does: a contract the owner
      ;; calls cannot move their position unseen.
      (try! (as-contract? ((with-ft MIA_TOKEN_V2 "miamicoin" mia))
        (try! (contract-call? MIA_TOKEN_V2 transfer mia current-contract owner none))
      ))
      (try! (contract-call? MIA_TOKEN_V2 transfer mia owner current-contract none))
      (finish owner held mia pool mia mia)
      (release (get ustx held))
      (print {
        notification: "move",
        payload: {
          owner: owner,
          from: from,
          pool: pool,
          amount: mia,
          claimed-ustx: (get ustx held),
        },
      })
      (ok mia)
    )
  )
)

;; Collect the STX earned so far. Allowed at any time, paused or frozen.
(define-public (claim)
  (claim-for tx-sender)
)

;; Pay `owner` the STX their position earned. Anyone may call it (a claim
;; bot after each clear): the STX only ever goes to the owner, and the unsold
;; MIA stays where it is.
(define-public (claim-for (owner principal))
  (let ((paid (try! (claim-one owner))))
    (release paid)
    (ok paid)
  )
)

;; claim-for up to 50 owners; owners without a position are skipped. Returns
;; the STX paid in total. `owed-ustx` is lowered once for the whole batch.
(define-public (claim-many (owners (list 50 principal)))
  (let ((paid (fold claim-step owners u0)))
    (release paid)
    (ok paid)
  )
)

;; claim-for without lowering `owed-ustx`: the caller does that once.
(define-private (claim-one (owner principal))
  (let ((held (try! (settle owner))))
    (asserts! (is-some (get from held)) ERR_NO_POSITION)
    (begin
      (finish owner held u0 (default-to u0 (get from held)) u0 (get mia held))
      (print {
        notification: "claim",
        payload: {
          owner: owner,
          claimed-ustx: (get ustx held),
          unsold-mia: (get mia held),
          caller: tx-sender,
        },
      })
      (ok (get ustx held))
    )
  )
)

;; --- clearing (the DAO side) -----------------------------------------------

;; Run the epoch's auction and open the next epoch. Anyone may call it once
;; the epoch has closed; the result depends only on the pools and the budget.
;; It succeeds with nothing to buy too, so the freeze always ends.
;; It first pulls the ccd016 vault's STX in (fuel-fair-book, which fails
;; harmlessly when the vault has none), so whoever clears buys with the whole
;; budget: nobody can close an epoch on a starved budget while the vault's
;; STX waits, pushing the buy back a week.
(define-public (clear)
  (let (
      (fueled (match (contract-call? .ccd016-swap-vault-mia-v2 fuel-fair-book)
        pushed true
        no-stx false
      ))
      (budget (get-budget))
    )
    (asserts! (not (var-get paused)) ERR_PAUSED)
    (asserts! (> (var-get epoch) u0) ERR_PAR_NOT_SET)
    (asserts! (>= burn-block-height (var-get closes-at)) ERR_WINDOW_OPEN)
    (let (
        (found (find-level budget))
        (res (match (get level found)
          level (fold fill-step POOLS_CHEAPEST_FIRST {
            level: level,
            fill: (get fill found),
            price: (pool-price level),
            acquired: u0,
            spent: u0,
            unowned: u0,
          })
          {
            level: u0,
            fill: u0,
            price: u0,
            acquired: u0,
            spent: u0,
            unowned: u0,
          }
        ))
        (acquired (get acquired res))
        (spent (get spent res))
        (closed (var-get epoch))
        ;; the first 20M MIA bought go to the developer-pay contract, the rest is burned
        (bought (var-get total-bought-mia))
        (to-dev (min-of acquired (- DEV_MIA_TOTAL (min-of bought DEV_MIA_TOTAL))))
        (burned (- acquired to-dev))
        ;; rounding leftovers nobody owns, from these fills and from sellers
        ;; who left since the last clear: burned too, never developer pay
        (unowned (+ (var-get unowned-mia) (get unowned res)))
        (to-burn (+ burned unowned))
      )
      (and
        (> to-dev u0)
        (try! (as-contract? ((with-ft MIA_TOKEN_V2 "miamicoin" to-dev))
          (try! (contract-call? MIA_TOKEN_V2 transfer to-dev current-contract DEV_PAY
            none
          ))
        ))
      )
      ;; permanently out of supply - this is the whole point
      (and
        (> to-burn u0)
        (try! (as-contract? ((with-ft MIA_TOKEN_V2 "miamicoin" to-burn))
          (try! (contract-call? MIA_TOKEN_V2 burn to-burn current-contract))
        ))
      )
      (and
        (> unowned u0)
        (var-set unowned-mia u0)
        (var-set total-unowned-burned (+ (var-get total-unowned-burned) unowned))
      )
      (var-set owed-ustx (+ (var-get owed-ustx) spent))
      (var-set total-bought-mia (+ bought acquired))
      (var-set total-spent-ustx (+ (var-get total-spent-ustx) spent))
      (var-set epoch (+ closed u1))
      (var-set closes-at (+ burn-block-height EPOCH_LENGTH))
      (print {
        notification: "clear",
        payload: {
          epoch: closed,
          budget: budget,
          clearing-pool: (get level found),
          price-scaled: (get price res),
          acquired: acquired,
          burned: burned,
          to-dev: to-dev,
          unowned-burned: unowned,
          spent: spent,
          next-closes-at: (var-get closes-at),
        },
      })
      (ok {
        acquired: acquired,
        spent: spent,
        price-scaled: (get price res),
      })
    )
  )
)

;; READ ONLY FUNCTIONS

;; Price of pool `pool` in uSTX per micro-MIA, scaled by PAR_SCALE (u0 for no pool).
(define-read-only (pool-price (pool uint))
  (price-at (var-get par-scaled) pool)
)

;; Par value of `amount` micro-MIA, in uSTX.
(define-read-only (get-par-ustx (amount uint))
  (/ (* amount (var-get par-scaled)) PAR_SCALE)
)

;; The committed par expressed the way it was ratified: uSTX per 1,000,000 MIA.
(define-read-only (get-par-ustx-per-1m-mia)
  (/ (* ONE_MILLION_MIA (var-get par-scaled)) PAR_SCALE)
)

(define-read-only (get-par-scaled)
  (var-get par-scaled)
)

;; The STX in the book a clear may spend, and a recall may take: its balance
;; minus unclaimed proceeds. A clear first adds what the vault holds
;; (`preview-clear` counts it).
(define-read-only (get-budget)
  (let (
      (balance (stx-get-balance current-contract))
      (owed (var-get owed-ustx))
    )
    (if (> balance owed)
      (- balance owed)
      u0
    )
  )
)

;; In the freeze: no withdrawals, moves only to a cheaper pool.
(define-read-only (is-frozen)
  (and
    (> (var-get epoch) u0)
    (>= (+ burn-block-height FREEZE_LENGTH) (var-get closes-at))
  )
)

(define-read-only (get-pool (pool uint))
  (let ((state (get-pool-state pool)))
    (merge state { price-scaled: (pool-price pool) })
  )
)

;; Unsold MIA per pool, cheapest pool (index 49) first.
(define-read-only (get-pools)
  (map get-pool-mia POOLS_CHEAPEST_FIRST)
)

;; A seller's unsold MIA and unclaimed STX; none without a position.
(define-read-only (get-position (owner principal))
  (match (map-get? positions owner)
    pos (some {
      pool: (get pool pos),
      mia: (compounded pos (get-pool-state (get pool pos))),
      ustx: (gain-of pos),
    })
    none
  )
)

;; What `clear` would do with the current pools, the book's budget and the STX
;; it would pull from the ccd016 vault.
(define-read-only (preview-clear)
  (let (
      (budget (+ (get-budget) (get-vault-ustx)))
      (found (find-level budget))
    )
    {
      budget: budget,
      clearing-pool: (get level found),
      acquired: (get cum found),
      price-scaled: (match (get level found)
        level (pool-price level)
        u0
      ),
    }
  )
)

;; Live STX backing per micro-MIA, scaled by PAR_SCALE - the ratified formula.
;; Advisory until `update-par` commits its output as the fixed par.
(define-read-only (calculate-par)
  (let (
      (treasury-ustx (get-treasury-balance))
      (supply (get-mia-total-supply))
    )
    (if (or (is-eq supply u0) (is-eq treasury-ustx u0))
      none
      (some (/ (* treasury-ustx PAR_SCALE) supply))
    )
  )
)

;; The mining treasury as ccd013's formula scopes it, now split between
;; mining-v3 and ccd014-pox5-staking-mia (CCIP-027). stx-account counts the
;; locked (stacked) STX that stx-get-balance would miss.
(define-read-only (get-treasury-balance)
  (let (
      (mining-v3 (stx-account MINING_TREASURY))
      (staked (stx-account POX5_STAKING))
    )
    (+ (get locked mining-v3) (get unlocked mining-v3) (get locked staked)
      (get unlocked staked)
    )
  )
)

;; Combined supply as ccd013 counts it: v1 (no decimals) scaled to micro, plus
;; v2. Literal principals: a call through a constant is rejected in read-only.
(define-read-only (get-mia-total-supply)
  (+
    (* MICRO_CITYCOINS
      (unwrap-panic (contract-call? 'SP466FNC0P7JWTNM2R9T199QRZN1MYEDTAR0KP27.miamicoin-token
        get-total-supply
      ))
    )
    (unwrap-panic (contract-call? 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2
      get-total-supply
    ))
  )
)

(define-read-only (get-info)
  {
    paused: (var-get paused),
    min-deposit: (var-get min-deposit),
    par-scaled: (var-get par-scaled),
    calculated-par: (calculate-par),
    ;; the STX here to spend; a clear first adds what the ccd016 vault holds
    budget-ustx: (get-budget),
    owed-ustx: (var-get owed-ustx),
    epoch: (var-get epoch),
    closes-at: (var-get closes-at),
    frozen: (is-frozen),
    total-bought-mia: (var-get total-bought-mia),
    total-to-dev-mia: (min-of (var-get total-bought-mia) DEV_MIA_TOTAL),
    total-burned-mia: (- (var-get total-bought-mia)
      (min-of (var-get total-bought-mia) DEV_MIA_TOTAL)
    ),
    total-spent-ustx: (var-get total-spent-ustx),
    ;; ownerless rounding leftovers: waiting for the next clear, burned so far
    ;; (not in total-bought-mia or total-burned-mia)
    unowned-mia: (var-get unowned-mia),
    total-unowned-burned: (var-get total-unowned-burned),
  }
)

;; PRIVATE FUNCTIONS

;; What the vault's fuel-fair-book would push: its STX above the Pyth fee reserve.
(define-private (get-vault-ustx)
  (sub-floor (stx-get-balance .ccd016-swap-vault-mia-v2)
    (get pyth-fee-budget
      (contract-call? .ccd016-swap-vault-mia-v2 get-config)
    ))
)

(define-private (claim-step
    (owner principal)
    (total uint)
  )
  (match (claim-one owner)
    paid (+ total paid)
    failed total
  )
)

(define-private (max-of
    (a uint)
    (b uint)
  )
  (if (> a b)
    a
    b
  )
)

(define-private (min-of
    (a uint)
    (b uint)
  )
  (if (< a b)
    a
    b
  )
)

;; pool-price for a par already read (a clear reads it once, not per pool)
(define-private (price-at
    (par uint)
    (pool uint)
  )
  (if (< pool POOL_COUNT)
    (/ (* par (- BPS (* pool STEP_BPS))) BPS)
    u0
  )
)

(define-private (get-pool-state (pool uint))
  (default-to EMPTY_POOL (map-get? pools pool))
)

(define-private (get-pool-mia (pool uint))
  (get mia (get-pool-state pool))
)

;; what a clear can buy from a pool: all its MIA, or nothing under MIN_POOL_MIA
(define-private (sellable (mia uint))
  (if (< mia MIN_POOL_MIA)
    u0
    mia
  )
)

(define-private (get-sum
    (pool uint)
    (gen uint)
    (scale uint)
  )
  (default-to u0
    (map-get? sums {
      pool: pool,
      gen: gen,
      scale: scale,
    })
  )
)

;; The unsold part of a position: amount * P / P0, across at most one scale
;; change; zero once its generation ended (the pool sold out). `state` is the
;; position's pool.
(define-private (compounded
    (pos {
      pool: uint,
      amount: uint,
      p: uint,
      s: uint,
      gen: uint,
      scale: uint,
    })
    (state {
      mia: uint,
      p: uint,
      gen: uint,
      scale: uint,
      sellers: uint,
      owed: uint,
    })
  )
  (begin
    (if (not (is-eq (get gen pos) (get gen state)))
      u0
      (let ((diff (- (get scale state) (get scale pos))))
        (if (is-eq diff u0)
          (/ (* (get amount pos) (get p state)) (get p pos))
          (if (is-eq diff u1)
            (/ (/ (* (get amount pos) (get p state)) (get p pos)) SCALE_FACTOR)
            u0
          )
        )
      )
    )
  )
)

;; STX earned since the snapshot: amount * (S - S0 + S_next / SCALE_FACTOR) / P0.
(define-private (gain-of (pos {
  pool: uint,
  amount: uint,
  p: uint,
  s: uint,
  gen: uint,
  scale: uint,
}))
  (let (
      (pool (get pool pos))
      (first-part (- (get-sum pool (get gen pos) (get scale pos)) (get s pos)))
      (second-part (/ (get-sum pool (get gen pos) (+ (get scale pos) u1)) SCALE_FACTOR))
    )
    (/ (* (get amount pos) (+ first-part second-part)) (get p pos))
  )
)

;; Pay out a position's STX. Returns the position's pool (none without a
;; position), that pool's state with the payment taken off its `owed`, the
;; unsold MIA and the STX paid. The pool itself is written by `finish`.
(define-private (settle (owner principal))
  (match (map-get? positions owner)
    pos (let (
        (state (get-pool-state (get pool pos)))
        (mia (compounded pos state))
        ;; S and the gain both round down, so every gain is within owed
        (pay (gain-of pos))
      )
      ;; `owed-ustx` goes down by `pay` in the public caller (`release`)
      (and
        (> pay u0)
        (try! (as-contract? ((with-stx pay))
          (try! (stx-transfer? pay current-contract owner))
        ))
      )
      (ok {
        from: (some (get pool pos)),
        state: (merge state { owed: (- (get owed state) pay) }),
        mia: mia,
        ustx: pay,
      })
    )
    (ok {
      from: none,
      state: EMPTY_POOL,
      mia: u0,
      ustx: u0,
    })
  )
)

;; The STX `settle` paid out is no longer owed to sellers.
(define-private (release (ustx uint))
  (and (> ustx u0) (var-set owed-ustx (- (var-get owed-ustx) ustx)))
)

;; After `settle`: write each pool a seller action touched, once, and the
;; position. `sub` MIA leaves the old pool, `add` MIA enters `pool`, and the
;; position keeps `amount` unsold MIA in `pool` (u0 deletes it).
(define-private (finish
    (owner principal)
    (held {
      from: (optional uint),
      state: {
        mia: uint,
        p: uint,
        gen: uint,
        scale: uint,
        sellers: uint,
        owed: uint,
      },
      mia: uint,
      ustx: uint,
    })
    (sub uint)
    (pool uint)
    (add uint)
    (amount uint)
  )
  (let (
      (from (get from held))
      (old (merge (get state held) { mia: (sub-floor (get mia (get state held)) sub) }))
    )
    (if (and (is-eq from (some pool)) (> amount u0))
      ;; the position stays in its pool
      (let ((state (merge old { mia: (+ (get mia old) add) })))
        (and
          (or
            (> (get ustx held) u0)
            (> sub u0)
            (> add u0)
          )
          (map-set pools pool state)
        )
        (write-position owner pool amount state)
      )
      (begin
        (match from
          left (map-set pools left (leave old))
          true
        )
        (if (> amount u0)
          (let (
              (joined (get-pool-state pool))
              (state (merge joined {
                mia: (+ (get mia joined) add),
                sellers: (+ (get sellers joined) u1),
              }))
            )
            (map-set pools pool state)
            (write-position owner pool amount state)
          )
          (map-delete positions owner)
        )
      )
    )
  )
)

;; A seller leaves the pool `state`. Every seller is paid and takes out all
;; their MIA before leaving, so when the last one leaves, what the pool still
;; holds is rounding that belongs to nobody: crumbs of `owed` go back to the
;; budget, crumbs of MIA to `unowned-mia` for the next clear to burn, and the
;; pool starts a fresh generation.
(define-private (leave (state {
  mia: uint,
  p: uint,
  gen: uint,
  scale: uint,
  sellers: uint,
  owed: uint,
}))
  (let (
      (sellers (- (get sellers state) u1))
      (crumbs (get owed state))
      (unowned (get mia state))
    )
    (if (is-eq sellers u0)
      (begin
        (and
          (> crumbs u0)
          (var-set owed-ustx (- (var-get owed-ustx) crumbs))
          (var-set total-spent-ustx (- (var-get total-spent-ustx) crumbs))
        )
        (and
          (> unowned u0)
          (var-set unowned-mia (+ (var-get unowned-mia) unowned))
        )
        (merge EMPTY_POOL { gen: (+ (get gen state) u1) })
      )
      (merge state { sellers: sellers })
    )
  )
)

;; a fresh snapshot of `pool` (in `state`) for the position
(define-private (write-position
    (owner principal)
    (pool uint)
    (amount uint)
    (state {
      mia: uint,
      p: uint,
      gen: uint,
      scale: uint,
      sellers: uint,
      owed: uint,
    })
  )
  (map-set positions owner {
    pool: pool,
    amount: amount,
    p: (get p state),
    s: (get-sum pool (get gen state) (get scale state)),
    gen: (get gen state),
    scale: (get scale state),
  })
)

;; a / b, rounded up
(define-private (div-up
    (a uint)
    (b uint)
  )
  (/ (+ a (- b u1)) b)
)

;; floors at zero: rounding keeps the positions' sum at or under the pool's MIA
(define-private (sub-floor
    (a uint)
    (b uint)
  )
  (if (> a b)
    (- a b)
    u0
  )
)

;; The clearing pool: walking from the cheapest pool, the most expensive pool
;; whose price times all the MIA up to it fits the budget; the next pool may
;; still fill partly if the budget left covers some of it at its own price.
;; Under MIN_CLEAR_USTX nothing is bought: a dust budget would take MIA whose
;; price rounds to zero uSTX.
(define-private (find-level (budget uint))
  (fold find-step POOLS_CHEAPEST_FIRST {
    budget-scaled: (if (< budget MIN_CLEAR_USTX) u0 (* budget PAR_SCALE)),
    par: (var-get par-scaled),
    cum: u0,
    level: none,
    fill: u0,
    done: false,
  })
)

(define-private (find-step
    (pool uint)
    (acc {
      budget-scaled: uint,
      par: uint,
      cum: uint,
      level: (optional uint),
      fill: uint,
      done: bool,
    })
  )
  (let (
      (q (sellable (get-pool-mia pool)))
      (price (price-at (get par acc) pool))
      (cum (get cum acc))
    )
    (if (or
        (get done acc)
        (is-eq q u0)
        (is-eq price u0)
      )
      acc
      (if (<= (* (+ cum q) price) (get budget-scaled acc))
        (merge acc {
          cum: (+ cum q),
          level: (some pool),
          fill: q,
        })
        ;; the budget runs out in this pool: fill what it covers at this
        ;; price, if anything (else the cheaper pools stay the clearing level)
        (let ((cap (/ (get budget-scaled acc) price)))
          (if (> cap cum)
            (merge acc {
              cum: cap,
              level: (some pool),
              fill: (- cap cum),
              done: true,
            })
            (merge acc { done: true })
          )
        )
      )
    )
  )
)

;; Pools cheaper than the clearing pool fill completely, the clearing pool by
;; `fill`; all at the clearing price.
(define-private (fill-step
    (pool uint)
    (acc {
      level: uint,
      fill: uint,
      price: uint,
      acquired: uint,
      spent: uint,
      unowned: uint,
    })
  )
  (if (< pool (get level acc))
    acc
    (let (
        (state (get-pool-state pool))
        (q (sellable (get mia state)))
        (f (if (is-eq pool (get level acc))
          (get fill acc)
          q
        ))
        (ustx (/ (* f (get price acc)) PAR_SCALE))
      )
      (if (is-eq f u0)
        acc
        (merge acc {
          acquired: (+ (get acquired acc) f),
          spent: (+ (get spent acc) ustx),
          unowned: (+ (get unowned acc) (apply-fill pool state f ustx)),
        })
      )
    )
  )
)

;; Sell `f` of the pool's MIA for `ustx`: credit S and the pool's `owed`,
;; shrink P (or start a new generation when the pool sells out). Returns the MIA
;; the fill leaves to nobody, which leaves the pool: the pool keeps `q * P' / P`
;; rounded up, the most its sellers can own once P has shrunk to P'. P' rounds
;; down, so that is never more than the `left` MIA that was not sold.
(define-private (apply-fill
    (pool uint)
    (state {
      mia: uint,
      p: uint,
      gen: uint,
      scale: uint,
      sellers: uint,
      owed: uint,
    })
    (f uint)
    (ustx uint)
  )
  (let (
      (q (get mia state))
      (owed (+ (get owed state) ustx))
      (p (get p state))
      (gen (get gen state))
      (scale (get scale state))
      (left (- q f))
    )
    (map-set sums {
      pool: pool,
      gen: gen,
      scale: scale,
    }
      (+ (get-sum pool gen scale) (/ (* ustx p) q))
    )
    (if (is-eq f q)
      (begin
        (map-set pools pool
          (merge state {
            mia: u0,
            p: PRECISION,
            gen: (+ gen u1),
            scale: u0,
            owed: owed,
          })
        )
        u0
      )
      (let (
          (factor (/ (* left PRECISION) q))
          (next (/ (* p factor) PRECISION))
        )
        (if (>= next SCALE_FACTOR)
          (let ((kept (div-up (* q next) p)))
            (map-set pools pool
              (merge state {
                mia: kept,
                p: next,
                owed: owed,
              })
            )
            (- left kept)
          )
          (let ((rescaled (/ (* p factor SCALE_FACTOR) PRECISION)))
            ;; P never goes under SCALE_FACTOR: a smaller P would round the
            ;; next sellers' STX down to nothing
            (if (>= rescaled SCALE_FACTOR)
              (let ((kept (div-up (* q rescaled) (* p SCALE_FACTOR))))
                (map-set pools pool
                  (merge state {
                    mia: kept,
                    p: rescaled,
                    scale: (+ scale u1),
                    owed: owed,
                  })
                )
                (- left kept)
              )
              ;; too little left to track: no position reaches it any more, so
              ;; all of it is unowned and the pool starts a new generation
              (begin
                (map-set pools pool
                  (merge state {
                    mia: u0,
                    p: PRECISION,
                    gen: (+ gen u1),
                    scale: u0,
                    owed: owed,
                  })
                )
                left
              )
            )
          )
        )
      )
    )
  )
)
