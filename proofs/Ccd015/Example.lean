import Ccd015.Paid

/-!
# A run, so that the theorems aren't about nothing

Lean runs the real book and token here, each time that it builds this file: two sellers put 1 and 2 million MIA into the pool at 10 % under par, the book has the STX for half
of it, `clear` sells half of both positions, and a stranger claims for the first seller, or the first seller moves the rest to another pool. After that come calls that the book refuses. The steps are those of `Reached`. The vault and the first MIA token are stand-ins.
-/
namespace Ccd015.Example
open Clarity

clarity_contract Vault from "example/vault.clar" at "SP000000000000000000002Q6VF78.ccd016-swap-vault-mia-v2" version 3
clarity_contract MiaV1 from "example/mia-v1.clar" at "SP466FNC0P7JWTNM2R9T199QRZN1MYEDTAR0KP27.miamicoin-token" version 1

def others : World := [Vault.contract, MiaV1.contract]
def all : World := world ++ others
def alice : Principal := .standard 1
def bob : Principal := .standard 2
def stranger : Principal := .standard 3

/-- 1 billion MIA, of which the two sellers have 1 and 2 million. The staking contract has 2 million STX, so par is 0.002 STX for 1 MIA. -/
def start : State :=
  { Parse.emptyState with
    ft := fun c t q => if c = mia ∧ t = "miamicoin" then (if q = alice then 10 ^ 12 else if q = bob then 2 * 10 ^ 12 else if q = stranger then 997 * 10 ^ 12 else 0) else 0
    supply := fun c t => if c = mia ∧ t = "miamicoin" then 10 ^ 15 else 0
    stx := fun q => if q = stranger then 10 ^ 12 else if (match q with | .contract _ n => n == "ccd014-pox5-staking-mia" | _ => false) then 2 * 10 ^ 12 else 0
    stxSupply := 10 ^ 13 }

/-- One transaction. If it doesn't return `ok`, the run stops. -/
def tx (u : Principal) (f : String) (args : List Value) (s : State) : Option (Value × State) :=
  match transact all 30 u book f args s with
  | .ok (.ok v) t => some (v, t)
  | _ => none

/-- What `clear` can spend arrives in the book, and the week is over. -/
def later (s : State) : State :=
  { s with stx := fun q => if q = book then s.stx q + 2700 * 10 ^ 6 else s.stx q, burnHeight := s.burnHeight + 1008 }

def sold : Option State := do
  let s ← match deploy all 30 Book.contract start with | .ok () s => some s | _ => none
  let (_, s) ← tx Dao.contract.id "update-par" [] s
  let (_, s) ← tx alice "deposit" [.uint 10, .uint (10 ^ 12)] s
  let (_, s) ← tx bob "deposit" [.uint 10, .uint (2 * 10 ^ 12)] s
  let (_, s) ← tx stranger "clear" [] (later s)
  return s

/-- What the first seller has after the claim, in uSTX, what the claim says it paid, and what is still in the position. -/
def claimed : Option (Value × Nat × Option Value) := do
  let (v, t) ← tx stranger "claim-for" [.principal alice] (← sold)
  return (v, t.stx alice, t.map book "positions" (.principal alice))

-- 900 STX for half of 1 million MIA at 0.0018 STX, and the other half is still in the pool
#guard (match claimed with
  | some (.uint 900000000, 900000000, some v) => v == (Pos.value { amount := 500000000000, next := 1, pool := 10 })
  | _ => false)
-- the book owes both sellers 2,700 STX in total, which it has, and holds the 1.5 million MIA that weren't sold
#guard (match sold.map fun s => (s.stx book, s.ft mia "miamicoin" book, s.map book "pools" (.uint 10), s.map book "fills" (fillKey 10 0)) with
  | some (2700000000, 1500000000000, some p, some f) => p == Pool.value { mia := 1500000000000, fills := 1, sellers := 2, owed := 2700000000 } && f == Fill.value { before := 3000000000000, after := 1500000000000, ustx := 2700000000 }
  | _ => false)
-- instead of that, the first seller moves to the pool at 12 % under par: the same 900 STX, the unsold half is in the new pool, and the seller's own MIA balance is still 0
#guard (match (do let (v, t) ← tx alice "move" [.uint 12] (← sold); return (v, t.stx alice, t.ft mia "miamicoin" alice, t.map book "positions" (.principal alice), t.map book "pools" (.uint 12))) with
  | some (.uint 500000000000, 900000000, 0, some v, some p) => v == (Pos.value { amount := 500000000000, next := 0, pool := 12 }) && p == Pool.value { mia := 500000000000, fills := 0, sellers := 1, owed := 0 }
  | _ => false)

/-! What the book refuses (`Refused.lean`), at the limits. The next window closes 1,008 blocks after the clear, so the freeze starts after 864. -/

/-- What a call returns, `blocks` after the clear: the number of its error, or 0 if it works. -/
def answer (blocks : Nat) (u : Principal) (f : String) (args : List Value) : Option Nat := do
  let s ← sold
  match transact all 30 u book f args { s with burnHeight := s.burnHeight + blocks } with
  | .ok (.ok _) _ => some 0
  | .ok (.err (.uint e)) _ => some e
  | _ => none

-- the last block before the freeze, and the first block of it: no withdrawal, and only moves to a cheaper pool
#guard answer 863 alice "withdraw" [.uint (5 * 10 ^ 11)] == some 0 && answer 864 alice "withdraw" [.uint (5 * 10 ^ 11)] == some 15031
#guard answer 863 alice "move" [.uint 9] == some 0 && answer 864 alice "move" [.uint 9] == some 15031 && answer 864 alice "move" [.uint 11] == some 0
-- at most 10 million MIA in one deposit, also in the freeze, and only pools below 50
#guard answer 864 stranger "deposit" [.uint 49, .uint (10 ^ 13)] == some 0 && answer 864 stranger "deposit" [.uint 49, .uint (10 ^ 13 + 1)] == some 15001 && answer 864 stranger "deposit" [.uint 50, .uint (10 ^ 13)] == some 15030
-- no clear before the end of the window
#guard answer 1007 stranger "clear" [] == some 15032 && answer 1008 stranger "clear" [] == some 0
end Ccd015.Example
