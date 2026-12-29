import Ccd015.Admin
import Ccd015.Level

/-! # `clear` -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

/-- `price-at` and `sellable`. -/
def priceN (par p : Nat) : Nat := if p < 50 then par * (10000 - p * 100) / 10000 else 0
def sellN (m : Nat) : Nat := if m < 1000000 then 0 else m
theorem sellN_le (m : Nat) : sellN m ≤ m := by unfold sellN; split <;> omega

/-- With a par of 2 or more, every pool has a price. -/
theorem price_pos {par : Nat} (h : par ≠ 1) : (∀ p < 50, 0 < priceN par p) ∨ ∀ p, priceN par p = 0 := by
  by_cases h0 : par = 0
  · exact .inr fun p => by unfold priceN; split <;> simp [h0]
  · refine .inl fun p hp => ?_
    rw [priceN, ite_eq_left hp]
    refine Nat.div_pos ?_ (by omega)
    have : 2 * 5000 ≤ par * (10000 - p * 100) := Nat.mul_le_mul (by omega) (by omega)
    omega

variable (o : World)

theorem price_run (d : Nat) (u v : Principal) (par p : Nat) (s : State) :
    (callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "price-at" [.uint par, .uint p] s).Runs (par * 10000 ≤ maxUint) fun r s' => s' = s ∧ r = .uint (priceN par p) := by
  simp only [clar_find]
  by_cases c : p < 50
  case neg => run_step [c]; simp [priceN, c]
  by_cases c2 : p * 100 ≤ maxUint
  case neg => exact absurd (show p * 100 ≤ maxUint by simp only [maxUint]; omega) c2
  by_cases c3 : p * 100 ≤ 10000
  case neg => omega
  by_cases c4 : par * (10000 - p * 100) ≤ maxUint
  case neg => run_step [c, c2, c3, c4]; exact fun h => c4 (Nat.le_trans (Nat.mul_le_mul_left par (Nat.sub_le ..)) h)
  run_step [c, c2, c3, c4]
  simp [priceN, c]

/-- What `find-level` carries from pool to pool. -/
def Found.value (B par : Nat) (a : Found) : Value :=
  .tuple [("budget-scaled", .uint B), ("cum", .uint a.cum), ("done", .bool a.done), ("fill", .uint a.fill),
    ("level", match a.level with | none => .none | some l => .some (.uint l)), ("par", .uint par)]

clar_stop "ccd015-redemption-book-mia-stx.price-at"

theorem state_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (p : Nat) :
    callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "get-pool-state" [.uint p] s = .ok (b.now p).value s := by
  have hm := h.now p
  simp only [clar_find] at *
  rcases hm with ⟨h1, h2⟩ | h1
  · run_step [h1]; rw [h2]; rfl
  · run_step [h1]

clar_stop "ccd015-redemption-book-mia-stx.get-pool-state"

/-- What `clear` reads of the pool `p`, once for both walks: its number and its state. -/
def entry (b : Abs) (p : Nat) : Value := .tuple [("pool", .uint p), ("state", (b.now p).value)]

theorem entry_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (p : Nat) :
    callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "get-pool-entry" [.uint p] s = .ok (entry b p) s := by
  have key := state_run o d u v h p
  simp only [clar_find] at *
  run_step
  generalize hy : callN _ _ _ _ _ _ _ _ = y
  obtain rfl := hy.symm.trans key
  run_step [entry]

theorem entries_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) : ∀ ps : List Nat,
    mapVals (callN (world ++ o) (d + 2)) ⟨u, v, book⟩ "get-pool-entry" (ps.map fun p => [.uint p]) s = .ok (ps.map (entry b)) s
  | [] => rfl
  | p :: ps => by simp only [List.map_cons, mapVals, entry_run o d u v h p, entries_run d u v h ps, bind_ok]

theorem sellable_run (d : Nat) (u v : Principal) (m : Nat) (s : State) :
    callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "sellable" [.uint m] s = .ok (.uint (sellN m)) s := by
  simp only [clar_find]
  by_cases c : m < 1000000 <;> run_step [c, sellN]

clar_stop "ccd015-redemption-book-mia-stx.get-pool-entry" "ccd015-redemption-book-mia-stx.sellable"

