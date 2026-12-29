import Ccd015.ClearCall

/-!
# The book's own functions, and all calls together
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-! What the arguments look like if the call runs at all. -/
theorem called {w : World} {d : Nat} {ctx : Ctx} {p : Principal} {f : String} {args : List Value} {s : State} {fd : FnDef} (hf : w.find p f = some fd) {P : State → Prop}
    (h : (bindParams fd.params args).isSome = true → takes fd.types args = true → (callN w (d + 1) false ctx p f args s).Then P) : (callN w (d + 1) false ctx p f args s).Then P := by
  by_cases h1 : (bindParams fd.params args).isSome = true
  · by_cases h2 : takes fd.types args = true
    · exact h h1 h2
    · rw [callN_succ, hf]; dsimp only
      split
      · trivial
      · split
        · trivial
        · first | trivial | (split <;> first | trivial | (rename_i e; exact absurd e h2))
  · rw [callN_succ, hf]; dsimp only
    split
    · trivial
    · split
      · trivial
      · rename_i e; exact absurd (by rw [e]; rfl) h1
theorem args0 {args : List Value} (h : (bindParams [] args).isSome = true) : args = [] := by
  cases args with
  | nil => rfl
  | cons => cases h
theorem args1 {n : String} {args : List Value} (h : (bindParams [n] args).isSome = true) : ∃ a, args = [a] := by
  rcases args with _ | ⟨a, _ | ⟨b, r⟩⟩ <;> first | exact ⟨_, rfl⟩ | cases h
theorem args2 {n m : String} {args : List Value} (h : (bindParams [n, m] args).isSome = true) : ∃ a b, args = [a, b] := by
  rcases args with _ | ⟨a, _ | ⟨b, _ | ⟨c, r⟩⟩⟩ <;> first | exact ⟨_, _, rfl⟩ | cases h
theorem isUint {a : Value} (h : Shape.uint.holds a = true) : ∃ n, a = .uint n := by cases a <;> first | exact ⟨_, rfl⟩ | simp [Shape.holds, Shape.holdsFields] at h
theorem isBool {a : Value} (h : Shape.bool.holds a = true) : ∃ n, a = .bool n := by cases a <;> first | exact ⟨_, rfl⟩ | simp [Shape.holds, Shape.holdsFields] at h
theorem isPrincipal {a : Value} (h : Shape.principal.holds a = true) : ∃ q, a = .principal q := by cases a <;> first | exact ⟨_, rfl⟩ | simp [Shape.holds, Shape.holdsFields] at h
theorem arePrincipals : ∀ {vs : List Value}, Shape.principal.holdsAll vs = true → ∃ qs : List Principal, vs = qs.map .principal
  | [], _ => ⟨[], rfl⟩
  | v :: vs, h => by
    simp only [Shape.holdsAll, Bool.and_eq_true] at h
    obtain ⟨q, rfl⟩ := isPrincipal h.1
    obtain ⟨qs, rfl⟩ := arePrincipals h.2
    exact ⟨q :: qs, rfl⟩

