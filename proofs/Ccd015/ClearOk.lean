import Ccd015.ClearCall
import Ccd015.Leave

/-!
# Nobody can stop a clear

Once the window is over and the book isn't paused, `clear` succeeds, whatever the sellers did: no pool, position or amount can make it fail. This file has the part after the call to the vault.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- The first 20 million MIA that the book buys are the developers'. -/
abbrev CAP : Nat := 20000000000000

/-- A clear that worked: it returned `ok`, and the next window is open. The developers, who had `D`, got MIA until the first 20 million of all that was bought are theirs; `B` was bought before. -/
def Cleared (closed B D : Nat) (r : Value) (t : State) : Prop :=
  (∃ v, r = .ok v) ∧ t.var book "epoch" = some (.uint (closed + 1)) ∧ t.var book "closes-at" = some (.uint (t.burnHeight + 1008)) ∧
    ∃ n, B ≤ n ∧ t.var book "total-bought-mia" = some (.uint n) ∧ t.ft mia "miamicoin" devPay + min B CAP = D + min n CAP

/-- The book's counters and the clock are far from the largest `uint`. -/
structure Counters (s : State) (b : Abs) : Prop where
  spent : b.spent ≤ 10 ^ 38
  bought : ∀ n, s.var book "total-bought-mia" = some (.uint n) → n ≤ 10 ^ 38
  burned : ∀ n, s.var book "total-unowned-burned" = some (.uint n) → n ≤ 10 ^ 38
  epoch : ∀ n, s.var book "epoch" = some (.uint n) → n ≤ 10 ^ 38
  clock : s.burnHeight ≤ 10 ^ 38

theorem big : 10 ^ 38 + 10 ^ 19 + 10 ^ 19 ≤ maxUint := by decide

theorem clear_end_ok (d : Nat) (u v : Principal) (s0 : State) {s : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) (hc : Counters s b) (hA : A ≤ 10 ^ 19) (hS : S ≤ 10 ^ 19)
    (hU : b.unowned ≤ 10 ^ 19) {bought closed : Nat} (h2 : bought ≤ 10 ^ 38) (h4 : closed ≤ 10 ^ 38) (dev burned l fill price B par : Nat) (a : Found) (budget : Nat) (x : Bool) (next : Nat) (es : Value) {D : Nat}
    (hcap : s.ft mia "miamicoin" devPay + min bought CAP = D + min (bought + A) CAP) (hnext : next = s.burnHeight + 1008) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩
      (clearEnv dev burned b.unowned bought closed S A (soldValue l fill price A S) (a.value B par) budget x next es) clearEnd s)).Runs True (Cleared closed bought D) := by
  subst hnext
  obtain ⟨n5, h5⟩ := h.rep.burned
  have b5 := hc.burned _ h5
  have big := big
  have q1 := h.spent
  have q2 := hc.spent
  have h7 := h.rep.owed
  have h8 := h.rep.spent
  have c2 : n5 + b.unowned ≤ maxUint := by omega
  have c3 : b.owed + S ≤ maxUint := by omega
  have c4 : bought + A ≤ maxUint := by omega
  have c5 : b.spent + S ≤ maxUint := by omega
  have c6 : closed + 1 ≤ maxUint := by omega
  simp only [clearEnd, clearBurn, clearPay, clearTail, clearRest, Book.«clear», clearEnv, Found.value, soldValue, clar_find] at *
  by_cases c1 : 0 < b.unowned
  all_goals
    run_step [c1, c2, h5, h7, h8, c3, c4, c5, c6]
    refine ⟨⟨_, rfl⟩, ?_, ?_, bought + A, Nat.le_add_right .., ?_, hcap⟩ <;> simp [State.setVar, State.log, clar_find]

theorem Counters.congr {s t : State} {b : Abs} (h : Counters s b) (hv : t.var = s.var) (hb : t.burnHeight = s.burnHeight) : Counters t b :=
  ⟨h.spent, by rw [hv]; exact h.bought, by rw [hv]; exact h.burned, by rw [hv]; exact h.epoch, by rw [hb]; exact h.clock⟩

