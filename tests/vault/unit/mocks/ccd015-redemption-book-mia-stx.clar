;; book stub: the vault only sends STX here and reports the fuel
(define-public (note-fuel (amount uint)) (if (> amount u0) (ok true) (err u15000)))
