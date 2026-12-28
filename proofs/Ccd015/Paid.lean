import Ccd015.Reach

/-!
# Every seller can always be paid
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

section
variable {s : State} {b : Abs} {O M : Nat}

/-- Below 10^19 micro units nothing in a claim can overflow. -/
theorem Good.easy (h : Good s b O 0 M) (hf : M + b.unowned ≤ s.ft mia "miamicoin" book) (hb : Balanced s) {q x} (hx : b.pos q = some x) (hs : Small b q) : Easy b s q := by
  have big : 10 ^ 19 * 10 ^ 19 ≤ maxUint := by decide
  have mul : ∀ {m n : Nat}, m < 10 ^ 19 → n < 10 ^ 19 → m * n ≤ maxUint := fun h1 h2 => Nat.le_trans (Nat.mul_le_mul (Nat.le_of_lt h1) (Nat.le_of_lt h2)) big
  have hq : book ≠ q := by rintro rfl; have := h.core.self; rw [show Book.contract.id = book from rfl, hx] at this; cases this
  have stx : s.stx book ≤ maxUint := Nat.le_trans (hb.stx.one book) hb.stxSupply
  have ft : s.ft mia "miamicoin" book ≤ maxUint := Nat.le_trans ((hb.ft _ _).one book) (hb.supply _ _)
  refine ⟨fun y hy => ?_, fun a ha => hb.stxFits hq ha, fun p => ?_⟩
  · rw [hx] at hy; cases hy
    have a := hs.amount x hx
    have n := hs.fills x hx
    have n' := (h.core.next q x hx).1
    refine ⟨?_, fun i hi => mul a (Nat.lt_of_le_of_lt (h.core.rec_le _ _ hi) (hs.fill x i hx hi).1), fun i hi => mul a (hs.fill x i hx hi).2, ?_⟩
    · have : 10 ^ 19 + 50 ≤ maxUint := by decide
      omega
    · rw [← share_mine hx]
      exact Nat.le_trans (h.core.share_owed x.pool q) (Nat.le_trans h.stx stx)
  · have := h.core.mia.one p; omega

/-- One claim, sent by anyone. -/
theorem claim_paid (d : Nat) (u : Principal) (h : Good s b O 0 M) (hf : M + b.unowned ≤ s.ft mia "miamicoin" book) (hb : Balanced s) {q x} (hx : b.pos q = some x) (hs : Small b q) :
    ∃ t b' O' M', transact (world ++ o) (d + 6) u book "claim-for" [.principal q] s = .ok (.ok (.uint (b.pays x).2)) t ∧
      Good t b' O' 0 M' ∧ M' + b'.unowned ≤ t.ft mia "miamicoin" book ∧ Claimed s t b b' q x := by
  have key := claim_for o d u u h q
  simp only [hx] at key
  obtain ⟨r, t, e, rfl, b', O', M', g, g1, g2⟩ := key.must (h.easy hf hb hx hs)
  refine ⟨t, b', O', M', ?_, g, by rw [g2.ft]; omega, g2⟩
  have hfind := world.found.Book.«claim-for» o
  rw [← e]
  unfold transact
  rw [show (world ++ o).find book "claim-for" = some Book.«claim-for» from hfind]
  exact callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hfind.symm.trans h'; simp [Book.«claim-for»]
end

