import Ccd015.Clear

/-! # `clear`, from the vault's call on -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

/-! The body of `clear`, cut into pieces: what is after the call to the vault, after the choice of the clearing pool and the fills, after the
payment to the developers, and after the burn. -/
def clearRest : Expr := match Book.«clear».body with | .let1 _ _ e => e | e => e
def clearTail : Expr := match clearRest with | .let1 _ _ (.seq _ (.seq _ (.seq _ (.let1 _ _ (.let1 _ _ e))))) => e | e => e
def clearPay : Expr := match clearTail with | .let1 _ _ (.let1 _ _ (.let1 _ _ (.let1 _ _ (.let1 _ _ (.let1 _ _ (.let1 _ _ (.let1 _ _ e))))))) => e | e => e
def clearBurn : Expr := match clearPay with | .seq _ e => e | e => e
def clearEnd : Expr := match clearBurn with | .seq _ e => e | e => e

theorem clearRest_cut : clearRest = match clearRest with
  | .let1 n a (.seq b (.seq c (.seq e (.let1 m f (.let1 k g _))))) => .let1 n a (.seq b (.seq c (.seq e (.let1 m f (.let1 k g clearTail))))) | e => e := rfl
theorem clearTail_cut : clearTail = match clearTail with
  | .let1 a a' (.let1 b b' (.let1 c c' (.let1 e e' (.let1 f f' (.let1 g g' (.let1 h h' (.let1 i i' _))))))) =>
    .let1 a a' (.let1 b b' (.let1 c c' (.let1 e e' (.let1 f f' (.let1 g g' (.let1 h h' (.let1 i i' clearPay))))))) | e => e := rfl
theorem clearPay_cut : clearPay = match clearPay with | .seq a _ => .seq a clearBurn | e => e := rfl
theorem clearBurn_cut : clearBurn = match clearBurn with | .seq a _ => .seq a clearEnd | e => e := rfl

/-- The variables of `clear` once all are set. -/
def clearEnv (dev burned unowned bought closed S A : Nat) (res found : Value) (budget : Nat) (x : Bool) : List (String × Value) :=
  [("to-burn", .uint (burned + unowned)), ("unowned", .uint unowned), ("burned", .uint burned), ("to-dev", .uint dev), ("bought", .uint bought), ("closed", .uint closed),
    ("spent", .uint S), ("acquired", .uint A), ("res", res), ("found", found), ("budget", .uint budget), ("fueled", .bool x)]

theorem sum_le_sum {f g : Nat → Nat} (h : ∀ p, f p ≤ g p) : ∀ {l : List Nat}, (l.map f).sum ≤ (l.map g).sum
  | [] => Nat.le_refl _
  | p :: l => by simp only [List.map_cons, List.sum_cons]; exact Nat.add_le_add (h p) (sum_le_sum h)

variable (o : World)

theorem min_run (d : Nat) (u v : Principal) (a b : Nat) (s : State) :
    callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "min-of" [.uint a, .uint b] s = .ok (.uint (min a b)) s := by
  simp only [clar_find]
  by_cases c : a < b
  · run_step [c]; rw [Nat.min_eq_left (Nat.le_of_lt c)]
  · run_step [c]; rw [Nat.min_eq_right (Nat.not_lt.1 c)]

clar_stop "ccd015-redemption-book-mia-stx.find-level" "ccd015-redemption-book-mia-stx.min-of"

/-- The state while `clear` runs: the pools have sold `A` micro-MIA for `S` uSTX, which `owed-ustx` doesn't have yet. -/
structure Sold (s : State) (b : Abs) (O S M A : Nat) : Prop where
  rep : Rep s.var s.map b
  core : Core b (O + S) (M - A)
  owed : O ≤ b.owed
  stx : O + S ≤ s.stx book
  spent : b.owed ≤ b.spent
  par : b.par ≠ 1

