import Clarity.Total

/-!
# Sums of exact shares

`RSum f t`: however many distinct keys you pick, their amounts `f` add up to at most `t`. It is `Clarity.SumAtMost` for rational numbers,
so that a seller's share is exact here and only the contract rounds.
-/
namespace Ccd015

def RSum {α : Type} (f : α → Rat) (t : Rat) : Prop := ∀ l : List α, l.Nodup → (l.map f).sum ≤ t

namespace RSum
variable {α : Type} {f g : α → Rat} {t u : Rat}

theorem one (h : RSum f t) (k : α) : f k ≤ t := by simpa [Rat.add_zero] using h [k] (by simp)

theorem nonneg (h : RSum f t) : 0 ≤ t := by simpa using h [] (by simp)

/-- Smaller entries, larger total. -/
theorem mono (h : RSum f t) (hf : ∀ k, g k ≤ f k) (ht : t ≤ u) : RSum g u := fun l hl => by
  have : (l.map g).sum ≤ (l.map f).sum := by
    clear hl
    induction l with
    | nil => simp
    | cons a l ih => simp only [List.map_cons, List.sum_cons]; have := hf a; grind
  have := h l hl
  grind

theorem scale (h : RSum f t) {c : Rat} (hc : 0 ≤ c) : RSum (fun k => f k * c) (t * c) := fun l hl => by
  have : (l.map fun k => f k * c).sum = (l.map f).sum * c := by
    clear hl
    induction l with
    | nil => simp
    | cons a l ih => simp only [List.map_cons, List.sum_cons, ih]; grind
  rw [this]
  exact Rat.mul_le_mul_of_nonneg_right (h l hl) hc

theorem add (h : RSum f t) (h' : RSum g u) : RSum (fun k => f k + g k) (t + u) := fun l hl => by
  have : (l.map fun k => f k + g k).sum = (l.map f).sum + (l.map g).sum := by
    clear hl
    induction l with
    | nil => simp [Rat.add_zero]
    | cons a l ih => simp only [List.map_cons, List.sum_cons, ih]; grind
  have := h l hl; have := h' l hl
  grind

theorem zero (hf : ∀ k, f k = 0) (ht : 0 ≤ t) : RSum f t := fun l _ => by
  have : (l.map f).sum = 0 := by induction l <;> simp_all [Rat.add_zero]
  grind

/-- After changing the entry at `k`, a total that changed by as much, or grew by more, still covers them all. -/
theorem set [DecidableEq α] (h : RSum f t) (k : α) (hg : ∀ x, x ≠ k → g x = f x) (h0 : 0 ≤ g k) (ht : t + g k ≤ u + f k) : RSum g u := by
  intro l hl
  have rest : ∀ r : List α, k ∉ r → (r.map g).sum = (r.map f).sum := fun r hr => by
    congr 1; exact List.map_congr_left fun x hx => hg x fun e => hr (e ▸ hx)
  have split : ∀ (m : α → Rat) (r : List α), k ∈ r → (r.map m).sum = m k + ((r.erase k).map m).sum := by
    intro m r hr
    induction r with
    | nil => cases hr
    | cons a r ih =>
      by_cases e : a = k
      · subst e; simp
      · have := ih ((List.mem_cons.1 hr).resolve_left (Ne.symm e))
        rw [List.erase_cons_tail (by simpa using e)]
        simp only [List.map_cons, List.sum_cons, this]; grind
  have hk : k ∉ l.erase k := fun hm => (hl.mem_erase_iff.1 hm).1 rfl
  have bound := h (k :: l.erase k) (List.nodup_cons.2 ⟨hk, hl.erase k⟩)
  simp only [List.map_cons, List.sum_cons] at bound
  by_cases hm : k ∈ l
  · rw [split g l hm, rest _ hk]; grind
  · rw [List.erase_of_not_mem hm] at bound; rw [rest _ hm]
    grind

end RSum
end Ccd015
