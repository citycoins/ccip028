import Ccd015.Claim
import Ccd015.Token
import Ccd015.Rules

/-! # The sellers' calls: claim, claim-for, claim-many, deposit, withdraw, move -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

clar_stop "ccd015-redemption-book-mia-stx.claim-one"

variable (o : World)

theorem release_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (a : Nat) (ha : a ≤ b.owed) :
    (callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "release" [.uint a] s).Runs True
      fun _ s' => Rep s'.var s'.map { b with owed := b.owed - a } ∧ s'.stx = s.stx ∧ s'.ft = s.ft := by
  have e := h.owed
  simp only [clar_find] at *
  by_cases h0 : 0 < a
  · run_step [h0, e, ha]
    exact ⟨h.setOwed _, rfl, rfl⟩
  · obtain rfl : a = 0 := by omega
    run_step
    exact ⟨h, rfl, rfl⟩

clar_stop "ccd015-redemption-book-mia-stx.release"

theorem Good.release {s s' : State} {b : Abs} {O pend a M : Nat} (h : Good s b O (pend + a) M) (hr : Rep s'.var s'.map { b with owed := b.owed - a }) (hs : s'.stx = s.stx) :
    Good s' { b with owed := b.owed - a } O pend M := by
  have a1 := h.owed; have a2 := h.stx; have a3 := h.spent
  exact ⟨hr, ⟨fun p => ⟨(h.core.pools p).mia, (h.core.pools p).ustx, (h.core.pools p).sellers, (h.core.pools p).fills⟩, h.core.owed, h.core.mia, h.core.next, h.core.self⟩,
    by simp only; omega, by rw [hs]; exact a2, by simp only; omega, h.par⟩

