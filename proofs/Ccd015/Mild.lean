import Clarity.Auto

/-!
# Expressions that can do no harm, for a property that depends on the sender

This is `Mild.Keeps` and `eval_then` of lean-clarity (`Clarity/Always.lean`, Apache License 2.0), with one change: what is assumed of the
built-ins (`Keeps.op`) may use who the sender is. `stx-transfer?` needs that: it moves the STX of its sender only.
-/
namespace Ccd015
open Clarity Clarity.Out.Then

/-- What `m` allows keeps `P`, in the contract `me` and for the senders `who`, which a built-in may depend on. -/
structure Keeps (m : Mild) (me : Principal) (who : Principal → Prop) (h : Caller) (P : State → Prop) : Prop where
  op : ∀ ctx o vs s, ctx.self = me → who ctx.sender → m.op o = true → P s → (evalOp ctx o vs s).Then P
  clear : ∀ s, P s → P s.clearMoved
  add : ∀ s t, P s → P (s.addMoved t)
  own : ∀ ctx f vs s, ctx.self = me → who ctx.sender → m.own f = true → P s → (h false ctx me f vs s).Then P
  other : ∀ ctx p f vs s, ctx.self = me → who ctx.sender → m.other p f = true → P s → (h true ctx p f vs s).Then P
  any : ∀ ctx p f vs s, ctx.self = me → who ctx.sender → m.any f = true → p ≠ me → P s → (h true ctx p f vs s).Then P
  act : m.act = true → who me

section
variable {m : Mild} {me : Principal} {who : Principal → Prop} {h : Caller} {fit : TraitId → Principal → String → Fit} {P : State → Prop} (hm : Keeps m me who h P)
set_option linter.unusedSectionVars false
include hm

theorem foldVals_then (ctx : Ctx) (hc : ctx.self = me) (hw : who ctx.sender) (f : String) (hf : m.own f = true) : ∀ (vs : List Value) (a : Value) (s : State),
    P s → (foldVals h ctx f vs a s).Then P
  | [], _, _, hs => hs
  | _ :: vs, _, _, hs => (hc ▸ hm.own _ _ _ _ hc hw hf hs).step fun a t ht => foldVals_then ctx hc hw f hf vs a t ht
theorem mapVals_then (ctx : Ctx) (hc : ctx.self = me) (hw : who ctx.sender) (f : String) (hf : m.own f = true) : ∀ (rows : List (List Value)) (s : State),
    P s → (mapVals h ctx f rows s).Then P
  | [], _, hs => hs
  | _ :: rows, _, hs => (hc ▸ hm.own _ _ _ _ hc hw hf hs).step fun _ t ht => (mapVals_then ctx hc hw f hf rows t ht).step fun _ _ hu => hu
theorem filterVals_then (ctx : Ctx) (hc : ctx.self = me) (hw : who ctx.sender) (f : String) (hf : m.own f = true) : ∀ (vs : List Value) (s : State),
    P s → (filterVals h ctx f vs s).Then P
  | [], _, hs => hs
  | _ :: vs, _, hs => (hc ▸ hm.own _ _ _ _ hc hw hf hs).step fun _ t ht => by
      split
      · exact (filterVals_then ctx hc hw f hf vs t ht).step fun _ _ hu => hu
      · trivial

