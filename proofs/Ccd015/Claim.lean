import Ccd015.Moves

/-! # Claims -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

clar_stop "ccd015-redemption-book-mia-stx.settle" "ccd015-redemption-book-mia-stx.finish"

/-- Of all positions only the one of `q` differs, and there are no new fills. -/
structure Only (b b' : Abs) (q : Principal) : Prop where
  fill : b'.fill = b.fill
  fills : ∀ p, (b'.now p).fills = (b.now p).fills
  pos : ∀ q', q' ≠ q → b'.pos q' = b.pos q'
  par : b'.par = b.par

theorem Only.share {b b' q} (h : Only b b' q) {q'} (hq : q' ≠ q) (p) : b'.share p q' = b.share p q' := by
  have e : b'.rec' p = b.rec' p := by funext i; simp only [Abs.rec', h.fill]
  simp only [Abs.share, e, h.fills, h.pos q' hq]

/-- What is left of the position `x` after one claim. -/
def Abs.rest (b : Abs) (x : Pos) : Option Pos := if (b.pays x).1 = 0 then none else some ⟨(b.pays x).1, (b.now x.pool).fills - b.left x, x.pool⟩

/-- A claim for `q` with the position `x` made `s'` of `s`: `q` got what the next 50 fills give, and the rest of the position goes on. -/
structure Claimed (s s' : State) (b b' : Abs) (q : Principal) (x : Pos) : Prop where
  only : Only b b' q
  pos : b'.pos q = b.rest x
  ft : s'.ft = s.ft
  stx : ∀ p, s'.stx p = if p = q then s.stx q + (b.pays x).2 else if p = book then s.stx book - (b.pays x).2 else s.stx p

theorem leave_now (b : Abs) (st p) : (b.leave st).now p = b.now p := by simp only [Abs.leave]; split <;> rfl

theorem fills_put {b : Abs} {p st q x} (h : st.fills = (b.now p).fills) (p') : ((b.put p st q x).now p').fills = (b.now p').fills := by
  rw [put_at]; split
  · rename_i e; rw [h, e]
  · rfl

/-- What is paid and taken off, together with the change in the pool, leaves the book `Good`. -/
theorem Good.after {s s' : State} {b b' : Abs} {O pend M O' M' pay : Nat} (h : Good s b O pend M) (hr : Rep s'.var s'.map b') (hc : Core b' O' M')
    (hs : s'.stx book = s.stx book - pay) (h1 : O' + pay + (b.owed - b'.owed) ≤ O) (hp : b'.par = b.par)
    (hv : b'.owed = b.owed ∧ b'.spent = b.spent ∨ ∃ c, b'.owed = b.owed - c ∧ b'.spent = b.spent - c) : Good s' b' O' (pend + pay) M' := by
  have a1 := h.owed; have a2 := h.stx; have a3 := h.spent
  have k : O' + (pend + pay) ≤ b'.owed ∧ b'.owed ≤ b'.spent := by
    rcases hv with ⟨e, e'⟩ | ⟨c, e, e'⟩
    · rw [e] at h1 ⊢; rw [e']; omega
    · rw [e] at h1 ⊢; rw [e']; omega
  exact ⟨hr, hc, k.1, by rw [hs]; omega, k.2, hp ▸ h.par⟩

variable (o : World)

theorem claim_one (d : Nat) (u v : Principal) {s : State} {b : Abs} {O pend M : Nat} (h : Good s b O pend M) (q : Principal) :
    (callN (world ++ o) (d + 5) false ⟨u, v, book⟩ book "claim-one" [.principal q] s).Runs (Easy b s q)
      fun r s' => match b.pos q with
        | none => s' = s ∧ r = .err (.uint 15002)
        | some x => r = .ok (.uint (b.pays x).2) ∧ ∃ b' O' M', Good s' b' O' (pend + (b.pays x).2) M' ∧ M' + b'.unowned ≤ M + b.unowned ∧ Claimed s s' b b' q x := by
  have key := settle_run o d u v h q
  cases hx : b.pos q with
  | none =>
    simp only [hx, heldValue, Pool.value, clar_find] at key ⊢
    run_step
    generalize hy : callN _ _ _ _ _ "settle" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, h⟩
    case inr => run_step; exact h
    run_step
    exact ⟨rfl, rfl⟩
  | some x =>
    simp only [hx] at key ⊢
    have hq : q ≠ book := fun e => by have := h.core.self; rw [e] at hx; rw [this] at hx; cases hx
    simp only [clar_find] at key ⊢
    run_step
    generalize hy : callN _ _ _ _ _ "settle" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t, rfl, pd, rfl⟩ | ⟨⟨e, t, rfl⟩, h⟩
    case inr => run_step; exact h
    clear hy key
    have hr := h.rep.congr pd.var pd.map
    have sq := h.core.seat hx
    have hs : t.stx book = s.stx book - (b.pays x).2 := by rw [pd.stx, ite_eq_right (Ne.symm hq), ite_eq_left rfl]
    have easy : Easy b s q → b.unowned + (b.now x.pool).mia ≤ maxUint := fun e => e.mia _
    have stx : ∀ s' : State, s'.stx = t.stx → ∀ p, s'.stx p = if p = q then s.stx q + (b.pays x).2 else if p = book then s.stx book - (b.pays x).2 else s.stx p := fun s' e p => by rw [e, pd.stx]
    have m1 : (b.share x.pool q).1 ≤ (b.now x.pool).mia := (h.core.pools x.pool).mia.one q
    have m0 : (b.now x.pool).owed ≤ O := h.core.owed.one x.pool
    have a1 := h.owed; have a2 := h.spent
    by_cases h0 : (b.pays x).1 = 0
    · have key := finish_out o (d + 2) u v hr q x.pool x.pool (b.now x.pool) (b.pays x).2 (b.pays x).1 (b.left x) 0 0 hx sq.2
        (by omega) (by omega)
      obtain ⟨O', M', good, g1, g2, g3, g4, g5⟩ := h.core.out hx (left_zero h0) (st := { b.now x.pool with mia := (b.now x.pool).mia - 0, owed := (b.now x.pool).owed - (b.pays x).2 }) (by rw [h0])
      have g6 : M' + (b.leave { b.now x.pool with mia := (b.now x.pool).mia - 0, owed := (b.now x.pool).owed - (b.pays x).2 }).unowned ≤ M + b.unowned := by omega
      simp only [heldValue, h0] at key ⊢
      run_step
      generalize hy : callN _ _ _ _ _ "finish" _ _ = y
      rcases Out.Runs.use hy key with ⟨r, t', rfl, hr', e1, e2⟩ | ⟨⟨e, t', rfl⟩, h⟩
      case inr => run_step; exact fun e => h (easy e)
      clear hy key
      run_step
      refine ⟨rfl, _, O', M', Good.after (s' := State.log t' _) h hr' good (by rw [← hs, ← e1]; rfl) g1 g4 (g5.imp id fun g => ⟨_, g.2⟩), ?_, ⟨?_, ?_, ?_, stx _ (by rw [← e1]; rfl)⟩⟩
      · exact g6
      · refine ⟨?_, fun p => ?_, fun q' hq' => ?_, g4⟩
        · show (b.leave _).fill = _; simp only [Abs.leave]; split <;> rfl
        · rw [fills_put, leave_now]
          rw [leave_now]; simp only [Pool.leave]; split <;> rfl
        · show (if q' = q then none else (b.leave _).pos q') = _
          rw [ite_eq_right hq']; simp only [Abs.leave]; split <;> rfl
      · show (if q = q then none else _) = _; simp [Abs.rest, h0]
      · rw [← pd.ft, ← e2]; rfl
    · have key := finish_stay o (d + 2) u v hr q x.pool (b.now x.pool) sq.1 (b.pays x).2 (b.pays x).1 (b.left x) 0 0 (b.pays x).1 (Nat.pos_of_ne_zero h0) (left_le x)
      have good := h.core.stay hx (sub := 0) (add := 0) (Nat.pos_of_ne_zero h0) (.inr ⟨rfl, rfl, rfl⟩)
      simp only [heldValue] at key ⊢
      run_step
      generalize hy : callN _ _ _ _ _ "finish" _ _ = y
      rcases Out.Runs.use hy key with ⟨r, t', rfl, hr', e1, e2⟩ | ⟨⟨e, t', rfl⟩, h⟩
      case inr => run_step; exact fun e => h (by have := easy e; omega)
      clear hy key
      run_step
      have m2 := pays_le hx
      have m3 := h.core.share_owed x.pool q
      refine ⟨rfl, _, _, _, Good.after (s' := State.log t' _) h hr' good (by rw [← hs, ← e1]; rfl) (by show _ + (b.owed - b.owed) ≤ _; omega) rfl (.inl ⟨rfl, rfl⟩), Nat.le_refl _, ⟨?_, ?_, ?_, stx _ (by rw [← e1]; rfl)⟩⟩
      · refine ⟨rfl, fun p => fills_put (by rfl) p, fun q' hq' => ?_, rfl⟩
        show (if q' = q then _ else b.pos q') = _; rw [ite_eq_right hq']
      · show (if q = q then _ else _) = _; simp [Abs.rest, h0]
      · rw [← pd.ft, ← e2]; rfl
end Ccd015
