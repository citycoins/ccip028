import Ccd015.VaultSafe
import Ccd015.Example

/-!
# A run with the real vault and developer pay

The same sale as in `Example`, but with the deployed sources around the book: `clear` fetches the STX from the vault, the developers get MIA, and what the theorems about the vault ask for is there after deployment.
-/
namespace Ccd015.ExampleVault
open Clarity
open Ccd015.Example (alice bob stranger start)

def every : World := Ccd015.all ++ [Example.MiaV1.contract]
def tx (u p : Principal) (f : String) (args : List Value) (s : State) : Option (Value × State) :=
  match transact every 30 u p f args s with
  | .ok v t => some (v, t)
  | _ => none
def deployed : Option State := every.foldlM (fun s c => match deploy every 30 c s with | .ok () t => some t | _ => none) start

/-- A `uint` in a data variable. -/
def held (s : State) (p : Principal) (n : String) : Bool := match s.var p n with | some (.uint _) => true | _ => false
-- the conditions of `anyone_takes` and of `VaultUp` hold after deployment
#guard (deployed.map fun s => held s vault "pyth-fee-budget" && held s vault "max-chunk-sats" && held s market "min-token-x-deposit" && held s market "min-token-y-deposit" && held s market "current-cycle"
  && s.var vault "batch-start" == some .none) == some true

/-- 2,700 STX arrive in the vault, not in the book, and the week is over. -/
def later (s : State) : State :=
  { s with stx := fun q => if q = vault then s.stx q + 2700 * 10 ^ 6 else s.stx q, burnHeight := s.burnHeight + 1008 }
def sold : Option State := do
  let s ← deployed
  let (_, s) ← tx dao book "update-par" [] s
  let (_, s) ← tx alice book "deposit" [.uint 10, .uint (10 ^ 12)] s
  let (_, s) ← tx bob book "deposit" [.uint 10, .uint (2 * 10 ^ 12)] s
  let (_, s) ← tx stranger book "clear" [] (later s)
  return s
def said (r : Option (Value × State)) (v : Value) : Bool := match r with | some (w, _) => w == v | none => false

-- the vault's 2,700 STX are with the book, half of the 3 million MIA are sold, and the developers have them
#guard (sold.map fun s => (s.stx vault, s.stx book, s.ft mia "miamicoin" book, s.ft mia "miamicoin" devPay)) == some (0, 2700000000, 1500000000000, 1500000000000)
-- a stranger can't change a setting, and the DAO can
#guard said (sold.bind (tx stranger vault "set-slippage-bps" [.uint 100])) (.err (.uint 16000))
#guard said (sold.bind (tx dao vault "set-slippage-bps" [.uint 100])) (.ok (.bool true))
-- nobody can pay the developers early, and anyone can at block 1,006,600
#guard said (sold.bind (tx stranger devPay "pay-devs" [])) (.err (.uint 15016))
#guard (sold.bind fun s => (tx stranger devPay "pay-devs" [] { s with burnHeight := 1006600 }).map fun (_, t) => t.ft mia "miamicoin" devPay) == some 0
end Ccd015.ExampleVault
