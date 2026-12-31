;; Title: CCD015 - MiamiCoin Redemption Book, STX-denominated (MIA)
;; Version: 3.0.0
;; Summary: Once per epoch, STX from the ccd016 vault buys MIA at or below par, in
;; one batch at one price. The first 20M MIA go to the developer-pay contract, the
;; rest is burned. Spec: SPEC-ccd015-pool-book.md.
;;
;; Pools: pool t asks par * (BPS - t * STEP_BPS) / BPS, from par (pool 0) to 51% of
;; par (pool 49). Any number of sellers share a pool and are filled pro-rata.
;;
;; Epoch (burn blocks): the first update-par opens epoch 1, each clear the next one;
;; it closes EPOCH_LENGTH later. From FREEZE_LENGTH before the close until `clear`,
;; MIA cannot be withdrawn or moved to a more expensive pool. Deposits and moves to
;; a cheaper pool stay open.
;;
;; Clearing (anyone, after the close): pools fill cheapest first, as far as the
;; budget reaches. The most expensive pool reached is the clearing pool; it may fill
;; partly, and every filled seller is paid its price. Nobody is paid less than their
;; own pool's price. A small offer higher up or more STX can raise the price for
;; everyone, up to par.
;;
;; Accounting: each fill of a pool is one record: its MIA before and after, and the
;; STX paid. For every fill not applied yet, a seller gets
;;   amount * ustx / mia-before       STX, and keeps
;;   amount * mia-after / mia-before  MIA,
;; both rounded down. That costs less than 1 uSTX and 1 micro-MIA per fill, and
;; positions never add up to more than the pool holds or owes. One call applies up
;; to 50 fills (a pool has at most one per epoch); `claim` again for the rest.
;;
;; Crumbs: rounding leaves a little MIA that nobody owns in the pool. A clear that
;; buys the whole pool buys it too. If the last seller leaves first, the next clear
;; burns it.

;; TRAITS

