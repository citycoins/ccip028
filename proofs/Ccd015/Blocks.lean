import Ccd015.Vaults

/-!
# The vault's `as-contract?` blocks

Only inside such a block does the vault act as itself, so only there can its STX and sBTC leave. This lists them all: the function, the allowances, and the one call that the block makes.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

/-- What a block calls: a function of another contract or of the vault itself, or the built-in transfer, and the addresses that are written out among the arguments. -/
inductive Calls where
  | contract (p : Principal) (f : String) (to : List Principal)
  | own (f : String)
  | stxTransfer (to : List Principal)
  | other
deriving DecidableEq, Repr

def addresses : List Expr → List Principal := fun es => es.filterMap fun | .lit (.principal p) => some p | _ => none
def Calls.of : Expr → Calls
  | .tryE (.callContract p f es) => .contract p f (addresses es)
  | .tryE (.call f _) => .own f
  | .tryE (.op .stxTransfer es) => .stxTransfer (addresses es)
  | _ => .other

mutual
/-- All blocks in an expression, with what they allow. -/
def blocks : Expr → List (List Allow × Calls)
  | .lit _ | .var _ => []
  | .let1 _ a b | .seq a b | .unwrapE a b | .unwrapErrE a b => blocks a ++ blocks b
  | .fold _ a b => blocks a ++ blocks b
  | .ite a b c | .matchOpt a _ b c | .matchRes a _ b _ c => blocks a ++ blocks b ++ blocks c
  | .ret a | .tryE a | .filter _ a => blocks a
  | .asSelf a => ([.all], .other) :: blocks a
  | .op _ es | .tuple _ es | .call _ es | .map _ es | .callContract _ _ es | .callTrait _ _ _ es => blocksAll es
  | .asContract ks es b => (ks, Calls.of b) :: (blocksAll es ++ blocks b)
  | .restrict o _ es b => blocks o ++ blocksAll es ++ blocks b
def blocksAll : List Expr → List (List Allow × Calls)
  | [] => []
  | e :: es => blocks e ++ blocksAll es
end

/-- The router, by its address: its code isn't part of these proofs. -/
abbrev router : Principal := .contract 32464745404049057448142986232304861231029543803726 "swap-router-sbtc-stx-jing-v6-1"
example : ∃ n, market = .contract 32464745404049057448142986232304861231029543803726 n := ⟨_, rfl⟩

abbrev wstx : Principal := .contract 29678583018342151864329429461548242956300833255142 "token-stx-v-1-2"

/-- **Every block of the vault.** sBTC goes to the market, the router or the rewards treasury, and STX to the book, the rewards treasury, or as the oracle fee. No block allows everything. -/
theorem vault_blocks : (Vault.contract.fns.flatMap fun (f, fd) => (blocks fd.body).map (f, ·)) = [
    ("dao-recall-sbtc", [.ft "sbtc-token"], .contract sbtc "transfer" [rewards]),
    ("fuel-fair-book", [.stx], .stxTransfer [Book.contract.id]),
    ("jing-place", [.ft "sbtc-token"], .contract market "deposit-token-x" [sbtc]),
    ("jing-refloor", [], .contract market "set-token-x-limit" []),
    ("jing-take", [.ft "sbtc-token", .stx], .contract market "swap" [sbtc, wstx]),
    ("router-swap", [.ft "sbtc-token", .stx], .contract router "smart-swap-sbtc-for-stx" []),
    ("router-swap-split", [.ft "sbtc-token", .stx], .contract router "swap-sbtc-for-stx" []),
    ("router-swap-split-dia", [.ft "sbtc-token"], .contract router "swap-sbtc-for-stx" []),
    ("sweep", [.ft "sbtc-token"], .contract sbtc "transfer" [rewards]),
    ("sweep", [.stx], .stxTransfer [rewards]),
    ("vault-mid", [.stx], .own "current-mid"),
    ("reclaim-core", [], .contract market "cancel-token-x-deposit" [sbtc])] := by decide +kernel
end Ccd015
