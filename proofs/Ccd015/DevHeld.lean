import Ccd015.Developers
import Ccd015.Others

/-!
# Before block 1,006,600 the developers' MIA can only grow

Whatever anyone calls, in whatever contract. The token only takes MIA from the sender of a transaction, which is a person; the contract itself sends MIA only in `pay-devs`, which refuses until then.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

/-- It is before the block from which the pay is due, and there are at least `M` micro-MIA in the contract. -/
structure Held (M : Nat) (s : State) : Prop where
  early : s.burnHeight < VESTS
  most : M ≤ s.ft mia "miamicoin" devPay

variable {M : Nat}
theorem Held.kept {s t : State} (h : Held M s) (hb : t.burnHeight = s.burnHeight) (hf : s.ft mia "miamicoin" devPay ≤ t.ft mia "miamicoin" devPay) : Held M t :=
  ⟨by rw [hb]; exact h.early, Nat.le_trans h.most hf⟩
theorem Held.only {cells : List Cell} {s t : State} (h : Held M s) (k : ChangedOnly cells s t) (hc : .ft mia "miamicoin" ∉ cells) : Held M t :=
  h.kept k.block.2.2.1 (Nat.le_of_eq (congrFun (k.ft _ _ hc) _).symm)

/-- A built-in, in any contract, but not one of the two with which the token takes MIA from its owner. -/
theorem Held.op {ctx : Ctx} {o : Op} (ho : ctx.self = mia → ∀ t, o ≠ .ftTransfer t ∧ o ≠ .ftBurn t) {vs s} (h : Held M s) : (evalOp ctx o vs s).Then (Held M) := by
  by_cases hm : ctx.self = mia ∧ ∃ t c, o = .ftMint t c
  · obtain ⟨hm, t, c, rfl⟩ := hm
    unfold evalOp; split <;> try trivial
    all_goals simp_all only
    repeat' split
    all_goals first | exact h | trivial | skip
    refine h.kept rfl ?_
    simp only [State.setFt, State.setSupply]
    split
    · rename_i e; rw [← e.2.1, ← e.2.2]; exact Nat.le_add_right _ _
    · exact Nat.le_refl _
  have hl := evalOp_leaves (cells := o.writes ctx.self) (.changedOnly _) (ctx := ctx) (o := o) (vs := vs) (fun _ => id) (.refl (s := s))
  refine Out.Then.imp (P := fun t => ChangedOnly (o.writes ctx.self) s t) (.of_leaves hl) fun t ht => h.only ht fun hn => ?_
  cases o <;> simp only [Op.writes, List.mem_cons, List.not_mem_nil, or_false, Cell.ft.injEq, reduceCtorEq] at hn
  · exact (ho hn.1.symm _).1 rfl
  · exact hm ⟨hn.1.symm, _, _, rfl⟩
  · exact (ho hn.1.symm _).2 rfl

variable (o : World)

/-- What the functions of the developer pay write, but for `pay-devs`. -/
def devCells : List Cell := [.var devPay "dev-rapha", .var devPay "next-rapha", .var devPay "dev-friedger", .var devPay "next-friedger"]

/-- The token's built-ins that take MIA from its owner are in `transfer` and `burn` only. -/
def noTaking : Mild := ⟨fun op => match op with | .ftTransfer _ | .ftBurn _ => false | _ => true, fun _ => true, fun _ _ => true, fun _ => true, true⟩