;; Principals are mainnet addresses, except the developer-pay contract and the
;; vault, which are deployed from the book's address.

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
;; over 50 fills behind: `claim` first (u15035 and u15036 are ccd015-dev-pay-mia's)
(define-constant ERR_FILLS_LEFT (err u15037))

(define-constant MICRO_CITYCOINS (pow u10 u6)) ;; MIA v2 carries 6 decimals
(define-constant ONE_MILLION_MIA (* u1000000 MICRO_CITYCOINS))
;; per deposit, not per seller
(define-constant MAX_PER_TRANSACTION (* u10000000 MICRO_CITYCOINS)) ;; 10M MIA

;; the book trades MIA v2 only; v1 just counts in par's supply (as in ccd013)
(define-constant MIA_TOKEN_V2 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2)

;; par's treasury: the mining treasury and its pox5 stake (CCIP-027)
(define-constant MINING_TREASURY 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-mining-v3)
(define-constant POX5_STAKING 'SPN4Y5QPGQA8882ZXW90ADC2DHYXMSTN8VAR8C3X.ccd014-pox5-staking-mia)
;; where dao-recall-stx returns unspent STX, which is converted yield. The mining
;; treasury is only read, never sent anything.
(define-constant REWARDS_TREASURY 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3)

;; --- par -------------------------------------------------------------------
;; Treasury STX over the combined v1 + v2 supply, scaled by PAR_SCALE. Until
;; update-par sets it there are no deposits and no clearing.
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
;; one call applies up to 50 fills to a position
(define-constant FILL_STEPS (list
  u0 u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20
  u21 u22 u23 u24 u25 u26 u27 u28 u29 u30 u31 u32 u33 u34 u35 u36 u37 u38
  u39 u40 u41 u42 u43 u44 u45 u46 u47 u48 u49
))
;; a clear skips pools under 1 MIA, so crumbs alone never set the price
(define-constant MIN_POOL_MIA MICRO_CITYCOINS)
;; a clear with a budget under 1 STX buys nothing
(define-constant MIN_CLEAR_USTX u1000000)
(define-constant EMPTY_POOL {
  mia: u0,
  fills: u0,
  sellers: u0,
  owed: u0,
})

;; --- epochs (burn blocks) --------------------------------------------------
(define-constant EPOCH_LENGTH u1008) ;; about a week
(define-constant FREEZE_LENGTH u144) ;; about a day
;; least time from an unpause to the close: a day open, a day frozen
(define-constant UNPAUSE_NOTICE u288)

;; --- developer pay ---------------------------------------------------------
;; `clear` sends the first 20M MIA bought here instead of burning them. How much
;; went here follows from total-bought-mia.
(define-constant DEV_PAY .ccd015-dev-pay-mia)
(define-constant DEV_MIA_TOTAL u20000000000000) ;; 20M MIA

;; DATA VARS

(define-data-var paused bool false)
(define-data-var min-deposit uint (* u100000 MICRO_CITYCOINS))

(define-data-var par-scaled uint u0)

;; u0 until the first update-par
(define-data-var epoch uint u0)
(define-data-var closes-at uint u0)

;; credited to pools and not claimed yet: not part of the budget, never recalled
(define-data-var owed-ustx uint u0)

(define-data-var total-bought-mia uint u0) ;; developer pay first, then burned
(define-data-var total-spent-ustx uint u0)

;; crumbs from pools whose last seller left; the next clear burns them
(define-data-var unowned-mia uint u0)
(define-data-var total-unowned-burned uint u0)

;; DATA MAPS

;; per pool: unsold MIA, number of fills, sellers, and STX credited but not claimed.
;; A pool without sellers is empty. `fills` only grows.
(define-map pools
  uint
  {
    mia: uint,
    fills: uint,
    sellers: uint,
    owed: uint,
  }
)

;; each fill of a pool, from 0: its MIA before and after, and the STX paid
(define-map fills
  {
    pool: uint,
    index: uint,
  }
  {
    mia-before: uint,
    mia-after: uint,
    ustx: uint,
  }
)

;; one per owner: its MIA before fill `next-fill`, the first not applied to it yet
(define-map positions
  principal
  {
    pool: uint,
    amount: uint,
    next-fill: uint,
  }
)

;; --- access ----------------------------------------------------------------

(define-read-only (is-dao-or-extension)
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
    ;; nobody can deposit while paused, so leave some time before the close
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

;; Return the unspent budget to the rewards treasury. What sellers are owed stays.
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

;; Set par to the formula's current value. This reprices every pool.
(define-public (update-par)
  (let ((snapshot (unwrap! (calculate-par) ERR_PAR_CALCULATION)))
    (try! (is-dao-or-extension))
    ;; at a par of 1, pools 1 to 49 would price at 0
    (asserts! (> snapshot u1) ERR_PAR_CALCULATION)
    ;; the first par opens epoch 1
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

;; Add MIA to `pool`, at any time until `clear`. A late deposit shares the budget with
;; the others and can raise the price. One pool per seller; `move` changes it.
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
        (held (try! (settle-all owner)))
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

;; Take unsold MIA out. Not in the freeze, unless the book is paused.
(define-public (withdraw (amount uint))
  (let ((owner tx-sender))
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (let (
        (held (try! (settle-all owner)))
        (pool (default-to u0 (get from held)))
      )
      (asserts! (is-some (get from held)) ERR_NO_POSITION)
      (asserts! (or (var-get paused) (not (is-frozen))) ERR_FROZEN)
      (asserts! (<= amount (get mia held)) ERR_INVALID_AMOUNT)
      (let ((total (- (get mia held) amount)))
        ;; leave nothing or at least min-deposit
        (asserts! (or (is-eq total u0) (>= total (var-get min-deposit)))
          ERR_BELOW_MIN_DEPOSIT
        )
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

;; Move the whole position to another pool; in the freeze only to a cheaper one.
(define-public (move (pool uint))
  (let ((owner tx-sender))
    (asserts! (not (var-get paused)) ERR_PAUSED)
    (asserts! (< pool POOL_COUNT) ERR_INVALID_POOL)
    (let (
        (held (try! (settle-all owner)))
        (from (default-to u0 (get from held)))
        (mia (get mia held))
      )
      ;; no position, or nothing unsold in it
      (asserts! (> mia u0) ERR_NO_POSITION)
      (asserts! (not (is-eq pool from)) ERR_SAME_POOL)
      (asserts! (or (not (is-frozen)) (> pool from)) ERR_FROZEN)
      ;; to the owner and straight back: a move then needs the owner's post-condition
      ;; on MIA, so no contract can move a position unseen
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

;; Collect the STX earned, at any time. Over 50 fills behind, call it again.
(define-public (claim)
  (claim-for tx-sender)
)

;; Pay `owner` the STX they earned. Anyone may call it; only the owner is paid.
(define-public (claim-for (owner principal))
  (let ((paid (try! (claim-one owner))))
    (release paid)
    (ok paid)
  )
)

;; claim-for up to 50 owners, skipping those without a position. Returns the STX
;; paid in total.
(define-public (claim-many (owners (list 50 principal)))
  (let ((paid (fold claim-step owners u0)))
    (release paid)
    (ok paid)
  )
)

;; claim-for, but the caller lowers `owed-ustx`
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
          fills-left: (get fills-left held),
          caller: tx-sender,
        },
      })
      (ok (get ustx held))
    )
  )
)

;; --- clearing (the DAO side) -----------------------------------------------

;; Run the epoch's auction and open the next epoch. Anyone, after the close. It
;; succeeds with nothing to buy too, so the freeze always ends. It first pulls in the
;; vault's STX, if any, so nobody can waste an epoch on an empty budget.
(define-public (clear)
  (let (
      (fueled (match (contract-call? .ccd016-swap-vault-mia-v2 fuel-fair-book)
        pushed true
        no-stx false
      ))
      (budget (get-budget))
      (closed (var-get epoch))
    )
    (asserts! (not (var-get paused)) ERR_PAUSED)
    (asserts! (> closed u0) ERR_PAR_NOT_SET)
    (asserts! (>= burn-block-height (var-get closes-at)) ERR_WINDOW_OPEN)
    (let (
        ;; each pool is read once, for both walks
        (entries (map get-pool-entry POOLS_CHEAPEST_FIRST))
        (found (find-level budget entries))
        (res (match (get level found)
          level (fold fill-step entries {
            level: level,
            fill: (get fill found),
            price: (price-at (get par found) level),
            acquired: u0,
            spent: u0,
          })
          {
            level: u0,
            fill: u0,
            price: u0,
            acquired: u0,
            spent: u0,
          }
        ))
        (acquired (get acquired res))
        (spent (get spent res))
        (next-closes-at (+ burn-block-height EPOCH_LENGTH))
        ;; the first 20M MIA go to developer pay, the rest is burned
        (bought (var-get total-bought-mia))
        (to-dev (min-of acquired (- DEV_MIA_TOTAL (min-of bought DEV_MIA_TOTAL))))
        (burned (- acquired to-dev))
        ;; crumbs from pools whose last seller left: burned, never developer pay
        (unowned (var-get unowned-mia))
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
      (var-set closes-at next-closes-at)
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
          next-closes-at: next-closes-at,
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

;; Par as it was ratified: uSTX per 1,000,000 MIA.
(define-read-only (get-par-ustx-per-1m-mia)
  (/ (* ONE_MILLION_MIA (var-get par-scaled)) PAR_SCALE)
)

(define-read-only (get-par-scaled)
  (var-get par-scaled)
)

;; The STX a clear may spend and a recall may take: the balance minus what sellers
;; are owed. A clear first adds the vault's STX.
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

;; No withdrawals, and moves only to a cheaper pool.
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

;; A seller's unsold MIA and unclaimed STX; none without a position. Over 50 fills
;; behind, both are as of the next `claim`, with `fills-left` still to apply after it.
(define-read-only (get-position (owner principal))
  (match (map-get? positions owner)
    pos (some (merge { pool: (get pool pos) }
      (walk pos (get fills (get-pool-state (get pool pos))))
    ))
    none
  )
)

;; What `clear` would do now, including the vault's STX.
(define-read-only (preview-clear)
  (let (
      (budget (+ (get-budget) (get-vault-ustx)))
      (found (find-level budget (map get-pool-entry POOLS_CHEAPEST_FIRST)))
    )
    {
      budget: budget,
      clearing-pool: (get level found),
      acquired: (get cum found),
      price-scaled: (match (get level found)
        level (price-at (get par found) level)
        u0
      ),
    }
  )
)

;; What update-par would set: treasury STX per micro-MIA, scaled by PAR_SCALE.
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

;; ccd013's mining treasury, now split between mining-v3 and pox5 (CCIP-027).
;; stx-account also counts the locked STX.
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

;; v1 (no decimals) scaled to micro-MIA, plus v2. Read-only code needs literal
;; principals.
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
    ;; without the vault's STX, which a clear adds first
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
    ;; crumbs waiting for the next clear, and burned so far; not in total-bought-mia
    ;; or total-burned-mia
    unowned-mia: (var-get unowned-mia),
    total-unowned-burned: (var-get total-unowned-burned),
  }
)

;; PRIVATE FUNCTIONS

;; What fuel-fair-book would push: the vault's STX above its Pyth fee reserve.
(define-private (get-vault-ustx)
  (sub-floor (stx-get-balance .ccd016-swap-vault-mia-v2)
    (get pyth-fee-budget (contract-call? .ccd016-swap-vault-mia-v2 get-config))
  )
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

;; pool-price with par passed in, so a clear reads it once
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

(define-private (get-pool-entry (pool uint))
  {
    pool: pool,
    state: (get-pool-state pool),
  }
)

;; what a clear can buy from a pool: all its MIA, or nothing under MIN_POOL_MIA
(define-private (sellable (mia uint))
  (if (< mia MIN_POOL_MIA)
    u0
    mia
  )
)

;; A position after up to 50 more fills: the MIA unsold, the STX earned, and how many
;; of the pool's `end` fills are left (none once it is sold out).
(define-private (walk
    (pos {
      pool: uint,
      amount: uint,
      next-fill: uint,
    })
    (end uint)
  )
  (let (
      (start (get next-fill pos))
      (walked (fold walk-step FILL_STEPS {
        pool: (get pool pos),
        start: start,
        end: end,
        mia: (get amount pos),
        ustx: u0,
      }))
      (mia (get mia walked))
    )
    {
      mia: mia,
      ustx: (get ustx walked),
      fills-left: (if (is-eq mia u0)
        u0
        (sub-floor end (+ start (len FILL_STEPS)))
      ),
    }
  )
)

;; One fill: the position's share of the STX and of the unsold MIA. Both round down,
;; so all shares fit in the pool's `ustx` and `mia-after`.
(define-private (walk-step
    (step uint)
    (acc {
      pool: uint,
      start: uint,
      end: uint,
      mia: uint,
      ustx: uint,
    })
  )
  (let (
      (index (+ (get start acc) step))
      (mia (get mia acc))
    )
    (if (or (>= index (get end acc)) (is-eq mia u0))
      acc
      ;; never none: every fill below the pool's count was recorded
      (let ((sold (unwrap-panic (map-get? fills {
          pool: (get pool acc),
          index: index,
        }))))
        (merge acc {
          mia: (/ (* mia (get mia-after sold)) (get mia-before sold)),
          ustx: (+ (get ustx acc) (/ (* mia (get ustx sold)) (get mia-before sold))),
        })
      )
    )
  )
)

;; `settle` for calls that change the position's MIA: refused with fills left
(define-private (settle-all (owner principal))
  (let ((held (try! (settle owner))))
    (asserts! (is-eq (get fills-left held) u0) ERR_FILLS_LEFT)
    (ok held)
  )
)

;; Pay a position's STX. Returns its pool (none without a position), that pool's
;; state with `owed` lowered, the unsold MIA, the STX paid and the fills left.
;; `finish` writes the pool.
(define-private (settle (owner principal))
  (match (map-get? positions owner)
    pos (let (
        (state (get-pool-state (get pool pos)))
        (walked (walk pos (get fills state)))
        ;; shares round down, so this is never more than `owed`
        (pay (get ustx walked))
      )
      ;; the public caller lowers `owed-ustx` (`release`)
      (and
        (> pay u0)
        (try! (as-contract? ((with-stx pay))
          (try! (stx-transfer? pay current-contract owner))
        ))
      )
      (ok {
        from: (some (get pool pos)),
        state: (merge state { owed: (- (get owed state) pay) }),
        mia: (get mia walked),
        ustx: pay,
        fills-left: (get fills-left walked),
      })
    )
    (ok {
      from: none,
      state: EMPTY_POOL,
      mia: u0,
      ustx: u0,
      fills-left: u0,
    })
  )
)

;; `settle` paid `ustx`: it is no longer owed
(define-private (release (ustx uint))
  (and (> ustx u0) (var-set owed-ustx (- (var-get owed-ustx) ustx)))
)

;; After `settle`, write the pools and the position: `sub` MIA leaves the old pool,
;; `add` enters `pool`, and the position keeps `amount` there (u0 deletes it). Only a
;; claim gets here with fills left.
(define-private (finish
    (owner principal)
    (held {
      from: (optional uint),
      state: {
        mia: uint,
        fills: uint,
        sellers: uint,
        owed: uint,
      },
      mia: uint,
      ustx: uint,
      fills-left: uint,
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
        (write-position owner pool amount
          (- (get fills state) (get fills-left held))
        )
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
            (write-position owner pool amount (get fills state))
          )
          (map-delete positions owner)
        )
      )
    )
  )
)

;; One seller leaves a pool. After the last one only crumbs are left: the STX goes
;; back to the budget, the MIA to `unowned-mia`.
(define-private (leave (state {
  mia: uint,
  fills: uint,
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
        (merge EMPTY_POOL { fills: (get fills state) })
      )
      (merge state { sellers: sellers })
    )
  )
)

;; `amount` MIA in `pool`, with the fills below `next-fill` applied
(define-private (write-position
    (owner principal)
    (pool uint)
    (amount uint)
    (next-fill uint)
  )
  (map-set positions owner {
    pool: pool,
    amount: amount,
    next-fill: next-fill,
  })
)

;; a - b, or u0 if b is larger
(define-private (sub-floor
    (a uint)
    (b uint)
  )
  (if (> a b)
    (- a b)
    u0
  )
)

;; The clearing pool: the most expensive one the budget reaches when all cheaper MIA
;; is bought at its price. It may fill partly. Under MIN_CLEAR_USTX nothing is bought.
(define-private (find-level
    (budget uint)
    (entries (list 50
      {
        pool: uint,
        state: {
          mia: uint,
          fills: uint,
          sellers: uint,
          owed: uint,
        },
      }
    ))
  )
  (fold find-step entries {
    budget-scaled: (if (< budget MIN_CLEAR_USTX)
      u0
      (* budget PAR_SCALE)
    ),
    par: (var-get par-scaled),
    cum: u0,
    level: none,
    fill: u0,
    done: false,
  })
)

(define-private (find-step
    (entry {
      pool: uint,
      state: {
        mia: uint,
        fills: uint,
        sellers: uint,
        owed: uint,
      },
    })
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
      (pool (get pool entry))
      (q (sellable (get mia (get state entry))))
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
        ;; the budget ends in this pool: buy what it covers at this price, or, if that
        ;; adds nothing, stay at the pool before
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

;; Cheaper pools fill completely, the clearing pool by `fill`, all at one price.
(define-private (fill-step
    (entry {
      pool: uint,
      state: {
        mia: uint,
        fills: uint,
        sellers: uint,
        owed: uint,
      },
    })
    (acc {
      level: uint,
      fill: uint,
      price: uint,
      acquired: uint,
      spent: uint,
    })
  )
  (if (< (get pool entry) (get level acc))
    acc
    (let (
        (pool (get pool entry))
        (state (get state entry))
        (q (sellable (get mia state)))
        (f (if (is-eq pool (get level acc))
          (get fill acc)
          q
        ))
        (ustx (/ (* f (get price acc)) PAR_SCALE))
      )
      (if (is-eq f u0)
        acc
        (begin
          (apply-fill pool state f ustx)
          (merge acc {
            acquired: (+ (get acquired acc) f),
            spent: (+ (get spent acc) ustx),
          })
        )
      )
    )
  )
)

;; Record the sale of `f` MIA for `ustx`, and credit the STX to the pool.
(define-private (apply-fill
    (pool uint)
    (state {
      mia: uint,
      fills: uint,
      sellers: uint,
      owed: uint,
    })
    (f uint)
    (ustx uint)
  )
  (let ((left (- (get mia state) f)))
    (map-set fills {
      pool: pool,
      index: (get fills state),
    } {
      mia-before: (get mia state),
      mia-after: left,
      ustx: ustx,
    })
    (map-set pools pool
      (merge state {
        mia: left,
        fills: (+ (get fills state) u1),
        owed: (+ (get owed state) ustx),
      })
    )
  )
)
