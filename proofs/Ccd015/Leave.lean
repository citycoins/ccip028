import Ccd015.Paid
import Ccd015.Inside

/-!
# Every seller can always get their unsold MIA back

`withdraw` succeeds whenever its own rules allow it: there is no freeze, or the book is paused; the seller isn't more than 50 fills behind; and what stays in the pool is nothing or at
least the minimum deposit. Nothing else can stop it: not the book's MIA, not another seller, and no overflow.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- What `withdraw` of `a` micro-MIA asks for, from the seller `q` with the position `x`. -/
structure MayLeave (s : State) (b : Abs) (q : Principal) (x : Pos) (a : Nat) : Prop where
  pos : b.pos q = some x
  /-- At most 50 fills behind. -/
  near : b.left x = 0
  some : 0 < a
  most : a ≤ (b.pays x).1
  /-- What stays is nothing, or at least the minimum deposit. -/
  rest : a = (b.pays x).1 ∨ ∃ m, s.var book "min-deposit" = .some (.uint m) ∧ m ≤ (b.pays x).1 - a
  /-- The book is paused, or not frozen. -/
  time : s.var book "paused" = .some (.bool true) ∨ Unfrozen s

/-- The MIA that the book sends arrives. -/
theorem mia_sent {t : State} (hb : Balanced t) {a : Nat} {q : Principal} (hq : q ≠ book) (ha : a ≤ t.ft mia "miamicoin" book) :
    t.clearMoved.ft mia "miamicoin" q + a ≤ maxUint ∧ tooMuchMoved t.clearMoved book mia "miamicoin" a = false := by
  have h1 := hb.fits mia "miamicoin" (Ne.symm hq) ha
  refine ⟨h1, ?_⟩
  simp [tooMuchMoved, State.clearMoved, movedTotal]; omega

