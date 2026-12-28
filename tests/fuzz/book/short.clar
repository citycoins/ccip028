;; ============================================================================
;; SHORT BUILD (tests/fuzz/book/build.py --short): one call applies 3 fills to a
;; position instead of 50. More actions that keep pools partly filled, and what
;; must hold for a position that is behind.
;; ============================================================================

(define-public (rv-move (pool uint))
  (move (mod pool u3)))

(define-public (rv-withdraw-all)
  (withdraw (match (get-position tx-sender) pos (get mia pos) u1)))

;; fuzz aid, like rv-reset-min: a pause would refuse every later clear
(define-public (rv-unpause)
  (ok (var-set paused false)))

;; clear with a budget for a part of what the pools hold, 0.1% to 120% of its par value
(define-public (rv-clear-part (part uint))
  (let ((want (/ (* (get-par-ustx (rv-pools-mia)) (+ u1 (mod part u1200))) u1000))
        (have (get-budget)))
    (and (> want have)
         (begin
           (try! (stx-transfer? (- want have) tx-sender current-contract))
           (var-set rv-funded (+ (var-get rv-funded) (- want have)))))
    (clear)))

;; ============================================================================
;; 11: what `get-position` shows, against the raw records: a position that sold out
;; within one call's fills is done; else exactly the fills past them are left.
;; ============================================================================

(define-private (rv-raw-step (step uint) (acc { pool: uint, index: uint, end: uint, mia: uint, ustx: uint }))
  (match (map-get? fills { pool: (get pool acc), index: (get index acc) })
    sold (merge acc {
      index: (+ (get index acc) u1),
      ustx: (+ (get ustx acc) (/ (* (get mia acc) (get ustx sold)) (get mia-before sold))),
      mia: (/ (* (get mia acc) (get mia-after sold)) (get mia-before sold)),
    })
    acc))

(define-private (rv-shown-step (who principal) (ok-so-far bool))
  (match (map-get? positions who)
    pos (let ((shown (unwrap-panic (get-position who)))
              (end (get fills (get-pool-state (get pool pos))))
              (raw (fold rv-raw-step (list u0 u1 u2) {
                pool: (get pool pos), index: (get next-fill pos), end: end, mia: (get amount pos), ustx: u0 })))
      (and ok-so-far
           (is-eq (get mia shown) (get mia raw))
           (is-eq (get ustx shown) (get ustx raw))
           (is-eq (get fills-left shown) (if (is-eq (get mia raw) u0) u0 (- end (get index raw))))))
    ok-so-far))

(define-read-only (invariant-shown-position-matches-records)
  (fold rv-shown-step RV-ACCOUNTS true))
