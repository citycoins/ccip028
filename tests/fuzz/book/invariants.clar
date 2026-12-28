;; ============================================================================
;; RENDEZVOUS INVARIANTS for ccd015-redemption-book-mia-stx (the pool book)
;; ============================================================================
;; Append-only block; tests/fuzz/book/build.py binds MIA v2 / v1 to mocks, the par
;; formula's STX accounts to simnet addresses, the DAO gate to the deployer
;; account, the minimum deposit to 1000 micro-MIA, epochs to 0 blocks and the
;; freeze to never, so every public function is reachable in any order.
;; Everything else is the production book: pools, the fill records,
;; uniform-price clearing, claims, recall and the burn.
;;
;; rv-fund puts STX in the way the ccd016 vault does, rv-fund-vault leaves it in
;; the vault for `clear` to pull; both count it, so the STX side can be conserved.
;; ============================================================================

(define-map context (string-ascii 100) { called: uint })

;; the highest par so far; Rendezvous calls update-context after every successful call
(define-data-var rv-top-par uint u0)

(define-private (update-context (function-name (string-ascii 100)) (called uint))
  (begin
    (and (> (var-get par-scaled) (var-get rv-top-par)) (var-set rv-top-par (var-get par-scaled)))
    (ok (map-set context function-name { called: called }))))

(define-constant RV-ACCOUNTS (list
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG
  'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC
  'ST2NEB84ASENDXKYGJPQW86YXQCEFEX2ZQPG87ND
  'ST2REHHS5J3CERCRBEPMGH7921Q6PYKAADT7JP2VB
  'ST3AM1A56AK2C1XAFJ4115ZSV26EB49BVQ10MGCS0
  'ST3PF13W7Z0RRM42A8VZRVFQ75SV1K26RXEP8YGKJ
  'ST3NBRSFKX28FQ2ZJ1MAKX58HKHSDGNV5N7R21XCP
  'STNHKEPYEPJ8ET55ZZ0M5A34J0R3N5FM2CMMMAZ6))

(define-data-var rv-funded uint u0)

;; ---------------------------------------------------------------------------
;; wrappers
;; ---------------------------------------------------------------------------

;; the vault's push: STX in, no strings attached
(define-public (rv-fund (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender current-contract))
    (var-set rv-funded (+ (var-get rv-funded) amount))
    (ok true)))

;; STX waiting in the vault when someone clears
(define-public (rv-fund-vault (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender .ccd016-swap-vault-mia-v2))
    (var-set rv-funded (+ (var-get rv-funded) amount))
    (ok true)))

;; fuzz aid: one random set-min-deposit by the DAO account would refuse every
;; later deposit for the rest of the sweep
(define-public (rv-reset-min)
  (ok (var-set min-deposit u1000)))

;; the developer payout lives in its own contract; this lets the fuzzer reach it
(define-public (rv-pay-devs)
  (contract-call? .ccd015-dev-pay-mia pay-devs))

;; a deposit into a real pool, at or over the minimum and under the ceiling,
;; so it reaches the pool accounting instead of the argument guards
(define-public (rv-deposit (pool uint) (amount uint))
  (let ((low (if (< (var-get min-deposit) MAX_PER_TRANSACTION) (var-get min-deposit) MAX_PER_TRANSACTION)))
    (deposit (mod pool POOL_COUNT)
      (+ low (mod amount (+ u1 (- MAX_PER_TRANSACTION low)))))))

;; ---------------------------------------------------------------------------
;; readers
;; ---------------------------------------------------------------------------

(define-private (rv-pool-mia-step (pool uint) (acc uint))
  (+ acc (get mia (get-pool-state pool))))

(define-private (rv-pools-mia)
  (fold rv-pool-mia-step POOLS_CHEAPEST_FIRST u0))

