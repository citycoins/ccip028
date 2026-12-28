;; Stand-in for ccd016-swap-vault-mia-v2: what the book's `clear` and
;; `preview-clear` call. Like the vault, it forwards all its STX to the book and
;; fails when it has none (no Pyth fee reserve, as at activation).
(define-constant STX_FAIR_BOOK .ccd015-redemption-book-mia-stx)
(define-constant ERR_NO_FUNDS (err u16006))

(define-public (fuel-fair-book)
  (let ((amount (stx-get-balance current-contract)))
    (asserts! (> amount u0) ERR_NO_FUNDS)
    (try! (as-contract? ((with-stx amount))
      (try! (stx-transfer? amount current-contract STX_FAIR_BOOK))
    ))
    (ok amount)
  )
)

(define-read-only (get-config)
  { pyth-fee-budget: u0 }
)
