;; ============================================================================
;; CLAIRVOYANCE CHECKS for ccd015-dev-pay-mia
;; ============================================================================
;; Each check states every way in which one function can end: what it returns, when
;; (predicate), and every variable that it then writes. SELF is this contract; build.py
;; fills in its principal. README.md says what this doesn't cover.
;; ============================================================================

;; ----------------------------------------------------------------------------
;; Rapha: only the current address proposes a new one. That changes neither address,
;; and proposing the current one withdraws the proposal.
;; ----------------------------------------------------------------------------

;; #[clairvoyance(
;;   (always-explore SELF.propose-rapha)
;;   (define-symbol current-rapha (loaded-var SELF.dev-rapha (dev-rapha principal)))
;;   (halt
;;     (result (err u15035))
;;     (predicate (not (is-eq (contract-caller principal) (current-rapha principal))))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok { notification: "propose-rapha", payload: { from: (contract-caller principal), next: (next principal) } }))
;;     (predicate (and
;;       (is-eq (contract-caller principal) (current-rapha principal))
;;       (not (is-eq (contract-caller principal) (next principal)))
;;     ))
;;     (var-write SELF.next-rapha (some (next principal)))
;;   )
;;   (halt
;;     (result (ok { notification: "propose-rapha", payload: { from: (contract-caller principal), next: (next principal) } }))
;;     (predicate (is-eq (contract-caller principal) (current-rapha principal) (next principal)))
;;     (var-write SELF.next-rapha none)
;;   )
;; )]
(define-public (check-propose-rapha (next principal))
  (propose-rapha next)
)

;; Only the proposed address confirms. It gets Rapha's half; Friedger's stays as it is.
;;
;; #[clairvoyance(
;;   (always-explore SELF.confirm-rapha)
;;   (define-symbol proposed-rapha (loaded-var SELF.next-rapha (next-rapha (optional principal))))
;;   (halt
;;     (result (err u15036))
;;     (predicate (not (is-eq (proposed-rapha (optional principal)) (some (contract-caller principal)))))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok { notification: "confirm-rapha", payload: { dev: (contract-caller principal) } }))
;;     (predicate (is-eq (proposed-rapha (optional principal)) (some (contract-caller principal))))
;;     (var-write SELF.dev-rapha (contract-caller principal))
;;     (var-write SELF.next-rapha none)
;;   )
;; )]
(define-public (check-confirm-rapha)
  (confirm-rapha)
)

;; ----------------------------------------------------------------------------
;; Friedger: only the current address proposes a new one. That changes neither address,
;; and proposing the current one withdraws the proposal.
;; ----------------------------------------------------------------------------

;; #[clairvoyance(
;;   (always-explore SELF.propose-friedger)
;;   (define-symbol current-friedger (loaded-var SELF.dev-friedger (dev-friedger principal)))
;;   (halt
;;     (result (err u15035))
;;     (predicate (not (is-eq (contract-caller principal) (current-friedger principal))))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok { notification: "propose-friedger", payload: { from: (contract-caller principal), next: (next principal) } }))
;;     (predicate (and
;;       (is-eq (contract-caller principal) (current-friedger principal))
;;       (not (is-eq (contract-caller principal) (next principal)))
;;     ))
;;     (var-write SELF.next-friedger (some (next principal)))
;;   )
;;   (halt
;;     (result (ok { notification: "propose-friedger", payload: { from: (contract-caller principal), next: (next principal) } }))
;;     (predicate (is-eq (contract-caller principal) (current-friedger principal) (next principal)))
;;     (var-write SELF.next-friedger none)
;;   )
;; )]
(define-public (check-propose-friedger (next principal))
  (propose-friedger next)
)

;; Only the proposed address confirms. It gets Friedger's half; Rapha's stays as it is.
;;
;; #[clairvoyance(
;;   (always-explore SELF.confirm-friedger)
;;   (define-symbol proposed-friedger (loaded-var SELF.next-friedger (next-friedger (optional principal))))
;;   (halt
;;     (result (err u15036))
;;     (predicate (not (is-eq (proposed-friedger (optional principal)) (some (contract-caller principal)))))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok { notification: "confirm-friedger", payload: { dev: (contract-caller principal) } }))
;;     (predicate (is-eq (proposed-friedger (optional principal)) (some (contract-caller principal))))
;;     (var-write SELF.dev-friedger (contract-caller principal))
;;     (var-write SELF.next-friedger none)
;;   )
;; )]
(define-public (check-confirm-friedger)
  (confirm-friedger)
)
