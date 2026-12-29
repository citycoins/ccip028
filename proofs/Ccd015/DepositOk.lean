import Ccd015.Placed

/-! # `deposit` works whenever its own rules allow it -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

theorem deposit_ok (d : Nat) (u v : Principal) {s : State} {b : Abs} {O M : Nat} (h : Good s b O 0 M) (hm : M + b.unowned ≤ s.ft mia "miamicoin" book) (hb : Balanced s) (h0 : s.moved = [])
    {p a : Nat} (hl : MayDeposit s b u p a) (hs : Small b u) :
    ∃ t b', callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "deposit" [.uint p, .uint a] s = .ok (.ok (.uint (b.unsold u + a))) t ∧
      Placed t b b' u p (b.unsold u + a) a ∧
      (∀ q, t.ft mia "miamicoin" q = if q = book then s.ft mia "miamicoin" book + a else if q = u then s.ft mia "miamicoin" u - a else s.ft mia "miamicoin" q) ∧ t.stx u = s.stx u + b.earned u := by
  suffices H : (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "deposit" [.uint p, .uint a] s).Runs True fun r t => r = .ok (.uint (b.unsold u + a)) ∧
      ∃ b', Placed t b b' u p (b.unsold u + a) a ∧
        (∀ q, t.ft mia "miamicoin" q = if q = book then s.ft mia "miamicoin" book + a else if q = u then s.ft mia "miamicoin" u - a else s.ft mia "miamicoin" q) ∧ t.stx u = s.stx u + b.earned u by
    obtain ⟨r, t, e, rfl, b', h⟩ := H.must trivial; exact ⟨t, b', e, h⟩
  have key := settle_all o d u v h u
  have hu := hl.user
  have top : s.ft mia "miamicoin" book + a ≤ maxUint := hb.fits mia "miamicoin" hu hl.amount.2.2
  have big : 10 ^ 19 + 1 ≤ maxUint := by decide
  have room := hl.room
  have m2 := h.core.mia.one p
  have h1 := hl.running.1
  have h2 := h.rep.par
  obtain ⟨n3, h3, c7⟩ := hl.least
  have c2 := hl.running.2
  have c3 := hl.pool
  have c4 := hl.amount.1
  have c5 := hl.amount.2.1
  -- the MIA arrives, whatever `settle-all` has paid
  have send : ∀ t : State, t.moved = [] → t.ft = s.ft → ∃ t1, callN (world ++ o) (d + 5) true ⟨u, v, book⟩ mia "transfer" [.uint a, .principal u, .principal book, .none] t = .ok (.ok (.bool true)) t1 ∧ MiaMoved t t1 u a ∧
      ∀ q, t1.ft mia "miamicoin" q = if q = book then s.ft mia "miamicoin" book + a else if q = u then s.ft mia "miamicoin" u - a else s.ft mia "miamicoin" q := by
    intro t e1 e2
    obtain ⟨r, t1, tr, ⟨rfl, mv, -, -, hft⟩ | ⟨-, -, hn⟩⟩ := (transfer_run o (me := book) (d + 4) u v book a t).must ⟨by rw [e2]; exact top, first_sent hu (n := 0) (by omega) (.inl e1)⟩
    · exact ⟨t1, tr, mv, fun q => by rw [hft q, e2]⟩
    · exact absurd ⟨Nat.ne_of_gt c4, hu, by rw [e2]; exact hl.amount.2.2⟩ hn
  simp only [clar_find] at key h1 h2 h3 ⊢
  run_step [h1, h2, c2, c3, c4, c5]
  generalize hy : callN _ _ _ _ _ "settle-all" _ _ = y
  cases hx : b.pos u with
  | none =>
    have eu : b.unsold u = 0 := by simp [Abs.unsold, hx]
    have ee : b.earned u = 0 := by simp [Abs.earned, hx]
    rw [eu] at c7 ⊢; rw [ee]
    simp only [hx] at key
    rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨-, hn⟩
    case inr => exact absurd ⟨fun x e => (by rw [hx] at e; cases e), fun _ => hb.stxFits (Ne.symm hu), fun p => by have := h.core.mia.one p; omega⟩ hn
    clear hy key
    simp only [heldValue]
    obtain ⟨t1, tr, mv, hft⟩ := send t h0 rfl
    have hr := h.rep.congr mv.var mv.map
    obtain ⟨r, t2, fin, hr2, e1, e2⟩ := (finish_new o (d + 3) u v hr u p ⟨0, 0, 0, 0⟩ 0 0 0 0 a (0 + a) (by omega)).must ⟨by omega, by omega⟩
    obtain ⟨b', O', M', g, g1, g2⟩ := good_new (s' := t2) (pend := 0) h hx hu c4 (by rw [Nat.zero_add] at hr2; exact hr2) (by rw [e1, mv.stx])
    obtain rfl := g.rep.unique hr2
    obtain ⟨r, t3, rel, hr3, e3, e4⟩ := (release_run o (d + 4) u v g.rep 0 g2).must trivial
    simp only [heldValue, clar_find] at tr fin rel
    run_step [h3, c7, show 0 + a ≤ maxUint by omega]
    generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
    obtain rfl := hy.symm.trans tr
    run_step
    generalize hy : callN _ _ _ _ _ "finish" _ _ = y
    obtain rfl := hy.symm.trans fin
    run_step
    generalize hy : callN _ _ _ _ _ "release" _ _ = y
    obtain rfl := hy.symm.trans rel
    run_step
    refine ⟨rfl, _, placed hr3 rfl rfl rfl (fun _ => rfl) (fun _ _ => rfl) rfl, fun q => ?_, ?_⟩
    · show t3.ft mia "miamicoin" q = _; rw [e4, e2]; exact hft q
    · show t3.stx u = _; rw [e3, e1, mv.stx]; rfl
  | some x =>
    have eu : b.unsold u = (b.pays x).1 := by simp [Abs.unsold, hx]
    have ee : b.earned u = (b.pays x).2 := by simp [Abs.earned, hx]
    rw [eu] at c7 ⊢; rw [ee]
    have easy := h.easy hm hb hx hs
    obtain ⟨near, one⟩ := hl.before x hx
    have m1 := (h.core.pools x.pool).mia.one u
    have m3 := h.core.mia.one x.pool
    have m4 := easy.mia x.pool
    rw [share_all h.core hx near] at m1
    have a0 := h.core.owed.one x.pool
    have a1 := h.owed
    have a2 := h.spent
    simp only [hx, near, ite_true] at key
    rcases Out.Runs.use hy key with ⟨r, t, rfl, pd, rfl⟩ | ⟨-, hn⟩
    case inr => exact absurd easy hn
    clear hy key
    simp only [heldValue]
    have h3' : t.var book "min-deposit" = some (.uint n3) := by rw [pd.var]; exact h3
    obtain ⟨t1, tr, mv, hft⟩ := send t (by rw [pd.moved, h0]) pd.ft
    have hr := h.rep.congr (mv.var.trans pd.var) (mv.map.trans pd.map)
    have sb : t1.stx book = s.stx book - (b.pays x).2 := by rw [mv.stx, pd.stx, ite_eq_right (Ne.symm hu), ite_eq_left rfl]
    have su : t1.stx u = s.stx u + (b.pays x).2 := by rw [mv.stx, pd.stx, ite_eq_left rfl]
    have c6 : (b.pays x).1 + a ≤ maxUint := by omega
    simp only [clar_find] at h3' tr
    by_cases c10 : x.pool = p
    · subst c10
      obtain ⟨r, t2, fin, hr2, e1, e2⟩ := (finish_stay o (d + 3) u v hr u x.pool (b.now x.pool) (h.core.seat hx).1 (b.pays x).2 (b.pays x).1 0 0 a ((b.pays x).1 + a) (by omega) (Nat.zero_le _)).must (by omega)
      obtain ⟨b', O', M', g, g1, g2⟩ := good_stay (s' := t2) (pend := 0) h hx (sub := 0) (add := a) (by omega) near (Nat.zero_le _) (by omega) hr2 (by rw [e1]; exact sb)
      obtain rfl := g.rep.unique hr2
      obtain ⟨r, t3, rel, hr3, e3, e4⟩ := (release_run o (d + 4) u v g.rep (b.pays x).2 g2).must trivial
      simp only [heldValue, clar_find] at fin rel
      by_cases c9 : (b.pays x).1 = 0
      case' pos => run_step [h3', c6, c7, eq_true c9]
      case' neg => run_step [h3', c6, c7, c9]
      all_goals
        generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
        obtain rfl := hy.symm.trans tr
        run_step
        generalize hy : callN _ _ _ _ _ "finish" _ _ = y
        obtain rfl := hy.symm.trans fin
        run_step
        generalize hy : callN _ _ _ _ _ "release" _ _ = y
        obtain rfl := hy.symm.trans rel
        run_step
        refine ⟨rfl, _, placed hr3 rfl rfl rfl (fun _ => rfl) (fun _ _ => rfl) rfl, fun q => ?_, ?_⟩
        · show t3.ft mia "miamicoin" q = _; rw [e4, e2]; exact hft q
        · show t3.stx u = _; rw [e3, e1]; exact su
    · -- everything had sold, so another pool may be chosen
      have c9 : (b.pays x).1 = 0 := one.resolve_left c10
      rw [c9] at c6 c7 ⊢
      obtain ⟨r, t2, fin, hr2, e1, e2⟩ := (finish_move o (d + 3) u v hr u x.pool p c10 (b.now x.pool) (b.pays x).2 0 0 0 a (0 + a) (by omega) (h.core.seat hx).2 (by omega) (by omega)).must ⟨by omega, by omega, by omega⟩
      obtain ⟨b', O', M', g, g1, g2⟩ := good_move (s' := t2) (pend := 0) h hx near c10 (sub := 0) (add := a) c4 c9.symm (by rw [Nat.zero_add] at hr2; exact hr2) (by rw [e1]; exact sb)
      obtain rfl := g.rep.unique hr2
      obtain ⟨r, t3, rel, hr3, e3, e4⟩ := (release_run o (d + 4) u v g.rep (b.pays x).2 g2).must trivial
      simp only [heldValue, clar_find] at fin rel
      run_step [h3', c6, c7]
      generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
      obtain rfl := hy.symm.trans tr
      run_step
      generalize hy : callN _ _ _ _ _ "finish" _ _ = y
      obtain rfl := hy.symm.trans fin
      run_step
      generalize hy : callN _ _ _ _ _ "release" _ _ = y
      obtain rfl := hy.symm.trans rel
      run_step
      have la := left_as (b := b) (q := u) (p := x.pool) (st := { b.now x.pool with mia := (b.now x.pool).mia - 0, owed := (b.now x.pool).owed - (b.pays x).2 }) rfl
      refine ⟨rfl, _, placed hr3 rfl rfl rfl la.1 la.2.1 la.2.2, fun q => ?_, ?_⟩
      · show t3.ft mia "miamicoin" q = _; rw [e4, e2]; exact hft q
      · show t3.stx u = _; rw [e3, e1]; exact su
end Ccd015
