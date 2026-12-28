
;; ============================================================================
;; RENDEZVOUS CHECKS for ccd015-dev-pay-mia
;; ============================================================================
;; Append-only block; build.py binds MIA v2 to a mock, the two developers to simnet
;; accounts that Rendezvous calls from, and vests from the start.
;; ============================================================================

(define-map context (string-ascii 100) { called: uint })

(define-private (update-context (function-name (string-ascii 100)) (called uint))
  (ok (map-set context function-name { called: called })))

(define-public (rv-fund (amount uint))
  (contract-call? .mock-mia transfer (+ u1 (mod amount u1000000000000)) tx-sender current-contract none))

(define-private (rv-mia (who principal))
  (unwrap-panic (contract-call? .mock-mia get-balance who)))

;; ============================================================================
;; 1: a pending address is never the current one.
;; ============================================================================

(define-read-only (invariant-pending-differs)
  (and (not (is-eq (var-get next-rapha) (some (var-get dev-rapha))))
       (not (is-eq (var-get next-friedger) (some (var-get dev-friedger))))))

;; ============================================================================
;; Properties. (ok false) discards a run in which nothing happened.
;; ============================================================================

;; Whoever calls pay-devs, the whole balance leaves: half each, the odd micro-MIA to
;; Friedger. One micro-MIA alone stays.
(define-private (test-pay-half-each (amount uint))
  (let (
      (funded (is-ok (rv-fund amount)))
      (rapha (var-get dev-rapha))
      (friedger (var-get dev-friedger))
      (held (rv-mia current-contract))
      (rapha-before (rv-mia rapha))
      (friedger-before (rv-mia friedger))
      (paid (is-ok (pay-devs)))
    )
    (asserts! (is-eq paid (> held u1)) (err u950))
    (asserts! (is-eq (rv-mia current-contract) (if paid u0 held)) (err u951))
    (asserts! (or (not paid)
        (if (is-eq rapha friedger)
          (is-eq (- (rv-mia rapha) rapha-before) held)
          (and (is-eq (- (rv-mia rapha) rapha-before) (/ held u2))
               (is-eq (- (rv-mia friedger) friedger-before) (- held (/ held u2))))))
      (err u952))
    (ok paid)))

;; A change of both halves is pending: the caller's own for one, `other` for the other.
;; Random callers alone almost never get there.
(define-private (rv-propose-both (for-rapha bool) (other principal))
  (let ((mine (if for-rapha (var-get dev-rapha) (var-get dev-friedger)))
        (theirs (if for-rapha (var-get dev-friedger) (var-get dev-rapha)))
        (next-mine (if (is-eq tx-sender mine) none (some tx-sender)))
        (next-theirs (if (is-eq other theirs) none (some other))))
    (var-set next-rapha (if for-rapha next-mine next-theirs))
    (var-set next-friedger (if for-rapha next-theirs next-mine))))

;; Only the current address proposes, only the proposed one confirms, and Friedger's
;; half stays as it is.
(define-private (test-rapha-moves-only-raphas-half (next principal) (confirm bool) (pending bool))
  (let (
      (arranged (if pending (rv-propose-both true next) true))
      (dev (var-get dev-rapha))
      (proposed (var-get next-rapha))
      (other (list (some (var-get dev-friedger)) (var-get next-friedger)))
      (done (if confirm (is-ok (confirm-rapha)) (is-ok (propose-rapha next))))
    )
    (asserts! (is-eq done (if confirm (is-eq (some tx-sender) proposed) (is-eq tx-sender dev))) (err u960))
    (asserts! (is-eq (var-get dev-rapha) (if (and done confirm) tx-sender dev)) (err u961))
    (asserts! (is-eq (var-get next-rapha)
        (if (not done) proposed (if (or confirm (is-eq next dev)) none (some next)))) (err u962))
    (asserts! (is-eq other (list (some (var-get dev-friedger)) (var-get next-friedger))) (err u963))
    (ok done)))

;; The same for Friedger's half.
(define-private (test-friedger-moves-only-friedgers-half (next principal) (confirm bool) (pending bool))
  (let (
      (arranged (if pending (rv-propose-both false next) true))
      (dev (var-get dev-friedger))
      (proposed (var-get next-friedger))
      (other (list (some (var-get dev-rapha)) (var-get next-rapha)))
      (done (if confirm (is-ok (confirm-friedger)) (is-ok (propose-friedger next))))
    )
    (asserts! (is-eq done (if confirm (is-eq (some tx-sender) proposed) (is-eq tx-sender dev))) (err u970))
    (asserts! (is-eq (var-get dev-friedger) (if (and done confirm) tx-sender dev)) (err u971))
    (asserts! (is-eq (var-get next-friedger)
        (if (not done) proposed (if (or confirm (is-eq next dev)) none (some next)))) (err u972))
    (asserts! (is-eq other (list (some (var-get dev-rapha)) (var-get next-rapha))) (err u973))
    (ok done)))