theorem Claimed.congr {s s' t : State} {b b' : Abs} {q x} (h : Claimed s s' b b' q x) {a : Nat} (h1 : t.stx = s'.stx) (h2 : t.ft = s'.ft) :
    Claimed s t b { b' with owed := a } q x :=
  ⟨⟨h.only.fill, h.only.fills, h.only.pos, h.only.par⟩, h.pos, h2.trans h.ft, fun p => by rw [h1]; exact h.stx p⟩

/-- **A claim**, by anyone for `q`. -/
theorem claim_for (d : Nat) (u v : Principal) {s : State} {b : Abs} {O M : Nat} (h : Good s b O 0 M) (q : Principal) :
    (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "claim-for" [.principal q] s).Runs (Easy b s q)
      fun r s' => match b.pos q with
        | none => s' = s ∧ r = .err (.uint 15002)
        | some x => r = .ok (.uint (b.pays x).2) ∧ ∃ b' O' M', Good s' b' O' 0 M' ∧ M' + b'.unowned ≤ M + b.unowned ∧ Claimed s s' b b' q x := by
  have key := claim_one o d u v h q
  cases hx : b.pos q with
  | none =>
    simp only [hx, clar_find] at key ⊢
    run_step
    generalize hy : callN _ _ _ _ _ "claim-one" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, h⟩
    case inr => run_step; exact h
    run_step
    exact ⟨rfl, rfl⟩
  | some x =>
    simp only [hx, Nat.zero_add] at key ⊢
    simp only [clar_find] at key ⊢
    run_step
    generalize hy : callN _ _ _ _ _ "claim-one" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, b', O', M', g, g1, g2⟩ | ⟨⟨e, t, rfl⟩, h⟩
    case inr => run_step; exact h
    clear hy key
    have key := release_run o (d + 4) u v g.rep (b.pays x).2 (by have := g.owed; omega)
    simp only [clar_find] at key
    run_step
    generalize hy : callN _ _ _ _ _ "release" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t', rfl, hr, e1, e2⟩ | ⟨⟨e, t', rfl⟩, h⟩
    case inr => exact (h trivial).elim
    run_step
    exact ⟨rfl, _, O', M', Good.release (pend := 0) (by simpa using g) hr e1, g1, g2.congr e1 e2⟩

/-- Claims for several sellers at once, one after the other: each pays as `claim-one` does, and one that fails changes nothing. -/
theorem claim_steps (d : Nat) (u v : Principal) : ∀ (qs : List Principal) (n : Nat) (s : State) (b : Abs) (O pend M : Nat), Good s b O pend M →
    (foldVals (callN (world ++ o) (d + 6)) ⟨u, v, book⟩ "claim-step" (qs.map .principal) (.uint n) s).Runs False
      fun r s' => ∃ a b' O' M', r = .uint (n + a) ∧ Good s' b' O' (pend + a) M' ∧ M' + b'.unowned ≤ M + b.unowned ∧ s'.ft = s.ft
  | [], n, s, b, O, pend, M, h => ⟨0, b, O, M, rfl, h, Nat.le_refl _, rfl⟩
  | q :: qs, n, s, b, O, pend, M, h => by
    have key := claim_one o d u v h q
    have step : (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "claim-step" [.principal q, .uint n] s).Runs False
        fun r s' => ∃ a b' O' M', r = .uint (n + a) ∧ Good s' b' O' (pend + a) M' ∧ M' + b'.unowned ≤ M + b.unowned ∧ s'.ft = s.ft := by
      simp only [clar_find] at key ⊢
      run_step
      generalize hy : callN _ _ _ _ _ "claim-one" _ _ = y
      cases hx : b.pos q with
      | none =>
        simp only [hx] at key
        rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, -⟩
        case inr => run_step; exact fun h => h
        run_step
        exact ⟨0, b, O, M, rfl, h, Nat.le_refl _, rfl⟩
      | some x =>
        simp only [hx] at key
        rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, b', O', M', g, g1, g2⟩ | ⟨⟨e, t, rfl⟩, -⟩
        case inr => run_step; exact fun h => h
        by_cases c : n + (b.pays x).2 ≤ maxUint
        case neg => run_step [c]; exact fun h => h
        run_step [c]
        exact ⟨_, b', O', M', rfl, g, g1, g2.ft⟩
    simp only [List.map_cons, foldVals]
    generalize hy : callN _ _ _ _ _ _ _ _ = y
    rcases Out.Runs.use hy step with ⟨r, t, rfl, a, b', O', M', rfl, g, g1, g2⟩ | ⟨⟨e, t, rfl⟩, -⟩
    case inr => exact fun h => h
    simp only [bind_ok]
    refine (claim_steps d u v qs (n + a) t b' O' (pend + a) M' g).imp id ?_
    rintro r s' ⟨a', b'', O'', M'', rfl, k, k1, k2⟩
    exact ⟨a + a', b'', O'', M'', by rw [Nat.add_assoc], by rw [← Nat.add_assoc]; exact k, Nat.le_trans k1 g1, k2.trans g2⟩

theorem claim_many (d : Nat) (u v : Principal) {s : State} {b : Abs} {O M : Nat} (h : Good s b O 0 M) (qs : List Principal) :
    (callN (world ++ o) (d + 7) false ⟨u, v, book⟩ book "claim-many" [.list (qs.map .principal)] s).Runs False
      fun _ s' => ∃ b' O' M', Good s' b' O' 0 M' ∧ M' + b'.unowned ≤ M + b.unowned ∧ s'.ft = s.ft := by
  have key := claim_steps o d u v qs 0 s b O 0 M h
  simp only [clar_find] at key ⊢
  run_step [↓stopFold]
  split
  case isFalse => run_step; exact fun h => h
  run_step [↓stopFold]
  generalize hy : foldVals _ _ _ _ _ _ = y
  rcases Out.Runs.use hy key with ⟨r, t, rfl, a, b', O', M', rfl, g, g1, g2⟩ | ⟨⟨e, t, rfl⟩, -⟩
  case inr => run_step; exact fun h => h
  clear hy key
  simp only [Nat.zero_add] at *
  have key := release_run o (d + 5) u v g.rep a (by have := g.owed; omega)
  simp only [clar_find] at key
  run_step
  generalize hy : callN _ _ _ _ _ "release" _ _ = y
  rcases Out.Runs.use hy key with ⟨r, t', rfl, hr, e1, e2⟩ | ⟨⟨e, t', rfl⟩, h⟩
  case inr => exact (h trivial).elim
  run_step
  exact ⟨_, O', M', Good.release (pend := 0) (by simpa using g) hr e1, g1, e2.trans g2⟩

/-! ## Deposits, withdrawals and moves -/

theorem settle_all (d : Nat) (u v : Principal) {s : State} {b : Abs} {O pend M : Nat} (h : Good s b O pend M) (q : Principal) :
    (callN (world ++ o) (d + 5) false ⟨u, v, book⟩ book "settle-all" [.principal q] s).Runs (Easy b s q)
      fun r s' => match b.pos q with
        | none => s' = s ∧ r = .ok (heldValue none ⟨0, 0, 0, 0⟩ 0 0 0)
        | some x => if b.left x = 0 then
            Paid s s' q (b.pays x).2 ∧ r = .ok (heldValue (some x.pool) { b.now x.pool with owed := (b.now x.pool).owed - (b.pays x).2 } (b.pays x).1 (b.pays x).2 0)
          else r = .err (.uint 15037) := by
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
    simp only [hx, heldValue, Pool.value, clar_find] at key ⊢
    run_step
    generalize hy : callN _ _ _ _ _ "settle" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t, rfl, pd, rfl⟩ | ⟨⟨e, t, rfl⟩, h⟩
    case inr => run_step; exact h
    by_cases h0 : b.left x = 0
    · run_step [h0]
      rw [ite_eq_left h0]; exact ⟨pd, rfl⟩
    · run_step [h0]
      rw [ite_eq_right h0]

clar_stop "ccd015-redemption-book-mia-stx.settle-all"

/-! What each way through `finish` leaves. The book's MIA in pools (`M'`) and out of them grows by what comes in and falls by what goes out. -/
section
variable {s s' : State} {b : Abs} {O pend M : Nat} (h : Good s b O pend M) {q : Principal} {x : Pos}
include h

theorem Good.not_book (hx : b.pos q = some x) : q ≠ book := fun e => by have := h.core.self; rw [e] at hx; rw [this] at hx; cases hx

theorem good_stay (hx : b.pos q = some x) {sub add amount : Nat} (h0 : 0 < amount) (hl : b.left x = 0) (h1 : sub ≤ (b.pays x).1) (h2 : amount + sub = (b.pays x).1 + add)
    (hr : Rep s'.var s'.map (b.put x.pool { b.now x.pool with mia := (b.now x.pool).mia - sub + add, owed := (b.now x.pool).owed - (b.pays x).2 } q (some ⟨amount, (b.now x.pool).fills - 0, x.pool⟩)))
    (hs : s'.stx book = s.stx book - (b.pays x).2) : ∃ b' O' M', Good s' b' O' (pend + (b.pays x).2) M' ∧ M' + b'.unowned + sub ≤ M + b.unowned + add ∧ (b.pays x).2 ≤ b'.owed := by
  have good := h.core.stay hx (sub := sub) (add := add) h0 (.inl ⟨hl, h1, h2⟩)
  rw [hl] at good
  have m2 := pays_le hx
  have m3 := h.core.share_owed x.pool q
  have m4 : (b.share x.pool q).1 ≤ (b.now x.pool).mia := (h.core.pools x.pool).mia.one q
  have m5 : (b.now x.pool).mia ≤ M := h.core.mia.one x.pool
  rw [share_all h.core hx hl] at m4
  have a1 := h.owed
  exact ⟨_, _, _, h.after hr good hs (by show _ + (b.owed - b.owed) ≤ _; omega) rfl (.inl ⟨rfl, rfl⟩), by show _ + b.unowned + _ ≤ _; omega, by show _ ≤ b.owed; omega⟩

theorem good_out (hx : b.pos q = some x) (hl : b.left x = 0) {sub : Nat} (h1 : sub = (b.pays x).1)
    (hr : Rep s'.var s'.map ((b.leave { b.now x.pool with mia := (b.now x.pool).mia - sub, owed := (b.now x.pool).owed - (b.pays x).2 }).put x.pool
      (Pool.leave { b.now x.pool with mia := (b.now x.pool).mia - sub, owed := (b.now x.pool).owed - (b.pays x).2 }) q none))
    (hs : s'.stx book = s.stx book - (b.pays x).2) : ∃ b' O' M', Good s' b' O' (pend + (b.pays x).2) M' ∧ M' + b'.unowned + sub ≤ M + b.unowned ∧ (b.pays x).2 ≤ b'.owed := by
  subst h1
  obtain ⟨O', M', good, g1, g2, g3, g4, g5⟩ := h.core.out hx hl rfl
  have k := h.after hr good hs g1 g4 (g5.imp id fun g => ⟨_, g.2⟩)
  have := k.owed
  refine ⟨_, O', M', k, ?_, by omega⟩
  show M' + (b.leave _).unowned + _ ≤ _
  generalize (b.leave _).unowned = z at *; omega

theorem good_new (hx : b.pos q = none) (hq : q ≠ book) {p add : Nat} (h0 : 0 < add)
    (hr : Rep s'.var s'.map (b.put p { b.now p with mia := (b.now p).mia + add, sellers := (b.now p).sellers + 1 } q (some ⟨add, (b.now p).fills, p⟩)))
    (hs : s'.stx = s.stx) : ∃ b' O' M', Good s' b' O' (pend + 0) M' ∧ M' + b'.unowned ≤ M + b.unowned + add ∧ 0 ≤ b'.owed := by
  have k := h.after (pay := 0) hr (h.core.join hx hq (p := p) h0) (by rw [hs]; rfl) (by show _ + (b.owed - b.owed) ≤ _; omega) rfl (.inl ⟨rfl, rfl⟩)
  exact ⟨_, _, _, k, by show _ + b.unowned ≤ _; omega, Nat.zero_le _⟩

theorem good_move (hx : b.pos q = some x) (hl : b.left x = 0) {p : Nat} (hp : x.pool ≠ p) {sub add : Nat} (h0 : 0 < add) (h1 : sub = (b.pays x).1)
    (hr : Rep s'.var s'.map (((b.leave { b.now x.pool with mia := (b.now x.pool).mia - sub, owed := (b.now x.pool).owed - (b.pays x).2 }).put x.pool
      (Pool.leave { b.now x.pool with mia := (b.now x.pool).mia - sub, owed := (b.now x.pool).owed - (b.pays x).2 }) q none).put p
        { b.now p with mia := (b.now p).mia + add, sellers := (b.now p).sellers + 1 } q (some ⟨add, (b.now p).fills, p⟩)))
    (hs : s'.stx book = s.stx book - (b.pays x).2) : ∃ b' O' M', Good s' b' O' (pend + (b.pays x).2) M' ∧ M' + b'.unowned + sub ≤ M + b.unowned + add ∧ (b.pays x).2 ≤ b'.owed := by
  subst h1
  obtain ⟨O', M', good, g1, g2, g3, g4, g5⟩ := h.core.out hx hl rfl
  have join := good.join (q := q) (by simp [Abs.put]) (h.not_book hx) (p := p) h0
  have e : ((b.leave { b.now x.pool with mia := (b.now x.pool).mia - (b.pays x).1, owed := (b.now x.pool).owed - (b.pays x).2 }).put x.pool
      (Pool.leave { b.now x.pool with mia := (b.now x.pool).mia - (b.pays x).1, owed := (b.now x.pool).owed - (b.pays x).2 }) q none).now p = b.now p := by
    rw [put_at, ite_eq_right (Ne.symm hp), leave_now]
  rw [e] at join
  have k := h.after hr join hs g1 g4 (g5.imp id fun g => ⟨_, g.2⟩)
  have := k.owed
  refine ⟨_, O', _, k, ?_, by omega⟩
  show M' + add + (b.leave _).unowned + _ ≤ _
  generalize (b.leave _).unowned = z at *; omega
end

clar_stop "miamicoin-token-v2.transfer" "miamicoin-token-v2.burn"

/-- How a call ends: with an error, which undoes everything, or with a state for which the property holds. -/
def Ends (s : State) (r : Value) (s' : State) : Prop := (∃ e, r = .err e) ∧ s' = s ∨ Inv s'
/-- The same for a call with the rules `P`: only if they hold, it ends without an error. -/
def EndsBy (P : Prop) (s : State) (r : Value) (s' : State) : Prop := (∃ e, r = .err e) ∧ s' = s ∨ Inv s' ∧ P
/-- The same for a call that, without an error, ends in a state with `P`. -/
def EndsWith (P : State → Prop) (s : State) (r : Value) (s' : State) : Prop := (∃ e, r = .err e) ∧ s' = s ∨ Inv s' ∧ P s'
theorem EndsWith.ends {P : State → Prop} {s s' : State} {r : Value} (h : EndsWith P s r s') : Ends s r s' := h.imp id And.left
theorem EndsWith.imp {P Q : State → Prop} {s s' : State} {r : Value} (hi : ∀ t, P t → Q t) (h : EndsWith P s r s') : EndsWith Q s r s' := Or.imp id (fun k => ⟨k.1, hi _ k.2⟩) h
theorem EndsBy.ends {P : Prop} {s s' : State} {r : Value} (h : EndsBy P s r s') : Ends s r s' := h.imp id And.left

theorem Inv.log {s : State} {v : Value} (h : Inv s) : Inv (s.log v) := by
  obtain ⟨b, O, M, h, hm⟩ := h
  exact ⟨b, O, M, ⟨h.rep, h.core, h.owed, h.stx, h.spent, h.par⟩, hm⟩

theorem deposit_run (d : Nat) (u v : Principal) {s : State} (h : Inv s) (hu : u ≠ book) (pool a : Nat) :
    (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "deposit" [.uint pool, .uint a] s).Runs False (EndsBy (∀ b, Rep s.var s.map b → DepositRules s b u pool a) s) := by
  obtain ⟨b, O, M, h, hm⟩ := h
  have key := settle_all o d u v h u
  obtain ⟨c1, h1⟩ := h.rep.paused
  have h2 := h.rep.par
  obtain ⟨n3, h3⟩ := h.rep.minDeposit
  have w1 := h1
  have w3 := h3
  simp only [clar_find] at key h1 h2 h3 ⊢
  cases c1
  case true => run_step [h1]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  by_cases c2 : 0 < b.par
  case neg => run_step [h1, h2, c2]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  by_cases c3 : pool < 50
  case neg => run_step [h1, h2, c2, c3]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  by_cases c4 : 0 < a
  case neg => run_step [h1, h2, c2, c3, c4]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  by_cases c5 : a ≤ 10000000000000
  case neg => run_step [h1, h2, c2, c3, c4, c5]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  run_step [h1, h2, c2, c3, c4, c5]
  generalize hy : callN _ _ _ _ _ "settle-all" _ _ = y
  cases hx : b.pos u with
  | none =>
    simp only [hx] at key
    rcases Out.Runs.use hy key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, -⟩
    case inr => run_step; exact fun h => h
    clear hy key
    simp only [heldValue]
    by_cases c6 : 0 + a ≤ maxUint
    case neg => run_step [c6]; exact fun h => h
    by_cases c7 : n3 ≤ 0 + a
    case neg => run_step [h3, c6, c7]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    run_step [h3, c6, c7]
    have key := transfer_run o (me := book) (d + 4) u v book a t
    simp only [clar_find] at key
    generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t1, rfl, ⟨rfl, mv, -, hle, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t, rfl⟩, -⟩
    rotate_left
    · run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    · run_step; exact fun h => h
    clear hy key
    have ft1 : t1.ft mia "miamicoin" book = t.ft mia "miamicoin" book + a := (hft book).trans (ite_eq_left rfl)
    have hr := h.rep.congr mv.var mv.map
    have key := finish_new o (d + 3) u v hr u pool ⟨0, 0, 0, 0⟩ 0 0 0 0 a (0 + a) (by omega)
    simp only [heldValue, clar_find] at key
    run_step
    generalize hy : callN _ _ _ _ _ "finish" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t2, rfl, hr2, e1, e2⟩ | ⟨⟨e, t2, rfl⟩, -⟩
    case inr => run_step; exact fun h => h
    clear hy key
    obtain ⟨b', O', M', g, g1, g2⟩ := good_new (s' := t2) (pend := 0) h hx hu c4 (by rw [Nat.zero_add] at hr2; exact hr2) (by rw [e1, mv.stx])
    have key := release_run o (d + 4) u v g.rep 0 g2
    simp only [clar_find] at key
    run_step
    generalize hy : callN _ _ _ _ _ "release" _ _ = y
    rcases Out.Runs.use hy key with ⟨r, t3, rfl, hr3, e3, e4⟩ | ⟨⟨e, t3, rfl⟩, h⟩
    case inr => exact (h trivial).elim
    run_step
    have g' : Good t3 _ O' 0 M' := Good.release (a := 0) g hr3 e3
    refine .inr ⟨Inv.log ⟨_, O', M', g', ?_⟩, fun _ e => by
      cases h.rep.unique e
      exact ⟨⟨w1, c2⟩, c3, ⟨c4, c5, hle⟩, fun x e => (by rw [hx] at e; cases e), n3, w3, by simpa only [Abs.unsold, hx] using c7⟩⟩
    show M' + b'.unowned ≤ t3.ft mia "miamicoin" book
    rw [e4, e2, ft1]; omega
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
    have h3' : t.var book "min-deposit" = some (.uint n3) := by rw [pd.var]; exact h3
    have key := transfer_run o (me := book) (d + 4) u v book a t
    simp only [clar_find] at h3' key
    by_cases c9 : (b.pays x).1 = 0
    · rw [c9]
      by_cases c6 : 0 + a ≤ maxUint
      case neg => run_step [c6]; exact fun h => h
      by_cases c7 : n3 ≤ 0 + a
      case neg => run_step [h3', c6, c7]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      run_step [h3', c6, c7]
      by_cases c10 : x.pool = pool
      · subst c10
        generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t1, rfl, ⟨rfl, mv, -, hle, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t, rfl⟩, -⟩
        rotate_left
        · run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
        · run_step; exact fun h => h
        clear hy key
        have ft1 : t1.ft mia "miamicoin" book = t.ft mia "miamicoin" book + a := (hft book).trans (ite_eq_left rfl)
        have hr := h.rep.congr (mv.var.trans pd.var) (mv.map.trans pd.map)
        have key := finish_stay o (d + 3) u v hr u x.pool (b.now x.pool) (h.core.seat hx).1 (b.pays x).2 0 0 0 a (0 + a) (by omega) (Nat.zero_le _)
        simp only [heldValue, clar_find] at key
        run_step
        generalize hy : callN _ _ _ _ _ "finish" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t2, rfl, hr2, e1, e2⟩ | ⟨⟨e, t2, rfl⟩, -⟩
        case inr => run_step; exact fun h => h
        clear hy key
        obtain ⟨b', O', M', g, g1, g2⟩ := good_stay (s' := t2) (pend := 0) h hx (sub := 0) (add := a) (by omega) hl (Nat.zero_le _) (by omega) hr2 (by rw [e1, mv.stx, pd.stx, ite_eq_right (Ne.symm hub), ite_eq_left rfl])
        have key := release_run o (d + 4) u v g.rep (b.pays x).2 g2
        simp only [clar_find] at key
        run_step
        generalize hy : callN _ _ _ _ _ "release" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t3, rfl, hr3, e3, e4⟩ | ⟨⟨e, t3, rfl⟩, h⟩
        case inr => exact (h trivial).elim
        run_step
        have g' : Good t3 _ O' 0 M' := Good.release (a := (b.pays x).2) g hr3 e3
        refine .inr ⟨Inv.log ⟨_, O', M', g', ?_⟩, fun _ e => by
          cases h.rep.unique e
          exact ⟨⟨w1, c2⟩, c3, ⟨c4, c5, by rw [← pd.ft]; exact hle⟩, fun y e => (by rw [hx] at e; cases e; exact ⟨hl, .inr c9⟩), n3, w3, by simpa only [Abs.unsold, hx, c9] using c7⟩⟩
        show M' + b'.unowned ≤ t3.ft mia "miamicoin" book
        rw [e4, e2, ft1, pd.ft]; omega
      · -- everything had sold, so another pool may be chosen
        generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t1, rfl, ⟨rfl, mv, -, hle, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t, rfl⟩, -⟩
        rotate_left
        · run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
        · run_step; exact fun h => h
        clear hy key
        have ft1 : t1.ft mia "miamicoin" book = t.ft mia "miamicoin" book + a := (hft book).trans (ite_eq_left rfl)
        have hr := h.rep.congr (mv.var.trans pd.var) (mv.map.trans pd.map)
        have m0 : (b.now x.pool).owed ≤ O := h.core.owed.one x.pool
        have a1 := h.owed
        have a2 := h.spent
        have key := finish_move o (d + 3) u v hr u x.pool pool c10 (b.now x.pool) (b.pays x).2 0 0 0 a (0 + a) (by omega) (h.core.seat hx).2 (by omega) (by omega)
        simp only [heldValue, clar_find] at key
        run_step
        generalize hy : callN _ _ _ _ _ "finish" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t2, rfl, hr2, e1, e2⟩ | ⟨⟨e, t2, rfl⟩, -⟩
        case inr => run_step; exact fun h => h
        clear hy key
        obtain ⟨b', O', M', g, g1, g2⟩ := good_move (s' := t2) (pend := 0) h hx hl c10 (sub := 0) (add := a) c4 c9.symm (by rw [Nat.zero_add] at hr2; exact hr2) (by rw [e1, mv.stx, pd.stx, ite_eq_right (Ne.symm hub), ite_eq_left rfl])
        have key := release_run o (d + 4) u v g.rep (b.pays x).2 g2
        simp only [clar_find] at key
        run_step
        generalize hy : callN _ _ _ _ _ "release" _ _ = y
        rcases Out.Runs.use hy key with ⟨r, t3, rfl, hr3, e3, e4⟩ | ⟨⟨e, t3, rfl⟩, h⟩
        case inr => exact (h trivial).elim
        run_step
        have g' : Good t3 _ O' 0 M' := Good.release (a := (b.pays x).2) g hr3 e3
        refine .inr ⟨Inv.log ⟨_, O', M', g', ?_⟩, fun _ e => by
          cases h.rep.unique e
          exact ⟨⟨w1, c2⟩, c3, ⟨c4, c5, by rw [← pd.ft]; exact hle⟩, fun y e => (by rw [hx] at e; cases e; exact ⟨hl, .inr c9⟩), n3, w3, by simpa only [Abs.unsold, hx, c9] using c7⟩⟩
        show M' + b'.unowned ≤ t3.ft mia "miamicoin" book
        rw [e4, e2, ft1, pd.ft]; omega
    · by_cases c6 : (b.pays x).1 + a ≤ maxUint
      case neg => run_step [c6]; exact fun h => h
      by_cases c10 : x.pool = pool
      case neg => run_step [c6, c9, c10]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      subst c10
      by_cases c7 : n3 ≤ (b.pays x).1 + a
      case neg => run_step [h3', c6, c7, c9]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      run_step [h3', c6, c7, c9]
      generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
      rcases Out.Runs.use hy key with ⟨r, t1, rfl, ⟨rfl, mv, -, hle, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t, rfl⟩, -⟩
      rotate_left
      · run_step; exact .inl ⟨⟨_, rfl⟩, rfl⟩
      · run_step; exact fun h => h
      clear hy key
      have ft1 : t1.ft mia "miamicoin" book = t.ft mia "miamicoin" book + a := (hft book).trans (ite_eq_left rfl)
      have hr := h.rep.congr (mv.var.trans pd.var) (mv.map.trans pd.map)
      have key := finish_stay o (d + 3) u v hr u x.pool (b.now x.pool) (h.core.seat hx).1 (b.pays x).2 (b.pays x).1 0 0 a ((b.pays x).1 + a) (by omega) (Nat.zero_le _)
      simp only [heldValue, clar_find] at key
      run_step
      generalize hy : callN _ _ _ _ _ "finish" _ _ = y
      rcases Out.Runs.use hy key with ⟨r, t2, rfl, hr2, e1, e2⟩ | ⟨⟨e, t2, rfl⟩, -⟩
      case inr => run_step; exact fun h => h
      clear hy key
      obtain ⟨b', O', M', g, g1, g2⟩ := good_stay (s' := t2) (pend := 0) h hx (sub := 0) (add := a) (by omega) hl (Nat.zero_le _) (by omega) hr2 (by rw [e1, mv.stx, pd.stx, ite_eq_right (Ne.symm hub), ite_eq_left rfl])
      have key := release_run o (d + 4) u v g.rep (b.pays x).2 g2
      simp only [clar_find] at key
      run_step
      generalize hy : callN _ _ _ _ _ "release" _ _ = y
      rcases Out.Runs.use hy key with ⟨r, t3, rfl, hr3, e3, e4⟩ | ⟨⟨e, t3, rfl⟩, h⟩
      case inr => exact (h trivial).elim
      run_step
      have g' : Good t3 _ O' 0 M' := Good.release (a := (b.pays x).2) g hr3 e3
      refine .inr ⟨Inv.log ⟨_, O', M', g', ?_⟩, fun _ e => by
        cases h.rep.unique e
        exact ⟨⟨w1, c2⟩, c3, ⟨c4, c5, by rw [← pd.ft]; exact hle⟩, fun y e => (by rw [hx] at e; cases e; exact ⟨hl, .inl rfl⟩), n3, w3, by simpa only [Abs.unsold, hx] using c7⟩⟩
      show M' + b'.unowned ≤ t3.ft mia "miamicoin" book
      rw [e4, e2, ft1, pd.ft]; omega

end Ccd015
