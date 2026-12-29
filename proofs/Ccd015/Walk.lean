import Ccd015.State

/-! # `walk`: up to 50 fills applied to a position -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

/-- What `walk` is given and returns while it goes over the fills. -/
def accValue (fin start pool : Nat) (a : Nat × Nat) : Value :=
  .tuple [("end", .uint fin), ("mia", .uint a.1), ("pool", .uint pool), ("start", .uint start), ("ustx", .uint a.2)]

variable (o : World)

/-- One step: a fill that is there is applied; after the last one, or once sold out, nothing happens. -/
theorem walk_step (d : Nat) (u v : Principal) (F : Nat → Option Fill) (k fin start pool : Nat) (a : Nat × Nat) (s : State)
    (hF : ∀ i, s.map book "fills" (fillKey pool i) = (F i).map Fill.value)
    (hi : ∀ i < fin, ∃ f, F i = some f ∧ 0 < f.before) :
    (callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "walk-step" [.uint k, accValue fin start pool a] s).Runs
      (start + k ≤ maxUint ∧ ∀ f, F (start + k) = some f → start + k < fin → a.1 * f.after ≤ maxUint ∧ a.1 * f.ustx ≤ maxUint ∧ (f.step a).2 ≤ maxUint)
      fun r s' => s' = s ∧ r = accValue fin start pool (if start + k < fin then ((F (start + k)).getD ⟨0, 0, 0⟩).step a else a) := by
  have hf := hF (start + k)
  simp only [accValue, fillKey, clar_find] at *
  by_cases h1 : start + k ≤ maxUint
  case neg => run_step [h1]; exact fun h => h1 h.1
  by_cases h2 : fin ≤ start + k
  · run_step [h1, h2]
    simp [Nat.not_lt.2 h2]
  have h2' : start + k < fin := by omega
  obtain ⟨f, hf', hb⟩ := hi _ h2'
  rw [hf'] at hf
  by_cases h3 : a.1 = 0
  · run_step [h1, h2, h3]
    simp [h2', hf', Fill.step, h3]
  simp only [Option.map_some, Fill.value] at hf
  by_cases h4 : a.1 * f.after ≤ maxUint
  case neg => run_step [h1, h2, h3, hf, h4]; exact fun h => h4 (h.2 f hf' h2').1
  by_cases h5 : a.1 * f.ustx ≤ maxUint
  case neg => run_step [h1, h2, h3, hf, h4, h5, Nat.pos_iff_ne_zero.1 hb]; exact fun h => h5 (h.2 f hf' h2').2.1
  by_cases h6 : a.2 + a.1 * f.ustx / f.before ≤ maxUint
  case neg => run_step [h1, h2, h3, hf, h4, h5, h6, Nat.pos_iff_ne_zero.1 hb]; exact fun h => h6 (h.2 f hf' h2').2.2
  run_step [h1, h2, h3, hf, h4, h5, h6, Nat.pos_iff_ne_zero.1 hb]
  simp [h2', hf', Fill.step]

/-- The steps from number `k` on. -/
theorem walk_fold (d : Nat) (u v : Principal) (F : Nat → Option Fill) (fin start pool : Nat) (s : State)
    (hF : ∀ i, s.map book "fills" (fillKey pool i) = (F i).map Fill.value)
    (hi : ∀ i < fin, ∃ f, F i = some f ∧ 0 < f.before) (G : Nat → Fill) (hG : G = fun i => (F i).getD ⟨0, 0, 0⟩) (A : Prop) : ∀ (n k : Nat) (a : Nat × Nat),
    (A → start + (k + n) ≤ maxUint ∧ ∀ j, k ≤ j → start + j < fin → a.1 = a.1 ∧
      (replay G (j - k) (start + k) a).1 * (G (start + j)).after ≤ maxUint ∧ (replay G (j - k) (start + k) a).1 * (G (start + j)).ustx ≤ maxUint ∧
      (replay G (j - k + 1) (start + k) a).2 ≤ maxUint) →
    (foldVals (callN (world ++ o) (d + 1)) ⟨u, v, book⟩ "walk-step" ((List.range' k n).map .uint) (accValue fin start pool a) s).Runs A
      fun r s' => s' = s ∧ r = accValue fin start pool (replay G (min n (fin - (start + k))) (start + k) a)
  | 0, k, a, _ => by simp only [List.range'_zero, List.map_nil, foldVals, Nat.zero_min, replay]; exact ⟨rfl, rfl⟩
  | n + 1, k, a, hA => by
    simp only [List.range'_succ, List.map_cons, foldVals]
    generalize hx : callN _ _ _ _ _ _ _ _ = x
    rcases Out.Runs.use hx (walk_step o d u v F k fin start pool a s hF hi) with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, h⟩
    · have hs : (if start + k < fin then ((F (start + k)).getD ⟨0, 0, 0⟩).step a else a) = replay G (min 1 (fin - (start + k))) (start + k) a := by
        subst hG; split
        · rw [show min 1 (fin - (start + k)) = 1 by omega]; rfl
        · rw [show min 1 (fin - (start + k)) = 0 by omega]; rfl
      simp only [bind_ok, hs]
      refine (walk_fold d u v F fin start pool t hF hi G hG A n (k + 1) _ fun h => ?_).imp id fun r s' hr => ⟨hr.1, ?_⟩
      · have ⟨h1, h2⟩ := hA h
        refine ⟨by omega, fun j hj hj' => ⟨rfl, ?_⟩⟩
        have h2 := (h2 j (by omega) hj').2
        rw [show min 1 (fin - (start + k)) = 1 by omega]
        have e : ∀ m, replay G m (start + (k + 1)) (replay G 1 (start + k) a) = replay G (m + 1) (start + k) a := by
          intro m; rw [Nat.add_comm m 1, replay_add]; rfl
        rw [e, e, show j - (k + 1) + 1 = j - k by omega]; exact h2
      · rw [hr.2]; congr 1
        by_cases h : start + k < fin
        · rw [show min 1 (fin - (start + k)) = 1 by omega, show min (n + 1) (fin - (start + k)) = 1 + min n (fin - (start + (k + 1))) by omega, replay_add]
          simp only [Nat.add_assoc]
        · rw [show min 1 (fin - (start + k)) = 0 by omega, show min (n + 1) (fin - (start + k)) = 0 by omega, show min n (fin - (start + (k + 1))) = 0 by omega]; rfl
    · refine fun ha => h ?_
      have ⟨h1, h2⟩ := hA ha
      refine ⟨by omega, fun f hf hlt => ?_⟩
      have h2 := (h2 k (Nat.le_refl k) hlt).2
      have hg : G (start + k) = f := by rw [hG]; simp [hf]
      simp only [Nat.sub_self, replay, hg] at h2; exact h2

theorem replay_le {F : Nat → Fill} {n i : Nat} (h : ∀ j < i + n, (F j).after ≤ (F j).before) (a) : (replay F n i a).1 ≤ a.1 := by
  induction n generalizing i a with
  | zero => exact Nat.le_refl _
  | succ n ih =>
    refine Nat.le_trans (ih (fun j hj => h j (by omega)) _) ?_
    simp only [Fill.step]
    rcases Nat.eq_zero_or_pos (F i).before with h0 | h0
    · simp [h0]
    · exact Nat.div_le_of_le_mul (by rw [Nat.mul_comm]; exact Nat.mul_le_mul_right _ (h i (by omega)))
theorem replay_grows (F : Nat → Fill) (n i a) : a.2 ≤ (replay F n i a).2 := by
  rw [show a = (a.1, a.2) from rfl, replay_from]; exact Nat.le_add_right ..
theorem replay_part {F : Nat → Fill} {m n : Nat} (h : m ≤ n) (i a) : (replay F m i a).2 ≤ (replay F n i a).2 := by
  obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
  rw [replay_add]; exact replay_grows ..

/-- What `walk` makes of the position `x`: its MIA and the uSTX it gets, after 50 fills or all there are. -/
def walked (G : Nat → Fill) (fin : Nat) (x : Pos) : Nat × Nat := replay G (min 50 (fin - x.next)) x.next (x.amount, 0)
/-- How many fills are left after that. -/
def fillsLeft (G : Nat → Fill) (fin : Nat) (x : Pos) : Nat := if (walked G fin x).1 = 0 then 0 else fin - (x.next + 50)

/-- No step of `walk` comes near the largest `uint`. -/
structure Fits (G : Nat → Fill) (fin : Nat) (x : Pos) : Prop where
  steps : x.next + 50 ≤ maxUint
  mia : ∀ i < fin, x.amount * (G i).after ≤ maxUint
  ustx : ∀ i < fin, x.amount * (G i).ustx ≤ maxUint
  sum : (replay G (fin - x.next) x.next (x.amount, 0)).2 ≤ maxUint

theorem walk_run (d : Nat) (u v : Principal) (F : Nat → Option Fill) (G : Nat → Fill) (hG : G = fun i => (F i).getD ⟨0, 0, 0⟩) (fin : Nat) (x : Pos) (s : State)
    (hF : ∀ i, s.map book "fills" (fillKey x.pool i) = (F i).map Fill.value)
    (hi : ∀ i < fin, ∃ f, F i = some f ∧ 0 < f.before) (hd : ∀ i < fin, (G i).after ≤ (G i).before) :
    (callN (world ++ o) (d + 3) false ⟨u, v, book⟩ book "walk" [x.value, .uint fin] s).Runs (Fits G fin x)
      fun r s' => s' = s ∧ r = .tuple [("fills-left", .uint (fillsLeft G fin x)), ("mia", .uint (walked G fin x).1), ("ustx", .uint (walked G fin x).2)] := by
  have key := walk_fold o (d + 1) u v F fin x.next x.pool s hF hi G hG (Fits G fin x) 50 0 (x.amount, 0) fun h => ⟨by have := h.steps; omega, fun j _ hj => ⟨rfl, ?_⟩⟩
  · simp only [Nat.add_zero, accValue, Pos.value, clar_find] at *
    run_step [↓stopFold]
    generalize hx : foldVals _ _ _ _ _ _ = y
    rcases Out.Runs.use hx key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, h⟩
    · have hw : replay G (min 50 (fin - x.next)) x.next (x.amount, 0) = walked G fin x := rfl
      simp only [hw]
      by_cases h0 : (walked G fin x).1 = 0
      · run_step [h0]; simp [fillsLeft, h0]
      · by_cases h1 : x.next + 50 ≤ maxUint
        case neg => run_step [h0, h1]; exact fun h => h1 h.steps
        by_cases h2 : x.next + 50 < fin
        · have : x.next + 50 ≤ fin := by omega
          run_step [h0, h1, h2, this]; simp [fillsLeft, h0]
        · run_step [h0, h1, h2]
          simp [fillsLeft, h0]; omega
    · run_step; exact h
  · simp only [Nat.add_zero, Nat.sub_zero]
    have h1 := replay_le (F := G) (n := j) (i := x.next) (fun i hi => hd i (by omega)) (x.amount, 0)
    refine ⟨Nat.le_trans (Nat.mul_le_mul_right _ h1) (h.mia _ hj), Nat.le_trans (Nat.mul_le_mul_right _ h1) (h.ustx _ hj), Nat.le_trans (replay_part (by omega) _ _) h.sum⟩
end Ccd015
