;; Title: CCD015 developer pay (MIA)
;; Version: 1.0.0
;; Summary: Receives the first 20M MIA the ccd015 book buys (the book enforces the
;; cap) and, from DEV_VESTS_AT, pays out its whole MIA balance, half to each
;; developer. Anyone may call pay-devs; there is no admin. Each developer can move
;; their half to a new address, e.g. a post-quantum one.
;; Deployed from the book's address. Spec: SPEC-ccd015-pool-book.md (Developer pay).

(define-constant MIA_TOKEN_V2 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2)

;; rapha.btc and friedger.btc, until either moves to a new address
(define-data-var dev-rapha principal 'SP3PG1594FP1PS252REV00W2SB08VQ0PTZRJ872SG)
(define-data-var dev-friedger principal 'SP3ESHH5K4RDSN7Z0CE1X4S674FT85HZW7DAR1HT0)

;; proposed new addresses, until they confirm
(define-data-var next-rapha (optional principal) none)
(define-data-var next-friedger (optional principal) none)

;; burn block, ~6 months after 980312 (2026-12-15)
(define-constant DEV_VESTS_AT u1006600)

(define-constant ERR_DEV_LOCKED (err u15016))
(define-constant ERR_NOTHING_TO_PAY (err u15017))
(define-constant ERR_BALANCE (err u15018))
(define-constant ERR_NOT_DEV (err u15035))
(define-constant ERR_NOT_PROPOSED (err u15036))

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
    ;; one micro-MIA cannot be split: it waits for the next payout
    (asserts! (> half u0) ERR_NOTHING_TO_PAY)
    (try! (as-contract? ((with-ft MIA_TOKEN_V2 "miamicoin" held))
      (try! (contract-call? MIA_TOKEN_V2 transfer half current-contract
        (var-get dev-rapha) none
      ))
      (try! (contract-call? MIA_TOKEN_V2 transfer rest current-contract
        (var-get dev-friedger) none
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

;; --- moving a developer's address -----------------------------------------
;; The current address proposes `next`, and `next` confirms. Proposing again
;; replaces the proposal, proposing the current address cancels it. One pair of
;; functions per developer, so neither can touch the other's half.

;; Rapha's half
(define-public (propose-rapha (next principal))
  (begin
    (asserts! (is-eq contract-caller (var-get dev-rapha)) ERR_NOT_DEV)
    (var-set next-rapha
      (if (is-eq next contract-caller)
        none
        (some next)
      ))
    (ok (print {
      notification: "propose-rapha",
      payload: {
        from: contract-caller,
        next: next,
      },
    }))
  )
)

(define-public (confirm-rapha)
  (begin
    (asserts! (is-eq (some contract-caller) (var-get next-rapha))
      ERR_NOT_PROPOSED
    )
    (var-set dev-rapha contract-caller)
    (var-set next-rapha none)
    (ok (print {
      notification: "confirm-rapha",
      payload: { dev: contract-caller },
    }))
  )
)

;; Friedger's half
(define-public (propose-friedger (next principal))
  (begin
    (asserts! (is-eq contract-caller (var-get dev-friedger)) ERR_NOT_DEV)
    (var-set next-friedger
      (if (is-eq next contract-caller)
        none
        (some next)
      ))
    (ok (print {
      notification: "propose-friedger",
      payload: {
        from: contract-caller,
        next: next,
      },
    }))
  )
)

(define-public (confirm-friedger)
  (begin
    (asserts! (is-eq (some contract-caller) (var-get next-friedger))
      ERR_NOT_PROPOSED
    )
    (var-set dev-friedger contract-caller)
    (var-set next-friedger none)
    (ok (print {
      notification: "confirm-friedger",
      payload: { dev: contract-caller },
    }))
  )
)

;; The MIA waiting to be paid and the burn block it can be paid from.
(define-read-only (get-info)
  {
    ;; get-balance never fails; read-only code needs the literal principal
    held: (unwrap-panic (contract-call? 'SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2
      get-balance current-contract
    )),
    vests-at: DEV_VESTS_AT,
    rapha: (var-get dev-rapha),
    friedger: (var-get dev-friedger),
    next-rapha: (var-get next-rapha),
    next-friedger: (var-get next-friedger),
  }
)
