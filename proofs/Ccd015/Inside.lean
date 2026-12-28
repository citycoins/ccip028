import Clarity.Auto

/-!
# What a call can change, next to unknown contracts

`changesOnly` of lean-clarity follows the source of a function and of all that it calls. If that works in a few known contracts `w`, it also works with any others `o` next to them:
the function never gets there.
-/
namespace Ccd015
open Clarity

mutual
theorem inside_mono {w w' : World} {cells : List Cell} {sub sub' : Principal → String → List (Option Value) → Bool} {self : Principal} (h : ∀ p f vs, sub p f vs = true → sub' p f vs = true) :
    ∀ (e : Expr) (k : Known), e.inside w false cells sub self k = true → e.inside w' false cells sub' self k = true
  | .lit _, _, _ | .var _, _, _ => rfl
  | .ret e, k, he | .tryE e, k, he | .asSelf e, k, he => by simp only [Expr.inside] at he ⊢; exact inside_mono h e _ he
  | .let1 _ a b, k, he | .seq a b, k, he | .unwrapE a b, k, he | .unwrapErrE a b, k, he => by
    simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨inside_mono h a _ he.1, inside_mono h b _ he.2⟩
  | .ite a b c, k, he => by
    simp only [Expr.inside, Bool.and_eq_true] at he ⊢
    refine ⟨inside_mono h a _ he.1, ?_⟩
    have := he.2
    split <;> rename_i e <;> simp only [e] at this ⊢
    · exact inside_mono h b _ this
    · exact inside_mono h c _ this
    · simp only [Bool.and_eq_true] at this ⊢; exact ⟨inside_mono h b _ this.1, inside_mono h c _ this.2⟩
  | .matchOpt a n b c, k, he => by
    simp only [Expr.inside, Bool.and_eq_true] at he ⊢
    refine ⟨⟨inside_mono h a _ he.1.1, inside_mono h c _ he.1.2⟩, ?_⟩
    have := he.2
    split
    · rfl
    · split at this
      · rename_i e _ e'; exact absurd e' e
      · exact inside_mono h b _ this
  | .matchRes a n b m c, k, he => by
    simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨⟨inside_mono h a _ he.1.1, inside_mono h b _ he.1.2⟩, inside_mono h c _ he.2⟩
  | .op o es, k, he => by simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨he.1, insideAll_mono h es _ he.2⟩
  | .tuple _ es, k, he => by simp only [Expr.inside] at he ⊢; exact insideAll_mono h es _ he
  | .call f es, k, he | .callContract _ f es, k, he => by simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨insideAll_mono h es _ he.1, h _ _ _ he.2⟩
  | .callTrait x t f es, k, he => by
    simp only [Expr.inside, Bool.and_eq_true] at he ⊢
    refine ⟨insideAll_mono h es _ he.1, ?_⟩
    have := he.2
    split at this
    · exact h _ _ _ this
    · simp at this
  | .asContract _ es b, k, he => by simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨insideAll_mono h es _ he.1, inside_mono h b _ he.2⟩
  | .restrict a _ es b, k, he => by simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨⟨inside_mono h a _ he.1.1, insideAll_mono h es _ he.1.2⟩, inside_mono h b _ he.2⟩
  | .fold f a b, k, he => by simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨⟨h _ _ _ he.1.1, inside_mono h a _ he.1.2⟩, inside_mono h b _ he.2⟩
  | .map f es, k, he => by simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨h _ _ _ he.1, insideAll_mono h es _ he.2⟩
  | .filter f a, k, he => by simp only [Expr.inside, Bool.and_eq_true] at he ⊢; exact ⟨h _ _ _ he.1, inside_mono h a _ he.2⟩
theorem insideAll_mono {w w' : World} {cells : List Cell} {sub sub' : Principal → String → List (Option Value) → Bool} {self : Principal} (h : ∀ p f vs, sub p f vs = true → sub' p f vs = true) :
    ∀ (es : List Expr) (k : Known), insideAll w false cells sub self k es = true → insideAll w' false cells sub' self k es = true
  | [], _, _ => rfl
  | e :: es, k, he => by simp only [insideAll, Bool.and_eq_true] at he ⊢; exact ⟨inside_mono h e _ he.1, insideAll_mono h es _ he.2⟩
end

theorem callInside_append {w o : World} {l : Limits} (hl : l.closedWorld = false) : ∀ n p f vs, callInside w l n p f vs = true → callInside (w ++ o) l n p f vs = true
  | 0, _, _, _, h => by cases h
  | n + 1, p, f, vs, h => by
    simp only [callInside, Bool.or_eq_true, Bool.and_eq_true] at h ⊢
    cases hf : w.find p f with
    | none => rw [hf] at h; simp at h
    | some fd =>
      rw [hf] at h; rw [find_append hf]
      refine h.imp id fun h => ⟨h.1, ?_⟩
      have := h.2
      rw [hl] at this ⊢
      exact inside_mono (callInside_append hl n) _ _ this

/-- `callN_changesOnly`, with any other contracts next to those that it was checked in. -/
theorem changes_only {w : World} {p : Principal} {f : String} {cells : List Cell} (h : changesOnly w p f cells = true) (o : World) (d : Nat) (ctx : Ctx) (args : List Value) (s : State) :
    (callN (w ++ o) d true ctx p f args s).Keeps cells s :=
  callN_changesOnly (callInside_append rfl _ _ _ _ h) d ctx args s

/-- The same for a call inside the contract, so also for its private functions. -/
theorem changes_only' {w : World} {p : Principal} {f : String} {cells : List Cell} (h : changesOnly w p f cells = true) (o : World) (d : Nat) (inter : Bool) (ctx : Ctx) (hi : inter = true ∨ ctx.self = p)
    (args : List Value) (s : State) : (callN (w ++ o) d inter ctx p f args s).Keeps cells s :=
  callN_leaves (l := { cells }) (.changedOnly cells) (fun _ _ h => absurd h (by simp)) 30 d inter ctx p f [] args s ⟨by simp, by simp, by simp⟩ (fun _ _ _ => callInside_append rfl _ _ _ _ h) trivial hi
end Ccd015
