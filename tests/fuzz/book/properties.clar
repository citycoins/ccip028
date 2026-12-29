
;; ============================================================================
;; RENDEZVOUS PROPERTIES (`test` mode; the normal build only)
;; ============================================================================
;; State carries over from one property to the next, so the pools fill up over a run.
;; (ok false) discards a run in which nothing happened.

(define-private (rv-open)
  (begin
    (and (is-eq (var-get par-scaled) u0) (var-set par-scaled u204249))
    (and (is-eq (var-get epoch) u0) (var-set epoch u1))
    true))

;; deposit into the caller's own pool, or into `pool` without a position
(define-private (rv-join (pool uint) (amount uint))
  (deposit
    (match (map-get? positions tx-sender) pos (get pool pos) (mod pool POOL_COUNT))
    (+ MIN_POOL_MIA (mod amount (- MAX_PER_TRANSACTION MIN_POOL_MIA)))))

(define-private (rv-mia-of (pool uint))
  (get mia (get-pool-state pool)))

(define-private (rv-row (pool uint) (before uint) (after uint))
  { pool: pool, before: before, after: after })

;; One pool after a clear. `bad` is u1 if the wrong pools sold (cheaper than the
;; clearing pool: everything; dearer: nothing), u2 if MIA was left that the budget
;; could still have bought at that pool's price.
(define-private (rv-rule
    (p { pool: uint, before: uint, after: uint })
    (acc { level: (optional uint), budget: uint, got: uint, sum: uint, bad: uint }))
  (let ((sold (- (get before p) (get after p))) (pool (get pool p)))
    (merge acc {
      sum: (+ (get sum acc) sold),
      bad: (if (> (get bad acc) u0) (get bad acc)
        (if (not (match (get level acc) level
              (if (> pool level) (or (< (get before p) MIN_POOL_MIA) (is-eq (get after p) u0))
                (if (is-eq pool level) (> sold u0) (is-eq sold u0)))
              (is-eq sold u0)))
          u1
          (if (and (>= (get after p) MIN_POOL_MIA) (>= (get budget acc) MIN_CLEAR_USTX)
                   (> (/ (* (get budget acc) PAR_SCALE) (pool-price pool)) (get got acc)))
            u2 u0))),
    })))

;; A clear does what `preview-clear` showed: one price for everyone, cheapest pools
;; first, never over budget, and it buys all the budget reaches.
(define-private (test-clear-is-the-auction (pool uint) (amount uint) (part uint) (in-vault uint))
  (let (
      (opened (rv-open))
      (joined (is-ok (rv-join pool amount)))
      ;; from nothing to 120% of what all pools cost at par
      (want (/ (* (get-par-ustx (rv-pools-mia)) (mod part u1200)) u1000))
      (funded (if (> want (get-budget)) (is-ok (rv-fund (- want (get-budget)))) true))
      (fueled (if (> (mod in-vault u3) u0) (is-ok (rv-fund-vault (+ u1 (mod in-vault u3000000000)))) true))
      (before (map rv-mia-of POOLS_CHEAPEST_FIRST))
      (shown (preview-clear))
      (done (unwrap! (clear) (err u900)))
      (gross (/ (* (get acquired done) (get price-scaled done)) PAR_SCALE))
      (check (fold rv-rule
        (map rv-row POOLS_CHEAPEST_FIRST before (map rv-mia-of POOLS_CHEAPEST_FIRST))
        { level: (get clearing-pool shown), budget: (get budget shown), got: (get acquired done), sum: u0, bad: u0 }))
    )
    (asserts! (is-eq (get acquired done) (get acquired shown)) (err u901))
    (asserts! (is-eq (get price-scaled done) (get price-scaled shown)) (err u902))
    (asserts! (<= (get spent done) (get budget shown)) (err u903))
    ;; one price: each pool's payment rounds down by less than 1 uSTX
    (asserts! (and (<= (get spent done) gross) (<= gross (+ (get spent done) POOL_COUNT))) (err u904))
    (asserts! (is-eq (get sum check) (get acquired done)) (err u905))
    (asserts! (is-eq (get bad check) u0) (err (+ u910 (get bad check))))
    (ok (> (get acquired done) u0))))

;; More STX never buys less MIA and never lowers the price.
(define-private (test-more-stx-never-buys-less (pool uint) (amount uint) (budget uint) (extra uint))
  (let (
      (opened (rv-open))
      (joined (is-ok (rv-join pool amount)))
      (less (mod budget u200000000000))
      (low (find-level less (map get-pool-entry POOLS_CHEAPEST_FIRST)))
      (high (find-level (+ less (mod extra u100000000000)) (map get-pool-entry POOLS_CHEAPEST_FIRST)))
    )
    (asserts! (<= (get cum low) (get cum high)) (err u920))
    (match (get level low) level
      (asserts! (<= (unwrap! (get level high) (err u921)) level) (err u922))
      true)
    (ok (is-some (get level high)))))

(define-private (rv-shown (who principal))
  (get-position who))

(define-private (rv-same (who principal)
    (a (optional { pool: uint, mia: uint, ustx: uint, fills-left: uint }))
    (b (optional { pool: uint, mia: uint, ustx: uint, fills-left: uint })))
  (or (is-eq who tx-sender) (is-eq a b)))

(define-private (rv-and (a bool) (b bool))
  (and a b))

;; A seller's deposit, withdrawal, move or claim changes nobody else's MIA or STX.
(define-private (test-others-unchanged (kind uint) (pool uint) (amount uint))
  (let (
      (opened (rv-open))
      (before (map rv-shown RV-ACCOUNTS))
      (action (mod kind u4))
      (done (if (is-eq action u0) (is-ok (rv-join pool amount))
        (if (is-eq action u1) (is-ok (withdraw (match (get-position tx-sender) pos (get mia pos) u1)))
          (if (is-eq action u2) (is-ok (move (mod pool POOL_COUNT)))
            (is-ok (claim))))))
    )
    (asserts! (fold rv-and (map rv-same RV-ACCOUNTS before (map rv-shown RV-ACCOUNTS)) true) (err u930))
    (ok done)))

;; A claim pays exactly what `get-position` showed, and a second one nothing.
(define-private (test-claim-pays-what-is-shown)
  (match (get-position tx-sender) pos
    (let (
        (before (stx-get-balance tx-sender))
        (claimed (is-ok (claim)))
        (after (stx-get-balance tx-sender))
        (again (is-ok (claim)))
      )
      (asserts! (is-eq (- after before) (get ustx pos)) (err u940))
      (asserts! (is-eq (stx-get-balance tx-sender) after) (err u941))
      (ok (> (get ustx pos) u0)))
    (ok false)))
