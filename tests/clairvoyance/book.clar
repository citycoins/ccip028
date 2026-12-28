;; ============================================================================
;; CLAIRVOYANCE CHECKS for ccd015-redemption-book-mia-stx
;; ============================================================================
;; Each check states every way in which one function can end: what it returns, when
;; (predicate), and every variable that it then writes. SELF is this contract; build.py
;; fills in its principal. README.md says what this doesn't cover.
;;
;; `set-paused` isn't here: it writes `closes-at` at the end of an `and`, and
;; Clairvoyance takes that write as always done.
;; ============================================================================

;; Who may change a setting: the DAO itself and the contracts it has enabled as
;; extensions. `caller-is-extension` is the DAO's answer about the immediate caller.

;;; #[clairvoyance(
;;;   (define-symbol may-set-book (or (is-eq (tx-sender principal) DAO) (caller-is-extension bool)))
;;; )]

;; The smallest deposit: more than 0. No other setting changes with it.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-min-deposit)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u15000))
;;     (predicate (not (may-set-book bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u15001))
;;     (predicate (and (may-set-book bool) (< (amount uint) u1)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok { notification: "set-min-deposit", payload: { min-deposit: (amount uint) } }))
;;     (predicate (and (may-set-book bool) (> (amount uint) u0)))
;;     (var-write SELF.min-deposit (amount uint))
;;   )
;; )]
(define-public (check-set-min-deposit (amount uint))
  (set-min-deposit amount)
)