/-- A call to the book. -/
theorem book_keeps {d : Nat} (ih : AllKeep o d) {ctx : Ctx} {f : String} {args : List Value} {s : State} (hw : ctx.sender ≠ book) (h : Inv s) :
    (callN (world ++ o) (d + 1) true ctx book f args s).Then Inv := by
  have hfind : ∀ f, (world ++ o).find book f = lookup Book.contract.fns f := fun f => rfl
  cases hf : (world ++ o).find book f with
  | none => rw [callN_succ, hf]; trivial
  | some fd =>
    by_cases k1 : fd.kind = .priv
    · rw [callN_succ, hf]; simp only [k1, and_self, ite_true]; trivial
    by_cases k2 : fd.kind = .readOnly
    · exact (readOnly_run _ _ _ _ _ _ _ _ hf k2).thn fun _ _ e => e ▸ h
    have hm : ∀ x ∈ Book.contract.fns, x.2.kind = .priv ∨ x.2.kind = .readOnly ∨ x.1 ∈ ["is-dao-or-extension", "callback", "set-paused", "dao-recall-stx", "set-min-deposit", "update-par", "deposit",
      "withdraw", "move", "claim", "claim-for", "claim-many", "clear"] := by decide
    have hm := ((hm _ (lookup_mem (by rw [← hfind]; exact hf))).resolve_left k1).resolve_left k2
    rw [callN_ext _ _ _ _ _ _ _ (fun fd' h' => by rw [hf] at h'; cases h'; exact k1)]
    have up : ∀ k, (callN (world ++ o) (d + 1 + k) false ⟨ctx.sender, ctx.self, book⟩ book f args s).May (Ends s) → (callN (world ++ o) (d + 1) false ⟨ctx.sender, ctx.self, book⟩ book f args s).Then Inv :=
      fun k hx => .upto (callN_upto _ _ _ _ _ _ _ _ _) (hx.thn fun _ _ e => e.inv h)
    refine called hf fun h1 h2 => ?_
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hm
    clear k1 k2
    generalize ctx.sender = u at *
    generalize ctx.self = v at *
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    · cases (world.found.Book.«is-dao-or-extension» o).symm.trans hf
      obtain rfl := args0 h1
      exact (dao_run o d u v s).thn fun _ _ e => e.1 ▸ h
    · cases (world.found.Book.«callback» o).symm.trans hf
      obtain ⟨a, b, rfl⟩ := args2 h1
      simp only [Book.«callback», takes, Bool.and_true, Bool.and_eq_true] at h2
      refine Out.May.thn (Q := fun _ t => t = s) ?_ fun _ _ e => e ▸ h
      obtain ⟨q, rfl⟩ := isPrincipal h2.1
      have h3 := h2.2
      simp only [clar_find]
      run_may [h3]; rfl
    · cases (world.found.Book.«set-paused» o).symm.trans hf
      obtain ⟨a, rfl⟩ := args1 h1
      simp only [Book.«set-paused», takes, Bool.and_true] at h2
      obtain ⟨n, rfl⟩ := isBool h2
      exact up 1 (paused_run o d u v h n)
    · cases (world.found.Book.«dao-recall-stx» o).symm.trans hf
      obtain rfl := args0 h1
      exact up 1 (recall_run o d u v h)
    · cases (world.found.Book.«set-min-deposit» o).symm.trans hf
      obtain ⟨a, rfl⟩ := args1 h1
      simp only [Book.«set-min-deposit», takes, Bool.and_true] at h2
      obtain ⟨n, rfl⟩ := isUint h2
      exact up 1 (minDeposit_run o d u v h n)
    · cases (world.found.Book.«update-par» o).symm.trans hf
      obtain rfl := args0 h1
      exact up 1 (updatePar_run o d u v h)
    · cases (world.found.Book.«deposit» o).symm.trans hf
      obtain ⟨a, b, rfl⟩ := args2 h1
      simp only [Book.«deposit», takes, Bool.and_true, Bool.and_eq_true] at h2
      obtain ⟨n, rfl⟩ := isUint h2.1
      obtain ⟨m, rfl⟩ := isUint h2.2
      exact up 5 ((deposit_run o d u v h hw n m).imp id fun _ _ => EndsBy.ends).may
    · cases (world.found.Book.«withdraw» o).symm.trans hf
      obtain ⟨a, rfl⟩ := args1 h1
      simp only [Book.«withdraw», takes, Bool.and_true] at h2
      obtain ⟨n, rfl⟩ := isUint h2
      exact up 5 ((withdraw_run o d u v h n).imp id fun _ _ => EndsBy.ends).may
    · cases (world.found.Book.«move» o).symm.trans hf
      obtain ⟨a, rfl⟩ := args1 h1
      simp only [Book.«move», takes, Bool.and_true] at h2
      obtain ⟨n, rfl⟩ := isUint h2
      exact up 5 ((move_run o d u v h n).imp id fun _ _ => EndsBy.ends).may
    · cases (world.found.Book.«claim» o).symm.trans hf
      obtain rfl := args0 h1
      exact up 6 (claim_ends o d u v h)
    · cases (world.found.Book.«claim-for» o).symm.trans hf
      obtain ⟨a, rfl⟩ := args1 h1
      simp only [Book.«claim-for», takes, Bool.and_true] at h2
      obtain ⟨q, rfl⟩ := isPrincipal h2
      exact up 5 (claimFor_ends o d u v h q)
    · cases (world.found.Book.«claim-many» o).symm.trans hf
      obtain ⟨a, rfl⟩ := args1 h1
      simp only [Book.«claim-many», takes, Bool.and_true] at h2
      have : ∃ vs, a = .list vs := by cases a <;> first | exact ⟨_, rfl⟩ | simp [Shape.holds, Shape.holdsFields] at h2
      obtain ⟨vs, rfl⟩ := this
      simp only [Shape.holds, Bool.and_eq_true] at h2
      obtain ⟨qs, rfl⟩ := arePrincipals h2.2
      exact up 6 (claimMany_ends o d u v h qs)
    · cases (world.found.Book.«clear» o).symm.trans hf
      obtain rfl := args0 h1
      exact clear_keeps o ih u v hw h

/-- **Every call keeps the property**: to any function of any contract, from any contract and any sender but the book itself. -/
theorem all_keep : ∀ d, AllKeep o d
  | 0 => fun _ _ _ _ _ _ _ _ _ => by rw [callN_zero]; trivial
  | d + 1 => fun inter ctx p f args s hs hw h => by
    by_cases hb : p = book
    · subst hb
      have := hs.resolve_right fun e => e.1 rfl
      subst this
      exact book_keeps o (all_keep d) hw h
    · by_cases hm : p = mia
      · subst hm; exact mia_keeps o (all_keep d) (hs.imp id And.right) hw h
      · exact fn_keeps o (all_keep d) hb (hs.imp id And.right) hw h fun e => absurd e hm
end Ccd015
