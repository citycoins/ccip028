import Ccd015.ClearRun
import Ccd015.Mild

/-!
# What other contracts can do

They can't write the book's storage, can't lower its STX (only the book sends its own), and can't lower its MIA (the token moves and burns
only what belongs to the sender). So the property holds after whatever they do, if it holds after each call they make.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

theorem Inv.kept {s t : State} (h : Inv s) (hv : t.var book = s.var book) (hm : t.map book = s.map book) (hs : s.stx book ≤ t.stx book)
    (hf : s.ft mia "miamicoin" book ≤ t.ft mia "miamicoin" book) : Inv t := by
  obtain ⟨b, O, M, h, hb⟩ := h
  have r := h.rep
  refine ⟨b, O, M, ⟨⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩, h.core, h.owed, Nat.le_trans h.stx hs, h.spent, h.par⟩, Nat.le_trans hb hf⟩ <;> first
    | (rw [hm]; first | exact r.pool | exact r.fill | exact r.pos)
    | (rw [hv]; first | exact r.owed | exact r.spent | exact r.unowned | exact r.par | exact r.paused | exact r.minDeposit | exact r.epoch | exact r.closes | exact r.bought | exact r.burned)

theorem Inv.stxOp {ctx : Ctx} (hw : ctx.sender ≠ book) {o : Op} (ho : o = .stxTransfer ∨ o = .stxBurn) {vs s} (h : Inv s) : (evalOp ctx o vs s).Then Inv := by
  have key : ∀ x, ¬x ≠ ctx.sender → x ≠ book := fun x hx => by rw [Decidable.not_not.1 hx]; exact hw
  rcases ho with rfl | rfl
  · unfold evalOp; split <;> try trivial
    all_goals simp_all only
    repeat' split
    all_goals first | exact h | trivial | skip
    have e := key _ ‹¬_ ≠ ctx.sender›
    refine h.kept rfl rfl ?_ (Nat.le_refl _)
    simp only [State.moveStx, State.setStx]
    split
    · rename_i e'; rw [← e']; exact Nat.le_add_right _ _
    · rw [ite_eq_right (Ne.symm e)]; exact Nat.le_refl _
  · unfold evalOp; split <;> try trivial
    all_goals simp_all only
    repeat' split
    all_goals first | exact h | trivial | skip
    have e := key _ ‹¬_ ≠ ctx.sender›
    refine h.kept rfl rfl ?_ (Nat.le_refl _)
    simp only [State.moveStx, State.setStx, State.setStxSupply]
    rw [ite_eq_right (Ne.symm e)]; exact Nat.le_refl _

/-- A built-in in a contract that is not the book, and not one that takes MIA from its owner. -/
theorem Inv.op {ctx : Ctx} (hw : ctx.sender ≠ book) (hc : ctx.self ≠ book) {o : Op} (ho : ctx.self = mia → ∀ t, o ≠ .ftTransfer t ∧ o ≠ .ftBurn t) {vs s} (h : Inv s) :
    (evalOp ctx o vs s).Then Inv := by
  by_cases hs : o = .stxTransfer ∨ o = .stxBurn
  · exact h.stxOp hw hs
  by_cases hm : ctx.self = mia ∧ ∃ t c, o = .ftMint t c
  · obtain ⟨hm, t, c, rfl⟩ := hm
    unfold evalOp; split <;> try trivial
    all_goals simp_all only [reduceCtorEq]
    repeat' split
    all_goals first | exact h | trivial | skip
    refine h.kept rfl rfl (Nat.le_refl _) ?_
    simp only [State.setFt, State.setSupply]
    split
    · rename_i e; rw [← e.2.1, ← e.2.2]; exact Nat.le_add_right _ _
    · exact Nat.le_refl _
  have hl := evalOp_leaves (cells := o.writes ctx.self) (.changedOnly _) (ctx := ctx) (o := o) (vs := vs) (fun _ => id) (.refl (s := s))
  refine Out.Then.imp (P := fun t => ChangedOnly (o.writes ctx.self) s t) (by generalize evalOp ctx o vs s = r at hl; cases r <;> first | exact hl | trivial) fun t ht => ?_
  refine h.kept (funext fun n => ht.var _ n fun hn => ?_) (funext fun n => ht.map _ n fun hn => ?_) (Nat.le_of_eq (congrFun (ht.stx fun hn => ?_) _).symm)
    (Nat.le_of_eq (congrFun (ht.ft _ _ fun hn => ?_) _).symm)
  · cases o <;> simp [Op.writes] at hn; exact hc hn.1.symm
  · cases o <;> simp [Op.writes] at hn <;> exact hc hn.1.symm
  · cases o <;> simp [Op.writes] at hn hs
  · cases o <;> simp only [Op.writes, List.mem_cons, List.not_mem_nil, or_false, Cell.ft.injEq, reduceCtorEq] at hn
    · exact (ho hn.1.symm _).1 rfl
    · exact hm ⟨hn.1.symm, _, _, rfl⟩
    · exact (ho hn.1.symm _).2 rfl