theorem withdraw_ok (d : Nat) (u v : Principal) {s : State} {b : Abs} {O M : Nat} (h : Good s b O 0 M) (hm : M + b.unowned ≤ s.ft mia "miamicoin" book) (hb : Balanced s)
    {x : Pos} {a : Nat} (hl : MayLeave s b u x a) (hs : Small b u) (ht : s.burnHeight + 144 ≤ maxUint) :
    ∃ t, callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "withdraw" [.uint a] s = .ok (.ok (.uint ((b.pays x).1 - a))) t ∧
      t.ft mia "miamicoin" u = s.ft mia "miamicoin" u + a ∧ t.stx u = s.stx u + (b.pays x).2 := by
  suffices H : (callN (world ++ o) (d + 6) false ⟨u, v, book⟩ book "withdraw" [.uint a] s).Runs True fun r t => r = .ok (.uint ((b.pays x).1 - a)) ∧
      t.ft mia "miamicoin" u = s.ft mia "miamicoin" u + a ∧ t.stx u = s.stx u + (b.pays x).2 by
    obtain ⟨r, t, e, rfl, h⟩ := H.must trivial; exact ⟨t, e, h⟩
  have hx := hl.pos
  have easy := h.easy hm hb hx hs
  have key := settle_all o d u v h u
  have hub := h.not_book hx
  have m1 := (h.core.pools x.pool).mia.one u
  have m2 := h.core.mia.one x.pool
  have m3 := easy.mia x.pool
  rw [share_all h.core hx hl.near] at m1
  have ha : a ≤ s.ft mia "miamicoin" book := by have := hl.most; omega
  obtain ⟨n3, h3⟩ := h.rep.minDeposit
  simp only [clar_find] at key h3 ⊢
  run_step [hl.some]
  generalize hy : callN _ _ _ _ _ "settle-all" _ _ = y
  simp only [hx, hl.near, ite_true] at key
  rcases Out.Runs.use hy key with ⟨r, t, rfl, pd, rfl⟩ | ⟨⟨e, t, rfl⟩, hn⟩
  case inr => exact absurd easy hn
  clear hy key
  simp only [heldValue]
  have hr := h.rep.congr pd.var pd.map
  have h3' : t.var book "min-deposit" = some (.uint n3) := by rw [pd.var]; exact h3
  have tr := transfer_run o (me := book) (d + 4) book book u a t.clearMoved
  have hsend : t.clearMoved.ft mia "miamicoin" u + a ≤ maxUint ∧ tooMuchMoved t.clearMoved book mia "miamicoin" a = false := by
    have := mia_sent hb hub ha
    refine ⟨?_, by simpa [tooMuchMoved, State.clearMoved, movedTotal] using this.2⟩
    show t.ft mia "miamicoin" u + a ≤ _; rw [pd.ft]; exact this.1
  have hhas : a ≠ 0 ∧ book ≠ u ∧ a ≤ t.clearMoved.ft mia "miamicoin" book := ⟨Nat.ne_of_gt hl.some, Ne.symm hub, by show _ ≤ t.ft mia "miamicoin" book; rw [pd.ft]; exact ha⟩
  have hr1 : ∀ t1 : State, MiaMoved t.clearMoved t1 book a → Rep (t1.addMoved t).var (t1.addMoved t).map b := fun t1 mv => hr.congr mv.var mv.map
  have a0 := h.core.owed.one x.pool
  have a1 := h.owed
  have a2 := h.spent
  have hmost := hl.most
  have hpaused : t.var book "paused" = some (.bool true) ∨ (t.var book "paused" = some (.bool false) ∧ Unfrozen t) := by
    obtain ⟨c, hc⟩ := hr.paused
    cases c
    · refine .inr ⟨hc, ?_⟩
      rcases hl.time with e | e
      · rw [pd.var, e] at hc; cases hc
      · exact e.imp (fun e => by rw [pd.var]; exact e) fun ⟨n, e1, e2⟩ => ⟨n, by rw [pd.var]; exact e1, by rw [pd.clock]; exact e2⟩
    · exact .inl hc
  have frozen := fun hf => unfrozen_run o (d + 4) u v hr hf (by rw [pd.clock]; exact ht)
  simp only [clar_find] at hpaused h3' tr frozen
  obtain ⟨r, t1, tr, ⟨rfl, mv, -, hle, hft⟩ | ⟨-, -, hn⟩⟩ := tr.must hsend
  case inr => exact absurd hhas hn
  have m1 : t1.moved = [(book, mia, "miamicoin", a)] := mv.moved
  have m2 : t1.nftMoved = [] := mv.others.1
  have m3 : t1.stxMoved = [] := mv.others.2
  have fu : t1.ft mia "miamicoin" u = s.ft mia "miamicoin" u + a := (hft u).trans ((ite_eq_left rfl).trans (by show t.ft mia "miamicoin" u + a = _; rw [pd.ft]))
  have su : t1.stx u = s.stx u + (b.pays x).2 := by rw [mv.stx]; show t.stx u = _; rw [pd.stx, ite_eq_left rfl]
  have sb : t1.stx book = s.stx book - (b.pays x).2 := by rw [mv.stx]; show t.stx book = _; rw [pd.stx, ite_eq_right (Ne.symm hub), ite_eq_left rfl]
  simp only [clar_find] at m1 m2 m3
  rcases hpaused with h2 | ⟨h2, hf⟩
  case' inl => run_step [h2]
  case' inr =>
    run_step [h2]
    generalize hy : callN _ _ _ _ _ "is-frozen" _ _ = y
    obtain rfl := hy.symm.trans (frozen hf)
    run_step
  all_goals
    by_cases c5 : (b.pays x).1 - a = 0
    · run_step [hmost, c5]
      generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
      obtain rfl := hy.symm.trans tr
      run_step [m1, m2, m3]
      obtain ⟨r, t2, key, hr2, e1, e2⟩ := (finish_out o (d + 3) u v (hr1 t1 mv) u x.pool x.pool (b.now x.pool) (b.pays x).2 (b.pays x).1 0 a 0 hx (h.core.seat hx).2 (by omega) (by omega)).must (by omega)
      obtain ⟨b', O', M', g, g1, g2⟩ := good_out (s' := t2) (pend := 0) h hx hl.near (sub := a) (by omega) hr2 (by rw [e1]; exact sb)
      simp only [heldValue, clar_find] at key
      generalize hy : callN _ _ _ _ _ "finish" _ _ = y
      obtain rfl := hy.symm.trans key
      obtain ⟨r, t3, key, hr3, e3, e4⟩ := (release_run o (d + 4) u v g.rep (b.pays x).2 g2).must trivial
      simp only [clar_find] at key
      run_step
      generalize hy : callN _ _ _ _ _ "release" _ _ = y
      obtain rfl := hy.symm.trans key
      run_step
      refine ⟨by rw [c5], ?_, ?_⟩
      · show t3.ft mia "miamicoin" u = _; rw [e4, e2]; exact fu
      · show t3.stx u = _; rw [e3, e1]; exact su
    · have c7 : n3 ≤ (b.pays x).1 - a := by
        rcases hl.rest with e | ⟨m, e, hm⟩
        · omega
        · simp only [clar_find] at e; rw [h3] at e; cases e; exact hm
      run_step [hmost, c5, c7, h3']
      generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
      obtain rfl := hy.symm.trans tr
      run_step [m1, m2, m3]
      obtain ⟨r, t2, key, hr2, e1, e2⟩ := (finish_stay o (d + 3) u v (hr1 t1 mv) u x.pool (b.now x.pool) (h.core.seat hx).1 (b.pays x).2 (b.pays x).1 0 a 0 ((b.pays x).1 - a) (by omega) (Nat.zero_le _)).must (by omega)
      obtain ⟨b', O', M', g, g1, g2⟩ := good_stay (s' := t2) (pend := 0) h hx (sub := a) (add := 0) (by omega) hl.near hmost (by omega) hr2 (by rw [e1]; exact sb)
      simp only [heldValue, clar_find] at key
      generalize hy : callN _ _ _ _ _ "finish" _ _ = y
      obtain rfl := hy.symm.trans key
      obtain ⟨r, t3, key, hr3, e3, e4⟩ := (release_run o (d + 4) u v g.rep (b.pays x).2 g2).must trivial
      simp only [clar_find] at key
      run_step
      generalize hy : callN _ _ _ _ _ "release" _ _ = y
      obtain rfl := hy.symm.trans key
      run_step
      refine ⟨rfl, ?_, ?_⟩
      · show t3.ft mia "miamicoin" u = _; rw [e4, e2]; exact fu
      · show t3.stx u = _; rw [e3, e1]; exact su