/-- The end of `clear`: what is written, whatever the MIA that nobody owned. -/
theorem Sold.done {s : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) (hm : M - A ≤ s.ft mia "miamicoin" book) {t : State}
    (hr : Rep t.var t.map { b with owed := b.owed + S, spent := b.spent + S, unowned := 0 }) (hs : t.stx = s.stx) (hf : t.ft = s.ft) : Inv t := by
  have a1 := h.owed; have a2 := h.stx; have a3 := h.spent
  refine ⟨_, O + S, M - A, ⟨hr, ⟨fun p => ⟨(h.core.pools p).mia, (h.core.pools p).ustx, (h.core.pools p).sellers, (h.core.pools p).fills⟩, h.core.owed, h.core.mia, h.core.next, h.core.self⟩,
    ?_, by rw [hs]; exact a2, ?_, h.par⟩, by rw [hf]; exact hm⟩
  · show O + S + 0 ≤ b.owed + S; omega
  · show b.owed + S ≤ b.spent + S; omega
/-- `clear` after the burn: it takes note of what it did. -/
theorem clear_end (d : Nat) (u v : Principal) (s0 : State) {s : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) (hm : M - A ≤ s.ft mia "miamicoin" book)
    (dev burned bought closed : Nat) (l fill price B par : Nat) (a : Found) (budget : Nat) (x : Bool) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩
      (clearEnv dev burned b.unowned bought closed S A (soldValue l fill price A S) (a.value B par) budget x) clearEnd s)).May (EndsWith (·.map book = s.map book) s0) := by
  obtain ⟨n3, h3⟩ := h.rep.closes
  obtain ⟨n5, h5⟩ := h.rep.burned
  have h7 := h.rep.owed
  have h8 := h.rep.spent
  simp only [clearEnd, clearBurn, clearPay, clearTail, clearRest, Book.«clear», clearEnv, Found.value, soldValue, clar_find] at *
  have other : ∀ {n : String}, (n = "min-deposit" ∨ n = "epoch" ∨ n = "closes-at" ∨ n = "total-bought-mia" ∨ n = "total-unowned-burned") →
    ∀ {s : State} {b : Abs}, Rep s.var s.map b → ∀ z, Rep (s.setVar book n (.uint z)).var (s.setVar book n (.uint z)).map b :=
    fun hn _ _ h z => h.setOther _ _ (.inr ⟨hn, _, rfl⟩)
  by_cases c1 : 0 < b.unowned
  case' pos =>
    by_cases c2 : n5 + b.unowned ≤ maxUint
    case neg => run_may [c1, c2, h5]
    have hr := other (n := "total-unowned-burned") (by simp) (h.rep.setUnowned 0) (n5 + b.unowned)
  case' neg =>
    have hr := h.rep
    have c2 : b.unowned = 0 := by omega
  all_goals
    by_cases c3 : b.owed + S ≤ maxUint
    case neg => run_may [c1, c2, h5, h7, c3]
    by_cases c4 : bought + A ≤ maxUint
    case neg => run_may [c1, c2, h5, h7, c3, c4]
    by_cases c5 : b.spent + S ≤ maxUint
    case neg => run_may [c1, c2, h5, h7, h8, c3, c4, c5]
    by_cases c6 : closed + 1 ≤ maxUint
    case neg => run_may [c1, c2, h5, h7, h8, c3, c4, c5, c6]
    by_cases c7 : s.burnHeight + 1008 ≤ maxUint
    case neg => run_may [c1, c2, h5, h7, h8, c3, c4, c5, c6, c7]
    run_may [c1, c2, h5, h7, h8, h3, c3, c4, c5, c6, c7]
    have hr := other (n := "closes-at") (by simp) (other (n := "epoch") (by simp) ((other (n := "total-bought-mia") (by simp) (hr.setOwed (b.owed + S)) (bought + A)).setSpent (b.spent + S)) (closed + 1)) (s.burnHeight + 1008)
    refine .inr ⟨Inv.log (h.done hm ?_ rfl rfl), rfl⟩
    first | exact hr | (simp only [c2] at hr; exact hr)
