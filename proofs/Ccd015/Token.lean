import Ccd015.Runs
import Ccd015.State

/-! # The two calls of the MIA token that the book makes: `transfer` and `burn` -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

/-- What a transfer or a burn of MIA leaves alone, and what it counts as moved. -/
structure MiaMoved (s s' : State) (src : Principal) (a : Nat) : Prop where
  var : s'.var = s.var
  map : s'.map = s.map
  stx : s'.stx = s.stx
  moved : s'.moved = (src, mia, "miamicoin", a) :: s.moved
  others : s'.nftMoved = s.nftMoved ∧ s'.stxMoved = s.stxMoved

variable (o : World)

theorem transfer_run {me : Principal} (d : Nat) (src v dst : Principal) (a : Nat) (s : State) :
    (callN (world ++ o) (d + 1) true ⟨src, v, me⟩ mia "transfer" [.uint a, .principal src, .principal dst, .none] s).Runs
      (s.ft mia "miamicoin" dst + a ≤ maxUint ∧ tooMuchMoved s src mia "miamicoin" a = false)
      fun r s' => (r = .ok (.bool true) ∧ MiaMoved s s' src a ∧ src ≠ dst ∧ a ≤ s.ft mia "miamicoin" src ∧
          ∀ p, s'.ft mia "miamicoin" p = if p = dst then s.ft mia "miamicoin" dst + a else if p = src then s.ft mia "miamicoin" src - a else s.ft mia "miamicoin" p) ∨
        (∃ e, r = .err e) ∧ s' = s ∧ ¬(a ≠ 0 ∧ src ≠ dst ∧ a ≤ s.ft mia "miamicoin" src) := by
  simp only [clar_find]
  by_cases c1 : a = 0
  · run_step [c1]; exact .inr ⟨⟨_, rfl⟩, rfl, fun h => h.1 c1⟩
  by_cases c2 : src = dst
  · run_step [c1, c2]; exact .inr ⟨⟨_, rfl⟩, rfl, fun h => h.2.1 c2⟩
  by_cases c3 : s.ft (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" src < a
  · run_step [c1, c2, c3]; exact .inr ⟨⟨_, rfl⟩, rfl, fun h => by have := h.2.2; omega⟩
  by_cases c4 : s.ft (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" dst + a ≤ maxUint
  case neg => run_step [c1, c2, c3, c4]; exact fun h => c4 h.1
  cases c5 : tooMuchMoved s src (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" a
  case true => run_step [c1, c2, c3, c4, c5]; exact fun h => by simp at h
  run_step [c1, c2, c3, c4, c5]
  refine .inl ⟨rfl, ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩, c2, by omega, fun p => ?_⟩
  simp only [State.move, State.setFt, true_and]

theorem burn_run (d : Nat) (src v : Principal) (a : Nat) (s : State) :
    (callN (world ++ o) (d + 1) true ⟨src, v, book⟩ mia "burn" [.uint a, .principal src] s).Runs (a ≤ s.supply mia "miamicoin" ∧ tooMuchMoved s src mia "miamicoin" a = false)
      fun r s' => (r = .ok (.bool true) ∧ MiaMoved s s' src a ∧ a ≤ s.ft mia "miamicoin" src ∧
          ∀ p, s'.ft mia "miamicoin" p = if p = src then s.ft mia "miamicoin" src - a else s.ft mia "miamicoin" p) ∨
        (∃ e, r = .err e) ∧ s' = s ∧ ¬(a ≠ 0 ∧ a ≤ s.ft mia "miamicoin" src) := by
  simp only [clar_find]
  by_cases c1 : a = 0
  · run_step [c1]; exact .inr ⟨⟨_, rfl⟩, rfl, fun h => h.1 c1⟩
  by_cases c3 : s.ft (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" src < a
  · run_step [c1, c3]; exact .inr ⟨⟨_, rfl⟩, rfl, fun h => by have := h.2; omega⟩
  by_cases c4 : a ≤ s.supply (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin"
  case neg => run_step [c1, c3, c4]; exact fun h => c4 h.1
  cases c5 : tooMuchMoved s src (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" a
  case true => run_step [c1, c3, c4, c5]; exact fun h => by simp at h
  run_step [c1, c3, c4, c5]
  refine .inl ⟨rfl, ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩, by omega, fun p => ?_⟩
  simp only [State.move, State.setFt, State.setSupply, true_and]
/-- Only the MIA of `u` can have become less. -/
structure MiaKept (s s' : State) (u : Principal) : Prop where
  var : s'.var = s.var
  map : s'.map = s.map
  stx : s'.stx = s.stx
  ft : ∀ p, p ≠ u → s.ft mia "miamicoin" p ≤ s'.ft mia "miamicoin" p

theorem MiaKept.refl {s : State} {u} : MiaKept s s u := ⟨rfl, rfl, rfl, fun _ _ => Nat.le_refl _⟩

theorem moved_log (s : State) (v u c t a) : tooMuchMoved (s.log v) u c t a = tooMuchMoved s u c t a := rfl

/-- Whoever calls `transfer`, with whatever arguments: it only takes MIA from the sender of the transaction. -/
theorem transfer_any (d : Nat) (u v : Principal) (args : List Value) (s : State) :
    (callN (world ++ o) (d + 1) false ⟨u, v, mia⟩ mia "transfer" args s).May fun _ s' => MiaKept s s' u := by
  simp only [clar_find]
  rcases args with _ | ⟨a, _ | ⟨f, _ | ⟨t, _ | ⟨m, _ | ⟨x, r⟩⟩⟩⟩⟩
  case nil => run_may
  case cons.nil => run_may
  case cons.cons.nil => run_may
  case cons.cons.cons.nil => run_may
  case cons.cons.cons.cons.cons => run_may
  cases a <;> try (run_may; done)
  cases f <;> try (run_may; done)
  cases t <;> try (run_may; done)
  rename_i a src dst
  cases m <;> try (run_may; done)
  case' some y =>
    by_cases ht : (Shape.buff 34).holds y = true
    case neg => run_may [ht]
  case' none => have ht : Shape.uint.holds (.uint 0) = true := rfl
  all_goals
    by_cases c0 : src = u
    case neg => run_may [ht, c0]; exact .refl
    subst c0
    by_cases c1 : a = 0
    · run_may [ht, c1]; exact ⟨rfl, rfl, rfl, fun _ _ => Nat.le_refl _⟩
    by_cases c2 : src = dst
    · run_may [ht, c1, c2]; exact ⟨rfl, rfl, rfl, fun _ _ => Nat.le_refl _⟩
    by_cases c3 : s.ft (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" src < a
    · run_may [ht, c1, c2, c3]; exact ⟨rfl, rfl, rfl, fun _ _ => Nat.le_refl _⟩
    by_cases c4 : s.ft (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" dst + a ≤ maxUint
    case neg => run_may [ht, c1, c2, c3, c4]
    by_cases c5 : tooMuchMoved s src (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" a = true
    · run_may [ht, c1, c2, c3, c4, moved_log, c5]
    run_may [ht, c1, c2, c3, c4, moved_log, c5]
    refine ⟨rfl, rfl, rfl, fun p hp => ?_⟩
    simp only [State.move, State.setFt, true_and, hp]
    split
    · rename_i e; rw [← e.2]; exact Nat.le_add_right _ _
    · exact Nat.le_refl _

/-- The same for `burn`. -/
theorem burn_any (d : Nat) (u v : Principal) (args : List Value) (s : State) :
    (callN (world ++ o) (d + 1) false ⟨u, v, mia⟩ mia "burn" args s).May fun _ s' => MiaKept s s' u := by
  simp only [clar_find]
  rcases args with _ | ⟨a, _ | ⟨f, _ | ⟨x, r⟩⟩⟩
  case nil => run_may
  case cons.nil => run_may
  case cons.cons.cons => run_may
  cases a <;> try (run_may; done)
  cases f <;> try (run_may; done)
  rename_i a src
  by_cases c0 : u = src
  case neg => run_may [c0]; exact .refl
  subst c0
  by_cases c1 : a = 0
  · run_may [c1]; exact .refl
  by_cases c3 : s.ft (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" u < a
  · run_may [c1, c3]; exact .refl
  by_cases c4 : a ≤ s.supply (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin"
  case neg => run_may [c1, c3, c4]
  by_cases c5 : tooMuchMoved s u (Principal.contract 32712953068614272552629536092024418915323159366471 "miamicoin-token-v2") "miamicoin" a = true
  · run_may [c1, c3, c4, c5]
  run_may [c1, c3, c4, c5]
  refine ⟨rfl, rfl, rfl, fun p hp => ?_⟩
  simp only [State.move, State.setFt, State.setSupply, true_and, hp]; exact Nat.le_refl _
end Ccd015
