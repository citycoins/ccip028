import Ccd015.Model

/-!
# The clearing price, as arithmetic

`find` is the loop of `find-level`. `find_ok`: what it chooses costs at most the budget. All pools under the clearing one sell everything
they have, the clearing one sells `fill` of it, and all at the clearing pool's price.
-/
namespace Ccd015

structure Found where
  (cum : Nat) (level : Option Nat) (fill : Nat) (done : Bool)

/-- One pool that has `q` to sell at `price`, for the budget `B`. -/
def Found.step (B q price p : Nat) (a : Found) : Found :=
  if a.done = true ∨ q = 0 ∨ price = 0 then a
  else if (a.cum + q) * price ≤ B then ⟨a.cum + q, some p, q, a.done⟩
  else if a.cum < B / price then ⟨B / price, some p, B / price - a.cum, true⟩
  else { a with done := true }

def find (B : Nat) (q price : Nat → Nat) : List Nat → Found → Found
  | [], a => a
  | p :: ps, a => find B q price ps (a.step B (q p) (price p) p)

/-- What pool `p` sells if pool `l` is the clearing one. -/
def sold (q : Nat → Nat) (l fill p : Nat) : Nat := if p < l then 0 else if p = l then fill else q p

theorem sold_gt {q l fill} : ∀ {ps : List Nat}, (∀ p ∈ ps, l < p) → (ps.map (sold q l fill)).sum = (ps.map q).sum
  | [], _ => rfl
  | p :: ps, h => by
    have h1 := h p (.head _)
    simp only [List.map_cons, List.sum_cons, sold_gt fun p' hp => h p' (.tail _ hp)]
    rw [sold, ite_eq_right (by omega), ite_eq_right (by omega)]

section
variable {B : Nat} {q price : Nat → Nat}

/-- After the pools `ps`: what the loop keeps. -/
structure FoundOk (B : Nat) (q price : Nat → Nat) (ps : List Nat) (a : Found) : Prop where
  level : ∀ l, a.level = some l → l ∈ ps ∧ a.fill ≤ q l ∧ (ps.map (sold q l a.fill)).sum = a.cum ∧ a.cum * price l ≤ B
  all : a.done = false → (ps.map q).sum = a.cum

theorem FoundOk.step {ps : List Nat} {a : Found} (h : FoundOk B q price ps a) {p : Nat} (hp : ∀ p' ∈ ps, p < p') (h0 : 0 < price p) :
    FoundOk B q price (ps ++ [p]) (a.step B (q p) (price p) p) := by
  have keep : ∀ l, a.level = some l → l ∈ ps ++ [p] ∧ a.fill ≤ q l ∧ ((ps ++ [p]).map (sold q l a.fill)).sum = a.cum ∧ a.cum * price l ≤ B := by
    intro l hl
    obtain ⟨h1, h2, h3, h4⟩ := h.level l hl
    refine ⟨List.mem_append_left _ h1, h2, ?_, h4⟩
    have : sold q l a.fill p = 0 := by rw [sold, ite_eq_left (hp l h1)]
    simp [h3, this]
  have last : ∀ f, ((ps ++ [p]).map (sold q p f)).sum = (ps.map q).sum + f := by
    intro f
    simp only [List.map_append, List.sum_append, sold_gt hp, List.map_cons, List.map_nil, List.sum_cons, List.sum_nil, Nat.add_zero]
    rw [sold, ite_eq_right (Nat.lt_irrefl p), ite_eq_left rfl]
  unfold Found.step
  split
  · rename_i c
    refine ⟨keep, fun hd => ?_⟩
    have : q p = 0 := by rcases c with c | c | c <;> first | (rw [hd] at c; cases c) | exact c | omega
    simp [this, h.all hd]
  · rename_i c
    have hd : a.done = false := by cases e : a.done <;> simp_all
    have hs := h.all hd
    split
    · rename_i c2
      refine ⟨fun l hl => ?_, fun _ => by simp [hs]⟩
      cases hl
      exact ⟨by simp, Nat.le_refl _, by rw [last, hs], c2⟩
    · rename_i c2
      split
      · rename_i c3
        refine ⟨fun l hl => ?_, fun e => by cases e⟩
        cases hl
        refine ⟨by simp, ?_, by rw [last, hs]; show a.cum + (B / price p - a.cum) = B / price p; omega, Nat.div_mul_le_self ..⟩
        have : B / price p < a.cum + q p := (Nat.div_lt_iff_lt_mul h0).2 (Nat.not_le.1 c2)
        show B / price p - a.cum ≤ q p; omega
      · exact ⟨keep, fun e => by cases e⟩

theorem find_steps : ∀ (rest ps : List Nat) (a : Found), FoundOk B q price ps a → (ps ++ rest).Pairwise (fun x y => y < x) → (∀ p ∈ rest, 0 < price p) →
    FoundOk B q price (ps ++ rest) (find B q price rest a)
  | [], ps, a, h, _, _ => by rw [List.append_nil]; exact h
  | p :: rest, ps, a, h, ho, h0 => by
    have e : ps ++ p :: rest = (ps ++ [p]) ++ rest := by simp
    have := find_steps rest (ps ++ [p]) _ (h.step (fun p' hp => (List.pairwise_append.1 ho).2.2 p' hp p (.head _)) (h0 p (.head _))) (e ▸ ho) fun p hp => h0 p (.tail _ hp)
    rw [e]; exact this

