import Ccd015.Leave

/-!
# What `deposit` and `move` ask for, and what they leave

Both succeed (`MoveOk.lean`, `DepositOk.lean`) whenever their own rules allow it (`MayDeposit`, `MayMove`), and then the MIA is in the pool that the seller chose, the STX earned so far is paid, and nobody else's position is
touched. Nothing else can stop them: not the book's MIA or STX, not another seller, and no overflow.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- What `deposit_works` asks for: the call's own rules, a sender who isn't the book, and a count of sellers that isn't absurd. -/
structure MayDeposit (s : State) (b : Abs) (q : Principal) (p a : Nat) : Prop extends DepositRules s b q p a where
  user : q ≠ book
  room : (b.now p).sellers < 10 ^ 19

/-- What `move_works` asks for: the call's own rules, and a count of sellers in the new pool that isn't absurd. -/
structure MayMove (s : State) (b : Abs) (q : Principal) (x : Pos) (p : Nat) : Prop extends MoveRules s b q x p where
  room : (b.now p).sellers < 10 ^ 19

/-- **What a deposit or a move leaves behind** in the state `t`, with the records `b'` instead of `b`: `q` has `m` micro-MIA in the pool `p`, of which `add` is new in that pool. The position starts at the
pool's next fill, so no earlier fill counts for it. All other positions, and all fills, are as before. -/
structure Placed (t : State) (b b' : Abs) (q : Principal) (p m add : Nat) : Prop where
  rep : Rep t.var t.map b'
  pos : b'.pos q = some ⟨m, (b.now p).fills, p⟩
  rest : ∀ q', q' ≠ q → b'.pos q' = b.pos q'
  mia : (b'.now p).mia = (b.now p).mia + add
  fills : ∀ p', (b'.now p').fills = (b.now p').fills
  fill : b'.fill = b.fill

/-- After it, the seller's whole share is the unsold MIA. All that was earned before has been paid. -/
theorem Placed.share {t b b' q p m add} (h : Placed t b b' q p m add) : b'.share p q = (m, 0) := by
  simp [Abs.share, shareOf, h.pos, h.fills, replay]

theorem placed {t : State} {b b1 : Abs} {q : Principal} {p m n add z : Nat} {st : Pool} (hr : Rep t.var t.map { b1.put p st q (some ⟨m, n, p⟩) with owed := z }) (h1 : n = (b.now p).fills)
    (h2 : st.fills = (b.now p).fills) (h3 : st.mia = (b.now p).mia + add) (h4 : ∀ p', (b1.now p').fills = (b.now p').fills) (h5 : ∀ q', q' ≠ q → b1.pos q' = b.pos q') (h6 : b1.fill = b.fill) :
    Placed t b { b1.put p st q (some ⟨m, n, p⟩) with owed := z } q p m add where
  rep := hr
  pos := by simp [Abs.put, h1]
  rest q' h := by simp [Abs.put, h, h5 q' h]
  mia := by show ((b1.put p st q (some ⟨m, n, p⟩)).now p).mia = _; rw [put_at, ite_eq_left rfl, h3]
  fills p' := by
    show ((b1.put p st q (some ⟨m, n, p⟩)).now p').fills = _
    rw [put_at]; split
    · rename_i e; rw [e, h2]
    · exact h4 p'
  fill := h6

/-- The first half of a move changes no other position, and no fill. -/
theorem left_as {b : Abs} {q : Principal} {p : Nat} {st : Pool} (hf : st.fills = (b.now p).fills) :
    (∀ p', (((b.leave st).put p st.leave q none).now p').fills = (b.now p').fills) ∧ (∀ q', q' ≠ q → ((b.leave st).put p st.leave q none).pos q' = b.pos q') ∧
      ((b.leave st).put p st.leave q none).fill = b.fill := by
  refine ⟨fun p' => ?_, fun q' h => ?_, ?_⟩
  · rw [put_at]; split
    · rename_i e; rw [e, ← hf]; simp only [Pool.leave]; split <;> rfl
    · rw [leave_now]
  · simp only [Abs.put, h, ite_false, Abs.leave]; split <;> rfl
  · simp only [Abs.put, Abs.leave]; split <;> rfl

/-- A transaction starts with nothing sent, so what a seller sends can't add up to more than 128 bits. -/
theorem first_sent {t : State} {q : Principal} (hq : q ≠ book) {a n : Nat} (ha : a ≤ maxUint) (hm : t.moved = [] ∨ t.moved = [(book, mia, "miamicoin", n)]) : tooMuchMoved t q mia "miamicoin" a = false := by
  rcases hm with e | e <;> simp only [tooMuchMoved, e, movedTotal, Ne.symm hq, false_and, ite_false, Nat.zero_add] <;> simpa using ha

end Ccd015