/-! ## Calls -/

theorem _root_.Clarity.Out.May.imp {Q R : Value → State → Prop} {x : Out Value} (h : x.May Q) (hi : ∀ v s, Q v s → R v s) : x.May R := by
  cases x <;> first | exact hi _ _ h | trivial | exact h.elim
theorem _root_.Clarity.Out.May.thn {Q : Value → State → Prop} {P : State → Prop} {x : Out Value} (h : x.May Q) (hi : ∀ v s, Q v s → P s) : x.Then P := by
  cases x <;> first | exact hi _ _ h | trivial | exact h.elim

theorem Inv.clear {s : State} (h : Inv s) : Inv s.clearMoved := h.kept rfl rfl (Nat.le_refl _) (Nat.le_refl _)
theorem Inv.add {s t : State} (h : Inv s) : Inv (s.addMoved t) := h.kept rfl rfl (Nat.le_refl _) (Nat.le_refl _)

variable (o : World)

/-- A call between contracts, or one inside `p`, seen from `p`. -/
theorem callN_self (w : World) (d : Nat) (inter : Bool) (ctx : Ctx) (p : Principal) (hc : inter = true ∨ ctx.self = p) (f : String) (args s) (hp : ∀ fd, w.find p f = some fd → fd.kind ≠ .priv) :
    ∃ v, callN w (d + 1) inter ctx p f args s = callN w (d + 1) false ⟨ctx.sender, v, p⟩ p f args s := by
  cases inter with
  | true => exact ⟨_, callN_ext w d ctx p f args s hp⟩
  | false => have := hc.resolve_left (by simp); subst this; exact ⟨ctx.caller, rfl⟩

/-- What every call from outside the book keeps, in calls up to `d` deep. -/
def AllKeep (d : Nat) : Prop := ∀ (inter : Bool) (ctx : Ctx) (p : Principal) (f : String) (args : List Value) (s : State),
  (inter = true ∨ p ≠ book ∧ ctx.self = p) → ctx.sender ≠ book → Inv s → (callN (world ++ o) d inter ctx p f args s).Then Inv

theorem callee_self {inter : Bool} {ctx : Ctx} {p : Principal} (h : inter = true ∨ ctx.self = p) : (callee inter ctx p).self = p ∧ (callee inter ctx p).sender = ctx.sender := by
  cases inter with
  | true => exact ⟨rfl, rfl⟩
  | false => exact ⟨h.resolve_left (by simp), rfl⟩

/-- A function of a contract that is not the book. -/
theorem fn_keeps {d : Nat} (ih : AllKeep o d) {inter : Bool} {ctx : Ctx} {p : Principal} {f : String} {args : List Value} {s : State} (hp : p ≠ book)
    (hs : inter = true ∨ ctx.self = p) (hw : ctx.sender ≠ book) (h : Inv s)
    (hm : p = mia → ∀ fd, (world ++ o).find p f = some fd → fd.body.mild ⟨fun op => match op with | .ftTransfer _ | .ftBurn _ => false | _ => true, fun _ => true, fun _ _ => true, fun _ => true, true⟩ = true) :
    (callN (world ++ o) (d + 1) inter ctx p f args s).Then Inv := by
  rw [callN_succ]
  split
  · trivial
  · rename_i fd hf
    split
    · trivial
    · split
      · trivial
      · split
        · refine Out.Then.closeCall ?_ h
          obtain ⟨e1, e2⟩ := callee_self hs
          by_cases hpm : p = mia
          · refine eval_then (me := p) (who := (· ≠ book)) (m := ⟨fun op => match op with | .ftTransfer _ | .ftBurn _ => false | _ => true, fun _ => true, fun _ _ => true, fun _ => true, true⟩)
              ⟨fun ctx op vs s h1 h2 h3 h => h.op h2 (by rw [h1]; exact hp) (fun _ t => ⟨fun e => (by rw [e] at h3; cases h3), fun e => (by rw [e] at h3; cases h3)⟩), fun s h => h.clear, fun s t h => h.add,
                fun ctx f vs s h1 h2 _ h => ih _ _ _ _ _ _ (.inr ⟨hp, h1⟩) h2 h, fun ctx q f vs s _ h2 _ h => ih _ _ _ _ _ _ (.inl rfl) h2 h,
                fun ctx q f vs s _ h2 _ _ h => ih _ _ _ _ _ _ (.inl rfl) h2 h, fun _ => hp⟩ _ e1 (by rw [e2]; exact hw) _ _ _ (hm hpm fd hf) h
          · refine eval_then (me := p) (who := (· ≠ book)) (m := .all)
              ⟨fun ctx op vs s h1 h2 _ h => h.op h2 (by rw [h1]; exact hp) (fun e => absurd (h1.symm.trans e) hpm), fun s h => h.clear, fun s t h => h.add,
                fun ctx f vs s h1 h2 _ h => ih _ _ _ _ _ _ (.inr ⟨hp, h1⟩) h2 h, fun ctx q f vs s _ h2 _ h => ih _ _ _ _ _ _ (.inl rfl) h2 h,
                fun ctx q f vs s _ h2 _ _ h => ih _ _ _ _ _ _ (.inl rfl) h2 h, fun _ => hp⟩ _ e1 (by rw [e2]; exact hw) _ _ _ (Expr.mild_all _) h
        · trivial

