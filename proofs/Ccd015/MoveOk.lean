import Ccd015.Placed

/-! # `move` works whenever its own rules allow it -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

theorem move_ok (d : Nat) (u v : Principal) {s : State} {b : Abs} {O M : Nat} (h : Good s b O 0 M) (hm : M + b.unowned ≤ s.ft mia "miamicoin" book) (hb : Balanced s) (h0 : s.moved = [])
    {x : Pos} {p : Nat} (hl : MayMove s b u x p) (hs : Small b u) (ht : s.burnHeight + 144 ≤ maxUint) :
    ∃ t b', callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "move" [.uint p] s = .ok (.ok (.uint (b.pays x).1)) t ∧
      Placed t b b' u p (b.pays x).1 (b.pays x).1 ∧ t.ft mia "miamicoin" = s.ft mia "miamicoin" ∧ t.stx u = s.stx u + (b.pays x).2 := by
  suffices H : (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "move" [.uint p] s).Runs True fun r t => r = .ok (.uint (b.pays x).1) ∧
      ∃ b', Placed t b b' u p (b.pays x).1 (b.pays x).1 ∧ t.ft mia "miamicoin" = s.ft mia "miamicoin" ∧ t.stx u = s.stx u + (b.pays x).2 by
    obtain ⟨r, t, e, rfl, b', h⟩ := H.must trivial; exact ⟨t, b', e, h⟩
  have hx := hl.pos
  have hub := h.not_book hx
  have easy := h.easy hm hb hx hs
  have key := settle_all o d u v h u
  have m1 := (h.core.pools x.pool).mia.one u
  have m2 := h.core.mia [x.pool, p] (by simpa using hl.pool.2)
  simp only [List.map_cons, List.map_nil, List.sum_cons, List.sum_nil, Nat.add_zero] at m2
  have m3 := easy.mia x.pool
  have top : s.ft mia "miamicoin" book ≤ maxUint := Nat.le_trans ((hb.ft _ _).one book) (hb.supply _ _)
  have big : 10 ^ 19 + 1 ≤ maxUint := by decide
  have room := hl.room
  rw [share_all h.core hx hl.near] at m1
  have ha : (b.pays x).1 ≤ s.ft mia "miamicoin" book := by omega
  have h1 := hl.running
  have c1 := hl.pool.1
  have c2 := hl.pool.2
  have c3 := hl.some
  simp only [clar_find] at key h1 ⊢
  run_step [h1, c1]
  generalize hy : callN _ _ _ _ _ "settle-all" _ _ = y
  simp only [hx, hl.near, ite_true] at key
  rcases Out.Runs.use hy key with ⟨r, t, rfl, pd, rfl⟩ | ⟨⟨e, t, rfl⟩, hn⟩
  case inr => exact absurd easy hn
  clear hy key
  simp only [heldValue]
  have hr := h.rep.congr pd.var pd.map
  -- the freeze
  obtain ⟨c, hc, frozen⟩ : ∃ c, (c = false ∨ x.pool < p) ∧ callN (world ++ o) (d + 5) false ⟨u, v, book⟩ book "is-frozen" [] t = .ok (.bool c) t := by
    have ht' : t.burnHeight + 144 ≤ maxUint := by rw [pd.clock]; exact ht
    rcases hl.time with hf | hf
    · exact ⟨false, .inl rfl, unfrozen_run o (d + 4) u v hr (hf.imp (fun e => by rw [pd.var]; exact e) fun ⟨n, e1, e2⟩ => ⟨n, by rw [pd.var]; exact e1, by rw [pd.clock]; exact e2⟩) ht'⟩
    · obtain ⟨r, t', e, ⟨c, rfl, -⟩, rfl⟩ := (frozen_run o (d + 4) u v hr).must ht'
      exact ⟨c, .inr hf, e⟩
  -- the MIA goes to the seller
  have hsend : t.clearMoved.ft mia "miamicoin" u + (b.pays x).1 ≤ maxUint ∧ tooMuchMoved t.clearMoved book mia "miamicoin" (b.pays x).1 = false := by
    have := mia_sent hb hub ha
    refine ⟨?_, by simpa [tooMuchMoved, State.clearMoved, movedTotal] using this.2⟩
    show t.ft mia "miamicoin" u + _ ≤ _; rw [pd.ft]; exact this.1
  have hhas : (b.pays x).1 ≠ 0 ∧ book ≠ u ∧ (b.pays x).1 ≤ t.clearMoved.ft mia "miamicoin" book := ⟨Nat.ne_of_gt c3, Ne.symm hub, by show _ ≤ t.ft mia "miamicoin" book; rw [pd.ft]; exact ha⟩
  obtain ⟨r, t1, tr, ⟨rfl, mv, -, -, hft⟩ | ⟨-, -, hn⟩⟩ := (transfer_run o (me := book) (d + 4) book book u (b.pays x).1 t.clearMoved).must hsend
  case inr => exact absurd hhas hn
  have fb : t1.ft mia "miamicoin" book = s.ft mia "miamicoin" book - (b.pays x).1 := (hft book).trans ((ite_eq_right (Ne.symm hub)).trans ((ite_eq_left rfl).trans (by show t.ft mia "miamicoin" book - _ = _; rw [pd.ft])))
  have fu : t1.ft mia "miamicoin" u = s.ft mia "miamicoin" u + (b.pays x).1 := (hft u).trans ((ite_eq_left rfl).trans (by show t.ft mia "miamicoin" u + _ = _; rw [pd.ft]))
  -- and straight back
  have hback : (t1.addMoved t).ft mia "miamicoin" book + (b.pays x).1 ≤ maxUint ∧ tooMuchMoved (t1.addMoved t) u mia "miamicoin" (b.pays x).1 = false :=
    ⟨by show t1.ft mia "miamicoin" book + _ ≤ _; omega, first_sent hub (n := (b.pays x).1) (by omega) (.inr (by show t1.moved ++ t.moved = _; rw [mv.moved, pd.moved, h0]; rfl))⟩
  obtain ⟨r, t2, tr', ⟨rfl, mv', -, -, hft'⟩ | ⟨-, -, hn⟩⟩ := (transfer_run o (me := book) (d + 4) u v book (b.pays x).1 (t1.addMoved t)).must hback
  case inr => exact absurd ⟨Nat.ne_of_gt c3, hub, by show _ ≤ t1.ft mia "miamicoin" u; omega⟩ hn
  have f2 : t2.ft mia "miamicoin" = s.ft mia "miamicoin" := by
    funext q
    rw [hft' q]
    show (if q = book then t1.ft mia "miamicoin" book + _ else if q = u then t1.ft mia "miamicoin" u - _ else t1.ft mia "miamicoin" q) = _
    by_cases e : q = book
    · rw [ite_eq_left e, e, fb]; omega
    · rw [ite_eq_right e]; by_cases e' : q = u
      · rw [ite_eq_left e', e', fu]; omega
      · rw [ite_eq_right e', hft q, ite_eq_right e', ite_eq_right e]; show t.ft mia "miamicoin" q = _; rw [pd.ft]
  have x2 : t2.stx = t.stx := by rw [mv'.stx]; show t1.stx = _; rw [mv.stx]; rfl
  -- the pools and the position
  have a0 := h.core.owed.one x.pool
  have a1 := h.owed
  have a2 := h.spent
  have hr2 : Rep t2.var t2.map b := (hr.congr (s' := t1.addMoved t) mv.var mv.map).congr mv'.var mv'.map
  obtain ⟨r, t3, fin, hr3, e1, e2⟩ := (finish_move o (d + 3) u v hr2 u x.pool p c2 (b.now x.pool) (b.pays x).2 (b.pays x).1 0 (b.pays x).1 (b.pays x).1 (b.pays x).1 c3 (h.core.seat hx).2 (by omega) (by omega)).must ⟨by omega, by omega, by omega⟩
  obtain ⟨b', O', M', g, g1, g2⟩ := good_move (s' := t3) (pend := 0) h hx hl.near c2 c3 rfl hr3 (by rw [e1, x2, pd.stx, ite_eq_right (Ne.symm hub), ite_eq_left rfl])
  obtain rfl := g.rep.unique hr3
  obtain ⟨r, t4, rel, hr4, e3, e4⟩ := (release_run o (d + 4) u v g.rep (b.pays x).2 g2).must trivial
  have m1 : t1.moved = [(book, mia, "miamicoin", (b.pays x).1)] := mv.moved
  have m2 : t1.nftMoved = [] := mv.others.1
  have m3 : t1.stxMoved = [] := mv.others.2
  simp only [heldValue, clar_find] at m1 m2 m3 tr tr' fin rel frozen
  run_step [c2, Ne.symm c2, c3]
  generalize hy : callN _ _ _ _ _ "is-frozen" _ _ = y
  obtain rfl := hy.symm.trans frozen
  have cf : c = false ∨ c = true ∧ x.pool < p := by cases c <;> simp_all
  rcases cf with rfl | ⟨rfl, c4⟩
  case' inl => run_step
  case' inr => run_step [c4]
  all_goals
    generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
    obtain rfl := hy.symm.trans tr
    run_step [m1, m2, m3]
    generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
    obtain rfl := hy.symm.trans tr'
    run_step
    generalize hy : callN _ _ _ _ _ "finish" _ _ = y
    obtain rfl := hy.symm.trans fin
    run_step
    generalize hy : callN _ _ _ _ _ "release" _ _ = y
    obtain rfl := hy.symm.trans rel
    run_step
    have la := left_as (b := b) (q := u) (p := x.pool) (st := { b.now x.pool with mia := (b.now x.pool).mia - (b.pays x).1, owed := (b.now x.pool).owed - (b.pays x).2 }) rfl
    refine ⟨rfl, _, placed hr4 rfl rfl rfl la.1 la.2.1 la.2.2, ?_, ?_⟩
    · show t4.ft mia "miamicoin" = _; rw [e4, e2]; exact f2
    · show t4.stx u = _; rw [e3, e1, x2, pd.stx, ite_eq_left rfl]
end Ccd015
