import Ccd015.Book

/-!
# All states of the chain

A state is `Reached` if the book was deployed on a chain where anything may have happened before, and then anyone called anything, any number
of times, through any other contracts `o`, while other contracts were deployed and time passed.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- The book right after its deployment: no pools, no sellers, nothing owed. -/
def Abs.empty : Abs := ⟨fun _ => none, fun _ _ => none, fun _ => none, 0, 0, 0, 0⟩

theorem sum_zero {α : Type} {f : α → Nat} (h : ∀ a, f a = 0) (t : Nat) : SumAtMost f t := fun l _ => by
  have : ∀ l : List α, (l.map f).sum = 0 := fun l => by
    induction l with
    | nil => rfl
    | cons a l ih => rw [List.map_cons, List.sum_cons, h a, ih]
  rw [this]; exact Nat.zero_le _

theorem Core.empty : Core .empty 0 0 where
  pools p := ⟨sum_zero (fun _ => rfl) _, sum_zero (fun _ => rfl) _, sum_zero (fun _ => rfl) _, fun i hi => absurd hi (Nat.not_lt_zero _)⟩
  owed := sum_zero (fun _ => rfl) _
  mia := sum_zero (fun _ => rfl) _
  next _ _ h := by cases h
  self := rfl

/-- **Deployment.** The book must have no maps yet; the token, the DAO and all other contracts can be in any state. -/
theorem deployed (d : Nat) {s : State} (hm : ∀ n k, s.map book n k = none) : (deploy (world ++ o) d Book.contract s).Then Inv := by
  rw [deploy_eq]
  simp only [Book.contract, runInit]
  simp [eval, evalArgs, evalOp, bind_ok, lookup, Shape.holds, arith, settle, maxUint, Out.Then]
  refine ⟨.empty, 0, 0, ⟨⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩, .empty, Nat.le_refl _, Nat.zero_le _, Nat.le_refl _, by decide⟩, Nat.zero_le _⟩
  · exact fun p => hm _ _
  · exact fun p i => hm _ _
  · exact fun q => hm _ _
  all_goals simp [State.setVar, book, Book.contract, Abs.empty]

theorem Inv.setOther' {s : State} (h : Inv s) {c : Principal} (hc : c ≠ book) (n v) : Inv (s.setVar c n v) :=
  h.kept (funext fun n' => by simp [State.setVar, Ne.symm hc]) rfl (Nat.le_refl _) (Nat.le_refl _)

/-- Deploying any other contract, whose code can call anything. -/
theorem other_deployed (d : Nat) {c : Contract} (hc : c.id ≠ book ∧ c.id ≠ mia) {s : State} (h : Inv s) : (deploy (world ++ o) d c s).Then Inv := by
  have go : ∀ xs s, Inv s → (deploy.go (world ++ o) d c xs s).Then Inv := by
    intro xs
    induction xs with
    | nil => exact fun _ h => h
    | cons x xs ih =>
      obtain ⟨n, e⟩ := x
      intro s h
      simp only [deploy.go]
      refine Out.Then.step (P := Inv) ?_ fun v t ht => ?_
      · exact eval_then (me := c.id) (who := (· ≠ book)) (m := .all) (P := Inv)
          ⟨fun ctx op vs s h1 h2 _ h => h.op h2 (by rw [h1]; exact hc.1) (fun e => absurd (h1.symm.trans e) hc.2), fun s h => h.clear, fun s t h => h.add,
            fun ctx f vs s h1 h2 _ h => all_keep o d _ _ _ _ _ _ (.inr ⟨hc.1, h1⟩) h2 h, fun ctx q f vs s _ h2 _ h => all_keep o d _ _ _ _ _ _ (.inl rfl) h2 h,
            fun ctx q f vs s _ h2 _ _ h => all_keep o d _ _ _ _ _ _ (.inl rfl) h2 h, fun _ => hc.1⟩ _ rfl (by simp [deploy.sender, book, Book.contract]) _ _ _ (Expr.mild_all _) h
      · cases n with
        | none => exact ih _ ht
        | some n => dsimp only; split <;> first | exact ih _ (ht.setOther' hc.1 _ _) | trivial
  have := go c.init s h
  unfold deploy
  generalize deploy.go _ _ _ _ _ = y at this
  cases y <;> first | exact this | exact h | trivial

/-- What the chain can get to. -/
inductive Reached : State → Prop
  /-- The book is deployed. Before, anything may have happened, but no contract had its address. -/
  | deployed {s t d} : (∀ n k, s.map book n k = none) → Balanced s → deploy (world ++ o) d Book.contract s = .ok () t → Reached t
  /-- Another contract is deployed. -/
  | other {s t d} {c : Contract} : Reached s → c.id ≠ book ∧ c.id ≠ mia → deploy (world ++ o) d c s = .ok () t → Reached t
  /-- Anyone calls any function of any contract. The sender of a transaction is a person, so not the book. -/
  | call {s} (d : Nat) (sender p : Principal) (f : String) (args : List Value) : Reached s → sender ≠ book → Reached ((transact (world ++ o) d sender p f args s).result s).2
  /-- Time passes, and accounts may have got other amounts of STX, but the book not less. -/
  | later {s t} : Reached s → Later s t → s.stx book ≤ t.stx book → Reached t

/-- **Every state is covered**: what the sellers of each pool still get is there, in STX and in MIA. -/
theorem Reached.inv {s : State} (h : Reached o s) : Inv s ∧ Balanced s := by
  induction h with
  | deployed hm hb e =>
    rename_i s t d
    have h1 := Ccd015.deployed o d hm
    have h2 := hb.deploy (w := world ++ o) (d := d) (c := Book.contract)
    rw [e] at h1 h2; exact ⟨h1, h2⟩
  | other _ hc e ih =>
    rename_i s t d c _
    have h1 := other_deployed o d hc ih.1
    have h2 := ih.2.deploy (w := world ++ o) (d := d) (c := c)
    rw [e] at h1 h2; exact ⟨h1, h2⟩
  | call d sender p f args _ hs ih =>
    rename_i s _
    refine ⟨?_, ih.2.transact⟩
    have : (transact (world ++ o) d sender p f args s).Then Inv := by
      unfold transact; split
      · exact all_keep o d _ _ _ _ _ _ (.inl rfl) hs ih.1
      · trivial
    generalize transact _ _ _ _ _ _ _ = y at this
    cases y <;> first | exact this | exact ih.1
  | later _ l hs ih => exact ⟨ih.1.kept (by rw [l.storage.1]) (by rw [l.storage.2.1]) hs (by rw [l.storage.2.2.1]; exact Nat.le_refl _), l.balanced⟩
end Ccd015