/-- All that a seller's call can change: these variables and maps of the book, the token's balances, and STX. Not the pause, the dates, par or the minimum. -/
def sellerCells : List Cell := [.var book "owed-ustx", .var book "total-spent-ustx", .var book "unowned-mia", .map book "positions", .map book "pools", .ft mia "miamicoin", .stx]
def claimCells : List Cell := [.var book "owed-ustx", .var book "total-spent-ustx", .var book "unowned-mia", .map book "positions", .map book "pools", .stx]

theorem claim_changes (d : Nat) (ctx : Ctx) (args : List Value) (s : State) : (callN (world ++ o) d true ctx book "claim-for" args s).Keeps claimCells s :=
  changes_only (by decide +kernel) o d ctx args s

theorem transact_eq (d : Nat) (u : Principal) (f : String) (args : List Value) (s : State) {fd : FnDef} (hf : (world ++ o).find book f = some fd) (hk : fd.kind = .pub) :
    transact (world ++ o) d u book f args s = callN (world ++ o) d true ⟨u, u, u⟩ book f args s := by
  unfold transact; rw [hf]; obtain ⟨_, _, _, _⟩ := fd; cases hk; rfl

theorem Claims.changed {d u q n s a t} (h : Claims o d u q n s a t) : ChangedOnly claimCells s t := by
  induction h with
  | done => exact .refl
  | claim e _ ih =>
    rename_i n s0 a0 t0 r0 s1 _
    have k := claim_changes o (d + 6) ⟨u, u, u⟩ [.principal q] s0
    rw [← transact_eq o _ _ _ _ _ (world.found.Book.«claim-for» o) rfl, e] at k
    exact ChangedOnly.trans k ih

/-- `withdraw`, sent by the seller. -/
theorem withdraw_sent (d : Nat) (q : Principal) {s : State} {b : Abs} {O M : Nat} (h : Good s b O 0 M) (hm : M + b.unowned ≤ s.ft mia "miamicoin" book) (hb : Balanced s)
    {x : Pos} {a : Nat} (hl : MayLeave s b q x a) (hs : Small b q) (ht : s.burnHeight + 144 ≤ maxUint) :
    ∃ t, transact (world ++ o) (d + 6) q book "withdraw" [.uint a] s = .ok (.ok (.uint ((b.pays x).1 - a))) t ∧
      t.ft mia "miamicoin" q = s.ft mia "miamicoin" q + a ∧ t.stx q = s.stx q + (b.pays x).2 := by
  have hf := world.found.Book.«withdraw» o
  obtain ⟨t, e, h⟩ := withdraw_ok o d q q h hm hb hl hs ht
  refine ⟨t, ?_, h⟩
  rw [transact_eq o _ _ _ _ _ hf rfl, ← e]
  exact callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hf.symm.trans h'; simp [Book.«withdraw»]