/-- `n` claims for `q` in a row, each a transaction that `u` sends, all succeed and pay `a` uSTX in total. -/
inductive Claims (d : Nat) (u q : Principal) : Nat → State → Nat → State → Prop
  | done {s} : Claims d u q 0 s 0 s
  | claim {n s a t r s'} : transact (world ++ o) (d + 6) u book "claim-for" [.principal q] s = .ok (.ok (.uint a)) t → Claims d u q n t r s' → Claims d u q (n + 1) s (a + r) s'

theorem Claimed.small {s s' b b' q x} (h : Claimed s s' b b' q x) {O M} (hc : Core b O M) (hx : b.pos q = some x) (hs : Small b q) : Small b' q := by
  have e : b'.rec' = b.rec' := by funext p i; simp only [Abs.rec', h.only.fill]
  have hr : ∀ y, b'.pos q = some y → y.pool = x.pool ∧ y.amount ≤ x.amount := fun y hy => by
    rw [h.pos] at hy; simp only [Abs.rest] at hy
    split at hy
    · cases hy
    · cases hy
      exact ⟨rfl, replay_le (F := b.rec' x.pool) (n := min 50 ((b.now x.pool).fills - x.next)) (i := x.next) (fun j hj => hc.rec_le _ _ (by have := (hc.next q x hx).1; omega)) (x.amount, 0)⟩
  refine ⟨fun y hy => Nat.lt_of_le_of_lt (hr y hy).2 (hs.amount x hx), fun y i hy hi => ?_, fun y hy => ?_⟩
  · rw [h.only.fills, (hr y hy).1] at hi; rw [e, (hr y hy).1]; exact hs.fill x i hx hi
  · rw [h.only.fills, (hr y hy).1]; exact hs.fills x hx

/-- What `q` has in the book after all claims: the unsold MIA `m`, up to date with the pool `p`. Rest after all claims. -/
def CaughtUp (t : State) (q : Principal) (p m : Nat) : Prop :=
  ∃ b O M, Good t b O 0 M ∧ M + b.unowned ≤ t.ft mia "miamicoin" book ∧ Small b q ∧ b.pos q = if m = 0 then none else some ⟨m, (b.now p).fills, p⟩

theorem Claimed.caught {s t : State} {b b' : Abs} {q x} (c : Claimed s t b b' q x) {O M O' M'} (hc : Core b O M) (hx : b.pos q = some x) (hs : Small b q) (g : Good t b' O' 0 M')
    (gf : M' + b'.unowned ≤ t.ft mia "miamicoin" book) (hl : b.left x = 0) : CaughtUp t q x.pool (b.pays x).1 :=
  ⟨b', O', M', g, gf, c.small hc hx hs, by rw [c.pos, c.only.fills, Abs.rest, hl, Nat.sub_zero]⟩

/-- Claims in a row pay the whole share. -/
theorem claims_all (d : Nat) (u q : Principal) (hu : u ≠ book) : ∀ (k : Nat) {s : State} {b : Abs} {O M : Nat} {x : Pos}, b.left x ≤ 50 * k → Reached o s → Good s b O 0 M →
    M + b.unowned ≤ s.ft mia "miamicoin" book → b.pos q = some x → Small b q →
    ∃ n t, n ≤ k + 1 ∧ Claims o d u q n s (b.share x.pool q).2 t ∧ t.stx q = s.stx q + (b.share x.pool q).2 ∧ Reached o t ∧ CaughtUp t q x.pool (b.share x.pool q).1 := by
  intro k
  induction k with
  | zero =>
    intro s b O M x hl hr h hf hx hs
    obtain ⟨t, b', O', M', e, g, gf, c⟩ := claim_paid o d u h hf hr.inv.2 hx hs
    have hr' := hr.call (d + 6) u book "claim-for" [.principal q] hu
    rw [e] at hr'
    rw [share_all h.core hx (by omega)]
    exact ⟨1, t, Nat.le_refl _, .claim (r := 0) e .done, by rw [c.stx, ite_eq_left rfl], hr', c.caught h.core hx hs g gf (by omega)⟩
  | succ k ih =>
    intro s b O M x hl hr h hf hx hs
    obtain ⟨t, b', O', M', e, g, gf, c⟩ := claim_paid o d u h hf hr.inv.2 hx hs
    have hr' := hr.call (d + 6) u book "claim-for" [.principal q] hu
    rw [e] at hr'
    have one : t.stx q = s.stx q + (b.pays x).2 := by rw [c.stx, ite_eq_left rfl]
    by_cases h0 : b.left x = 0
    · rw [share_all h.core hx h0]
      exact ⟨1, t, by omega, .claim (r := 0) e .done, one, hr', c.caught h.core hx hs g gf h0⟩
    have hp : (b.pays x).1 ≠ 0 := fun e => h0 (left_zero e)
    have hpos := c.pos
    simp only [Abs.rest, hp, ite_false] at hpos
    have er : b'.rec' = b.rec' := by funext p i; simp only [Abs.rec', c.only.fill]
    have hl' : b'.left ⟨(b.pays x).1, (b.now x.pool).fills - b.left x, x.pool⟩ ≤ 50 * k := by
      have hw : (walked (b.rec' x.pool) (b.now x.pool).fills x).1 ≠ 0 := hp
      simp only [Abs.left, fillsLeft, hw, ite_false] at h0 hl ⊢
      rw [er, c.only.fills]
      split <;> omega
    obtain ⟨n, t', hn, cs, ht, hrt⟩ := ih hl' hr' g gf hpos (c.small h.core hx hs)
    have hsh : b'.share x.pool q = shareOf (b.rec' x.pool) (b.now x.pool).fills x.pool (some ⟨(b.pays x).1, (b.now x.pool).fills - b.left x, x.pool⟩) := by
      simp only [Abs.share, er, c.only.fills, hpos]
    have sp := share_split h.core hx
    simp only [hp, ite_false] at sp
    rw [← hsh] at sp
    rw [sp]
    exact ⟨n + 1, t', by omega, .claim e cs, by rw [ht]; show t.stx q + _ = _; rw [one, Nat.add_assoc], hrt⟩

theorem Rep.unique {v m} {b b' : Abs} (h : Rep v m b) (h' : Rep v m b') : b = b' := by
  have pool : b.pool = b'.pool := funext fun p => by
    have := (h.pool p).symm.trans (h'.pool p)
    cases e : b.pool p <;> cases e' : b'.pool p <;> simp only [e, e', Option.map_none, Option.map_some, reduceCtorEq, Option.some.injEq] at this ⊢
    rename_i x y; cases x; cases y; simp only [Pool.value, Value.tuple.injEq, List.cons.injEq, Prod.mk.injEq, Value.uint.injEq, true_and, and_true] at this; simp [this]
  have fill : b.fill = b'.fill := funext fun p => funext fun i => by
    have := (h.fill p i).symm.trans (h'.fill p i)
    cases e : b.fill p i <;> cases e' : b'.fill p i <;> simp only [e, e', Option.map_none, Option.map_some, reduceCtorEq, Option.some.injEq] at this ⊢
    rename_i x y; cases x; cases y; simp only [Fill.value, Value.tuple.injEq, List.cons.injEq, Prod.mk.injEq, Value.uint.injEq, true_and, and_true] at this; simp [this]
  have pos : b.pos = b'.pos := funext fun q => by
    have := (h.pos q).symm.trans (h'.pos q)
    cases e : b.pos q <;> cases e' : b'.pos q <;> simp only [e, e', Option.map_none, Option.map_some, reduceCtorEq, Option.some.injEq] at this ⊢
    rename_i x y; cases x; cases y; simp only [Pos.value, Value.tuple.injEq, List.cons.injEq, Prod.mk.injEq, Value.uint.injEq, true_and, and_true] at this; simp [this]
  have o := h.owed.symm.trans h'.owed; have t := h.spent.symm.trans h'.spent; have u := h.unowned.symm.trans h'.unowned; have p := h.par.symm.trans h'.par
  simp only [Option.some.injEq, Value.uint.injEq] at o t u p
  cases b; cases b'; simp_all

/-- **Every seller of the pool book can always be paid.** Take any state that the chain can get to, and the records `b` that the book's storage holds. For every seller `q` with a position `x`
whose numbers are `Small`: anyone but the book can claim for `q`, the claim succeeds and pays exactly what the next 50 fills give, and claims in a row pay the seller's whole share.
The number of claims is at most the number of fills since the last one, divided by 50, and 1 more. -/
theorem every_seller_can_be_paid {s : State} (h : Reached o s) :
    (∃ b, Rep s.var s.map b) ∧ ∀ b, Rep s.var s.map b → ∀ q x, b.pos q = some x → Small b q → ∀ (d : Nat) (u : Principal), u ≠ book →
      (∃ t, transact (world ++ o) (d + 6) u book "claim-for" [.principal q] s = .ok (.ok (.uint (b.pays x).2)) t ∧ t.stx q = s.stx q + (b.pays x).2) ∧
      ∃ n t, n ≤ ((b.now x.pool).fills - x.next) / 50 + 1 ∧ Claims o d u q n s (b.share x.pool q).2 t ∧ t.stx q = s.stx q + (b.share x.pool q).2 ∧ Reached o t := by
  obtain ⟨⟨b, O, M, g, hf⟩, hb⟩ := h.inv
  refine ⟨⟨b, g.rep⟩, fun b' r q x hx hs d u hu => ?_⟩
  obtain rfl := g.rep.unique r
  refine ⟨?_, ?_⟩
  · obtain ⟨t, _, _, _, e, _, _, c⟩ := claim_paid o d u g hf hb hx hs
    exact ⟨t, e, by rw [c.stx, ite_eq_left rfl]⟩
  · obtain ⟨n, t, h1, h2, h3, h4, -⟩ := claims_all o d u q hu (((b.now x.pool).fills - x.next) / 50) (by simp only [Abs.left, fillsLeft]; split <;> omega) h g hf hx hs
    exact ⟨n, t, h1, h2, h3, h4⟩

/-- **The book is never short.** In every state that the chain can get to: the unclaimed STX of the sellers of each pool add up to at most what the pool owes, their unsold MIA to at most what the
pool has, what all pools owe is in the book, and so is their MIA together with the MIA that is left to burn. -/
theorem never_short {s : State} (h : Reached o s) :
    ∃ b, Rep s.var s.map b ∧ (∀ p, SumAtMost (fun q => (b.share p q).2) (b.now p).owed ∧ SumAtMost (fun q => (b.share p q).1) (b.now p).mia) ∧
      SumAtMost (fun p => (b.now p).owed) (s.stx book) ∧ SumAtMost (fun p => (b.now p).mia) (s.ft mia "miamicoin" book - b.unowned) ∧ b.unowned ≤ s.ft mia "miamicoin" book := by
  obtain ⟨⟨b, O, M, g, hf⟩, -⟩ := h.inv
  exact ⟨b, g.rep, fun p => ⟨(g.core.pools p).ustx, (g.core.pools p).mia⟩, fun l hl => Nat.le_trans (g.core.owed l hl) g.stx, fun l hl => Nat.le_trans (g.core.mia l hl) (by omega), by omega⟩
end Ccd015
