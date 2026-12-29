;; CCIP-028: activate the STX redemption book and the sBTC -> STX vault.
;; Deploy dev pay, vault, book and this proposal from the same address, in that order.
;; Runs only through base-dao; CCD001's approver threshold and sunset are unchanged.
;; No tokenholder vote.
(impl-trait 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.proposal-trait.proposal-trait)

(define-constant DAO 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao)
(define-constant ERR_UNAUTHORIZED (err u28000))
(define-constant ERR_BOOK_ALREADY_INITIALIZED (err u28001))

(define-public (execute (sender principal))
  (begin
    ;; base-dao.execute calls proposals as-contract; a direct call must not initialize
    ;; anything
    (asserts! (and (is-eq contract-caller DAO) (is-eq tx-sender DAO))
      ERR_UNAUTHORIZED
    )
    (asserts!
      (is-eq (contract-call? .ccd015-redemption-book-mia-stx get-par-scaled) u0)
      ERR_BOOK_ALREADY_INITIALIZED
    )

    ;; only the vault needs to be an extension, to withdraw the treasury's sBTC
    (try! (contract-call? 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao
      set-extension .ccd016-swap-vault-mia-v2 true
    ))
    ;; ccd013 would pay out the STX that dao-recall-stx and the vault's sweep return to
    ;; the rewards treasury: turn it off, so the book is the only redemption path
    (try! (contract-call? 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao
      set-extension
      'SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.ccd013-burn-to-exit-mia false
    ))
    (try! (contract-call?
      'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3
      set-allowed 'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token true
    ))

    ;; An earlier version of this proposal is on mainnet with a signal that cannot be
    ;; withdrawn, and its vault would take the treasury's sBTC. It runs only while its
    ;; book has no par: set one, so it can never run. Par would also open that book, so
    ;; pause it first. Its vault stays off, even if that proposal has already run.
    (try! (contract-call?
      'SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P.ccd015-redemption-book-mia-stx
      set-paused true
    ))
    (try! (contract-call?
      'SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P.ccd015-redemption-book-mia-stx
      update-par
    ))
    (try! (contract-call? 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao
      set-extension
      'SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P.ccd016-swap-vault-mia-v2 false
    ))

    ;; the vault's launch settings; the Pyth fee is 0, so no STX is kept back for it
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-window-blocks u288))
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-leeway-bps u1000))
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-slippage-bps u100))
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-max-chunk-sats u1000000))
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-maker-spread-bps u1))
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-dia-band-bps u1000))
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-router-cooldown u1))
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-no-pyth-slippage-bps u1000))
    (try! (contract-call? .ccd016-swap-vault-mia-v2 set-pyth-fee-budget u0))

    ;; 10,000 MIA (6 decimals): about 44% of holder wallets can deposit. The book
    ;; computes par itself.
    (try! (contract-call? .ccd015-redemption-book-mia-stx set-min-deposit u10000000000))
    (try! (contract-call? .ccd015-redemption-book-mia-stx update-par))
    (try! (contract-call? .ccd015-redemption-book-mia-stx set-paused false))
    (print {
      event: "ccip028-activated",
      book: .ccd015-redemption-book-mia-stx,
      vault: .ccd016-swap-vault-mia-v2,
      approved-by: sender,
    })
    ;; funding, swaps and the weekly clear are separate calls, open to anyone
    (ok true)
  )
)