theorem lookup_mem {α : Type} {f : String} {x : α} : ∀ {l : List (String × α)}, lookup l f = some x → (f, x) ∈ l
  | [], h => by cases h
  | y :: l, h => by
    simp only [lookup] at h
    split at h
    · rename_i e; cases h; rw [e]; exact .head _
    · exact .tail _ (lookup_mem h)

/-- A call to the token. -/
theorem mia_keeps {d : Nat} (ih : AllKeep o d) {inter : Bool} {ctx : Ctx} {f : String} {args : List Value} {s : State}
    (hs : inter = true ∨ ctx.self = mia) (hw : ctx.sender ≠ book) (h : Inv s) : (callN (world ++ o) (d + 1) inter ctx mia f args s).Then Inv := by
  have done : ∀ s', MiaKept s s' ctx.sender → Inv s' := fun s' k => h.kept (by rw [k.var]) (by rw [k.map]) (by rw [k.stx]; exact Nat.le_refl _) (k.ft book (Ne.symm hw))
  have hfind : ∀ f, (world ++ o).find mia f = lookup Mia.contract.fns f := fun f => rfl
  by_cases h1 : f = "transfer"
  · subst h1
    obtain ⟨v, e⟩ := callN_self (world ++ o) d inter ctx mia hs "transfer" args s (by intro fd hfd; have := (world.found.Mia.transfer o).symm.trans hfd; cases this; simp [Mia.transfer])
    rw [e]; exact (transfer_any o d ctx.sender v args s).thn fun _ s' k => done s' k
  by_cases h2 : f = "burn"
  · subst h2
    obtain ⟨v, e⟩ := callN_self (world ++ o) d inter ctx mia hs "burn" args s (by intro fd hfd; have := (world.found.Mia.burn o).symm.trans hfd; cases this; simp [Mia.burn])
    rw [e]; exact (burn_any o d ctx.sender v args s).thn fun _ s' k => done s' k
  refine fn_keeps o ih (by simp [clar_find]) hs hw h fun _ fd hfd => ?_
  rw [hfind] at hfd
  have key : ∀ x ∈ Mia.contract.fns, x.1 ≠ "transfer" → x.1 ≠ "burn" →
      x.2.body.mild ⟨fun op => match op with | .ftTransfer _ | .ftBurn _ => false | _ => true, fun _ => true, fun _ _ => true, fun _ => true, true⟩ = true := by decide
  exact key _ (lookup_mem hfd) h1 h2
/-! ## The book's own functions -/

clar_stop "ccd015-redemption-book-mia-stx.claim-for" "ccd015-redemption-book-mia-stx.release"

theorem Ends.inv {s : State} (h : Inv s) {r : Value} {s' : State} (e : Ends s r s') : Inv s' := by
  rcases e with ⟨_, rfl⟩ | e
  · exact h
  · exact e

theorem claimFor_ends (d : Nat) (u v : Principal) {s : State} (h : Inv s) (q : Principal) :
    (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "claim-for" [.principal q] s).May (Ends s) := by
  obtain ⟨b, O, M, h, hm⟩ := h
  have key := (claim_for o d u v h q).may
  generalize callN _ _ _ _ _ _ _ _ = y at key ⊢
  cases y <;> try exact key
  cases hx : b.pos q with
  | none => simp only [hx] at key; exact .inl ⟨⟨_, key.2⟩, key.1⟩
  | some x =>
    simp only [hx] at key
    obtain ⟨-, b', O', M', g, g1, g2⟩ := key
    exact .inr ⟨b', O', M', g, by rw [g2.ft]; omega⟩

theorem claim_ends (d : Nat) (u v : Principal) {s : State} (h : Inv s) :
    (callN (world ++ o) (d + 7) false ⟨u, v, book⟩ book "claim" [] s).May (Ends s) := by
  have key := claimFor_ends o d u v h u
  simp only [clar_find] at key ⊢
  run_may
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  rcases key.use hy with ⟨r, t, rfl, k⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
  rotate_left
  · run_may
  · run_may
  cases r <;> run_may
  · exact k
  · exact .inl ⟨⟨_, rfl⟩, rfl⟩

theorem claimMany_ends (d : Nat) (u v : Principal) {s : State} (h : Inv s) (qs : List Principal) :
    (callN (world ++ o) (d + 7) false ⟨u, v, book⟩ book "claim-many" [.list (qs.map .principal)] s).May (Ends s) := by
  obtain ⟨b, O, M, h, hm⟩ := h
  refine (claim_many o d u v h qs).may.imp fun r s' ⟨b', O', M', g, g1, g2⟩ => .inr ⟨b', O', M', g, by rw [g2]; omega⟩
end Ccd015