(define-private (rv-position-step (who principal) (acc { mia: uint, ustx: uint, ok: bool }))
  (match (map-get? positions who)
    pos (let ((end (get fills (get-pool-state (get pool pos))))
              (all (rv-walk-all pos end)))
      {
        mia: (+ (get mia acc) (get mia all)),
        ustx: (+ (get ustx acc) (get ustx all)),
        ok: (and (get ok acc) (> (get amount pos) u0) (< (get pool pos) POOL_COUNT) (<= (get next-fill pos) end)
                 (is-eq (get fills-left all) u0)),
      })
    acc))

;; the book's own `walk`, repeated the way repeated claims would: 400 fills behind
;; at most, far more than a position misses in a sweep
(define-private (rv-walk-step (step uint) (acc { pool: uint, end: uint, amount: uint, ustx: uint, next-fill: uint, left: uint }))
  (if (is-eq (get left acc) u0) acc
    (let ((w (walk { pool: (get pool acc), amount: (get amount acc), next-fill: (get next-fill acc) } (get end acc))))
      (merge acc {
        amount: (get mia w),
        ustx: (+ (get ustx acc) (get ustx w)),
        next-fill: (- (get end acc) (get fills-left w)),
        left: (get fills-left w),
      }))))

(define-private (rv-walk-all (pos { pool: uint, amount: uint, next-fill: uint }) (end uint))
  (let ((r (fold rv-walk-step (list u0 u1 u2 u3 u4 u5 u6 u7)
             (merge pos { end: end, ustx: u0, left: u1 }))))
    { mia: (get amount r), ustx: (get ustx r), fills-left: (get left r) }))

(define-private (rv-positions)
  (fold rv-position-step RV-ACCOUNTS { mia: u0, ustx: u0, ok: true }))

;; the records of a pool end exactly at its count: the last one leaves what later
;; deposits and withdrawals started from, and there is none after it
(define-private (rv-pool-ok (pool uint) (acc bool))
  (let ((count (get fills (get-pool-state pool))))
    (and acc
         (is-none (map-get? fills { pool: pool, index: count }))
         (or (is-eq count u0)
             (match (map-get? fills { pool: pool, index: (- count u1) })
               last (and (> (get mia-before last) (get mia-after last)) (>= (get mia-before last) MIN_POOL_MIA))
               false)))))

;; ============================================================================
;; 1: MIA CONSERVATION. The book's MIA balance equals the MIA its pools hold plus
;; the ownerless leftovers waiting for the next clear to burn them: deposits move MIA in, withdrawals move it out, a clear sends the first 20M
;; it buys to the developer-pay contract and burns the rest.
;; ============================================================================

(define-read-only (invariant-mia-conserved)
  (is-eq (unwrap-panic (contract-call? .mock-mia get-balance current-contract))
         (+ (rv-pools-mia) (var-get unowned-mia))))

;; ============================================================================
;; 2: STX CONSERVATION. Claims paid sellers total-spent minus owed; recalls
;; went to the rewards treasury, which nothing else funds.
;; ============================================================================

(define-read-only (invariant-stx-conserved)
  (is-eq (+ (stx-get-balance current-contract) (stx-get-balance REWARDS_TREASURY)
            (stx-get-balance .ccd016-swap-vault-mia-v2))
         (- (var-get rv-funded) (- (var-get total-spent-ustx) (var-get owed-ustx)))))

;; ============================================================================
;; 3: sellers' proceeds are always covered: the book holds at least what it
;; owes, and every position's unclaimed STX fits in what it owes.
;; ============================================================================

(define-read-only (invariant-owed-covered)
  (and (>= (stx-get-balance current-contract) (var-get owed-ustx))
       (<= (get ustx (rv-positions)) (var-get owed-ustx))))

;; ============================================================================
;; 4: positions never claim more MIA than the pools hold (rounding goes down).
;; ============================================================================

(define-read-only (invariant-positions-within-pools)
  (<= (get mia (rv-positions)) (rv-pools-mia)))

;; ============================================================================
;; 5: what the book says it burned (bought MIA and ownerless leftovers) is what
;; the token says was burned.
;; ============================================================================