theorem Sold.moved {s t : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) {src a} (mv : MiaMoved s.clearMoved t src a) : Sold (t.addMoved s) b O S M A :=
  ⟨h.rep.congr (s' := t.addMoved s) mv.var mv.map, h.core, h.owed, by show _ ≤ t.stx book; rw [mv.stx]; exact h.stx, h.spent, h.par⟩

/-- `clear` after the payment to the developers: it burns the rest. -/
theorem clear_burn (d : Nat) (u v : Principal) (s0 : State) {s : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) (dev burned : Nat)
    (hm : M - A + (burned + b.unowned) ≤ s.ft mia "miamicoin" book) (bought closed : Nat) (l fill price B par : Nat) (a : Found) (budget : Nat) (x : Bool) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩
      (clearEnv dev burned b.unowned bought closed S A (soldValue l fill price A S) (a.value B par) budget x) clearBurn s)).May (EndsWith (·.map book = s.map book) s0) := by
  by_cases c1 : 0 < burned + b.unowned
  case neg =>
    rw [clearBurn_cut]
    simp only [clearBurn, clearPay, clearTail, clearRest, Book.«clear»]
    have key := clear_end o d u v s0 h (by omega) dev burned bought closed l fill price B par a budget x
    simp only [clearEnv, clar_find] at key ⊢
    run_may [c1]
    exact key
  have key := burn_run o (d + 4) book book (burned + b.unowned) s.clearMoved
  rw [clearBurn_cut]
  simp only [clearBurn, clearPay, clearTail, clearRest, Book.«clear»]
  simp only [clearEnv, clar_find] at key ⊢
  run_may [c1]
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  rcases Out.Runs.use hy key with ⟨r, t1, rfl, ⟨rfl, mv, -, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t', rfl⟩, -⟩
  rotate_left
  · run_may [State.clearMoved]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  · simp only [bind_abort]
    generalize hz : closeAsContract _ _ _ _ = y
    rcases closeAs_abort book [.ft mia "miamicoin" (burned + b.unowned)] s e t' with ⟨i, hi⟩ | ⟨t'', hi⟩
    · obtain rfl := hz.symm.trans hi; run_may; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    · obtain rfl := hz.symm.trans hi; run_may
  clear hy
  have ft1 : t1.ft mia "miamicoin" book = s.ft mia "miamicoin" book - (burned + b.unowned) := (hft book).trans (ite_eq_left rfl)
  have m1 : t1.moved = [(book, mia, "miamicoin", burned + b.unowned)] := mv.moved
  have m2 : t1.nftMoved = [] := mv.others.1
  have m3 : t1.stxMoved = [] := mv.others.2
  have key := clear_end o d u v s0 (h.moved mv) (by show _ ≤ t1.ft mia "miamicoin" book; rw [ft1]; omega) dev burned bought closed l fill price B par a budget x
  rw [show (t1.addMoved s).map book = s.map book from congrFun mv.map book] at key
  simp only [clearEnv, clar_find] at m1 m2 m3 key
  run_may [m1, m2, m3]
  exact key

/-- The contract that pays the developers. -/
abbrev devPay : Principal := .contract 32153036021279864200481066319758226432430515945472 "ccd015-dev-pay-mia"

