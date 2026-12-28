;; ============================================================================
;; CLAIRVOYANCE CHECKS for ccd016-swap-vault-mia-v2
;; ============================================================================
;; Each check states every way in which one function can end: what it returns, when
;; (predicate), and every variable that it then writes. SELF is this contract; build.py
;; fills in its principal. README.md says what this doesn't cover.
;;
;; Each setting only changes within its limit, and no other one changes with it.
;; ============================================================================

;; Who may change a setting: the DAO itself and the contracts it has enabled as
;; extensions. `caller-is-extension` is the DAO's answer about the immediate caller.

;;; #[clairvoyance(
;;;   (define-symbol may-set-vault (or (is-eq (tx-sender principal) DAO) (caller-is-extension bool)))
;;; )]

;; At most 50%.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-no-pyth-slippage-bps)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (> (bps uint) u5000)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (<= (bps uint) u5000)))
;;     (var-write SELF.no-pyth-slippage-bps (bps uint))
;;   )
;; )]
(define-public (check-set-no-pyth-slippage-bps (bps uint))
  (set-no-pyth-slippage-bps bps)
)

;; At most 10 STX.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-pyth-fee-budget)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (> (ustx uint) u10000000)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (<= (ustx uint) u10000000)))
;;     (var-write SELF.pyth-fee-budget (ustx uint))
;;   )
;; )]
(define-public (check-set-pyth-fee-budget (ustx uint))
  (set-pyth-fee-budget ustx)
)

;; At most 0.5%.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-maker-spread-bps)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (> (bps uint) u50)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (<= (bps uint) u50)))
;;     (var-write SELF.maker-spread-bps (bps uint))
;;   )
;; )]
(define-public (check-set-maker-spread-bps (bps uint))
  (set-maker-spread-bps bps)
)

;; At most a week.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-window-blocks)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (> (blocks uint) u1008)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (<= (blocks uint) u1008)))
;;     (var-write SELF.window-blocks (blocks uint))
;;   )
;; )]
(define-public (check-set-window-blocks (blocks uint))
  (set-window-blocks blocks)
)

;; At most 10%.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-leeway-bps)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (> (bps uint) u1000)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (<= (bps uint) u1000)))
;;     (var-write SELF.leeway-bps (bps uint))
;;   )
;; )]
(define-public (check-set-leeway-bps (bps uint))
  (set-leeway-bps bps)
)

;; At most 10%.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-slippage-bps)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (> (bps uint) u1000)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (<= (bps uint) u1000)))
;;     (var-write SELF.slippage-bps (bps uint))
;;   )
;; )]
(define-public (check-set-slippage-bps (bps uint))
  (set-slippage-bps bps)
)

;; More than 0, at most 1 BTC.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-max-chunk-sats)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (or (< (sats uint) u1) (> (sats uint) u100000000))))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (> (sats uint) u0) (<= (sats uint) u100000000)))
;;     (var-write SELF.max-chunk-sats (sats uint))
;;   )
;; )]
(define-public (check-set-max-chunk-sats (sats uint))
  (set-max-chunk-sats sats)
)

;; At most 50%.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-dia-band-bps)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (> (bps uint) u5000)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (<= (bps uint) u5000)))
;;     (var-write SELF.dia-band-bps (bps uint))
;;   )
;; )]
(define-public (check-set-dia-band-bps (bps uint))
  (set-dia-band-bps bps)
)

;; At most a day.
;;
;; #[clairvoyance(
;;   (always-explore SELF.set-router-cooldown)
;;   (always-explore SELF.is-dao-or-extension)
;;   (halt
;;     (result (err u16000))
;;     (predicate (not (may-set-vault bool)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (err u16033))
;;     (predicate (and (may-set-vault bool) (> (blocks uint) u144)))
;;     (early-return)
;;   )
;;   (halt
;;     (result (ok true))
;;     (predicate (and (may-set-vault bool) (<= (blocks uint) u144)))
;;     (var-write SELF.router-cooldown-blocks (blocks uint))
;;   )
;; )]
(define-public (check-set-router-cooldown (blocks uint))
  (set-router-cooldown blocks)
)