theorem not_much {s : State} {q : Principal} {a : Nat} (h : a ≤ maxUint) : tooMuchMoved s.clearMoved q mia "miamicoin" a = false := by
  simp [tooMuchMoved, State.clearMoved, movedTotal]; exact h

theorem clear_burn_ok (d : Nat) (u v : Principal) (s0 : State) {s : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) (hc : Counters s b) (hA : A ≤ 10 ^ 19) (hS : S ≤ 10 ^ 19)
    (hU : b.unowned ≤ 10 ^ 19) {bought closed : Nat} (h2 : bought ≤ 10 ^ 38) (h4 : closed ≤ 10 ^ 38) (dev burned : Nat) (hm : burned + b.unowned ≤ s.ft mia "miamicoin" book)
    (hs : s.ft mia "miamicoin" book ≤ s.supply mia "miamicoin") (hs' : s.supply mia "miamicoin" ≤ maxUint) (l fill price B par : Nat) (a : Found) (budget : Nat) (x : Bool) (next : Nat) (es : Value) {D : Nat}
    (hcap : s.ft mia "miamicoin" devPay + min bought CAP = D + min (bought + A) CAP) (hnext : next = s.burnHeight + 1008) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩
      (clearEnv dev burned b.unowned bought closed S A (soldValue l fill price A S) (a.value B par) budget x next es) clearBurn s)).Runs True (Cleared closed bought D) := by
  by_cases c1 : 0 < burned + b.unowned
  case neg =>
    rw [clearBurn_cut]
    simp only [clearBurn, clearPay, clearTail, clearRest, Book.«clear»]
    have key := clear_end_ok o d u v s0 h hc hA hS hU h2 h4 dev burned l fill price B par a budget x next es hcap hnext
    simp only [clearEnv, clar_find] at key ⊢
    run_step [c1]
    exact key
  obtain ⟨r, t1, key, ⟨rfl, mv, -, hft⟩ | ⟨-, -, hn⟩⟩ := (burn_run o (d + 4) book book (burned + b.unowned) s.clearMoved).must ⟨Nat.le_trans hm hs, not_much (by omega)⟩
  case inr => exact absurd ⟨by omega, hm⟩ hn
  have only := changes_only (w := world) (p := mia) (f := "burn") (cells := [.ft mia "miamicoin", .supply mia "miamicoin"]) (by decide +kernel) o (d + 4 + 1) ⟨book, book, book⟩
    [.uint (burned + b.unowned), .principal book] s.clearMoved
  rw [key] at only
  have m1 : t1.moved = [(book, mia, "miamicoin", burned + b.unowned)] := mv.moved
  have m2 : t1.nftMoved = [] := mv.others.1
  have m3 : t1.stxMoved = [] := mv.others.2
  have next := clear_end_ok o d u v s0 (h.moved mv) (hc.congr (t := t1.addMoved s) mv.var only.block.2.2.1) hA hS hU h2 h4 dev burned l fill price B par a budget x next es (D := D)
    (by rw [show (t1.addMoved s).ft mia "miamicoin" devPay = s.ft mia "miamicoin" devPay from (hft devPay).trans (ite_eq_right (by simp [book, Book.contract, devPay]))]; exact hcap)
    (hnext.trans (congrArg (· + 1008) only.block.2.2.1.symm))
  rw [clearBurn_cut]
  simp only [clearBurn, clearPay, clearTail, clearRest, Book.«clear»]
  simp only [clearEnv, clar_find] at m1 m2 m3 key next ⊢
  run_step [c1]
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  obtain rfl := hy.symm.trans key
  run_step [m1, m2, m3]
  exact next

