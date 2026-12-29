import Ccd015.MoveOk
import Ccd015.DepositOk

/-!
# `deposit` and `move` work in every state that the chain can get to

Whenever their own rules allow it (`MayDeposit`, `MayMove`). A transaction starts with nothing sent, `s.moved = []`.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- That a transaction starts with nothing sent leaves no state out: each one can also be reached that way. -/
theorem Reached.fresh {s : State} (h : Reached o s) : Reached o s.clearMoved :=
  h.later ⟨⟨rfl, rfl, rfl, rfl, rfl⟩, Nat.le_refl _, Nat.le_refl _, Nat.le_refl _, Nat.le_refl _, h.inv.2.congr rfl rfl rfl rfl⟩ (Nat.le_refl _)

/-- **`deposit` works whenever its own rules allow it.** It returns the seller's unsold MIA with the new `a`, all of it is in the pool `p` (`Placed`), exactly `a` micro-MIA goes from the seller to the book, and
the seller gets the STX earned so far. -/
theorem deposit_works {s : State} (h : Reached o s) (h0 : s.moved = []) {b : Abs} (hr : Rep s.var s.map b) {q : Principal} {p a : Nat} (hl : MayDeposit s b q p a) (hs : Small b q) (d : Nat) :
    ∃ t b', transact (world ++ o) (d + 6) q book "deposit" [.uint p, .uint a] s = .ok (.ok (.uint (b.unsold q + a))) t ∧ Placed t b b' q p (b.unsold q + a) a ∧
      (∀ q', t.ft mia "miamicoin" q' = if q' = book then s.ft mia "miamicoin" book + a else if q' = q then s.ft mia "miamicoin" q - a else s.ft mia "miamicoin" q') ∧
      t.stx q = s.stx q + b.earned q := by
  obtain ⟨⟨b', O, M, g, hf⟩, hb⟩ := h.inv
  obtain rfl := g.rep.unique hr
  have hf' := world.found.Book.«deposit» o
  obtain ⟨t, b1, e, h⟩ := deposit_ok o d q q g hf hb h0 hl hs
  refine ⟨t, b1, ?_, h⟩
  rw [transact_eq o _ _ _ _ _ hf' rfl, ← e]
  exact callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hf'.symm.trans h'; simp [Book.«deposit»]

/-- **`move` works whenever its own rules allow it.** All the unsold MIA is in the new pool afterwards (`Placed`), the seller gets the STX earned so far, and nobody's own MIA balance is changed, nor the
book's. -/
theorem move_works {s : State} (h : Reached o s) (h0 : s.moved = []) {b : Abs} (hr : Rep s.var s.map b) {q : Principal} {x : Pos} {p : Nat} (hl : MayMove s b q x p) (hs : Small b q)
    (ht : s.burnHeight + 144 ≤ maxUint) (d : Nat) :
    ∃ t b', transact (world ++ o) (d + 6) q book "move" [.uint p] s = .ok (.ok (.uint (b.pays x).1)) t ∧ Placed t b b' q p (b.pays x).1 (b.pays x).1 ∧
      t.ft mia "miamicoin" = s.ft mia "miamicoin" ∧ t.stx q = s.stx q + (b.pays x).2 := by
  obtain ⟨⟨b', O, M, g, hf⟩, hb⟩ := h.inv
  obtain rfl := g.rep.unique hr
  have hf' := world.found.Book.«move» o
  obtain ⟨t, b1, e, h⟩ := move_ok o d q q g hf hb h0 hl hs ht
  refine ⟨t, b1, ?_, h⟩
  rw [transact_eq o _ _ _ _ _ hf' rfl, ← e]
  exact callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hf'.symm.trans h'; simp [Book.«move»]
end Ccd015
