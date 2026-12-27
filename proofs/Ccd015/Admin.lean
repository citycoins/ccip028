import Ccd015.Withdraw

/-! # The DAO's functions -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

clar_stop "base-dao.is-extension"

variable (o : World)

/-- The DAO check changes nothing. -/
theorem dao_run (d : Nat) (u v : Principal) (s : State) :
    (callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "is-dao-or-extension" [] s).May fun r s' => s' = s ∧ (r = .ok (.bool true) ∨ ∃ e, r = .err e) := by
  have key := readOnly_run (world ++ o) d true ⟨u, v, book⟩ Dao.contract.id "is-extension" [.principal v] s (world.found.Dao.«is-extension» o) rfl
  simp only [clar_find] at key ⊢
  by_cases c : u = Principal.contract 32248054608655128386932884330252704409191037272630 "base-dao"
  · run_may [c]; exact ⟨rfl, .inl rfl⟩
  · run_may [c]
    generalize hy : callN _ _ _ _ _ _ _ _ = y
    rcases key.use hy with ⟨r, t, rfl, rfl⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
    · cases r <;> run_may
      rename_i x
      cases x <;> run_may
      · exact ⟨rfl, .inr ⟨_, rfl⟩⟩
      · exact ⟨rfl, .inl rfl⟩
    · run_may
    · run_may

clar_stop "ccd015-redemption-book-mia-stx.is-dao-or-extension"

clar_stop "ccd015-redemption-book-mia-stx.calculate-par" "ccd015-redemption-book-mia-stx.get-treasury-balance" "ccd015-redemption-book-mia-stx.get-mia-total-supply"