theorem find_zero (hz : ∀ p, price p = 0) : ∀ (ps : List Nat) (a : Found), find B q price ps a = a
  | [], _ => rfl
  | p :: ps, a => by rw [find, Found.step, ite_eq_left (.inr (.inr (hz p)))]; exact find_zero hz ps a

/-- **The clearing pool.** What is sold costs at most the budget `B`, and no pool sells more than it has. -/
theorem find_ok {L : List Nat} (ho : L.Pairwise fun x y => y < x) (h0 : (∀ p ∈ L, 0 < price p) ∨ ∀ p, price p = 0) (l : Nat)
    (hl : (find B q price L ⟨0, none, 0, false⟩).level = some l) :
    l ∈ L ∧ (find B q price L ⟨0, none, 0, false⟩).fill ≤ q l ∧ (L.map (sold q l (find B q price L ⟨0, none, 0, false⟩).fill)).sum * price l ≤ B := by
  rcases h0 with h0 | h0
  · have := (find_steps (B := B) (q := q) (price := price) L [] ⟨0, none, 0, false⟩ ⟨fun l hl => (by cases hl), fun _ => rfl⟩ ho h0).level l hl
    refine ⟨this.1, this.2.1, ?_⟩
    have e := this.2.2.1; simp only [List.nil_append] at e; rw [e]; exact this.2.2.2
  · rw [find_zero h0] at hl; cases hl

/-- What pool `p` gets for its MIA, rounded down. -/
def paid (q : Nat → Nat) (l fill price p : Nat) : Nat := sold q l fill p * price / 100000000

/-- **Never more than the budget**: rounding down per pool only makes it less. -/
theorem paid_le {L : List Nat} {l fill price budget : Nat} (h : (L.map (sold q l fill)).sum * price ≤ budget * 100000000) :
    (L.map (paid q l fill price)).sum ≤ budget := by
  refine Nat.le_trans (sum_scale (sold q l fill) price 100000000 (by omega) L) ?_
  exact (Nat.div_le_iff_le_mul_add_pred (by omega)).2 (by omega)
end

/-- The fill `f` paid at most the price `p`, in uSTX per micro-MIA times 10^8, as `par-scaled` is. -/
def Fill.AtMost (p : Nat) (f : Fill) : Prop := f.ustx * 100000000 ≤ (f.before - f.after) * p
theorem Fill.AtMost.mono {p p' : Nat} {f : Fill} (h : f.AtMost p) (hp : p ≤ p') : f.AtMost p' := Nat.le_trans h (Nat.mul_le_mul_left _ hp)

/-- The records `b'` have the fills of `b`, and maybe more. The new ones paid at most the price `p`. -/
structure MoreFills (p : Nat) (b b' : Abs) : Prop where
  count : ∀ q, (b.now q).fills ≤ (b'.now q).fills
  old : ∀ q i, i < (b.now q).fills → b'.fill q i = b.fill q i
  new : ∀ q i f, (b.now q).fills ≤ i → i < (b'.now q).fills → b'.fill q i = some f → f.AtMost p

theorem MoreFills.refl (p : Nat) (b : Abs) : MoreFills p b b := ⟨fun _ => Nat.le_refl _, fun _ _ _ => rfl, fun _ _ _ h1 h2 => absurd h1 (Nat.not_le.2 h2)⟩
theorem MoreFills.mono {p p' : Nat} {b b' : Abs} (h : MoreFills p b b') (hp : p ≤ p') : MoreFills p' b b' := ⟨h.count, h.old, fun q i f h1 h2 h3 => (h.new q i f h1 h2 h3).mono hp⟩
theorem MoreFills.trans {p : Nat} {a b c : Abs} (h : MoreFills p a b) (h' : MoreFills p b c) : MoreFills p a c where
  count q := Nat.le_trans (h.count q) (h'.count q)
  old q i hi := by rw [h'.old q i (Nat.lt_of_lt_of_le hi (h.count q)), h.old q i hi]
  new q i f h1 h2 h3 := by
    by_cases c : i < (b.now q).fills
    · exact h.new q i f h1 c (by rw [← h'.old q i c]; exact h3)
    · exact h'.new q i f (Nat.not_lt.1 c) h2 h3
/-- One fill of `f` micro-MIA at the price `p`. -/
theorem MoreFills.sell {b : Abs} {q f p : Nat} (hf : f ≤ (b.now q).mia) : MoreFills p b (b.sell q f (f * p / 100000000)) := by
  have hat : ∀ q', ((b.sell q f (f * p / 100000000)).now q').fills = if q' = q then (b.now q).fills + 1 else (b.now q').fills := by
    intro q'; simp only [Abs.now, Abs.sell]; split <;> rfl
  refine ⟨fun q' => ?_, fun q' i hi => ?_, fun q' i g h1 h2 h3 => ?_⟩
  · rw [hat]; split
    · rename_i e; rw [e]; exact Nat.le_succ _
    · exact Nat.le_refl _
  · simp only [Abs.sell]; rw [ite_eq_right]; rintro ⟨rfl, rfl⟩; exact Nat.lt_irrefl _ hi
  · rw [hat] at h2
    split at h2
    · rename_i e; subst e
      have : i = (b.now q').fills := by omega
      simp only [Abs.sell] at h3; rw [ite_eq_left ⟨trivial, this⟩] at h3
      obtain rfl := Option.some.inj h3
      show f * p / 100000000 * 100000000 ≤ ((b.now q').mia - ((b.now q').mia - f)) * p
      rw [Nat.sub_sub_self hf]; exact Nat.div_mul_le_self ..
    · exact absurd h1 (Nat.not_le.2 h2)
end Ccd015
