;; Title: CCD015 developer pay (MIA)
;; Version: 1.0.0
;; Summary: Holds the MIA the ccd015 redemption book sends it (the first 20M MIA
;; the book buys) and, from DEV_VESTS_AT, pays it out half to each developer.
;; Anyone may call pay-devs. No admin and no state: the payout is the
;; contract's whole MIA balance, so MIA sent here by anyone else is paid out
;; too. Not a DAO extension. Deployed from the same address as the book, which
;; names it as .ccd015-dev-pay-mia; the 20M cap is enforced by the book.
;; Spec: SPEC-ccd015-pool-book.md (Developer pay).

(define-constant MIA_TOKEN_V2 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2)

;; rapha.btc and friedger.btc
(define-constant DEV_RAPHA 'SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG)
(define-constant DEV_FRIEDGER 'SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0)

;; burn block, ~6 months after 980312 (2026-12-15)
(define-constant DEV_VESTS_AT u1006600)

(define-constant ERR_DEV_LOCKED (err u15016))
(define-constant ERR_NOTHING_TO_PAY (err u15017))
(define-constant ERR_BALANCE (err u15018))

;; Pay the MIA held here, half to each developer, once vested.
(define-public (pay-devs)
  (let (
      (held (unwrap! (contract-call? MIA_TOKEN_V2 get-balance current-contract)
        ERR_BALANCE
      ))
      (half (/ held u2))
      (rest (- held half))
    )
    (asserts! (>= burn-block-height DEV_VESTS_AT) ERR_DEV_LOCKED)
    ;; a single micro-MIA cannot be split: it waits for the next payout
    (asserts! (> half u0) ERR_NOTHING_TO_PAY)
    (try! (as-contract? ((with-ft MIA_TOKEN_V2 "miamicoin" held))
      (try! (contract-call? MIA_TOKEN_V2 transfer half current-contract DEV_RAPHA none))
      (try! (contract-call? MIA_TOKEN_V2 transfer rest current-contract DEV_FRIEDGER
        none
      ))
    ))
    (ok (print {
      notification: "pay-devs",
      payload: {
        rapha: half,
        friedger: rest,
      },
    }))
  )
)

;; The MIA waiting to be paid and the burn block it can be paid from.
(define-read-only (get-info)
  {
    ;; get-balance never fails; literal principal: read-only code cannot call through a constant
    held: (unwrap-panic (contract-call? 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2
      get-balance current-contract
    )),
    vests-at: DEV_VESTS_AT,
  }
)
