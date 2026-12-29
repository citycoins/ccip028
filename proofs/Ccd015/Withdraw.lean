import Ccd015.Calls

/-! # Withdrawals and moves -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

variable (o : World)

/-- `is-frozen` says yes or no, and no only if there is no freeze. -/
theorem frozen_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) :
    (callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "is-frozen" [] s).Runs (s.burnHeight + 144 ≤ maxUint) fun r s' => (∃ x, r = .bool x ∧ (x = false → Unfrozen s)) ∧ s' = s := by
  obtain ⟨n, hn⟩ := h.closes
  obtain ⟨m, hm⟩ := h.epoch
  have w1 := hn
  have w2 := hm
  simp only [clar_find] at hn hm ⊢
  by_cases c0 : 0 < m
  case neg => run_step [hm, c0]; exact ⟨⟨_, rfl, fun _ => .inl (by rw [w2, Nat.eq_zero_of_not_pos c0])⟩, rfl⟩
  by_cases c1 : s.burnHeight + 144 ≤ maxUint
  case neg => run_step [hn, hm, c0, c1]; exact c1
  by_cases c2 : n ≤ s.burnHeight + 144
  · run_step [hn, hm, c0, c1, c2]; exact ⟨⟨_, rfl, fun e => by cases e⟩, rfl⟩
  · run_step [hn, hm, c0, c1, c2]; exact ⟨⟨_, rfl, fun _ => .inr ⟨n, w1, Nat.not_le.1 c2⟩⟩, rfl⟩

theorem unfrozen_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (hf : Unfrozen s) (ht : s.burnHeight + 144 ≤ maxUint) :
    callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "is-frozen" [] s = .ok (.bool false) s := by
  obtain ⟨m, hm⟩ := h.epoch
  rcases hf with h0 | ⟨n, hn, c2⟩
  · simp only [clar_find] at *
    run_step [h0]
  · simp only [clar_find] at *
    by_cases c0 : 0 < m
    · run_step [hn, hm, c0, ht, Nat.not_le.2 c2]
    · run_step [hm, c0]

clar_stop "ccd015-redemption-book-mia-stx.is-frozen"