/-- **`withdraw` works whenever its own rules allow it** (`MayLeave`), in every state that the chain can get to: the seller gets the MIA they ask for, and the STX of their last fills. -/
theorem withdraw_works {s : State} (h : Reached o s) {b : Abs} (hr : Rep s.var s.map b) {q : Principal} {x : Pos} {a : Nat} (hl : MayLeave s b q x a) (hs : Small b q)
    (ht : s.burnHeight + 144 ≤ maxUint) (d : Nat) :
    ∃ t, transact (world ++ o) (d + 6) q book "withdraw" [.uint a] s = .ok (.ok (.uint ((b.pays x).1 - a))) t ∧
      t.ft mia "miamicoin" q = s.ft mia "miamicoin" q + a ∧ t.stx q = s.stx q + (b.pays x).2 := by
  obtain ⟨⟨b', O, M, g, hf⟩, hb⟩ := h.inv
  obtain rfl := g.rep.unique hr
  exact withdraw_sent o d q g hf hb hl hs ht

/-- **Every seller can always leave with everything.** In every state that the chain can get to, if the book is paused or there is no freeze: after at most (open fills) / 50 + 1 claims, which anyone
can send, a `withdraw` of all the unsold MIA works. The seller has then got the whole share, in STX and in MIA. -/
theorem every_seller_can_leave {s : State} (h : Reached o s) {b : Abs} (hr : Rep s.var s.map b) {q : Principal} {x : Pos} (hx : b.pos q = some x) (hs : Small b q)
    (time : s.var book "paused" = some (.bool true) ∨ Unfrozen s) (ht : s.burnHeight + 144 ≤ maxUint) (hm : 0 < (b.share x.pool q).1) (d : Nat) (u : Principal) (hu : u ≠ book) :
    ∃ n t t', n ≤ ((b.now x.pool).fills - x.next) / 50 + 1 ∧ Claims o d u q n s (b.share x.pool q).2 t ∧
      transact (world ++ o) (d + 6) q book "withdraw" [.uint (b.share x.pool q).1] t = .ok (.ok (.uint 0)) t' ∧
      t'.ft mia "miamicoin" q = s.ft mia "miamicoin" q + (b.share x.pool q).1 ∧ t'.stx q = s.stx q + (b.share x.pool q).2 := by
  obtain ⟨⟨b', O, M, g, hf⟩, -⟩ := h.inv
  obtain rfl := g.rep.unique hr
  obtain ⟨n, t, h1, cs, e1, hrt, b1, O1, M1, g1, gf, hs1, hp⟩ :=
    claims_all o d u q hu (((b'.now x.pool).fills - x.next) / 50) (by simp only [Abs.left, fillsLeft]; split <;> omega) h g hf hx hs
  have only := cs.changed
  generalize b'.share x.pool q = sh at *
  rw [ite_eq_right (Nat.ne_of_gt hm)] at hp
  have pay : b1.pays ⟨sh.1, (b1.now x.pool).fills, x.pool⟩ = (sh.1, 0) := by simp [Abs.pays, walked, replay]
  have var : ∀ n, n ≠ "owed-ustx" → n ≠ "total-spent-ustx" → n ≠ "unowned-mia" → t.var book n = s.var book n := fun n a1 a2 a3 => only.var _ _ (by simp [claimCells, a1, a2, a3])
  have leave : MayLeave t b1 q ⟨sh.1, (b1.now x.pool).fills, x.pool⟩ sh.1 := by
    refine ⟨hp, ?_, hm, by rw [pay]; exact Nat.le_refl _, .inl (by rw [pay]), ?_⟩
    · simp only [Abs.left, fillsLeft]; split <;> omega
    · rw [var "paused" (by simp) (by simp) (by simp)]
      refine time.imp id fun f => ?_
      unfold Unfrozen
      rw [var "epoch" (by simp) (by simp) (by simp), var "closes-at" (by simp) (by simp) (by simp), only.block.2.2.1]; exact f
  obtain ⟨t', e2, e3, e4⟩ := withdraw_sent o d q g1 gf hrt.inv.2 leave hs1 (by rw [only.block.2.2.1]; exact ht)
  rw [pay] at e2 e4
  have ft : t.ft mia = s.ft mia := funext fun n => only.ft _ _ (by simp [claimCells])
  exact ⟨n, t, t', h1, cs, by rw [e2, Nat.sub_self], by rw [e3, ft], by rw [e4, e1]; rfl⟩
end Ccd015