/-- `clear` after the fills: it pays the developers and burns the rest. -/
theorem clear_pay (d : Nat) (u v : Principal) (s0 : State) {s : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) (dev burned : Nat)
    (hm : M - A + (burned + b.unowned) + dev ≤ s.ft mia "miamicoin" book) (bought closed : Nat) (l fill price B par : Nat) (a : Found) (budget : Nat) (x : Bool) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩
      (clearEnv dev burned b.unowned bought closed S A (soldValue l fill price A S) (a.value B par) budget x) clearPay s)).May (EndsWith (·.map book = s.map book) s0) := by
  by_cases c1 : 0 < dev
  case neg =>
    rw [clearPay_cut]
    simp only [clearPay, clearTail, clearRest, Book.«clear»]
    have key := clear_burn o d u v s0 h dev burned (by omega) bought closed l fill price B par a budget x
    simp only [clearEnv, clar_find] at key ⊢
    run_may [c1]
    exact key
  have key := transfer_run o (me := book) (d + 4) book book devPay dev s.clearMoved
  rw [clearPay_cut]
  simp only [clearPay, clearTail, clearRest, Book.«clear»]
  simp only [clearEnv, clar_find] at key ⊢
  run_may [c1]
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  rcases Out.Runs.use hy key with ⟨r, t1, rfl, ⟨rfl, mv, hne, -, hft⟩ | ⟨⟨e, rfl⟩, rfl, -⟩⟩ | ⟨⟨e, t', rfl⟩, -⟩
  rotate_left
  · run_may [State.clearMoved]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  · simp only [bind_abort]
    generalize hz : closeAsContract _ _ _ _ = y
    rcases closeAs_abort book [.ft mia "miamicoin" (dev)] s e t' with ⟨i, hi⟩ | ⟨t'', hi⟩
    · obtain rfl := hz.symm.trans hi; run_may; exact .inl ⟨⟨_, rfl⟩, rfl⟩
    · obtain rfl := hz.symm.trans hi; run_may
  clear hy
  have ft1 : t1.ft mia "miamicoin" book = s.ft mia "miamicoin" book - (dev) := (hft book).trans ((ite_eq_right hne).trans (ite_eq_left rfl))
  have m1 : t1.moved = [(book, mia, "miamicoin", dev)] := mv.moved
  have m2 : t1.nftMoved = [] := mv.others.1
  have m3 : t1.stxMoved = [] := mv.others.2
  have key := clear_burn o d u v s0 (h.moved mv) dev burned (by show _ ≤ t1.ft mia "miamicoin" book; rw [ft1]; omega) bought closed l fill price B par a budget x
  rw [show (t1.addMoved s).map book = s.map book from congrFun mv.map book] at key
  simp only [clearEnv, clar_find] at m1 m2 m3 key
  run_may [m1, m2, m3]
  exact key
/-- `clear` after the fills: `A` micro-MIA was bought for `S` uSTX. -/
theorem clear_tail (d : Nat) (u v : Principal) (s0 : State) {s : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) (hm : M + b.unowned ≤ s.ft mia "miamicoin" book) (hA : A ≤ M)
    (l fill price B par : Nat) (a : Found) (budget : Nat) (x : Bool) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩
      [("res", soldValue l fill price A S), ("found", a.value B par), ("budget", .uint budget), ("fueled", .bool x)] clearTail s)).May (EndsWith (·.map book = s.map book) s0) := by
  have k1 := fun a b => min_run o (d + 4) u v a b s
  obtain ⟨n2, h2⟩ := h.rep.epoch
  obtain ⟨n4, h4⟩ := h.rep.bought
  have h9 := h.rep.unowned
  have c1 : min n4 20000000000000 ≤ 20000000000000 := Nat.min_le_right ..
  have c2 : min A (20000000000000 - min n4 20000000000000) ≤ A := Nat.min_le_left ..
  rw [clearTail_cut]
  simp only [clearTail, clearRest, Book.«clear»]
  simp only [clar_find] at h2 h4 h9 k1 ⊢
  run_may [soldValue, h2, h4]
  generalize hy : callN _ _ _ _ _ "min-of" _ _ = y
  obtain rfl := hy.symm.trans (k1 _ _)
  run_may [c1]
  generalize hy : callN _ _ _ _ _ "min-of" _ _ = y
  obtain rfl := hy.symm.trans (k1 _ _)
  generalize min A (20000000000000 - min n4 20000000000000) = dev at *
  by_cases c3 : A - dev + b.unowned ≤ maxUint
  case neg => run_may [c2, h9, c3]
  run_may [c2, h9, c3]
  exact clear_pay o d u v s0 h dev (A - dev) (by omega) n4 n2 l fill price B par a budget x