mutual
theorem eval_then (ctx : Ctx) (hc : ctx.self = me) (hw : who ctx.sender) (env : List (String × Value)) : ∀ (e : Expr) (s : State), e.mild m = true → P s →
    (eval ⟨h, fit⟩ ctx env e s).Then P
  | .lit _, _, _, hs => hs
  | .var _, _, _, hs => by rw [eval]; split <;> first | exact hs | trivial
  | .let1 _ a b, s, he, hs | .seq a b, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (eval_then ctx hc hw env a s he.1 hs).step fun _ t ht => eval_then ctx hc hw _ b t he.2 ht
  | .ret a, s, he, hs => (eval_then ctx hc hw env a s he hs).step fun _ _ ht => ht
  | .ite a b c, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (eval_then ctx hc hw env a s he.1.1 hs).step fun _ t ht => by
      split
      · split
        · exact eval_then ctx hc hw env b t he.1.2 ht
        · exact eval_then ctx hc hw env c t he.2 ht
      · trivial
  | .op _ es, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (evalArgs_then ctx hc hw env es s he.2 hs).step fun _ _ ht => hm.op _ _ _ _ hc hw he.1 ht
  | .tuple _ es, s, he, hs => (evalArgs_then ctx hc hw env es s he hs).step fun _ _ ht => ht
  | .tryE a, s, he, hs => (eval_then ctx hc hw env a s he hs).step fun _ _ ht => by split <;> first | exact ht | trivial
  | .unwrapE a b, s, he, hs | .unwrapErrE a b, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (eval_then ctx hc hw env a s he.1 hs).step fun _ t ht => (eval_then ctx hc hw env b t he.2 ht).step fun _ _ hu => by
      split <;> first | exact hu | trivial
  | .matchOpt a _ b c, s, he, hs | .matchRes a _ b _ c, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (eval_then ctx hc hw env a s he.1.1 hs).step fun _ t ht => by
      split <;> first
        | exact eval_then ctx hc hw _ b t he.1.2 ht
        | exact eval_then ctx hc hw _ c t he.2 ht
        | trivial
  | .call _ es, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (evalArgs_then ctx hc hw env es s he.2 hs).step fun _ _ ht => hc ▸ hm.own _ _ _ _ hc hw he.1 ht
  | .callContract _ _ es, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (evalArgs_then ctx hc hw env es s he.2 hs).step fun _ _ ht => hm.other _ _ _ _ _ hc hw he.1 ht
  | .callTrait _ _ _ es, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    rw [eval]; split
    · exact (evalArgs_then ctx hc hw env es s he.2 hs).step fun _ _ ht => by
        split
        · trivial
        · exact Out.Then.close_fit _ (hm.any _ _ _ _ _ hc hw he.1 (hc ▸ ‹_›) ht)
    · trivial
  | .asContract _ es b, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    have hw' : who ctx.self := by rw [hc]; exact hm.act he.1.1
    exact (evalArgs_then ctx hc hw env es s he.1.2 hs).step fun _ t ht => by
      split
      · exact Out.Then.closeAs hm.add (eval_then { ctx with sender := ctx.self, caller := ctx.self } hc hw' env b _ he.2 (hm.clear _ ht)) ht
      · trivial
  | .restrict o _ es b, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (eval_then ctx hc hw env o s he.1.1 hs).step fun _ t ht => (evalArgs_then ctx hc hw env es t he.1.2 ht).step fun _ u hu => by
      split
      · exact Out.Then.closeAs hm.add (eval_then ctx hc hw env b _ he.2 (hm.clear _ hu)) hu
      · trivial
  | .asSelf b, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    have hw' : who ctx.self := by rw [hc]; exact hm.act he.1
    exact eval_then { ctx with sender := ctx.self, caller := ctx.self } hc hw' env b s he.2 hs
  | .fold _ l i, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (eval_then ctx hc hw env l s he.1.2 hs).step fun _ t ht => (eval_then ctx hc hw env i t he.2 ht).step fun _ _ hu => by
      split
      · exact foldVals_then hm ctx hc hw _ he.1.1 _ _ _ hu
      · trivial
  | .map _ ls, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (evalArgs_then ctx hc hw env ls s he.2 hs).step fun _ _ ht => by
      split
      · exact (mapVals_then hm ctx hc hw _ he.1 _ _ ht).step fun _ _ hu => hu
      · trivial
  | .filter _ l, s, he, hs => by
    simp only [Expr.mild, Bool.and_eq_true] at he
    exact (eval_then ctx hc hw env l s he.2 hs).step fun _ _ ht => by
      split
      · exact (filterVals_then hm ctx hc hw _ he.1 _ _ ht).step fun _ _ hu => hu
      · trivial
theorem evalArgs_then (ctx : Ctx) (hc : ctx.self = me) (hw : who ctx.sender) (env : List (String × Value)) : ∀ (es : List Expr) (s : State), mildAll m es = true → P s →
    (evalArgs ⟨h, fit⟩ ctx env es s).Then P
  | [], _, _, hs => hs
  | e :: es, s, he, hs => by
    simp only [mildAll, Bool.and_eq_true] at he
    exact (eval_then ctx hc hw env e s he.1 hs).step fun _ t ht => (evalArgs_then ctx hc hw env es t he.2 ht).step fun _ _ hu => hu
end
end

end Ccd015
