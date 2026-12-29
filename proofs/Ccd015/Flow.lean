import Clarity.Auto
import Clarity.Allowances

/-! # An `as-contract?` block takes no more from its contract than its allowances say: the library's `asContract_caps`, for the calls of a world -/
namespace Ccd015
open Clarity

theorem block_caps {w : World} {d : Nat} {env : List (String × Value)} {me u v : Principal} {body : Expr} {as : List Allowance} (hall : hasAll as = false) (s : State) :
    (closeAsContract me as s (eval ⟨callN w d, w.fit⟩ ⟨u, v, me⟩ env body s.clearMoved)).Then fun t =>
      s.stx me ≤ t.stx me + capStx as ∧ ∀ p n, s.ft p n me ≤ t.ft p n me + capFt p n as :=
  (asContract_caps (callN_falls w d) hall ⟨u, v, me⟩ env body s).imp fun _ k => ⟨k.1, k.2⟩
end Ccd015