/-- An abort inside `as-contract?` is one outside, or an error of the allowance check. -/
theorem closeAs_abort (p as s e s') : (∃ i, closeAsContract p as s (.abort e s') = .ok (.err i) s) ∨ ∃ t, closeAsContract p as s (.abort e s') = .abort e t := by
  simp only [closeAsContract]
  split
  · exact .inr ⟨_, rfl⟩
  · split
    · exact .inl ⟨_, rfl⟩
    · exact .inr ⟨_, rfl⟩

theorem withdraw_run (d : Nat) (u v : Principal) {s : State} (h : Inv s) (a : Nat) :
    (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "withdraw" [.uint a] s).Runs False (EndsBy (∀ b, Rep s.var s.map b → ∃ x, MayLeave s b u x a) s) := by
  obtain ⟨b, O, M, h, hm⟩ := h
  have key := settle_all o d u v h u
  obtain ⟨n3, h3⟩ := h.rep.minDeposit
  have w3 := h3
  simp only [clar_find] at key h3 ⊢
  by_cases c1 : 0 < a
  case neg => run_step [c1]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  run_step [c1]
  generalize hy : callN _ _ _ _ _ "settle-all" _ _ = y
  cases hx : b.pos u with
  | none =>
    simp only [hx] at key
    rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, -⟩
    case inr => run_step; exact fun h => h
    simp only [heldValue]
    run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  | some x =>
    have hub := h.not_book hx
    simp only [hx] at key
    by_cases hl : b.left x = 0
    case neg =>
      simp only [hl, ite_false] at key
      rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, -⟩
      · run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      · run_step; exact fun h => h
    simp only [hl, ite_true] at key
    rcases Out.Runs.use hy key with ⟨r, t, rfl, pd, rfl⟩ | ⟨⟨e, t, rfl⟩, -⟩
    case inr => run_step; exact fun h => h
    clear hy key
    simp only [heldValue]
    have hr := h.rep.congr pd.var pd.map
    obtain ⟨c2, h2⟩ := hr.paused
    have h3' : t.var book "min-deposit" = some (.uint n3) := by rw [pd.var]; exact h3
    have key := frozen_run o (d + 4) u v hr
    have w2 := h2
    simp only [clar_find] at h2 h3' key
    cases c2
    case' true =>
      have time : s.var book "paused" = some (.bool true) ∨ Unfrozen s := .inl (by rw [← pd.var]; exact w2)
      run_step [h2]
    case' false =>
      run_step [h2]
      generalize hf : callN _ _ _ _ _ "is-frozen" _ _ = y
      rcases Out.Runs.use hf key with ⟨r, t', rfl, ⟨c4, rfl, free⟩, ht⟩ | ⟨⟨e, t', rfl⟩, -⟩
      case inr => run_step; exact fun h => h
      rw [ht]
      cases c4
      case true => run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      clear hf key
      have time : s.var book "paused" = some (.bool true) ∨ Unfrozen s := .inr ((free rfl).same pd.var pd.clock)
      run_step
    all_goals
      by_cases c3 : a ≤ (b.pays x).1
      case neg => run_step [c3]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      have tr := transfer_run o (me := book) (d + 4) book book u a t.clearMoved
      simp only [clar_find] at tr
      have hr1 : ∀ t1 : State, MiaMoved t.clearMoved t1 book a → Rep (t1.addMoved t).var (t1.addMoved t).map b := fun t1 mv => hr.congr mv.var mv.map
      have a0 := h.core.owed.one x.pool
      have a1 := h.owed
      have a2 := h.spent
      by_cases c5 : (b.pays x).1 - a = 0
      · run_step [c3, c5]
        generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
        rcases Out.Runs.use hy tr with ⟨r, t1, rfl, ⟨rfl, mv, -, hle, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t', rfl⟩, -⟩
        rotate_left
        · run_step [State.clearMoved]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
        · simp only [bind_abort]
          generalize hz : closeAsContract _ _ _ _ = y
          rcases closeAs_abort book [.ft mia "miamicoin" a] t e t' with ⟨i, hi⟩ | ⟨t'', hi⟩
          · obtain rfl := hz.symm.trans hi; run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
          · obtain rfl := hz.symm.trans hi; run_step; exact fun h => h
        clear hy
        have ft1 : t1.ft mia "miamicoin" book = t.ft mia "miamicoin" book - a := (hft book).trans ((ite_eq_right (Ne.symm hub)).trans (ite_eq_left rfl))
        have hle : a ≤ t.ft mia "miamicoin" book := hle
        have m1 : t1.moved = [(book, mia, "miamicoin", a)] := mv.moved
        have m2 : t1.nftMoved = [] := mv.others.1
        have m3 : t1.stxMoved = [] := mv.others.2
        simp only [clar_find] at m1 m2 m3
        run_step [m1, m2, m3]
        have key := finish_out o (d + 3) u v (hr1 t1 mv) u x.pool x.pool (b.now x.pool) (b.pays x).2 (b.pays x).1 0 a 0 hx (h.core.seat hx).2 (by omega) (by omega)
        simp only [heldValue, clar_find] at key
        run_step
        generalize hy : callN _ _ _ _ _ "finish" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t2, rfl, hr2, e1, e2⟩ | ⟨⟨e, t2, rfl⟩, -⟩
        case inr => run_step; exact fun h => h
        clear hy key
        obtain ⟨b', O', M', g, g1, g2⟩ := good_out (s' := t2) (pend := 0) h hx hl (sub := a) (by omega) hr2 (by rw [e1]; show t1.stx book = _; rw [mv.stx]; show t.stx book = _; rw [pd.stx, ite_eq_right (Ne.symm hub), ite_eq_left rfl])
        have key := release_run o (d + 4) u v g.rep (b.pays x).2 g2
        simp only [clar_find] at key
        run_step
        generalize hy : callN _ _ _ _ _ "release" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t3, rfl, hr3, e3, e4⟩ | ⟨⟨e, t3, rfl⟩, h⟩
        case inr => exact (h trivial).elim
        run_step
        have g' : Good t3 _ O' 0 M' := Good.release (a := (b.pays x).2) g hr3 e3
        refine .inr ⟨Inv.log ⟨_, O', M', g', ?_⟩, fun _ e => by cases h.rep.unique e; exact ⟨x, hx, hl, c1, c3, .inl (by omega), time⟩⟩
        show M' + b'.unowned ≤ t3.ft mia "miamicoin" book
        rw [e4, e2]; show _ ≤ t1.ft mia "miamicoin" book; rw [ft1, pd.ft]; omega
      · by_cases c7 : n3 ≤ (b.pays x).1 - a
        case neg => run_step [c3, c5, c7, h3']; exact .inl ⟨⟨_, rfl⟩, rfl⟩
        run_step [c3, c5, c7, h3']
        generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
        rcases Out.Runs.use hy tr with ⟨r, t1, rfl, ⟨rfl, mv, -, hle, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t', rfl⟩, -⟩
        rotate_left
        · run_step [State.clearMoved]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
        · simp only [bind_abort]
          generalize hz : closeAsContract _ _ _ _ = y
          rcases closeAs_abort book [.ft mia "miamicoin" a] t e t' with ⟨i, hi⟩ | ⟨t'', hi⟩
          · obtain rfl := hz.symm.trans hi; run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
          · obtain rfl := hz.symm.trans hi; run_step; exact fun h => h
        clear hy
        have ft1 : t1.ft mia "miamicoin" book = t.ft mia "miamicoin" book - a := (hft book).trans ((ite_eq_right (Ne.symm hub)).trans (ite_eq_left rfl))
        have hle : a ≤ t.ft mia "miamicoin" book := hle
        have m1 : t1.moved = [(book, mia, "miamicoin", a)] := mv.moved
        have m2 : t1.nftMoved = [] := mv.others.1
        have m3 : t1.stxMoved = [] := mv.others.2
        simp only [clar_find] at m1 m2 m3
        run_step [m1, m2, m3]
        have key := finish_stay o (d + 3) u v (hr1 t1 mv) u x.pool (b.now x.pool) (h.core.seat hx).1 (b.pays x).2 (b.pays x).1 0 a 0 ((b.pays x).1 - a) (by omega) (Nat.zero_le _)
        simp only [heldValue, clar_find] at key
        run_step
        generalize hy : callN _ _ _ _ _ "finish" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t2, rfl, hr2, e1, e2⟩ | ⟨⟨e, t2, rfl⟩, -⟩
        case inr => run_step; exact fun h => h
        clear hy key
        obtain ⟨b', O', M', g, g1, g2⟩ := good_stay (s' := t2) (pend := 0) h hx (sub := a) (add := 0) (by omega) hl c3 (by omega) hr2 (by rw [e1]; show t1.stx book = _; rw [mv.stx]; show t.stx book = _; rw [pd.stx, ite_eq_right (Ne.symm hub), ite_eq_left rfl])
        have key := release_run o (d + 4) u v g.rep (b.pays x).2 g2
        simp only [clar_find] at key
        run_step
        generalize hy : callN _ _ _ _ _ "release" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t3, rfl, hr3, e3, e4⟩ | ⟨⟨e, t3, rfl⟩, h⟩
        case inr => exact (h trivial).elim
        run_step
        have g' : Good t3 _ O' 0 M' := Good.release (a := (b.pays x).2) g hr3 e3
        refine .inr ⟨Inv.log ⟨_, O', M', g', ?_⟩, fun _ e => by cases h.rep.unique e; exact ⟨x, hx, hl, c1, c3, .inr ⟨n3, w3, c7⟩, time⟩⟩
        show M' + b'.unowned ≤ t3.ft mia "miamicoin" book
        rw [e4, e2]; show _ ≤ t1.ft mia "miamicoin" book; rw [ft1, pd.ft]; omega

/-- A `move` sends the MIA to its owner and takes it back, so the book has as much as before. -/
theorem move_run (d : Nat) (u v : Principal) {s : State} (h : Inv s) (pool : Nat) :
    (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "move" [.uint pool] s).Runs False (EndsBy (∀ b, Rep s.var s.map b → ∃ x, MoveRules s b u x pool) s) := by
  obtain ⟨b, O, M, h, hm⟩ := h
  have key := settle_all o d u v h u
  obtain ⟨c1, h1⟩ := h.rep.paused
  have w1 := h1
  simp only [clar_find] at key h1 ⊢
  cases c1
  case true => run_step [h1]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  by_cases c2 : pool < 50
  case neg => run_step [h1, c2]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  run_step [h1, c2]
  generalize hy : callN _ _ _ _ _ "settle-all" _ _ = y
  cases hx : b.pos u with
  | none =>
    simp only [hx] at key
    rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, -⟩
    case inr => run_step; exact fun h => h
    simp only [heldValue]
    run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  | some x =>
    have hub := h.not_book hx
    simp only [hx] at key
    by_cases hl : b.left x = 0
    case neg =>
      simp only [hl, ite_false] at key
      rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, -⟩
      · run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      · run_step; exact fun h => h
    simp only [hl, ite_true] at key
    rcases Out.Runs.use hy key with ⟨r, t, rfl, pd, rfl⟩ | ⟨⟨e, t, rfl⟩, -⟩
    case inr => run_step; exact fun h => h
    clear hy key
    simp only [heldValue]
    have hr := h.rep.congr pd.var pd.map
    have key := frozen_run o (d + 4) u v hr
    simp only [clar_find] at key
    by_cases c3 : 0 < (b.pays x).1
    case neg => run_step [c3]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    by_cases c4 : pool = x.pool
    · run_step [c3, c4]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    run_step [c3, c4]
    generalize hf : callN _ _ _ _ _ "is-frozen" _ _ = y
    rcases Out.Runs.use hf key with ⟨r, t', rfl, ⟨c5, rfl, free⟩, ht⟩ | ⟨⟨e, t', rfl⟩, -⟩
    case inr => run_step; exact fun h => h
    rw [ht]
    clear hf key
    cases c5 <;> by_cases c6 : x.pool < pool
    rotate_right
    · run_step [c6]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    all_goals
      run_step [c6]
      have tr := transfer_run o (me := book) (d + 4) book book u (b.pays x).1 t.clearMoved
      simp only [clar_find] at tr
      have hr1 : ∀ t1 : State, MiaMoved t.clearMoved t1 book (b.pays x).1 → Rep (t1.addMoved t).var (t1.addMoved t).map b := fun t1 mv => hr.congr mv.var mv.map
      have a0 := h.core.owed.one x.pool
      have a1 := h.owed
      have a2 := h.spent
      generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
      rcases Out.Runs.use hy tr with ⟨r, t1, rfl, ⟨rfl, mv, -, hle, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t', rfl⟩, -⟩
      rotate_left
      · run_step [State.clearMoved]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      · simp only [bind_abort]
        generalize hz : closeAsContract _ _ _ _ = y
        rcases closeAs_abort book [.ft mia "miamicoin" (b.pays x).1] t e t' with ⟨i, hi⟩ | ⟨t'', hi⟩
        · obtain rfl := hz.symm.trans hi; run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
        · obtain rfl := hz.symm.trans hi; run_step; exact fun h => h
      clear hy
      have ft1 : t1.ft mia "miamicoin" book = t.ft mia "miamicoin" book - (b.pays x).1 := (hft book).trans ((ite_eq_right (Ne.symm hub)).trans (ite_eq_left rfl))
      have hle : (b.pays x).1 ≤ t.ft mia "miamicoin" book := hle
      have m1 : t1.moved = [(book, mia, "miamicoin", (b.pays x).1)] := mv.moved
      have m2 : t1.nftMoved = [] := mv.others.1
      have m3 : t1.stxMoved = [] := mv.others.2
      simp only [clar_find] at m1 m2 m3
      run_step [m1, m2, m3]
      have key := transfer_run o (me := book) (d + 4) u v book (b.pays x).1 (t1.addMoved t)
      simp only [clar_find] at key
      generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
      rcases Out.Runs.use hy key with ⟨r, t2, rfl, ⟨rfl, mv', -, -, hft'⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t', rfl⟩, -⟩
      rotate_left
      · run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      · run_step; exact fun h => h
      clear hy key
      have ft2 : t2.ft mia "miamicoin" book = (t1.addMoved t).ft mia "miamicoin" book + (b.pays x).1 := (hft' book).trans (ite_eq_left rfl)
      have key := finish_move o (d + 3) u v ((hr1 t1 mv).congr mv'.var mv'.map) u x.pool pool (Ne.symm c4) (b.now x.pool) (b.pays x).2 (b.pays x).1 0 (b.pays x).1 (b.pays x).1 (b.pays x).1 c3 (h.core.seat hx).2 (by omega) (by omega)
      simp only [heldValue, clar_find] at key
      run_step
      generalize hy : callN _ _ _ _ _ "finish" _ _ = y
      rcases Out.Runs.use hy key with ⟨r, t3, rfl, hr2, e1, e2⟩ | ⟨⟨e, t3, rfl⟩, -⟩
      case inr => run_step; exact fun h => h
      clear hy key
      obtain ⟨b', O', M', g, g1, g2⟩ := good_move (s' := t3) (pend := 0) h hx hl (Ne.symm c4) c3 rfl hr2 (by rw [e1, mv'.stx]; show t1.stx book = _; rw [mv.stx]; show t.stx book = _; rw [pd.stx, ite_eq_right (Ne.symm hub), ite_eq_left rfl])
      have key := release_run o (d + 4) u v g.rep (b.pays x).2 g2
      simp only [clar_find] at key
      run_step
      generalize hy : callN _ _ _ _ _ "release" _ _ = y
      rcases Out.Runs.use hy key with ⟨r, t4, rfl, hr3, e3, e4⟩ | ⟨⟨e, t4, rfl⟩, h⟩
      case inr => exact (h trivial).elim
      run_step
      have g' : Good t4 _ O' 0 M' := Good.release (a := (b.pays x).2) g hr3 e3
      refine .inr ⟨Inv.log ⟨_, O', M', g', ?_⟩, fun _ e => by
        cases h.rep.unique e
        exact ⟨x, hx, w1, ⟨c2, Ne.symm c4⟩, hl, c3, by first | exact .inr c6 | exact .inl ((free rfl).same pd.var pd.clock)⟩⟩
      show M' + b'.unowned ≤ t4.ft mia "miamicoin" book
      rw [e4, e2, ft2]; show _ ≤ t1.ft mia "miamicoin" book + _; rw [ft1, pd.ft] at *; omega
end Ccd015