/-- The fills are in the maps, so a state with the same maps has the same fills. -/
theorem MoreFills.same {p : Nat} {a b b' : Abs} {v v' m m'} (h : MoreFills p a b) (r : Rep v m b) (r' : Rep v' m' b') (e : m' book = m book) : MoreFills p a b' := by
  have : b = { b with pool := b'.pool, fill := b'.fill, pos := b'.pos } := r.unique
    ⟨by rw [← e]; exact r'.pool, by rw [← e]; exact r'.fill, by rw [← e]; exact r'.pos, r.owed, r.spent, r.unowned, r.par, r.paused, r.minDeposit, r.epoch, r.closes, r.bought, r.burned⟩
  have e1 : b'.fill = b.fill := by rw [this]
  have e2 : ∀ q, b'.now q = b.now q := fun q => by unfold Abs.now; rw [this]
  exact ⟨fun q => by rw [e2]; exact h.count q, fun q i hi => by rw [e1]; exact h.old q i hi, fun q i f h1 h2 h3 => h.new q i f h1 (by rw [← e2]; exact h2) (by rw [← e1]; exact h3)⟩
/-- All earlier fills are in `t` as they were in `s`, and new ones paid at most the par of `s`. -/
def AtPar (s t : State) : Prop := ∀ b b', Rep s.var s.map b → Rep t.var t.map b' → MoreFills b.par b b'
theorem AtPar.refl (s : State) : AtPar s s := fun _ _ h h' => h.unique h' ▸ .refl _ _

/-- **`clear` after the vault's call**, from any state for which the property holds. -/
theorem clear_rest (d : Nat) (u v : Principal) (x : Bool) (s0 : State) {s : State} (h : Inv s) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩ [("fueled", .bool x)] clearRest s)).May (EndsWith (AtPar s) s0) := by
  obtain ⟨b, O, M, h, hm⟩ := h
  have k1 := budget_run o (d + 4) u v h.rep
  have k2 := fun budget => level_run o (d + 1) u v h.rep budget
  have k3 := price_run o (d + 3) u v b.par
  obtain ⟨c1, h1⟩ := h.rep.paused
  obtain ⟨n2, h2⟩ := h.rep.epoch
  obtain ⟨n3, h3⟩ := h.rep.closes
  have h6 := h.rep.par
  have a1 := h.owed
  have a2 := h.stx
  rw [clearRest_cut]
  simp only [clearRest, Book.«clear»]
  simp only [clar_find] at h1 h2 h3 h6 k1 k2 k3 ⊢
  run_may
  generalize hy : callN _ _ _ _ _ "get-budget" _ _ = y
  obtain rfl := hy.symm.trans k1
  cases c1
  case true => run_may [h1]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  by_cases c2 : 0 < n2
  case neg => run_may [h1, h2, c2]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  by_cases c3 : n3 ≤ s.burnHeight
  case neg => run_may [h1, h2, h3, c2, c3]; exact .inl ⟨⟨_, rfl⟩, rfl⟩
  run_may [h1, h2, h3, c2, c3]
  generalize hy : callN _ _ _ _ _ "find-level" _ _ = y
  rcases (k2 _).may.use hy with ⟨r, t, rfl, rfl, B, hB, rfl⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
  rotate_left
  · run_may
  · run_may
  have ok := find_ok (B := B) (q := fun p => sellN (b.now p).mia) (price := priceN b.par) pools_desc ((price_pos h.par).imp (fun f p hp => f p (pools_lt p hp)) id)
  generalize find B (fun p => sellN (b.now p).mia) (priceN b.par) pools ⟨0, none, 0, false⟩ = a at ok
  by_cases ha : a.level = none
  · have key := clear_tail o d u v s0 (s := t) (b := b) (O := O) (S := 0) (M := M) (A := 0) ⟨h.rep, h.core, by omega, a2, h.spent, h.par⟩ hm (Nat.zero_le _) 0 0 0 B b.par a (t.stx book - b.owed) x
    obtain ⟨cum, level, fill, done⟩ := a
    dsimp only at ha; subst ha
    simp only [Found.value, soldValue, clar_find] at key ⊢
    run_may
    exact key.imp fun _ _ => EndsWith.imp fun t' e b1 b2 r1 r2 => h.rep.unique r1 ▸ (MoreFills.refl _ b).same h.rep r2 e
  · obtain ⟨l, hl⟩ := Option.ne_none_iff_exists'.1 ha
    obtain ⟨hl1, hl2, hl3⟩ := ok l hl
    have hsum := paid_le (Nat.le_trans hl3 hB)
    have hprice := k3 l
    have fold := fill_fold o (d + 3) u v l a.fill (priceN b.par l) (fun p => sellN (b.now p).mia) pools t b O M 0 0 h.rep h.core pools_desc (fun _ _ => rfl) (fun _ => Nat.le_trans hl2 (sellN_le _))
    have hA : (pools.map (sold (fun p => sellN (b.now p).mia) l a.fill)).sum ≤ M := by
      refine Nat.le_trans ?_ (h.core.mia pools (by decide))
      refine sum_le_sum fun p => ?_
      unfold sold; split
      · exact Nat.zero_le _
      · split
        · rename_i e; rw [e]; exact Nat.le_trans hl2 (sellN_le _)
        · exact sellN_le _
    generalize (pools.map (sold (fun p => sellN (b.now p).mia) l a.fill)).sum = A at *
    generalize (pools.map (paid (fun p => sellN (b.now p).mia) l a.fill (priceN b.par l))).sum = S at *
    obtain ⟨cum, level, fill, done⟩ := a
    dsimp only at hl; subst hl
    have hpools : pools.map Value.uint = [.uint 49, .uint 48, .uint 47, .uint 46, .uint 45, .uint 44, .uint 43, .uint 42, .uint 41, .uint 40, .uint 39, .uint 38, .uint 37,
      .uint 36, .uint 35, .uint 34, .uint 33, .uint 32, .uint 31, .uint 30, .uint 29, .uint 28, .uint 27, .uint 26, .uint 25, .uint 24, .uint 23, .uint 22, .uint 21, .uint 20,
      .uint 19, .uint 18, .uint 17, .uint 16, .uint 15, .uint 14, .uint 13, .uint 12, .uint 11, .uint 10, .uint 9, .uint 8, .uint 7, .uint 6, .uint 5, .uint 4, .uint 3, .uint 2,
      .uint 1, .uint 0] := rfl
    rw [hpools] at fold
    simp only [Found.value, soldValue, clar_find] at fold ⊢
    run_may [h6]
    generalize hy : callN _ _ _ _ _ "price-at" _ _ = y
    rcases (hprice _).may.use hy with ⟨r, t, rfl, rfl, rfl⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
    rotate_left
    · run_may
    · run_may
    run_may [↓stopFold]
    generalize hy : foldVals _ _ _ _ _ _ = y
    rcases fold.may.use hy with ⟨r, t1, rfl, b', rfl, hr, hc, e1, ⟨e2, -⟩, e3, e4, e5, e6, more⟩ | ⟨e, t, rfl⟩ | ⟨w, rfl⟩
    rotate_left
    · run_may
    · run_may
    run_may
    have hS : O + S ≤ t.stx book := by
      show _ ≤ t.stx (Principal.contract 32153036021279864200481066319758226432430515945472 "ccd015-redemption-book-mia-stx")
      simp only [clar_find] at a2; omega
    have key := clear_tail o d u v s0 (s := t1) (b := b') (O := O) (S := S) (M := M) (A := A) ⟨hr, hc, by rw [e3]; exact a1, by rw [e1]; exact hS, by rw [e3, e4]; exact h.spent, by rw [e6]; exact h.par⟩
      (by rw [e5, e2]; exact hm) hA l fill (priceN b.par l) B b.par ⟨cum, some l, fill, done⟩ (t.stx book - b.owed) x
    simp only [Found.value, soldValue, clar_find] at key
    simp only [Nat.zero_add]
    exact key.imp fun _ _ => EndsWith.imp fun t' e b1 b2 r1 r2 => h.rep.unique r1 ▸ (more.mono (priceN_le _ _)).same hr r2 e
end Ccd015