theorem clear_pay_ok (d : Nat) (u v : Principal) (s0 : State) {s : State} {b : Abs} {O S M A : Nat} (h : Sold s b O S M A) (hc : Counters s b) (hA : A ≤ 10 ^ 19) (hS : S ≤ 10 ^ 19)
    (hU : b.unowned ≤ 10 ^ 19) {bought closed : Nat} (h2 : bought ≤ 10 ^ 38) (h4 : closed ≤ 10 ^ 38) (dev burned : Nat) (hm : burned + b.unowned + dev ≤ s.ft mia "miamicoin" book)
    (hs : s.ft mia "miamicoin" book + s.ft mia "miamicoin" devPay ≤ s.supply mia "miamicoin") (hs' : s.supply mia "miamicoin" ≤ maxUint) (l fill price B par : Nat) (a : Found) (budget : Nat) (x : Bool) (next : Nat) (es : Value) {D : Nat}
    (hcap : s.ft mia "miamicoin" devPay + dev + min bought CAP = D + min (bought + A) CAP) (hnext : next = s.burnHeight + 1008) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩
      (clearEnv dev burned b.unowned bought closed S A (soldValue l fill price A S) (a.value B par) budget x next es) clearPay s)).Runs True (Cleared closed bought D) := by
  by_cases c1 : 0 < dev
  case neg =>
    rw [clearPay_cut]
    simp only [clearPay, clearTail, clearRest, Book.«clear»]
    have key := clear_burn_ok o d u v s0 h hc hA hS hU h2 h4 dev burned (by omega) (by omega) hs' l fill price B par a budget x next es (D := D) (by omega) hnext
    simp only [clearEnv, clar_find] at key ⊢
    run_step [c1]
    exact key
  have hne : book ≠ devPay := by simp [book, Book.contract, devPay]
  obtain ⟨r, t1, key, ⟨rfl, mv, -, -, hft⟩ | ⟨-, -, hn⟩⟩ := (transfer_run o (me := book) (d + 4) book book devPay dev s.clearMoved).must ⟨by show s.ft mia "miamicoin" devPay + dev ≤ _; omega, not_much (by omega)⟩
  case inr => exact absurd ⟨by omega, hne, by show _ ≤ s.ft mia "miamicoin" book; omega⟩ hn
  have only := changes_only (w := world) (p := mia) (f := "transfer") (cells := [.ft mia "miamicoin"]) (by decide +kernel) o (d + 4 + 1) ⟨book, book, book⟩
    [.uint dev, .principal book, .principal devPay, .none] s.clearMoved
  rw [key] at only
  have m1 : t1.moved = [(book, mia, "miamicoin", dev)] := mv.moved
  have m2 : t1.nftMoved = [] := mv.others.1
  have m3 : t1.stxMoved = [] := mv.others.2
  have ft1 : t1.ft mia "miamicoin" book = s.ft mia "miamicoin" book - dev := (hft book).trans ((ite_eq_right hne).trans (ite_eq_left rfl))
  have sup : t1.supply mia "miamicoin" = s.supply mia "miamicoin" := only.supply _ _ (by simp)
  have next := clear_burn_ok o d u v s0 (h.moved mv) (hc.congr (t := t1.addMoved s) mv.var only.block.2.2.1) hA hS hU h2 h4 dev burned (by show _ ≤ t1.ft mia "miamicoin" book; rw [ft1]; omega)
    (by show t1.ft mia "miamicoin" book ≤ t1.supply mia "miamicoin"; rw [ft1, sup]; omega) (by show t1.supply mia "miamicoin" ≤ _; rw [sup]; exact hs') l fill price B par a budget x next es (D := D)
    (by rw [show (t1.addMoved s).ft mia "miamicoin" devPay = s.ft mia "miamicoin" devPay + dev from (hft devPay).trans (ite_eq_left rfl)]; exact hcap)
    (hnext.trans (congrArg (· + 1008) only.block.2.2.1.symm))
  rw [clearPay_cut]
  simp only [clearPay, clearTail, clearRest, Book.«clear»]
  simp only [clearEnv, clar_find] at m1 m2 m3 key next ⊢
  run_step [c1]
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  obtain rfl := hy.symm.trans key
  run_step [m1, m2, m3]
  exact next

/-- `Cleared`, seen from the state `s` before. -/
def ClearedFrom (closed : Nat) (s : State) (r : Value) (t : State) : Prop :=
  ∃ B, s.var book "total-bought-mia" = some (.uint B) ∧ Cleared closed B (s.ft mia "miamicoin" devPay) r t

theorem clear_tail_ok (d : Nat) (u v : Principal) (s0 : State) {s : State} {b : Abs} {O S M A n : Nat} (h : Sold s b O S M A) (hc : Counters s b) (hA : A ≤ 10 ^ 19) (hS : S ≤ 10 ^ 19)
    (hU : b.unowned ≤ 10 ^ 19) (hn : s.var book "epoch" = some (.uint n)) (hm : A + b.unowned ≤ s.ft mia "miamicoin" book)
    (hs : s.ft mia "miamicoin" book + s.ft mia "miamicoin" devPay ≤ s.supply mia "miamicoin") (hs' : s.supply mia "miamicoin" ≤ maxUint) (l fill price B par : Nat) (a : Found) (budget : Nat) (x : Bool) (es : Value) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩
      [("res", soldValue l fill price A S), ("found", a.value B par), ("entries", es), ("closed", .uint n), ("budget", .uint budget), ("fueled", .bool x)] clearTail s)).Runs True (ClearedFrom n s) := by
  have k1 := fun a b => min_run o (d + 4) u v a b s
  obtain ⟨n4, h4⟩ := h.rep.bought
  have b2 := hc.epoch _ hn
  have b4 := hc.bought _ h4
  have h9 := h.rep.unowned
  have c1 : min n4 20000000000000 ≤ 20000000000000 := Nat.min_le_right ..
  have c2 : min A (20000000000000 - min n4 20000000000000) ≤ A := Nat.min_le_left ..
  have big := big
  rw [clearTail_cut]
  simp only [clearTail, clearRest, Book.«clear»]
  have next := fun dev (hd : dev ≤ A) (hv : s.ft mia "miamicoin" devPay + dev + min n4 CAP = s.ft mia "miamicoin" devPay + min (n4 + A) CAP) =>
    (clear_pay_ok o d u v s0 h hc hA hS hU b4 b2 dev (A - dev) (by omega) hs hs' l fill price B par a budget x _ es hv rfl).imp id fun r t k => (⟨n4, h4, k⟩ : ClearedFrom n s r t)
  have cut : s.ft mia "miamicoin" devPay + min A (20000000000000 - min n4 20000000000000) + min n4 CAP = s.ft mia "miamicoin" devPay + min (n4 + A) CAP := by unfold CAP; omega
  have c4 : s.burnHeight + 1008 ≤ maxUint := by have := hc.clock; omega
  simp only [clar_find] at h4 h9 k1 ⊢
  run_step [soldValue, h4, c4]
  generalize hy : callN _ _ _ _ _ "min-of" _ _ = y
  obtain rfl := hy.symm.trans (k1 _ _)
  run_step [c1]
  generalize hy : callN _ _ _ _ _ "min-of" _ _ = y
  obtain rfl := hy.symm.trans (k1 _ _)
  generalize min A (20000000000000 - min n4 20000000000000) = dev at *
  have c3 : A - dev + b.unowned ≤ maxUint := by omega
  run_step [c2, h9, c3]
  exact next dev c2 cut

/-- No number that `clear` works with is near the largest `uint`. 10^19 micro units are 10 trillion MIA or STX, far more than there are. -/
structure Sizes (s : State) (b : Abs) : Prop extends Counters s b where
  par : b.par ≤ 10 ^ 19
  fills : ∀ p, (b.now p).fills ≤ 10 ^ 38
  mia : s.supply mia "miamicoin" ≤ 10 ^ 19
  stx : s.stxSupply ≤ 10 ^ 19

/-- The book isn't paused, an epoch has started, and its window is over. -/
structure Due (s : State) (n : Nat) : Prop where
  paused : s.var book "paused" = some (.bool false)
  epoch : s.var book "epoch" = some (.uint n)
  started : 0 < n
  over : ∃ m, s.var book "closes-at" = some (.uint m) ∧ m ≤ s.burnHeight

theorem one_of_sum {f : Nat → Nat} {p : Nat} : ∀ {l : List Nat}, p ∈ l → f p ≤ (l.map f).sum
  | a :: l, h => by
    simp only [List.map_cons, List.sum_cons]
    rcases List.mem_cons.1 h with rfl | h
    · exact Nat.le_add_right ..
    · exact Nat.le_trans (one_of_sum h) (Nat.le_add_left ..)

/-- **`clear` after the vault's call always works** if it is due. -/
theorem clear_rest_ok (d : Nat) (u v : Principal) (x : Bool) (s0 : State) {s : State} {b : Abs} {O M n : Nat} (h : Good s b O 0 M) (hm : M + b.unowned ≤ s.ft mia "miamicoin" book)
    (hb : Balanced s) (hz : Sizes s b) (due : Due s n) :
    (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩ [("fueled", .bool x)] clearRest s)).Runs True (ClearedFrom n s) := by
  have k1 := budget_run o (d + 4) u v h.rep
  have h1 := due.paused
  have h2 := due.epoch
  obtain ⟨n3, h3, c3⟩ := due.over
  have c2 := due.started
  have k4 := entries_run o (d + 3) u v h.rep pools
  have a1 := h.owed
  have a2 := h.stx
  have hne : book ≠ devPay := by simp [book, Book.contract, devPay]
  have two := hb.two mia "miamicoin" hne
  have stx := Nat.le_trans (hb.stx.one book) hz.stx
  have sup := hz.mia
  have big := big
  have mul : ∀ {m n : Nat}, m ≤ 10 ^ 19 → n ≤ 10 ^ 19 → m * n ≤ maxUint := fun h1 h2 => Nat.le_trans (Nat.mul_le_mul h1 h2) (by decide)
  have hsum : (pools.map fun p => sellN (b.now p).mia).sum ≤ M := Nat.le_trans (sum_le_sum fun p => sellN_le _) (h.core.mia pools (by decide))
  obtain ⟨r, t, k2, rfl, B, hB, rfl⟩ := (level_run o (d + 1) u v h.rep (s.stx book - b.owed)).must
    ⟨Nat.le_trans (Nat.mul_le_mul (show _ ≤ 10 ^ 19 by omega) (show 100000000 ≤ 10 ^ 19 by decide)) (by decide),
      Nat.le_trans (Nat.mul_le_mul hz.par (show 10000 ≤ 10 ^ 19 by decide)) (by decide), 10 ^ 19, by omega, by decide, mul (Nat.le_refl _) hz.par⟩
  rw [clearRest_cut]
  simp only [clearRest, Book.«clear»]
  have ok := find_ok (B := B) (q := fun p => sellN (b.now p).mia) (price := priceN b.par) pools_desc ((price_pos h.par).imp (fun f p hp => f p (pools_lt p hp)) id)
  generalize find B (fun p => sellN (b.now p).mia) (priceN b.par) pools ⟨0, none, 0, false⟩ = a at ok k2
  have k2' := k2
  simp only [clar_find] at h1 h3 k1 k2 k4 ⊢
  have h2' := h2
  simp only [clar_find] at h2'
  run_step
  generalize hy : callN _ _ _ _ _ "get-budget" _ _ = y
  obtain rfl := hy.symm.trans k1
  run_step [h1, h2', h3, c2, c3, ↓stopMap]
  generalize hy : mapVals _ _ _ _ _ = y
  obtain rfl := hy.symm.trans k4
  run_step
  generalize hy : callN _ _ _ _ _ "find-level" _ _ = y
  obtain rfl := hy.symm.trans k2
  clear k2 k2'
  by_cases ha : a.level = none
  · have key := clear_tail_ok o d u v s0 (s := t) (b := b) (O := O) (S := 0) (M := M) (A := 0) ⟨h.rep, h.core, by omega, a2, h.spent, h.par⟩ hz.toCounters (Nat.zero_le _) (Nat.zero_le _) (by omega) h2
      (by omega) two (by omega) 0 0 0 B b.par a (t.stx book - b.owed) x (.list (pools.map (entry b)))
    obtain ⟨cum, level, fill, done⟩ := a
    dsimp only at ha; subst ha
    simp only [Found.value, soldValue, clar_find] at key ⊢
    run_step
    exact key
  · obtain ⟨l, hl⟩ := Option.ne_none_iff_exists'.1 ha
    obtain ⟨hl1, hl2, hl3⟩ := ok l hl
    have hpaid := paid_le (Nat.le_trans hl3 hB)
    obtain ⟨r, t', hprice, rfl, rfl⟩ := (price_run o (d + 4) u v b.par l t).must (Nat.le_trans (Nat.mul_le_mul hz.par (show 10000 ≤ 10 ^ 19 by decide)) (by decide))
    have fold := fill_fold o (d + 3) u v l a.fill (priceN b.par l) (fun p => sellN (b.now p).mia) pools t' b O M 0 0 h.rep h.core pools_desc (fun _ _ => rfl) (fun _ => Nat.le_trans hl2 (sellN_le _))
    have hle : ∀ p, sold (fun p => sellN (b.now p).mia) l a.fill p ≤ (b.now p).mia := fun p => by
      unfold sold; split
      · exact Nat.zero_le _
      · split
        · rename_i e; rw [e]; exact Nat.le_trans hl2 (sellN_le _)
        · exact sellN_le _
    have hA : (pools.map (sold (fun p => sellN (b.now p).mia) l a.fill)).sum ≤ M := Nat.le_trans (sum_le_sum hle) (h.core.mia pools (by decide))
    have hone : ∀ p, (b.now p).mia ≤ M ∧ (b.now p).owed ≤ O := fun p => ⟨h.core.mia.one p, h.core.owed.one p⟩
    have hpart : ∀ p ∈ pools, paid (fun p => sellN (b.now p).mia) l a.fill (priceN b.par l) p ≤ 10 ^ 19 := fun p hp =>
      Nat.le_trans (one_of_sum hp) (by omega)
    obtain ⟨r, t1, fold, b', rfl, hr, hc, e1, ⟨e2, f1, f2, f3⟩, e3, e4, e5, e6, -⟩ := fold.must
      ⟨fun p hp => ⟨mul (Nat.le_trans (hle p) (by have := (hone p).1; omega)) (Nat.le_trans (priceN_le _ _) hz.par), by have := hz.fills p; omega, by have := (hone p).2; have := hpart p hp; omega⟩,
        by omega, by omega⟩
    clear hpart hle hone
    generalize (pools.map (sold (fun p => sellN (b.now p).mia) l a.fill)).sum = A at *
    generalize (pools.map (paid (fun p => sellN (b.now p).mia) l a.fill (priceN b.par l))).sum = S at *
    obtain ⟨cum, level, fill, done⟩ := a
    dsimp only at hl; subst hl
    have same : ∀ r t, ClearedFrom n t1 r t → ClearedFrom n t' r t := fun r t ⟨B, h1, h2⟩ => ⟨B, by rw [← f1]; exact h1, by rw [← e2]; exact h2⟩
    have key := clear_tail_ok o d u v s0 (s := t1) (b := b') (O := O) (S := S) (M := M) (A := A) (n := n)
      ⟨hr, hc, by rw [e3]; exact a1, by rw [e1]; omega, by rw [e3, e4]; exact h.spent, by rw [e6]; exact h.par⟩
      ⟨by rw [e4]; exact hz.spent, by rw [f1]; exact hz.bought, by rw [f1]; exact hz.burned, by rw [f1]; exact hz.epoch, by rw [f2]; exact hz.clock⟩
      (by omega) (by omega) (by rw [e5]; omega) (by rw [f1]; exact h2) (by rw [e5, e2]; omega) (by rw [e2, f3]; exact two) (by rw [f3]; omega) l fill (priceN b.par l) B b.par ⟨cum, some l, fill, done⟩ (t'.stx book - b.owed) x (.list (pools.map (entry b)))
    simp only [Found.value, soldValue, Nat.zero_add, clar_find] at fold hprice key ⊢
    run_step
    generalize hy : callN _ _ _ _ _ "price-at" _ _ = y
    obtain rfl := hy.symm.trans hprice
    run_step [↓stopFold]
    generalize hy : foldVals _ _ _ _ _ _ = y
    obtain rfl := hy.symm.trans fold
    run_step
    exact key.imp id same

/-- What the book makes of an answer, with the rest of `clear` as an unknown `g`. -/
theorem vault_answered {P : Out Value → Prop} {y : Out Value} {s t : State} {r : Value} {g : Value → State → Out Value} (hy : y = .ok r t) (hr : (∃ v, r = .ok v) ∨ ∃ v, r = .err v)
    (go : ∀ x : Bool, P (closeCall .pub s (g (.bool x) t))) :
    P (closeCall .pub s ((y.bind fun v s => match v with | .ok _ => .ok (.bool true) s | .err _ => .ok (.bool false) s | _ => .stuck (.illTyped "match")).bind g)) := by
  subst hy
  rcases hr with ⟨v, rfl⟩ | ⟨v, rfl⟩
  · exact go true
  · exact go false

/-- **`clear` works if it is due, whatever the vault answers**, `ok` or an error. The only thing that could stop it is an abort inside the vault's `fuel-fair-book`. -/
theorem clear_answered (d : Nat) (u : Principal) {s t : State} {b : Abs} {O M n : Nat} {r : Value} (hv : callN (world ++ o) (d + 5) true ⟨u, u, book⟩
      (.contract 32153036021279864200481066319758226432430515945472 "ccd016-swap-vault-mia-v2") "fuel-fair-book" [] s = .ok r t) (hr : (∃ v, r = .ok v) ∨ ∃ v, r = .err v)
    (h : Good t b O 0 M) (hm : M + b.unowned ≤ t.ft mia "miamicoin" book) (hb : Balanced t) (hz : Sizes t b) (due : Due t n) :
    ∃ v t', transact (world ++ o) (d + 6) u book "clear" [] s = .ok (.ok v) t' ∧ ClearedFrom n t (.ok v) t' := by
  have hf := world.found.Book.«clear» o
  rw [transact_eq o _ _ _ _ _ hf rfl, callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hf.symm.trans h'; simp [Book.«clear»], call0 (p := book) hf rfl rfl rfl clear_body]
  simp only [eval, evalArgs, bind_ok]
  have go : ∀ x : Bool, ∃ v t', closeCall .pub s (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, u, book⟩ [("fueled", .bool x)] clearRest t) = .ok (.ok v) t' ∧ ClearedFrom n t (.ok v) t' := fun x => by
    obtain ⟨r, t', e, h1⟩ := (clear_rest_ok o d u u x s h hm hb hz due).must trivial
    obtain ⟨B, h2, ⟨w, rfl⟩, h3⟩ := h1
    exact ⟨w, t', e, B, h2, ⟨w, rfl⟩, h3⟩
  exact vault_answered (P := fun z => ∃ v t', z = .ok (.ok v) t' ∧ ClearedFrom n t (.ok v) t') hv hr go
end Ccd015