theorem find_step (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (B par p : Nat) (a : Found) :
    (callN (world ++ o) (d + 3) false ⟨u, v, book⟩ book "find-step" [entry b p, a.value B par] s).Runs
      (par * 10000 ≤ maxUint ∧ a.cum + sellN (b.now p).mia ≤ maxUint ∧ (a.cum + sellN (b.now p).mia) * priceN par p ≤ maxUint)
      fun r s' => s' = s ∧ r = (a.step B (sellN (b.now p).mia) (priceN par p) p).value B par := by
  have k2 := fun s => sellable_run o (d + 1) u v (b.now p).mia s
  have k3 := price_run o (d + 1) u v par p s
  generalize hq : sellN (b.now p).mia = q at *
  generalize hw : priceN par p = w at *
  obtain ⟨cum, level, fill, done⟩ := a
  simp only [Found.value, entry, Pool.value, clar_find] at *
  generalize hv : (match level with | none => Value.none | some l => Value.some (.uint l)) = lv
  have ht : Shape.uint.opt.holds lv = true := by subst hv; cases level <;> rfl
  run_step [ht]
  generalize hy : callN _ _ _ _ _ "sellable" _ _ = y
  obtain rfl := hy.symm.trans (k2 _)
  run_step
  generalize hy : callN _ _ _ _ _ "price-at" _ _ = y
  rcases Out.Runs.use hy k3 with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, hn⟩
  case inr => run_step; exact fun h => hn h.1
  cases done
  case true => run_step; simp [Found.step, hv]
  by_cases c1 : q = 0
  · run_step [c1]; simp [Found.step, c1, hv]
  by_cases c2 : w = 0
  · run_step [c1, c2]; simp [Found.step, c2, hv]
  by_cases c3 : cum + q ≤ maxUint
  case neg => run_step [c1, c2, c3]; exact fun h => c3 h.2.1
  by_cases c4 : (cum + q) * w ≤ maxUint
  case neg => run_step [c1, c2, c3, c4]; exact fun h => c4 h.2.2
  by_cases c5 : (cum + q) * w ≤ B
  · run_step [c1, c2, c3, c4, c5]
    simp [Found.step, c1, c2, c5]
  by_cases c6 : cum < B / w
  · run_step [c1, c2, c3, c4, c5, c6, Nat.le_of_lt c6]
    simp [Found.step, c1, c2, c5, c6]
  · run_step [c1, c2, c3, c4, c5, c6]
    simp [Found.step, c1, c2, c5, c6, hv]

/-- The list `POOLS_CHEAPEST_FIRST`. -/
def pools : List Nat := (List.range 50).reverse
theorem pools_desc : pools.Pairwise fun x y => y < x := by decide
theorem pools_lt : ∀ p ∈ pools, p < 50 := by decide

clar_stop "ccd015-redemption-book-mia-stx.find-step"

theorem priceN_le (par p : Nat) : priceN par p ≤ par := by
  unfold priceN; split
  · exact Nat.div_le_of_le_mul (by rw [Nat.mul_comm 10000]; exact Nat.mul_le_mul_left _ (Nat.sub_le ..))
  · exact Nat.zero_le _

theorem step_cum (B q price p : Nat) (a : Found) : (a.step B q price p).cum ≤ a.cum + q := by
  unfold Found.step
  split
  · exact Nat.le_add_right ..
  · rename_i c
    split
    · exact Nat.le_refl _
    · rename_i c2
      split
      · exact Nat.le_of_lt ((Nat.div_lt_iff_lt_mul (by omega)).2 (Nat.not_le.1 c2))
      · exact Nat.le_add_right ..

/-- No step of `find-level` over the pools `ps` comes near the largest `uint`. -/
def FindFits (b : Abs) (par cum : Nat) (ps : List Nat) : Prop :=
  par * 10000 ≤ maxUint ∧ ∃ N, cum + (ps.map fun p => sellN (b.now p).mia).sum ≤ N ∧ N ≤ maxUint ∧ N * par ≤ maxUint

theorem find_fold (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (B par : Nat) : ∀ (ps : List Nat) (a : Found),
    (foldVals (callN (world ++ o) (d + 3)) ⟨u, v, book⟩ "find-step" (ps.map (entry b)) (a.value B par) s).Runs (FindFits b par a.cum ps)
      fun r s' => s' = s ∧ r = (find B (fun p => sellN (b.now p).mia) (priceN par) ps a).value B par
  | [], a => ⟨rfl, rfl⟩
  | p :: ps, a => by
    simp only [List.map_cons, foldVals]
    generalize hy : callN _ _ _ _ _ _ _ _ = y
    rcases Out.Runs.use hy (find_step o d u v h B par p a) with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, hn⟩
    · simp only [bind_ok]
      refine (find_fold d u v h B par ps _).imp ?_ fun _ _ h => h
      rintro ⟨h1, N, h2, h3⟩
      have := step_cum B (sellN (b.now p).mia) (priceN par p) p a
      simp only [List.map_cons, List.sum_cons] at h2
      exact ⟨h1, N, by omega, h3⟩
    · rintro ⟨h1, N, h2, h3, h4⟩
      simp only [List.map_cons, List.sum_cons] at h2
      exact hn ⟨h1, by omega, Nat.le_trans (Nat.mul_le_mul (by omega) (priceN_le par p)) h4⟩

/-- The pools as `clear` reads them have the type that `find-level` asks for. -/
theorem entries_fit (b : Abs) {t : Shape} (ht : ∀ p, t.holds (entry b p) = true) : ∀ ps : List Nat, t.holdsAll (ps.map (entry b)) = true
  | [] => rfl
  | p :: ps => by simp only [List.map_cons, Shape.holdsAll, ht p, entries_fit b ht ps, Bool.and_self]

theorem level_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (budget : Nat) :
    (callN (world ++ o) (d + 4) false ⟨u, v, book⟩ book "find-level" [.uint budget, .list (pools.map (entry b))] s).Runs (budget * 100000000 ≤ maxUint ∧ FindFits b b.par 0 pools) fun r s' => s' = s ∧
      ∃ B, B ≤ budget * 100000000 ∧ r = (find B (fun p => sellN (b.now p).mia) (priceN b.par) pools ⟨0, none, 0, false⟩).value B b.par := by
  have h1 := h.par
  have key := fun B => find_fold o d u v h B b.par pools ⟨0, none, 0, false⟩
  have fit := entries_fit b (t := .field "pool" .uint (.field "state" (.field "fills" .uint (.field "mia" .uint (.field "owed" .uint (.field "sellers" .uint .nil)))) .nil)) (fun p => rfl) pools
  have len : (pools.map (entry b)).length ≤ 50 := by simp [pools]
  generalize pools.map (entry b) = es at *
  simp only [clar_find] at h1 key fit ⊢
  by_cases c : budget < 1000000
  · run_step [c, h1, fit, len, ↓stopFold]
    generalize hy : foldVals _ _ _ _ _ _ = y
    rcases Out.Runs.use hy (key 0) with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, hn⟩
    · run_step; exact ⟨rfl, 0, Nat.zero_le _, rfl⟩
    · run_step; exact fun h => hn h.2
  · by_cases c2 : budget * 100000000 ≤ maxUint
    case neg => run_step [c, h1, c2, fit, len]; exact fun h => c2 h.1
    run_step [c, h1, c2, fit, len, ↓stopFold]
    generalize hy : foldVals _ _ _ _ _ _ = y
    rcases Out.Runs.use hy (key (budget * 100000000)) with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, hn⟩
    · run_step; exact ⟨rfl, _, Nat.le_refl _, rfl⟩
    · run_step; exact fun h => hn h.2

/-! ## The fills -/

/-- Neither the variables nor the clock nor the token changed. -/
def OnlyMaps (s s' : State) : Prop := s'.ft = s.ft ∧ s'.var = s.var ∧ s'.burnHeight = s.burnHeight ∧ s'.supply = s.supply

/-- `apply-fill` writes the fill and the pool. -/
theorem fill_run (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (p f x : Nat) (hf : f ≤ (b.now p).mia) :
    (callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "apply-fill" [.uint p, (b.now p).value, .uint f, .uint x] s).Runs ((b.now p).fills + 1 ≤ maxUint ∧ (b.now p).owed + x ≤ maxUint)
      fun _ s' => Rep s'.var s'.map (b.sell p f x) ∧ s'.stx = s.stx ∧ OnlyMaps s s' := by
  simp only [Pool.value, clar_find] at *
  by_cases c1 : (b.now p).fills + 1 ≤ maxUint
  case neg => run_step [hf, c1]; exact fun h => c1 h.1
  by_cases c2 : (b.now p).owed + x ≤ maxUint
  case neg => run_step [hf, c1, c2]; exact fun h => c2 h.2
  run_step [hf, c1, c2]
  refine ⟨?_, rfl, rfl, rfl, rfl, rfl⟩
  exact (h.setFill p (b.now p).fills ⟨(b.now p).mia - f, (b.now p).mia, x⟩).setPool p ⟨(b.now p).mia - f, (b.now p).fills + 1, (b.now p).sellers, (b.now p).owed + x⟩

clar_stop "ccd015-redemption-book-mia-stx.apply-fill"

def soldValue (l fill price a x : Nat) : Value :=
  .tuple [("acquired", .uint a), ("fill", .uint fill), ("level", .uint l), ("price", .uint price), ("spent", .uint x)]

/-- Selling `f` of the pool `p` at `price` comes nowhere near the largest `uint`. -/
def FillFits (b : Abs) (p f price a x : Nat) : Prop :=
  f * price ≤ maxUint ∧ (b.now p).fills + 1 ≤ maxUint ∧ (b.now p).owed + f * price / 100000000 ≤ maxUint ∧ a + f ≤ maxUint ∧ x + f * price / 100000000 ≤ maxUint

/-- One pool of the clear. -/
theorem fill_step (d : Nat) (u v : Principal) {s : State} {b : Abs} (h : Rep s.var s.map b) (l fill price a x p : Nat) (hf : p = l → fill ≤ (b.now p).mia) :
    (callN (world ++ o) (d + 2) false ⟨u, v, book⟩ book "fill-step" [entry b p, soldValue l fill price a x] s).Runs (FillFits b p (sold (fun p => sellN (b.now p).mia) l fill p) price a x)
      fun r s' => ∃ f, f = sold (fun p => sellN (b.now p).mia) l fill p ∧ r = soldValue l fill price (a + f) (x + f * price / 100000000) ∧
        (if f = 0 then s' = s else Rep s'.var s'.map (b.sell p f (f * price / 100000000)) ∧ s'.stx = s.stx ∧ OnlyMaps s s') := by
  have k2 := fun s => sellable_run o d u v (b.now p).mia s
  have k3 := fun f x hf => fill_run o d u v h p f x hf
  simp only [soldValue, entry, Pool.value, clar_find] at *
  by_cases c1 : p < l
  · run_step [c1]; exact ⟨0, by simp [sold, c1], by simp, rfl⟩
  run_step [c1]
  generalize hy : callN _ _ _ _ _ "sellable" _ _ = y
  obtain rfl := hy.symm.trans (k2 _)
  by_cases c2 : p = l
  · subst c2
    have hle := hf rfl
    have hs : sold (fun p => sellN (b.now p).mia) p fill p = fill := by simp [sold]
    by_cases c3 : fill * price ≤ maxUint
    case neg => run_step [c3]; rw [hs]; exact fun h => c3 h.1
    by_cases c4 : fill = 0
    · run_step [c3, c4, Nat.zero_mul, Nat.zero_div]
      exact ⟨0, (hs.trans c4).symm, by simp [c4], rfl⟩
    run_step [c3, c4]
    generalize hy : callN _ _ _ _ _ "apply-fill" _ _ = y
    rcases Out.Runs.use hy (k3 _ _ hle) with ⟨r, t, rfl, k4⟩ | ⟨⟨e, t, rfl⟩, hn⟩
    case inr => run_step; rw [hs]; exact fun h => hn ⟨h.2.1, h.2.2.1⟩
    by_cases c5 : a + fill ≤ maxUint
    case neg => run_step [c5]; rw [hs]; exact fun h => c5 h.2.2.2.1
    by_cases c6 : x + fill * price / 100000000 ≤ maxUint
    case neg => run_step [c5, c6]; rw [hs]; exact fun h => c6 h.2.2.2.2
    run_step [c5, c6]
    refine ⟨fill, (hs).symm, by first | rfl | simp, ?_⟩
    rw [ite_eq_right c4]; exact k4
  · have hle := sellN_le (b.now p).mia
    have hs : sold (fun p => sellN (b.now p).mia) l fill p = sellN (b.now p).mia := by simp [sold, c1, c2]
    by_cases c3 : sellN (b.now p).mia * price ≤ maxUint
    case neg => run_step [c2, c3]; rw [hs]; exact fun h => c3 h.1
    by_cases c4 : sellN (b.now p).mia = 0
    · run_step [c2, c3, c4, Nat.zero_mul, Nat.zero_div]
      exact ⟨0, (hs.trans c4).symm, by simp, rfl⟩
    run_step [c2, c3, c4]
    generalize hy : callN _ _ _ _ _ "apply-fill" _ _ = y
    rcases Out.Runs.use hy (k3 _ _ hle) with ⟨r, t, rfl, k4⟩ | ⟨⟨e, t, rfl⟩, hn⟩
    case inr => run_step; rw [hs]; exact fun h => hn ⟨h.2.1, h.2.2.1⟩
    by_cases c5 : a + sellN (b.now p).mia ≤ maxUint
    case neg => run_step [c5]; rw [hs]; exact fun h => c5 h.2.2.2.1
    by_cases c6 : x + sellN (b.now p).mia * price / 100000000 ≤ maxUint
    case neg => run_step [c5, c6]; rw [hs]; exact fun h => c6 h.2.2.2.2
    run_step [c5, c6]
    refine ⟨sellN (b.now p).mia, (hs).symm, by first | rfl | simp, ?_⟩
    rw [ite_eq_right c4]; exact k4

clar_stop "ccd015-redemption-book-mia-stx.fill-step"

/-- No fill of the pools `ps` comes near the largest `uint`. -/
def FillsFit (b : Abs) (q : Nat → Nat) (l fill price a x : Nat) (ps : List Nat) : Prop :=
  (∀ p ∈ ps, sold q l fill p * price ≤ maxUint ∧ (b.now p).fills + 1 ≤ maxUint ∧ (b.now p).owed + paid q l fill price p ≤ maxUint) ∧
    a + (ps.map (sold q l fill)).sum ≤ maxUint ∧ x + (ps.map (paid q l fill price)).sum ≤ maxUint

/-- **The whole clear**: the pools `ps` sell what `sold` says, one after the other, and every pool stays covered. Earlier fills stay as they are, and the new ones are at `price`. -/
theorem fill_fold (d : Nat) (u v : Principal) (l fill price : Nat) (q : Nat → Nat) : ∀ (ps : List Nat) (s : State) (b : Abs) (O M a x : Nat),
    Rep s.var s.map b → Core b O M → ps.Pairwise (fun x y => y < x) → (∀ p ∈ ps, sellN (b.now p).mia = q p) → (l ∈ ps → fill ≤ (b.now l).mia) →
    (foldVals (callN (world ++ o) (d + 2)) ⟨u, v, book⟩ "fill-step" (ps.map (entry b)) (soldValue l fill price a x) s).Runs (FillsFit b q l fill price a x ps)
      fun r s' => ∃ b', r = soldValue l fill price (a + (ps.map (sold q l fill)).sum) (x + (ps.map (paid q l fill price)).sum) ∧ Rep s'.var s'.map b' ∧
        Core b' (O + (ps.map (paid q l fill price)).sum) (M - (ps.map (sold q l fill)).sum) ∧ s'.stx = s.stx ∧ OnlyMaps s s' ∧
        b'.owed = b.owed ∧ b'.spent = b.spent ∧ b'.unowned = b.unowned ∧ b'.par = b.par ∧ MoreFills price b b'
  | [], s, b, O, M, a, x, h, hc, _, _, _ => ⟨b, rfl, h, hc, rfl, ⟨rfl, rfl, rfl, rfl⟩, rfl, rfl, rfl, rfl, .refl _ _⟩
  | p :: ps, s, b, O, M, a, x, h, hc, ho, hq, hl => by
    simp only [List.map_cons, foldVals, List.sum_cons]
    generalize hy : callN _ _ _ _ _ _ _ _ = y
    have hs : sold (fun p => sellN (b.now p).mia) l fill p = sold q l fill p := by simp only [sold, hq p (.head _)]
    rcases Out.Runs.use hy (fill_step o d u v h l fill price a x p fun e => e ▸ hl (by simp [e])) with ⟨r, t, rfl, f, hf, rfl, ht⟩ | ⟨⟨e, t, rfl⟩, hn⟩
    case inr =>
      rintro ⟨h1, h2, h3⟩
      obtain ⟨k1, k2, k3⟩ := h1 p (.head _)
      simp only [List.map_cons, List.sum_cons] at h2 h3
      rw [hs] at hn
      exact hn ⟨k1, k2, k3, by omega, by show x + paid q l fill price p ≤ _; omega⟩
    have rest : ∀ b' : Abs, (∀ p' ∈ ps, b'.now p' = b.now p') → FillsFit b q l fill price a x (p :: ps) → FillsFit b' q l fill price (a + sold q l fill p) (x + paid q l fill price p) ps := by
      rintro b' e ⟨h1, h2, h3⟩
      simp only [List.map_cons, List.sum_cons] at h2 h3
      exact ⟨fun p' hp => by rw [e p' hp]; exact h1 p' (.tail _ hp), by omega, by omega⟩
    have ho' := List.pairwise_cons.1 ho
    have hf' : f = sold q l fill p := by rw [hf]; simp only [sold, hq p (.head _)]
    have hx : f * price / 100000000 = paid q l fill price p := by rw [hf']; rfl
    simp only [bind_ok]
    by_cases c : f = 0
    · rw [ite_eq_left c] at ht; subst ht
      have e0 : paid q l fill price p = 0 := by rw [← hx, c]; simp
      have rest := rest b fun _ _ => rfl
      rw [← hf', e0, c, Nat.add_zero, Nat.add_zero] at rest
      have := fill_fold d u v l fill price q ps t b O M (a + f) (x + f * price / 100000000) h hc ho'.2 (fun p hp => hq p (.tail _ hp)) fun hp => hl (.tail _ hp)
      simp only [c, Nat.zero_mul, Nat.zero_div, Nat.add_zero] at this
      simp only [← hf', e0, c, Nat.zero_mul, Nat.zero_div, Nat.add_zero, Nat.zero_add]; exact this.imp rest fun _ _ h => h
    · rw [ite_eq_right c] at ht
      obtain ⟨hr, e1, e2, e3, e4, e5⟩ := ht
      have hle : f ≤ (b.now p).mia := by
        rw [hf]; unfold sold; split
        · exact Nat.zero_le _
        · split
          · rename_i e; exact e ▸ hl (by simp [e])
          · exact sellN_le _
      have hc' := hc.sell (p := p) (f := f) (ustx := f * price / 100000000) (M' := M - f) (by omega) (by omega) hle
      have other : ∀ p' ∈ ps, (b.sell p f (f * price / 100000000)).now p' = b.now p' := by
        intro p' hp; have := ho'.1 p' hp
        simp only [Abs.now, Abs.sell]; rw [ite_eq_right (by omega)]
      rw [show ps.map (entry b) = ps.map (entry (b.sell p f (f * price / 100000000))) from List.map_congr_left fun p' hp => by simp only [entry, other p' hp]]
      have := fill_fold d u v l fill price q ps t _ _ _ (a + f) (x + f * price / 100000000) hr hc' ho'.2
        (fun p' hp => by rw [other p' hp]; exact hq p' (.tail _ hp)) fun hp => by rw [other l hp]; exact hl (.tail _ hp)
      have rest := rest _ other
      rw [← hf', ← hx] at rest
      refine Out.Runs.imp (Q := ?_) ?_ rest ?_
      rotate_left
      · exact this
      rw [← hf', ← hx, e1.symm]
      unfold OnlyMaps
      rw [e2.symm, e3.symm, e4.symm, e5.symm]
      rw [← Nat.add_assoc, ← Nat.add_assoc, ← Nat.add_assoc, ← Nat.sub_sub]
      exact fun _ _ ⟨b', k1, k2, k3, k4, k5, k6, k7, k8, k9, k⟩ => ⟨b', k1, k2, k3, k4, k5, k6, k7, k8, k9, (MoreFills.sell hle).trans k⟩
end Ccd015
