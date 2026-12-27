import Ccd015.Finish

/-! # A claim, a deposit, a withdrawal and a move keep every pool covered -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

section
variable {b : Abs} {O M : Nat}

/-- **Catching up in pieces (property 3).** What a seller gets in all is what `walk` pays now, and what the position that is left gets later. -/
theorem share_split (h : Core b O M) {q x} (hx : b.pos q = some x) :
    b.share x.pool q = (
      if (b.pays x).1 = 0 then (0, (b.pays x).2) else
        let r := shareOf (b.rec' x.pool) (b.now x.pool).fills x.pool (some ⟨(b.pays x).1, (b.now x.pool).fills - b.left x, x.pool⟩)
        (r.1, (b.pays x).2 + r.2)) := by
  have hn := (h.next q x hx).1
  rw [share_mine hx]
  have e : replay (b.rec' x.pool) ((b.now x.pool).fills - x.next) x.next (x.amount, 0) =
      replay (b.rec' x.pool) ((b.now x.pool).fills - x.next - min 50 ((b.now x.pool).fills - x.next)) (x.next + min 50 ((b.now x.pool).fills - x.next)) (b.pays x) := by
    show _ = replay _ _ _ (replay _ _ _ _)
    rw [← replay_add]; congr 1; omega
  rw [e]
  by_cases h0 : (b.pays x).1 = 0
  · rw [ite_eq_left h0, show b.pays x = (0, (b.pays x).2) from Prod.ext h0 rfl, replay_none]
  · have hl : b.left x = (b.now x.pool).fills - (x.next + 50) := by
      have : ¬ (walked (b.rec' x.pool) (b.now x.pool).fills x).1 = 0 := h0
      simp [Abs.left, fillsLeft, this]
    rw [ite_eq_right h0, hl]
    simp only [shareOf, ite_true]
    rw [show b.pays x = ((b.pays x).1, (b.pays x).2) from rfl, replay_from]
    rw [show (b.now x.pool).fills - ((b.now x.pool).fills - (x.next + 50)) = x.next + min 50 ((b.now x.pool).fills - x.next) by omega,
      show (b.now x.pool).fills - (x.next + min 50 ((b.now x.pool).fills - x.next)) = (b.now x.pool).fills - x.next - min 50 ((b.now x.pool).fills - x.next) by omega]

theorem share_all (h : Core b O M) {q x} (hx : b.pos q = some x) (hl : b.left x = 0) : b.share x.pool q = b.pays x := by
  rw [share_split h hx, hl]
  split
  · rename_i h0; rw [← h0]
  · simp [shareOf, replay]
theorem left_zero {x} (h : (b.pays x).1 = 0) : b.left x = 0 := by
  have : (walked (b.rec' x.pool) (b.now x.pool).fills x).1 = 0 := h
  simp [Abs.left, fillsLeft, this]
theorem left_le (x : Pos) : b.left x ≤ (b.now x.pool).fills := by
  simp only [Abs.left, fillsLeft]; split <;> omega

theorem hold_of {q x} (hx : b.pos q = some x) : ∀ p', p' ≠ x.pool → hereOf p' (b.pos q) = 0 := by
  intro p' e; simp [hereOf, hx, Ne.symm e]
theorem here_of {q x} (hx : b.pos q = some x) : b.here x.pool q = 1 := by simp [Abs.here, hereOf, hx]

/-- The seller stays in the pool: either everything is applied, and `sub` goes out and `add` comes in, or only the claim changes. -/
theorem Core.stay (h : Core b O M) {q x} (hx : b.pos q = some x) {sub add amount : Nat} (h0 : 0 < amount)
    (ha : b.left x = 0 ∧ sub ≤ (b.pays x).1 ∧ amount + sub = (b.pays x).1 + add ∨ sub = 0 ∧ add = 0 ∧ amount = (b.pays x).1) :
    Core (b.put x.pool { b.now x.pool with mia := (b.now x.pool).mia - sub + add, owed := (b.now x.pool).owed - (b.pays x).2 } q (some ⟨amount, (b.now x.pool).fills - b.left x, x.pool⟩))
      (O - (b.pays x).2) (M + add - sub) := by
  have k := h.pools x.pool
  have m1 : (b.share x.pool q).1 ≤ (b.now x.pool).mia := k.mia.one q
  have m2 : (b.share x.pool q).2 ≤ (b.now x.pool).owed := k.ustx.one q
  have m3 := pays_le hx
  have m4 : (b.now x.pool).owed ≤ O := h.owed.one x.pool
  have m5 : (b.now x.pool).mia ≤ M := h.mia.one x.pool
  have m6 := share_split h hx
  have m7 := here_of hx
  have key : (shareOf (b.rec' x.pool) (b.now x.pool).fills x.pool (some ⟨amount, (b.now x.pool).fills - b.left x, x.pool⟩)).1 + sub = (b.share x.pool q).1 + add ∧
      (shareOf (b.rec' x.pool) (b.now x.pool).fills x.pool (some ⟨amount, (b.now x.pool).fills - b.left x, x.pool⟩)).2 + (b.pays x).2 = (b.share x.pool q).2 ∧ sub ≤ (b.share x.pool q).1 := by
    rcases ha with ⟨hl, h1, h2⟩ | ⟨rfl, rfl, rfl⟩
    · rw [share_all h hx hl, hl]; simp only [shareOf, ite_true, Nat.sub_zero, Nat.sub_self, replay]; omega
    · rw [m6, ite_eq_right (Nat.pos_iff_ne_zero.1 h0)]; simp only [Nat.add_zero, Nat.zero_le]; exact ⟨trivial, Nat.add_comm .., trivial⟩
  refine h.put (hold_of hx) (fun y hy => by cases hy; exact ⟨rfl, Nat.sub_le .., h0⟩) rfl ?_ ?_ ?_ ?_ ?_ ?_
  · simp only; omega
  · simp only; omega
  · simp only [hereOf, ite_true, m7]; omega
  · simp only; omega
  · simp only; omega
  · intro e; rw [e, h.self] at hx; cases hx

/-- The seller takes everything out of the pool. If it was the last one, what rounding left goes back. -/
theorem Core.out (h : Core b O M) {q x} (hx : b.pos q = some x) (hl : b.left x = 0) {st : Pool}
    (hst : st = { b.now x.pool with mia := (b.now x.pool).mia - (b.pays x).1, owed := (b.now x.pool).owed - (b.pays x).2 }) :
    ∃ O' M', Core ((b.leave st).put x.pool st.leave q none) O' M' ∧ O' + (b.pays x).2 + (b.owed - (b.leave st).owed) ≤ O ∧
      M' + (b.pays x).1 + ((b.leave st).unowned - b.unowned) ≤ M ∧ b.unowned ≤ (b.leave st).unowned ∧ (b.leave st).par = b.par ∧
      ((b.leave st).owed = b.owed ∧ (b.leave st).spent = b.spent ∨
        (b.pays x).2 ≤ (b.now x.pool).owed ∧ (b.leave st).owed = b.owed - st.owed ∧ (b.leave st).spent = b.spent - st.owed) := by
  have k := h.pools x.pool
  have m1 : (b.share x.pool q).1 ≤ (b.now x.pool).mia := k.mia.one q
  have m2 : (b.share x.pool q).2 ≤ (b.now x.pool).owed := k.ustx.one q
  have m4 : (b.now x.pool).owed ≤ O := h.owed.one x.pool
  have m5 : (b.now x.pool).mia ≤ M := h.mia.one x.pool
  have m6 := share_all h hx hl
  have m7 := here_of hx
  have m8 := (h.seat hx).2
  rw [m6] at m1 m2
  by_cases c : (b.now x.pool).sellers = 1
  · have c' : st.sellers = 1 := by rw [hst]; exact c
    have base := h.last hx rfl (by omega : (b.now x.pool).sellers ≤ 1) (O' := O - (b.now x.pool).owed) (M' := M - (b.now x.pool).mia) (by omega) (by omega)
    have e : (b.leave st).put x.pool st.leave q none = { b.put x.pool ⟨0, (b.now x.pool).fills, 0, 0⟩ q none with owed := b.owed - st.owed, spent := b.spent - st.owed, unowned := b.unowned + st.mia } := by
      simp only [Abs.leave, Pool.leave, c', ite_true, Abs.put]; rw [hst]
    rw [e]
    refine ⟨_, _, ⟨fun p => ⟨(base.pools p).mia, (base.pools p).ustx, (base.pools p).sellers, (base.pools p).fills⟩, base.owed, base.mia, base.next, base.self⟩, ?_⟩
    simp only [Abs.leave, c', ite_true]
    subst hst
    simp only at *
    exact ⟨by omega, by omega, by omega, trivial, .inr ⟨m2, trivial, trivial⟩⟩
  · have c' : ¬ st.sellers = 1 := by rw [hst]; exact c
    have base := h.put (st := st.leave) (q := q) (x := none) (O' := O - (b.pays x).2) (M' := M - (b.pays x).1) (hold_of hx) (fun y hy => by cases hy)
      (by simp only [Pool.leave, c', ite_false]; rw [hst])
      (by simp only [Pool.leave, c', ite_false, shareOf, m6]; rw [hst]; simp only; omega) (by simp only [Pool.leave, c', ite_false, shareOf, m6]; rw [hst]; simp only; omega)
      (by simp only [Pool.leave, c', ite_false, hereOf, m7]; rw [hst]; simp only; omega) (by simp only [Pool.leave, c', ite_false]; rw [hst]; simp only; omega)
      (by simp only [Pool.leave, c', ite_false]; rw [hst]; simp only; omega) (fun _ => rfl)
    have e : b.leave st = b := by simp [Abs.leave, c']
    rw [e]
    exact ⟨_, _, base, by omega, by omega, Nat.le_refl _, rfl, .inl ⟨rfl, rfl⟩⟩

/-- A seller with nothing in the book brings `add` to a pool. -/
theorem Core.join (h : Core b O M) {q} (hx : b.pos q = none) (hq : q ≠ book) {p add : Nat} (h0 : 0 < add) :
    Core (b.put p { b.now p with mia := (b.now p).mia + add, sellers := (b.now p).sellers + 1 } q (some ⟨add, (b.now p).fills, p⟩)) O (M + add) := by
  have e1 : b.share p q = (0, 0) := by simp [Abs.share, shareOf, hx]
  have e2 : b.here p q = 0 := by simp [Abs.here, hereOf, hx]
  refine h.put (fun p' _ => by simp [hereOf, hx]) (fun y hy => by cases hy; exact ⟨rfl, Nat.le_refl _, h0⟩) rfl ?_ ?_ ?_ ?_ ?_ (fun e => (hq e).elim)
  all_goals simp only [e1, e2, shareOf, hereOf, ite_true, Nat.sub_self, replay]
  all_goals omega
end
end Ccd015