(define-read-only (invariant-burned-matches-token)
  (is-eq (+ (get total-burned-mia (get-info)) (var-get total-unowned-burned))
         (contract-call? .mock-mia get-burned)))

;; ============================================================================
;; 6: every stored position is live (amount > 0, a real pool, no fill ahead of its
;; pool) and every pool has exactly the fill records it counts.
;; ============================================================================

(define-read-only (invariant-state-well-formed)
  (and (get ok (rv-positions))
       (fold rv-pool-ok POOLS_CHEAPEST_FIRST true)))
;; ============================================================================
;; 8: the pools' `owed` add up to what the book owes, their sellers are counted
;; right, and a pool without sellers owes nothing and holds nothing (no stranded
;; crumbs of STX or MIA).
;; ============================================================================

(define-private (rv-dues-step (pool uint) (acc { owed: uint, sellers: uint, ok: bool }))
  (let ((dues (get-pool-state pool)))
    {
      owed: (+ (get owed acc) (get owed dues)),
      sellers: (+ (get sellers acc) (get sellers dues)),
      ok: (and (get ok acc) (or (> (get sellers dues) u0)
                                (and (is-eq (get owed dues) u0) (is-eq (get mia dues) u0)))),
    }))

(define-private (rv-count-step (who principal) (acc uint))
  (if (is-some (map-get? positions who)) (+ acc u1) acc))

(define-read-only (invariant-no-stranded-stx)
  (let ((dues (fold rv-dues-step POOLS_CHEAPEST_FIRST { owed: u0, sellers: u0, ok: true })))
    (and (get ok dues)
         (is-eq (get owed dues) (var-get owed-ustx))
         (is-eq (get sellers dues) (fold rv-count-step RV-ACCOUNTS u0)))))

;; ============================================================================
;; 7: the developers get at most 20M MIA, nothing burns before that cap is
;; full, and what went to the developer-pay contract is either still there or
;; was paid to the two developers.
;; ============================================================================

(define-read-only (invariant-dev-pay-capped)
  (let ((info (get-info)))
    (and (<= (get total-to-dev-mia info) DEV_MIA_TOTAL)
         (or (is-eq (get total-burned-mia info) u0) (is-eq (get total-to-dev-mia info) DEV_MIA_TOTAL))
         (is-eq (get total-to-dev-mia info)
                (+ (unwrap-panic (contract-call? .mock-mia get-balance .ccd015-dev-pay-mia))
                   (unwrap-panic (contract-call? .mock-mia get-balance 'SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG))
                   (unwrap-panic (contract-call? .mock-mia get-balance 'SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0)))))))

;; ============================================================================
;; 9: MIA in the pools that no seller owns is only rounding: all pools together
;; hold less of it than MIN_POOL_MIA, the least a clear buys, so it can never set
;; the price on its own.
;; ============================================================================

(define-read-only (invariant-unowned-mia-is-dust)
  (< (rv-pools-mia) (+ (get mia (rv-positions)) MIN_POOL_MIA)))

;; ============================================================================
;; 10: sellers are not paid too little. What the book owes, and the MIA its pools
;; hold, exceed what the positions add up to by rounding only: per seller and fill
;; under 1 micro-MIA, and under 1 uSTX plus what that micro-MIA sells for later. Par
;; here is far above the real one: a micro-MIA can be worth many uSTX.
;; ============================================================================

(define-private (rv-fills-step (pool uint) (acc uint))
  (+ acc (get fills (get-pool-state pool))))

(define-read-only (invariant-sellers-not-short)
  (let ((all (rv-positions))
        (rounding (* (len RV-ACCOUNTS) (fold rv-fills-step POOLS_CHEAPEST_FIRST u0)))
        (worth (+ u1 (/ (var-get rv-top-par) PAR_SCALE))))
    (and (<= (var-get owed-ustx) (+ (get ustx all) (* rounding (+ u1 worth))))
         (<= (rv-pools-mia) (+ (get mia all) rounding)))))
