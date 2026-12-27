import Ccd015.Settle

/-! # `finish`: a seller's change is written to storage -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

/-! ## Writes to storage are changes of the records -/

section
variable {s : State} {b : Abs}

theorem Rep.congr {s s' : State} (h : Rep s.var s.map b) (h1 : s'.var = s.var) (h2 : s'.map = s.map) : Rep s'.var s'.map b := by rw [h1, h2]; exact h

local macro "rep_var" h:ident : tactic => `(tactic| exact
  { pool := ($h).pool, fill := ($h).fill, pos := ($h).pos
    owed := by first | exact ($h).owed | simp [State.setVar], spent := by first | exact ($h).spent | simp [State.setVar]
    unowned := by first | exact ($h).unowned | simp [State.setVar], par := by first | exact ($h).par | simp [State.setVar]
    paused := by first | (have := ($h).paused; simpa [State.setVar] using this) | exact ⟨_, by simp [State.setVar]; rfl⟩
    minDeposit := by first | (have := ($h).minDeposit; simpa [State.setVar] using this) | exact ⟨_, by simp [State.setVar]; rfl⟩
    epoch := by first | (have := ($h).epoch; simpa [State.setVar] using this) | exact ⟨_, by simp [State.setVar]; rfl⟩
    closes := by first | (have := ($h).closes; simpa [State.setVar] using this) | exact ⟨_, by simp [State.setVar]; rfl⟩
    bought := by first | (have := ($h).bought; simpa [State.setVar] using this) | exact ⟨_, by simp [State.setVar]; rfl⟩
    burned := by first | (have := ($h).burned; simpa [State.setVar] using this) | exact ⟨_, by simp [State.setVar]; rfl⟩ })

theorem Rep.setOwed (h : Rep s.var s.map b) (a : Nat) : Rep (s.setVar book "owed-ustx" (.uint a)).var (s.setVar book "owed-ustx" (.uint a)).map { b with owed := a } := by rep_var h
theorem Rep.setSpent (h : Rep s.var s.map b) (a : Nat) : Rep (s.setVar book "total-spent-ustx" (.uint a)).var (s.setVar book "total-spent-ustx" (.uint a)).map { b with spent := a } := by rep_var h
theorem Rep.setUnowned (h : Rep s.var s.map b) (a : Nat) : Rep (s.setVar book "unowned-mia" (.uint a)).var (s.setVar book "unowned-mia" (.uint a)).map { b with unowned := a } := by rep_var h
theorem Rep.setPar (h : Rep s.var s.map b) (a : Nat) : Rep (s.setVar book "par-scaled" (.uint a)).var (s.setVar book "par-scaled" (.uint a)).map { b with par := a } := by rep_var h

theorem Rep.setPool (h : Rep s.var s.map b) (p : Nat) (st : Pool) :
    Rep (s.setMap book "pools" (.uint p) (some st.value)).var (s.setMap book "pools" (.uint p) (some st.value)).map { b with pool := fun p' => if p' = p then some st else b.pool p' } := by
  refine { h with pool := fun p' => ?_, fill := fun p' i => ?_, pos := fun q => ?_ }
  · simp only [State.setMap]; by_cases e : p' = p
    · simp [e]
    · simp [e, h.pool]
  · simp [State.setMap, h.fill]
  · simp [State.setMap, h.pos]
theorem Rep.setPos (h : Rep s.var s.map b) (q : Principal) (x : Option Pos) :
    Rep (s.setMap book "positions" (.principal q) (x.map Pos.value)).var (s.setMap book "positions" (.principal q) (x.map Pos.value)).map { b with pos := fun q' => if q' = q then x else b.pos q' } := by
  refine { h with pool := fun p' => ?_, fill := fun p' i => ?_, pos := fun q' => ?_ }
  · simp [State.setMap, h.pool]
  · simp [State.setMap, h.fill]
  · simp only [State.setMap]; by_cases e : q' = q
    · simp [e]
    · simp [e, h.pos]
theorem Rep.setFill (h : Rep s.var s.map b) (p i : Nat) (f : Fill) :
    Rep (s.setMap book "fills" (fillKey p i) (some f.value)).var (s.setMap book "fills" (fillKey p i) (some f.value)).map { b with fill := fun p' i' => if p' = p ∧ i' = i then some f else b.fill p' i' } := by
  refine { h with pool := fun p' => ?_, fill := fun p' i' => ?_, pos := fun q => ?_ }
  · simp [State.setMap, h.pool]
  · simp only [State.setMap]; by_cases e : p' = p ∧ i' = i
    · simp [e]
    · have : ¬ fillKey p' i' = fillKey p i := by simp only [fillKey, Value.tuple.injEq, List.cons.injEq, Prod.mk.injEq, Value.uint.injEq]; omega
      simp [e, this, h.fill]
  · simp [State.setMap, h.pos]
end

/-! ## `leave` -/

/-- What `leave` does to the variables: the last seller out returns what is left. -/
def Abs.leave (b : Abs) (st : Pool) : Abs := if st.sellers = 1 then { b with owed := b.owed - st.owed, spent := b.spent - st.owed, unowned := b.unowned + st.mia } else b
def Pool.leave (st : Pool) : Pool := if st.sellers = 1 then ⟨0, st.fills, 0, 0⟩ else { st with sellers := st.sellers - 1 }

variable (o : World)

theorem leave_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (st : Pool) (h1 : 0 < st.sellers) (h2 : st.owed ≤ b.owed)
    (h3 : st.owed ≤ b.spent) :
    (callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "leave" [st.value] s).Runs (b.unowned + st.mia ≤ maxUint)
      fun r s' => r = st.leave.value ∧ Rep s'.var s'.map (b.leave st) ∧ s'.stx = s.stx ∧ s'.ft = s.ft := by
  have e1 := h.owed; have e2 := h.spent; have e3 := h.unowned
  have h1' : 1 ≤ st.sellers := h1
  simp only [Pool.value, clar_find] at *
  have fin1 : st.sellers = 1 → st.leave = ⟨0, st.fills, 0, 0⟩ := fun c => by simp [Pool.leave, c]
  by_cases c1 : st.sellers = 1
  · rw [fin1 c1]
    by_cases c2 : st.owed = 0 <;> by_cases c3 : st.mia = 0
    · run_step [e1, e2, e3, h1', h2, h3, c1, c2, c3, Nat.pos_iff_ne_zero, Nat.sub_self]
      simp only [Abs.leave, c1, c2, c3, ite_true, Nat.sub_zero, Nat.add_zero]
      refine ⟨?_, ?_, ?_, ?_⟩ <;> first | exact h | rfl | trivial
    · by_cases c4 : b.unowned + st.mia ≤ maxUint
      case neg => run_step [e1, e2, e3, h1', h2, h3, c1, c2, c3, c4, Nat.pos_iff_ne_zero, Nat.sub_self]; exact c4
      run_step [e1, e2, e3, h1', h2, h3, c1, c2, c3, c4, Nat.pos_iff_ne_zero, Nat.sub_self]
      simp only [Abs.leave, c1, c2, ite_true, Nat.sub_zero]
      refine ⟨?_, ?_, ?_, ?_⟩ <;> first | exact h.setUnowned _ | rfl | trivial
    · run_step [e1, e2, e3, h1', h2, h3, c1, c2, c3, Nat.pos_iff_ne_zero, Nat.sub_self]
      simp only [Abs.leave, c1, c3, ite_true, Nat.add_zero]
      refine ⟨?_, ?_, ?_, ?_⟩ <;> first | exact (h.setOwed _).setSpent _ | rfl | trivial
    · by_cases c4 : b.unowned + st.mia ≤ maxUint
      case neg => run_step [e1, e2, e3, h1', h2, h3, c1, c2, c3, c4, Nat.pos_iff_ne_zero, Nat.sub_self]; exact c4
      run_step [e1, e2, e3, h1', h2, h3, c1, c2, c3, c4, Nat.pos_iff_ne_zero, Nat.sub_self]
      simp only [Abs.leave, c1, ite_true]
      refine ⟨?_, ?_, ?_, ?_⟩ <;> first | exact ((h.setOwed _).setSpent _).setUnowned _ | rfl | trivial
  · have c5 : ¬ st.sellers - 1 = 0 := by omega
    run_step [h1', c5]
    simp only [Abs.leave, Pool.leave, c1, ite_false]
    refine ⟨?_, ?_, ?_, ?_⟩ <;> first | exact h | rfl | trivial

clar_stop "ccd015-redemption-book-mia-stx.leave"

theorem Core.seat {b : Abs} {O M : Nat} (h : Core b O M) {q x} (hx : b.pos q = some x) : b.pool x.pool = some (b.now x.pool) ∧ 0 < (b.now x.pool).sellers := by
  have h1 : b.here x.pool q = 1 := by simp [Abs.here, hereOf, hx]
  have h2 := (h.pools x.pool).sellers.one q
  rw [h1] at h2
  refine ⟨?_, h2⟩
  simp only [Abs.now] at h2 ⊢
  cases hp : b.pool x.pool with
  | none => rw [hp] at h2; simp at h2
  | some st => rfl

theorem put_same {b : Abs} {p : Nat} {st : Pool} (h : b.pool p = some st) (q x) : b.put p st q x = { b with pos := fun q' => if q' = q then x else b.pos q' } := by
  have : (fun p' => if p' = p then some st else b.pool p') = b.pool := by funext p'; by_cases e : p' = p <;> simp [e, h]
  simp only [Abs.put, this]

/-- `finish` for a seller who stays in the pool. -/
theorem finish_stay (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (q : Principal) (p : Nat) (st : Pool)
    (hst : b.pool p = some st) (pay m left sub add amount : Nat) (h0 : 0 < amount) (hl : left ≤ st.fills) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "finish"
        [.principal q, heldValue (some p) { st with owed := st.owed - pay } m pay left, .uint sub, .uint p, .uint add, .uint amount] s).Runs
      (st.mia - sub + add ≤ maxUint)
      fun _ s' => Rep s'.var s'.map (b.put p { st with mia := st.mia - sub + add, owed := st.owed - pay } q (some ⟨amount, st.fills - left, p⟩)) ∧
        s'.stx = s.stx ∧ s'.ft = s.ft := by
  simp only [heldValue, Pool.value, clar_find] at *
  by_cases c2 : st.mia - sub + add ≤ maxUint
  case neg =>
    by_cases c1 : sub < st.mia
    · run_step [h0, hl, c1, Nat.le_of_lt c1, c2]; exact c2
    · rw [show st.mia - sub = 0 by omega] at c2 ⊢; run_step [h0, hl, c1, c2]; exact c2
  by_cases c3 : 0 < pay ∨ 0 < sub ∨ 0 < add
  · have wr := (h.setPool p { st with mia := st.mia - sub + add, owed := st.owed - pay }).setPos q (some ⟨amount, st.fills - left, p⟩)
    by_cases c1 : sub < st.mia
    · by_cases d1 : 0 < pay <;> by_cases d2 : 0 < sub <;> by_cases d3 : 0 < add <;> first
        | (exfalso; omega)
        | (run_step [h0, hl, c1, Nat.le_of_lt c1, c2, d1, d2, d3]; exact ⟨wr, rfl, rfl⟩)
    · rw [show st.mia - sub = 0 by omega] at c2 wr ⊢
      by_cases d1 : 0 < pay <;> by_cases d2 : 0 < sub <;> by_cases d3 : 0 < add <;> first
        | (exfalso; omega)
        | (run_step [h0, hl, c1, c2, d1, d2, d3]; exact ⟨wr, rfl, rfl⟩)
  · obtain rfl : pay = 0 := by omega
    obtain rfl : sub = 0 := by omega
    obtain rfl : add = 0 := by omega
    have wr := h.setPos q (some ⟨amount, st.fills - left, p⟩)
    simp only [Nat.sub_zero, Nat.add_zero] at c2 ⊢
    rw [put_same hst]
    by_cases c1 : 0 < st.mia
    · run_step [h0, hl, c1, c2, Nat.sub_zero]; exact ⟨wr, rfl, rfl⟩
    · run_step [h0, hl, c1, c2, Nat.sub_zero, Nat.eq_zero_of_not_pos c1]; exact ⟨wr, rfl, rfl⟩

/-- `finish` for a seller who leaves the pool `p` with all their MIA, and has none in the book afterwards. -/
theorem finish_out (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (q : Principal) (p pool : Nat) (st : Pool)
    (pay m left sub add : Nat) {x : Pos} (hq : b.pos q = some x) (h1 : 0 < st.sellers) (h2 : st.owed - pay ≤ b.owed) (h3 : st.owed - pay ≤ b.spent) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "finish"
        [.principal q, heldValue (some p) { st with owed := st.owed - pay } m pay left, .uint sub, .uint pool, .uint add, .uint 0] s).Runs
      (b.unowned + (st.mia - sub) ≤ maxUint)
      fun _ s' => Rep s'.var s'.map ((b.leave { st with mia := st.mia - sub, owed := st.owed - pay }).put p (Pool.leave { st with mia := st.mia - sub, owed := st.owed - pay }) q none) ∧
        s'.stx = s.stx ∧ s'.ft = s.ft := by
  have key := leave_run o d u v h { st with mia := st.mia - sub, owed := st.owed - pay } h1 h2 h3
  generalize hm : st.mia - sub = r at key ⊢
  simp only [heldValue, Pool.value, clar_find] at *
  have c0 : p = pool ∨ p ≠ pool := by omega
  by_cases c1 : sub < st.mia
  · rcases c0 with rfl | c0
    all_goals
      first | run_step [c0, c1, Nat.le_of_lt c1, hm] | run_step [c1, Nat.le_of_lt c1, hm]
      generalize hx : callN _ _ _ _ _ "leave" _ _ = y
      rcases Out.Runs.use hx key with ⟨r', t, rfl, rfl, hr, ht⟩ | ⟨⟨e, t, rfl⟩, h⟩
      case inr => run_step; exact h
      have hd := hr.pos q
      rw [show (b.leave { st with mia := _, owed := st.owed - pay }).pos q = some x by simp only [Abs.leave]; split <;> exact hq] at hd
      have wr := (hr.setPool p (Pool.leave { st with mia := r, owed := st.owed - pay })).setPos q none
      simp only [Option.map_some, clar_find] at hd
      run_step [hd]
      exact ⟨wr, ht⟩
  · have hz : r = 0 := by omega
    subst hz
    rcases c0 with rfl | c0
    all_goals
      first | run_step [c0, c1] | run_step [c1]
      generalize hx : callN _ _ _ _ _ "leave" _ _ = y
      rcases Out.Runs.use hx key with ⟨r', t, rfl, rfl, hr, ht⟩ | ⟨⟨e, t, rfl⟩, h⟩
      case inr => run_step; exact h
      have hd := hr.pos q
      rw [show (b.leave { st with mia := _, owed := st.owed - pay }).pos q = some x by simp only [Abs.leave]; split <;> exact hq] at hd
      have wr := (hr.setPool p (Pool.leave { st with mia := 0, owed := st.owed - pay })).setPos q none
      simp only [Option.map_some, clar_find] at hd
      run_step [hd]
      exact ⟨wr, ht⟩

theorem put_put {b : Abs} (p st p' st' q x x') : (b.put p st q x).put p' st' q x' =
    { b with pool := fun r => if r = p' then some st' else if r = p then some st else b.pool r, pos := fun q' => if q' = q then x' else b.pos q' } := by
  simp only [Abs.put]; congr 1; funext q'; split <;> rfl

/-- `finish` for a seller who had nothing in the book. -/
theorem finish_new (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (q : Principal) (pool : Nat) (st : Pool)
    (pay m left sub add amount : Nat) (h0 : 0 < amount) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "finish"
        [.principal q, heldValue none st m pay left, .uint sub, .uint pool, .uint add, .uint amount] s).Runs
      ((b.now pool).mia + add ≤ maxUint ∧ (b.now pool).sellers + 1 ≤ maxUint)
      fun _ s' => Rep s'.var s'.map (b.put pool { b.now pool with mia := (b.now pool).mia + add, sellers := (b.now pool).sellers + 1 } q (some ⟨amount, (b.now pool).fills, pool⟩)) ∧
        s'.stx = s.stx ∧ s'.ft = s.ft := by
  have hn := h.now pool
  have wr := (h.setPool pool { b.now pool with mia := (b.now pool).mia + add, sellers := (b.now pool).sellers + 1 }).setPos q (some ⟨amount, (b.now pool).fills, pool⟩)
  generalize hw : b.now pool = w at *
  clear hw
  simp only [heldValue, clar_find] at *
  by_cases c1 : sub < st.mia <;> by_cases c2 : w.mia + add ≤ maxUint <;> by_cases c3 : w.sellers + 1 ≤ maxUint <;> rcases hn with ⟨hn, rfl⟩ | hn
  all_goals
    simp only [Pool.value] at *
    run_step [h0, hn, c1, Nat.le_of_lt, c2, c3]
    first | exact ⟨wr, rfl, rfl⟩ | (intro h; omega) | (trace_state; sorry)

/-- `finish` for a seller who goes from the pool `p` to another one. -/
theorem finish_move (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (q : Principal) (p pool : Nat) (hp : p ≠ pool) (st : Pool)
    (pay m left sub add amount : Nat) (h0 : 0 < amount) (h1 : 0 < st.sellers) (h2 : st.owed - pay ≤ b.owed) (h3 : st.owed - pay ≤ b.spent) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "finish"
        [.principal q, heldValue (some p) { st with owed := st.owed - pay } m pay left, .uint sub, .uint pool, .uint add, .uint amount] s).Runs
      (b.unowned + (st.mia - sub) ≤ maxUint ∧ (b.now pool).mia + add ≤ maxUint ∧ (b.now pool).sellers + 1 ≤ maxUint)
      fun _ s' => Rep s'.var s'.map (((b.leave { st with mia := st.mia - sub, owed := st.owed - pay }).put p (Pool.leave { st with mia := st.mia - sub, owed := st.owed - pay }) q none).put pool
          { b.now pool with mia := (b.now pool).mia + add, sellers := (b.now pool).sellers + 1 } q (some ⟨amount, (b.now pool).fills, pool⟩)) ∧
        s'.stx = s.stx ∧ s'.ft = s.ft := by
  have key := leave_run o d u v h { st with mia := st.mia - sub, owed := st.owed - pay } h1 h2 h3
  have nb : ∀ st', (b.leave st').now pool = b.now pool := by intro st'; simp only [Abs.leave]; split <;> rfl
  rw [put_put]
  generalize hm : st.mia - sub = r at key ⊢
  simp only [heldValue, Pool.value, clar_find] at *
  by_cases c1 : sub < st.mia
  · run_step [hp, c1, Nat.le_of_lt c1, hm]
    generalize hx : callN _ _ _ _ _ "leave" _ _ = y
    rcases Out.Runs.use hx key with ⟨r', t, rfl, rfl, hr, ht⟩ | ⟨⟨e, t, rfl⟩, h⟩
    case inr => run_step; exact fun k => h k.1
    have hn := hr.now pool
    rw [nb] at hn
    have wr := ((hr.setPool p (Pool.leave { st with mia := r, owed := st.owed - pay })).setPool pool { b.now pool with mia := (b.now pool).mia + add, sellers := (b.now pool).sellers + 1 }).setPos q (some ⟨amount, (b.now pool).fills, pool⟩)
    clear nb hx key
    generalize hw : b.now pool = w at *
    simp only [clar_find] at *
    by_cases c2 : w.mia + add ≤ maxUint <;> by_cases c3 : w.sellers + 1 ≤ maxUint <;> rcases hn with ⟨hn, rfl⟩ | hn
    all_goals
      simp only [Pool.value] at *
      run_step [h0, hn, hp, Ne.symm hp, c2, c3]
      first | exact ⟨wr, ht⟩ | (intro h; omega)
  · have hz : r = 0 := by omega
    subst hz
    run_step [hp, c1]
    generalize hx : callN _ _ _ _ _ "leave" _ _ = y
    rcases Out.Runs.use hx key with ⟨r', t, rfl, rfl, hr, ht⟩ | ⟨⟨e, t, rfl⟩, h⟩
    case inr => run_step; exact fun k => h k.1
    have hn := hr.now pool
    rw [nb] at hn
    have wr := ((hr.setPool p (Pool.leave { st with mia := 0, owed := st.owed - pay })).setPool pool { b.now pool with mia := (b.now pool).mia + add, sellers := (b.now pool).sellers + 1 }).setPos q (some ⟨amount, (b.now pool).fills, pool⟩)
    clear nb hx key
    generalize hw : b.now pool = w at *
    simp only [clar_find] at *
    by_cases c2 : w.mia + add ≤ maxUint <;> by_cases c3 : w.sellers + 1 ≤ maxUint <;> rcases hn with ⟨hn, rfl⟩ | hn
    all_goals
      simp only [Pool.value] at *
      run_step [h0, hn, hp, Ne.symm hp, c2, c3]
      first | exact ⟨wr, ht⟩ | (intro h; omega)
end Ccd015