/-- **Every call keeps the developers' MIA**: to any function of any contract, from any contract and any sender but the contract itself. -/
theorem held_kept : ∀ (d : Nat) (inter : Bool) (ctx : Ctx) (p : Principal) (f : String) (args : List Value) (s : State),
    (inter = true ∨ p ≠ devPay ∧ ctx.self = p) → ctx.sender ≠ devPay → Held M s → (callN (all ++ o) d inter ctx p f args s).Then (Held M)
  | 0 => fun _ _ _ _ _ _ _ _ _ => by rw [callN_zero]; trivial
  | d + 1 => fun inter ctx p f args s hs hw h => by
    have ih := held_kept d
    by_cases hp : p = devPay
    · subst hp
      obtain rfl := hs.resolve_right fun e => e.1 rfl
      by_cases hf : f = "pay-devs"
      · subst hf
        rcases args with _ | ⟨a, l⟩
        · refine Out.Then.upto (callN_upto _ (d + 1) 2 _ _ _ _ _ _) ?_
          rw [callN_ext _ (d + 2) _ _ _ _ _ fun fd h' => by cases (all.found.DevPay.«pay-devs» o).symm.trans h'; simp [DevPay.«pay-devs»]]
          exact (locked o d ctx.sender ctx.self h.early).thn fun _ t e => by rw [e.2]; exact h
        · rw [callN_succ, all.found.DevPay.«pay-devs» o]; trivial
      · cases hfd : (all ++ o).find devPay f with
        | none => rw [callN_succ, hfd]; trivial
        | some fd =>
          have hmem : (f, fd) ∈ DevPay.contract.fns := lookup_mem hfd
          have key : ∀ x ∈ DevPay.contract.fns, x.1 ≠ "pay-devs" → changesOnly all devPay x.1 devCells = true := by decide +kernel
          have k := changes_only (key _ hmem hf) o (d + 1) ctx args s
          exact Out.Then.imp (P := ChangedOnly devCells s) (.of_leaves k) fun t ht => h.only ht (by simp [devCells])
    · have hself : inter = true ∨ ctx.self = p := hs.imp id And.right
      have rest : (p = mia → ∀ fd, (all ++ o).find p f = some fd → fd.body.mild noTaking = true) → (callN (all ++ o) (d + 1) inter ctx p f args s).Then (Held M) := by
        intro hm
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
                obtain ⟨e1, e2⟩ := callee_self hself
                by_cases hpm : p = mia
                · refine eval_then (me := p) (who := (· ≠ devPay)) (m := noTaking)
                    ⟨fun ctx op vs s h1 h2 h3 h => h.op (fun _ t => ⟨fun e => (by rw [e] at h3; cases h3), fun e => (by rw [e] at h3; cases h3)⟩), fun s h => ⟨h.1, h.2⟩, fun s t h => ⟨h.1, h.2⟩,
                      fun ctx f vs s h1 h2 _ h => ih _ _ _ _ _ _ (.inr ⟨hp, h1⟩) h2 h, fun ctx q f vs s _ h2 _ h => ih _ _ _ _ _ _ (.inl rfl) h2 h,
                      fun ctx q f vs s _ h2 _ _ h => ih _ _ _ _ _ _ (.inl rfl) h2 h, fun _ => hp⟩ _ e1 (by rw [e2]; exact hw) _ _ _ (hm hpm fd hf) h
                · refine eval_then (me := p) (who := (· ≠ devPay)) (m := .all)
                    ⟨fun ctx op vs s h1 h2 _ h => h.op (fun e => absurd (h1.symm.trans e) hpm), fun s h => ⟨h.1, h.2⟩, fun s t h => ⟨h.1, h.2⟩,
                      fun ctx f vs s h1 h2 _ h => ih _ _ _ _ _ _ (.inr ⟨hp, h1⟩) h2 h, fun ctx q f vs s _ h2 _ h => ih _ _ _ _ _ _ (.inl rfl) h2 h,
                      fun ctx q f vs s _ h2 _ _ h => ih _ _ _ _ _ _ (.inl rfl) h2 h, fun _ => hp⟩ _ e1 (by rw [e2]; exact hw) _ _ _ (Expr.mild_all _) h
              · trivial
      by_cases hm : p = mia
      · subst hm
        have done : ∀ f, changesOnly all mia f [.ft mia "miamicoin", .supply mia "miamicoin"] = true → (∀ fd, (all ++ o).find mia f = some fd → fd.kind ≠ .priv) →
            (∀ v, (callN (all ++ o) (d + 1) false ⟨ctx.sender, v, mia⟩ mia f args s).May fun _ s' => MiaKept s s' ctx.sender) → (callN (all ++ o) (d + 1) inter ctx mia f args s).Then (Held M) := by
          intro f hc hk key
          obtain ⟨v, e⟩ := callN_self (all ++ o) d inter ctx mia hself f args s hk
          have k := changes_only hc o (d + 1) ⟨ctx.sender, v, v⟩ args s
          rw [callN_ext _ d _ _ _ _ _ hk] at k
          have key := key v
          rw [e]
          generalize callN (all ++ o) (d + 1) false ⟨ctx.sender, v, mia⟩ mia f args s = y at k key
          cases y with
          | ok r t => exact h.kept (ChangedOnly.block k).2.2.1 (key.ft _ (Ne.symm hw))
          | ret r t => exact key.elim
          | abort => trivial
          | stuck => trivial
        by_cases h1 : f = "transfer"
        · subst h1
          exact done "transfer" (by decide +kernel) (fun fd hfd => by cases (all.found.Mia.transfer o).symm.trans hfd; simp [Mia.transfer]) fun v => transfer_any (around o) d ctx.sender v args s
        by_cases h2 : f = "burn"
        · subst h2
          exact done "burn" (by decide +kernel) (fun fd hfd => by cases (all.found.Mia.burn o).symm.trans hfd; simp [Mia.burn]) fun v => burn_any (around o) d ctx.sender v args s
        refine rest fun _ fd hfd => ?_
        have key : ∀ x ∈ Mia.contract.fns, x.1 ≠ "transfer" → x.1 ≠ "burn" → x.2.body.mild noTaking = true := by decide
        exact key _ (lookup_mem hfd) h1 h2
      · exact rest fun e => absurd e hm

/-- **Before block 1,006,600 no transaction can lower the MIA held for the developers**: no function of any contract, whoever sends it. The sender is a person, so not the contract itself. -/
theorem developers_wait (d : Nat) (u p : Principal) (f : String) (args : List Value) {s : State} (hu : u ≠ devPay) (h : s.burnHeight < VESTS) :
    s.ft mia "miamicoin" devPay ≤ ((transact (all ++ o) d u p f args s).result s).2.ft mia "miamicoin" devPay := by
  have start : Held (s.ft mia "miamicoin" devPay) s := ⟨h, Nat.le_refl _⟩
  have : (transact (all ++ o) d u p f args s).Then (Held (s.ft mia "miamicoin" devPay)) := by
    unfold transact; split
    · exact held_kept o d _ _ _ _ _ _ (.inl rfl) hu start
    · trivial
  exact (this.result start).most
end Ccd015