theorem budget_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) :
    callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "get-budget" [] s = .ok (.uint (s.stx book - b.owed)) s := by
  have e := h.owed
  simp only [clar_find] at *
  by_cases c : b.owed < s.stx (Principal.contract 32153036021279864200481066319758226432430515945472 "ccd015-redemption-book-mia-stx")
  · have c' := Nat.le_of_lt c
    run_step [e, c, c']
  · have c' := Nat.sub_eq_zero_of_le (Nat.not_lt.1 c)
    run_step [e, c, c']

clar_stop "ccd015-redemption-book-mia-stx.get-budget"

theorem Good.congr {s s' : State} {b : Abs} {O pend M} (h : Good s b O pend M) (hr : Rep s'.var s'.map b) (hs : s'.stx = s.stx) : Good s' b O pend M :=
  ⟨hr, h.core, h.owed, by rw [hs]; exact h.stx, h.spent, h.par⟩

/-- A variable that the property says nothing about. -/
theorem Rep.setOther {s : State} {b : Abs} (h : Rep s.var s.map b) (n : String) (v : Value)
    (hn : n = "paused" ∧ (∃ x, v = .bool x) ∨ (n = "min-deposit" ∨ n = "epoch" ∨ n = "closes-at" ∨ n = "total-bought-mia" ∨ n = "total-unowned-burned") ∧ ∃ x, v = .uint x) :
    Rep (s.setVar book n v).var (s.setVar book n v).map b := by
  rcases hn with ⟨rfl, x, rfl⟩ | ⟨rfl | rfl | rfl | rfl | rfl, x, rfl⟩ <;>
    exact ⟨h.pool, h.fill, h.pos, by simp [State.setVar, h.owed], by simp [State.setVar, h.spent], by simp [State.setVar, h.unowned], by simp [State.setVar, h.par],
      by simp [State.setVar, h.paused], by simp [State.setVar, h.minDeposit], by simp [State.setVar, h.epoch], by simp [State.setVar, h.closes],
      by simp [State.setVar, h.bought], by simp [State.setVar, h.burned]⟩

theorem Inv.setOther {s : State} (h : Inv s) (n : String) (v : Value)
    (hn : n = "paused" ∧ (∃ x, v = .bool x) ∨ (n = "min-deposit" ∨ n = "epoch" ∨ n = "closes-at" ∨ n = "total-bought-mia" ∨ n = "total-unowned-burned") ∧ ∃ x, v = .uint x) :
    Inv (s.setVar book n v) := by
  obtain ⟨b, O, M, h, hm⟩ := h
  exact ⟨b, O, M, h.congr (h.rep.setOther n v hn) rfl, hm⟩

theorem minDeposit_run (d : Nat) (u v : Principal) {s : State} (h : Inv s) (a : Nat) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "set-min-deposit" [.uint a] s).May (Ends s) := by
  have key := dao_run o d u v s
  simp only [clar_find] at key ⊢
  run_may
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  rcases key.use hy with ⟨r, t, rfl, rfl, rfl | ⟨e, rfl⟩⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
  rotate_left
  · run_may; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  · run_may
  · run_may
  by_cases c : 0 < a
  case neg => run_may [c]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  run_may [c]
  exact .inr (h.setOther _ _ (.inr ⟨.inl rfl, _, rfl⟩)).log

theorem paused_run (d : Nat) (u v : Principal) {s : State} (h : Inv s) (a : Bool) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "set-paused" [.bool a] s).May (Ends s) := by
  have key := dao_run o d u v s
  obtain ⟨b, O, M, g, hm⟩ := id h
  obtain ⟨n1, h1⟩ := g.rep.epoch
  obtain ⟨n2, h2⟩ := g.rep.closes
  simp only [clar_find] at key h1 h2 ⊢
  run_may
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  rcases key.use hy with ⟨r, t, rfl, rfl, rfl | ⟨e, rfl⟩⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
  rotate_left
  · run_may; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  · run_may
  · run_may
  have h' := h.setOther "paused" (.bool a) (.inl ⟨rfl, _, rfl⟩)
  cases a
  case true => run_may [h2]; exact .inr h'.log
  by_cases c1 : 0 < n1
  case neg => run_may [h1, h2, c1]; exact .inr h'.log
  by_cases c2 : t.burnHeight + 288 ≤ maxUint
  case neg => run_may [h1, h2, c1, c2]
  by_cases c3 : t.burnHeight + 288 < n2
  · run_may [h1, h2, c1, c2, c3]
    exact .inr (h'.setOther "closes-at" _ (.inr ⟨.inr (.inr (.inl rfl)), _, rfl⟩)).log
  · run_may [h1, h2, c1, c2, c3]
    exact .inr (h'.setOther "closes-at" _ (.inr ⟨.inr (.inr (.inl rfl)), _, rfl⟩)).log

theorem recall_run (d : Nat) (u v : Principal) {s : State} (h : Inv s) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "dao-recall-stx" [] s).May (Ends s) := by
  have key := dao_run o d u v s
  obtain ⟨b, O, M, g, hm⟩ := id h
  have k1 := budget_run o d u v g.rep
  simp only [clar_find] at key k1 ⊢
  run_may
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  obtain rfl := hy.symm.trans k1
  run_may
  clear hy
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  rcases key.use hy with ⟨r, t, rfl, rfl, rfl | ⟨e, rfl⟩⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
  rotate_left
  · run_may; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  · run_may
  · run_may
  by_cases c : 0 < t.stx (Principal.contract 32153036021279864200481066319758226432430515945472 "ccd015-redemption-book-mia-stx") - b.owed
  case neg => run_may [c]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  run_may [c]
  have c1 : t.stx book - b.owed ≠ 0 := by simp only [clar_find]; omega
  have c2 : ¬t.stx book < t.stx book - b.owed := Nat.not_lt.2 (Nat.sub_le ..)
  by_cases c3 : t.stx (Principal.contract 32248054608655128386932884330252704409191037272630 "ccd002-treasury-mia-rewards-v3") + (t.stx book - b.owed) ≤ maxUint <;>
    simp only [clar_find] at c1 c2 c3
  case neg => run_may [c1, c2, c3]
  run_may [c1, c2, c3]
  have a1 := g.owed
  refine .inr (Inv.log ⟨b, O, M, ⟨g.rep, g.core, g.owed, ?_, g.spent, g.par⟩, hm⟩)
  simp only [State.addMoved, State.moveStx, State.setStx, State.clearMoved, clar_find] at *
  simp only [Principal.contract.injEq, String.reduceEq, and_false, ↓reduceIte]; omega

theorem updatePar_run (d : Nat) (u v : Principal) {s : State} (h : Inv s) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "update-par" [] s).May (Ends s) := by
  have key := dao_run o d u v s
  have k1 := readOnly_run (world ++ o) (d + 1) false ⟨u, v, book⟩ book "calculate-par" [] s (world.found.Book.«calculate-par» o) rfl
  have k2 := fun t => readOnly_run (world ++ o) (d + 1) false ⟨u, v, book⟩ book "get-treasury-balance" [] t (world.found.Book.«get-treasury-balance» o) rfl
  have k3 := fun t => readOnly_run (world ++ o) (d + 1) false ⟨u, v, book⟩ book "get-mia-total-supply" [] t (world.found.Book.«get-mia-total-supply» o) rfl
  obtain ⟨b, O, M, g, hm⟩ := id h
  obtain ⟨n1, h1⟩ := g.rep.epoch
  obtain ⟨n2, h2⟩ := g.rep.closes
  simp only [clar_find] at key k1 k2 k3 h1 h2 ⊢
  run_may
  generalize hy : callN _ _ _ _ _ "calculate-par" _ _ = y
  rcases k1.use hy with ⟨r, t, rfl, rfl⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
  rotate_left
  · run_may
  · run_may
  clear hy k1
  cases r <;> try (run_may; done)
  case none => run_may; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  case err => run_may; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  all_goals
    rename_i x
    run_may
    generalize hy : callN _ _ _ _ _ "is-dao-or-extension" _ _ = y
    rcases key.use hy with ⟨r, t, rfl, rfl, rfl | ⟨e, rfl⟩⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
    rotate_left
    · run_may; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    · run_may
    · run_may
    clear hy
    cases x <;> try (run_may; done)
    rename_i n
    by_cases c1 : 1 < n
    case neg => run_may [c1]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    have par : ∀ {s : State}, Inv s → Inv (s.setVar book "par-scaled" (.uint n)) := by
      rintro s ⟨b, O, M, h, hm⟩
      exact ⟨_, O, M, ⟨h.rep.setPar n, ⟨fun p => ⟨(h.core.pools p).mia, (h.core.pools p).ustx, (h.core.pools p).sellers, (h.core.pools p).fills⟩, h.core.owed, h.core.mia, h.core.next, h.core.self⟩,
        h.owed, h.stx, h.spent, by show n ≠ 1; omega⟩, hm⟩
    by_cases c2 : n1 = 0
    · subst c2
      by_cases c3 : t.burnHeight + 1008 ≤ maxUint
      case neg => run_may [c1, h1, c3]
      run_may [c1, h1, h2, c3]
      generalize hy : callN _ _ _ _ _ "get-treasury-balance" _ _ = y
      rcases (k2 _).use hy with ⟨r, t1, rfl, rfl⟩ | ⟨e, t1, rfl⟩ | ⟨w, rfl⟩
      rotate_left
      · run_may
      · run_may
      run_may
      generalize hy : callN _ _ _ _ _ "get-mia-total-supply" _ _ = y
      rcases (k3 _).use hy with ⟨r, t1, rfl, rfl⟩ | ⟨e, t1, rfl⟩ | ⟨w, rfl⟩
      rotate_left
      · run_may
      · run_may
      run_may [h1, h2]
      exact .inr (par ((h.setOther "epoch" _ (.inr ⟨.inr (.inl rfl), _, rfl⟩)).setOther "closes-at" _ (.inr ⟨.inr (.inr (.inl rfl)), _, rfl⟩))).log
    · run_may [c1, h1, h2, c2]
      generalize hy : callN _ _ _ _ _ "get-treasury-balance" _ _ = y
      rcases (k2 _).use hy with ⟨r, t1, rfl, rfl⟩ | ⟨e, t1, rfl⟩ | ⟨w, rfl⟩
      rotate_left
      · run_may
      · run_may
      run_may
      generalize hy : callN _ _ _ _ _ "get-mia-total-supply" _ _ = y
      rcases (k3 _).use hy with ⟨r, t1, rfl, rfl⟩ | ⟨e, t1, rfl⟩ | ⟨w, rfl⟩
      rotate_left
      · run_may
      · run_may
      run_may [h1, h2]
      exact .inr (par h).log
end Ccd015
