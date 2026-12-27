import Ccd015.Contracts
import Clarity.Total

/-!
# The book's accounting, as arithmetic

Pools, fills and positions as plain records, what a position still has to get (`Abs.share`), and the property that is kept
(`Core`): in every pool, the sellers' unclaimed STX and unsold MIA together are at most what the pool has.
Nothing here is about Clarity; `State.lean` says how the contract's storage holds these records.
-/
namespace Ccd015
open Clarity

structure Pool where
  (mia fills sellers owed : Nat)
structure Fill where
  (after before ustx : Nat)
structure Pos where
  (amount next pool : Nat)

/-- What one fill does to a position with `a.1` MIA that has earned `a.2` uSTX: both products are divided by the pool's MIA before
the fill, rounded down. This is the arithmetic of `walk-step`. -/
def Fill.step (f : Fill) (a : Nat × Nat) : Nat × Nat := (a.1 * f.after / f.before, a.2 + a.1 * f.ustx / f.before)

/-- The next `n` fills, from number `i` on. -/
def replay (F : Nat → Fill) : Nat → Nat → Nat × Nat → Nat × Nat
  | 0, _, a => a
  | n + 1, i, a => replay F n (i + 1) ((F i).step a)

section replay
variable (F : Nat → Fill)

theorem replay_add (m n i a) : replay F (m + n) i a = replay F n (i + m) (replay F m i a) := by
  induction m generalizing i a with
  | zero => simp [replay]
  | succ m ih => rw [show m + 1 + n = (m + n) + 1 by omega]; simp only [replay, ih]; congr 1; omega
theorem replay_snoc (n i a) : replay F (n + 1) i a = (F (i + n)).step (replay F n i a) := by rw [replay_add]; rfl
/-- A sold-out position gets nothing from later fills, so it may skip them. -/
theorem replay_none (n i u) : replay F n i (0, u) = (0, u) := by
  induction n generalizing i with
  | zero => rfl
  | succ n ih => simp [replay, Fill.step, ih]
theorem replay_from (n i m u) : replay F n i (m, u) = ((replay F n i (m, 0)).1, u + (replay F n i (m, 0)).2) := by
  induction n generalizing i m u with
  | zero => simp [replay]
  | succ n ih =>
    simp only [replay, Fill.step]
    rw [ih, ih (u := 0 + _)]; simp only [Nat.zero_add, Nat.add_assoc]
theorem replay_congr {F G : Nat → Fill} {n i a} (h : ∀ j, j < i + n → F j = G j) : replay F n i a = replay G n i a := by
  induction n generalizing i a with
  | zero => rfl
  | succ n ih => simp only [replay]; rw [h i (by omega), ih fun j hj => h j (by omega)]
end replay

/-- What a position in pool `p` still gets if every fill up to the pool's last is applied: its unsold MIA and its unclaimed uSTX. -/
def shareOf (F : Nat → Fill) (fills p : Nat) : Option Pos → Nat × Nat
  | none => (0, 0)
  | some x => if x.pool = p then replay F (fills - x.next) x.next (x.amount, 0) else (0, 0)
def hereOf (p : Nat) : Option Pos → Nat
  | none => 0
  | some x => if x.pool = p then 1 else 0

structure Abs where
  pool : Nat → Option Pool
  fill : Nat → Nat → Option Fill
  pos : Principal → Option Pos
  (owed spent unowned par : Nat)

namespace Abs
def now (b : Abs) (p : Nat) : Pool := (b.pool p).getD ⟨0, 0, 0, 0⟩
def rec' (b : Abs) (p i : Nat) : Fill := (b.fill p i).getD ⟨0, 0, 0⟩
def share (b : Abs) (p : Nat) (q : Principal) : Nat × Nat := shareOf (b.rec' p) (b.now p).fills p (b.pos q)
def here (b : Abs) (p : Nat) (q : Principal) : Nat := hereOf p (b.pos q)

/-- Write a pool and a position. -/
def put (b : Abs) (p : Nat) (st : Pool) (q : Principal) (x : Option Pos) : Abs :=
  { b with pool := fun p' => if p' = p then some st else b.pool p', pos := fun q' => if q' = q then x else b.pos q' }
/-- Write a fill of `f` for `ustx`. -/
def sell (b : Abs) (p f ustx : Nat) : Abs :=
  { b with
    pool := fun p' => if p' = p then some ⟨(b.now p).mia - f, (b.now p).fills + 1, (b.now p).sellers, (b.now p).owed + ustx⟩ else b.pool p'
    fill := fun p' i => if p' = p ∧ i = (b.now p).fills then some ⟨(b.now p).mia - f, (b.now p).mia, ustx⟩ else b.fill p' i }
end Abs

/-- **Pool `p` is covered**, whoever claims in whatever order. -/
structure PoolOk (b : Abs) (p : Nat) : Prop where
  /-- The sellers' unsold MIA together is at most the pool's. -/
  mia : SumAtMost (fun q => (b.share p q).1) (b.now p).mia
  /-- Their unclaimed uSTX together is at most what the pool owes. -/
  ustx : SumAtMost (fun q => (b.share p q).2) (b.now p).owed
  /-- There are at most as many sellers as the pool counts. -/
  sellers : SumAtMost (b.here p) (b.now p).sellers
  /-- Every fill up to the pool's last is recorded, and none divides by 0. -/
  fills : ∀ i < (b.now p).fills, ∃ f, b.fill p i = some f ∧ 0 < f.before ∧ f.after ≤ f.before

/-- Every pool is covered, and all pools together owe at most `O` uSTX and have at most `M` micro-MIA. -/
structure Core (b : Abs) (O M : Nat) : Prop where
  pools : ∀ p, PoolOk b p
  owed : SumAtMost (fun p => (b.now p).owed) O
  mia : SumAtMost (fun p => (b.now p).mia) M
  next : ∀ q x, b.pos q = some x → x.next ≤ (b.now x.pool).fills ∧ 0 < x.amount
  self : b.pos Book.contract.id = none

/-! ## One fill (property 1) -/

theorem sum_scale {α : Type} (g : α → Nat) (x b : Nat) (hb : 0 < b) : ∀ l : List α, (l.map fun q => g q * x / b).sum ≤ (l.map g).sum * x / b
  | [] => by simp
  | q :: l => by
    simp only [List.map_cons, List.sum_cons]
    have := sum_scale g x b hb l
    rw [Nat.add_mul]
    refine Nat.le_trans (Nat.add_le_add_left this _) ?_
    rw [Nat.le_div_iff_mul_le hb, Nat.add_mul]
    exact Nat.add_le_add (Nat.div_mul_le_self ..) (Nat.div_mul_le_self ..)

/-- **The rounded-down shares of one fill add up to at most the fill**, if the positions add up to at most the pool's MIA before it. -/
theorem SumAtMost.fill {α : Type} {g : α → Nat} {before : Nat} (h : SumAtMost g before) (hb : 0 < before) (x : Nat) :
    SumAtMost (fun q => g q * x / before) x := fun l hl =>
  Nat.le_trans (sum_scale g x before hb l) (Nat.div_le_of_le_mul (Nat.mul_le_mul_right x (h l hl)))

theorem _root_.Clarity.SumAtMost.add {α : Type} {f g : α → Nat} {s t : Nat} (h1 : SumAtMost f s) (h2 : SumAtMost g t) : SumAtMost (fun q => f q + g q) (s + t) := by
  intro l hl
  have : (l.map fun q => f q + g q).sum = (l.map f).sum + (l.map g).sum := by
    clear hl; induction l with
    | nil => rfl
    | cons a l ih => simp only [List.map_cons, List.sum_cons, ih]; omega
  rw [this]; exact Nat.add_le_add (h1 l hl) (h2 l hl)

/-- **The rounding bound (property 4)**: one fill leaves less than one unit per seller to nobody. -/
theorem fill_loss {α : Type} (g : α → Nat) (x b : Nat) (hb : 0 < b) : ∀ l : List α,
    (l.map g).sum * x < ((l.map fun q => g q * x / b).sum + l.length) * b ∨ l = []
  | [] => .inr rfl
  | q :: l => .inl (by
    have h1 : g q * x < (g q * x / b + 1) * b := by
      have := Nat.div_add_mod (g q * x) b; have := Nat.mod_lt (g q * x) hb
      rw [Nat.add_mul, Nat.mul_comm (_ / _)]; omega
    simp only [List.map_cons, List.sum_cons, List.length_cons]
    rcases fill_loss g x b hb l with h | rfl
    · rw [Nat.add_mul, show g q * x / b + (l.map fun q => g q * x / b).sum + (l.length + 1) = (g q * x / b + 1) + ((l.map fun q => g q * x / b).sum + l.length) by omega,
        Nat.add_mul]; omega
    · simpa using h1)

/-! ## What the calls do to the records -/

section
variable {b : Abs} {O M : Nat}

theorem shareOf_other {F fills p x} (h : hereOf p x = 0) : shareOf F fills p x = (0, 0) := by
  cases x with
  | none => rfl
  | some x => simp only [hereOf] at h; simp only [shareOf]; split <;> simp_all

/-- **A clear's fill** of `f` micro-MIA for `ustx`. -/
theorem Core.sell (h : Core b O M) {p f ustx M' : Nat} (h0 : 0 < (b.now p).mia) (hM : M ≤ M' + f) (hf : f ≤ (b.now p).mia) :
    Core (b.sell p f ustx) (O + ustx) M' := by
  have hat : ∀ p', (b.sell p f ustx).now p' = if p' = p then ⟨(b.now p).mia - f, (b.now p).fills + 1, (b.now p).sellers, (b.now p).owed + ustx⟩ else b.now p' := by
    intro p'; simp only [Abs.now, Abs.sell]; split <;> rfl
  have hrec : ∀ p', p' ≠ p → (b.sell p f ustx).rec' p' = b.rec' p' := by
    intro p' h; funext i; simp [Abs.rec', Abs.sell, h]
  have hrec1 : ∀ i, i < (b.now p).fills → (b.sell p f ustx).rec' p i = b.rec' p i := by
    intro i h; simp only [Abs.rec', Abs.sell]; rw [ite_eq_right (by omega)]
  have hrec2 : (b.sell p f ustx).rec' p (b.now p).fills = ⟨(b.now p).mia - f, (b.now p).mia, ustx⟩ := by simp [Abs.rec', Abs.sell]
  have hshare : ∀ q, (b.sell p f ustx).share p q = (Fill.mk ((b.now p).mia - f) (b.now p).mia ustx).step (b.share p q) := by
    intro q
    simp only [Abs.share, hat, ite_true, show (b.sell p f ustx).pos = b.pos from rfl]
    cases hx : b.pos q with
    | none => simp [shareOf, Fill.step]
    | some x =>
      simp only [shareOf]; split
      · rename_i hp; have hn := (h.next q x hx).1; rw [hp] at hn
        rw [show (b.now p).fills + 1 - x.next = ((b.now p).fills - x.next) + 1 by omega, replay_snoc,
          show x.next + ((b.now p).fills - x.next) = (b.now p).fills by omega, hrec2,
          replay_congr fun j hj => hrec1 j (by omega)]
      · simp [Fill.step]
  refine ⟨fun p' => ?_, ?_, ?_, fun q x hx => ?_, h.self⟩
  · by_cases e : p' = p
    · subst e
      have k := h.pools p'
      refine ⟨?_, ?_, ?_, fun i hi => ?_⟩
      · simp only [hshare, hat, ite_true, Fill.step]; exact SumAtMost.fill k.mia h0 _
      · simp only [hshare, hat, ite_true, Fill.step]; exact k.ustx.add (SumAtMost.fill k.mia h0 _)
      · simp only [hat, ite_true]; exact k.sellers
      · simp only [hat, ite_true] at hi
        simp only [Abs.sell]
        by_cases e : i = (b.now p').fills
        · rw [ite_eq_left ⟨trivial, e⟩]; exact ⟨_, rfl, h0, Nat.sub_le ..⟩
        · rw [ite_eq_right (fun h => e h.2)]; exact k.fills i (by omega)
    · have k := h.pools p'
      have hs : (b.sell p f ustx).share p' = b.share p' := by
        funext q; simp only [Abs.share, hat, e, ite_false, hrec p' e]; rfl
      refine ⟨?_, ?_, ?_, fun i hi => ?_⟩
      · rw [hs, hat, ite_eq_right e]; exact k.mia
      · rw [hs, hat, ite_eq_right e]; exact k.ustx
      · rw [hat, ite_eq_right e]; exact k.sellers
      · rw [hat, ite_eq_right e] at hi
        simp only [Abs.sell]; rw [ite_eq_right (fun h => e h.1)]; exact k.fills i hi
  · exact h.owed.set p (fun p' hp => by simp only [hat, hp, ite_false]) (by simp only [hat, ite_true]; omega)
  · exact h.mia.set p (fun p' hp => by simp only [hat, hp, ite_false]) (by simp only [hat, ite_true]; omega)
  · have := h.next q x hx
    refine ⟨?_, this.2⟩
    rw [hat]; split
    · rename_i e; rw [e] at this; exact Nat.le_succ_of_le this.1
    · exact this.1

theorem put_at (p st q x p') : (b.put p st q x).now p' = if p' = p then st else b.now p' := by
  simp only [Abs.now, Abs.put]; split <;> rfl
theorem put_share_other {p st q x p'} (hp : p' ≠ p) (hold : hereOf p' (b.pos q) = 0) (hnew : hereOf p' x = 0) : (b.put p st q x).share p' = b.share p' := by
  funext q'; simp only [Abs.share, put_at, hp, ite_false]
  by_cases e : q' = q
  · subst e; simp only [Abs.put, ite_true]; rw [shareOf_other hnew, shareOf_other hold]
  · simp only [Abs.put, e, ite_false]; rfl
theorem put_here_other {p st q x p'} (hold : hereOf p' (b.pos q) = 0) (hnew : hereOf p' x = 0) : (b.put p st q x).here p' = b.here p' := by
  funext q'; simp only [Abs.here, Abs.put]; split
  · rename_i e; rw [e, hold, hnew]
  · rfl

/-- **One seller's change** in the pool `p`: a deposit, a withdrawal, a claim, or one half of a move. -/
theorem Core.put (h : Core b O M) {p : Nat} {st : Pool} {q : Principal} {x : Option Pos} {O' M' : Nat}
    (hold : ∀ p', p' ≠ p → hereOf p' (b.pos q) = 0) (hnew : ∀ y, x = some y → y.pool = p ∧ y.next ≤ st.fills ∧ 0 < y.amount)
    (hf : st.fills = (b.now p).fills)
    (hm : (b.now p).mia + (shareOf (b.rec' p) st.fills p x).1 ≤ st.mia + (b.share p q).1)
    (hu : (b.now p).owed + (shareOf (b.rec' p) st.fills p x).2 ≤ st.owed + (b.share p q).2)
    (hs : (b.now p).sellers + hereOf p x ≤ st.sellers + b.here p q)
    (hO : O + st.owed ≤ O' + (b.now p).owed) (hM : M + st.mia ≤ M' + (b.now p).mia) (hq : q = Book.contract.id → x = none) :
    Core (b.put p st q x) O' M' := by
  have hnew' : ∀ p', p' ≠ p → hereOf p' x = 0 := by
    intro p' hp; cases x with
    | none => rfl
    | some y => have := (hnew y rfl).1; simp [hereOf, this, Ne.symm hp]
  have hsh : ∀ q', (b.put p st q x).share p q' = if q' = q then shareOf (b.rec' p) st.fills p x else b.share p q' := by
    intro q'; simp only [Abs.share, put_at, ite_true]; simp only [Abs.put]; split
    · rfl
    · rw [hf]; rfl
  have hhe : ∀ q', (b.put p st q x).here p q' = if q' = q then hereOf p x else b.here p q' := by
    intro q'; simp only [Abs.here, Abs.put]; split <;> rfl
  refine ⟨fun p' => ?_, ?_, ?_, fun q' y hy => ?_, ?_⟩
  · by_cases e : p' = p
    · subst e
      have k := h.pools p'
      refine ⟨?_, ?_, ?_, fun i hi => ?_⟩
      · rw [put_at, ite_eq_left rfl]; exact k.mia.set q (fun q' hq => by simp only [hsh, hq, ite_false]) (by simp only [hsh, ite_true]; exact hm)
      · rw [put_at, ite_eq_left rfl]; exact k.ustx.set q (fun q' hq => by simp only [hsh, hq, ite_false]) (by simp only [hsh, ite_true]; exact hu)
      · rw [put_at, ite_eq_left rfl]; exact k.sellers.set q (fun q' hq => by simp only [hhe, hq, ite_false]) (by simp only [hhe, ite_true]; exact hs)
      · rw [put_at, ite_eq_left rfl, hf] at hi; exact k.fills i hi
    · have k := h.pools p'
      refine ⟨?_, ?_, ?_, fun i hi => ?_⟩
      · rw [put_share_other e (hold p' e) (hnew' p' e), put_at, ite_eq_right e]; exact k.mia
      · rw [put_share_other e (hold p' e) (hnew' p' e), put_at, ite_eq_right e]; exact k.ustx
      · rw [put_here_other (hold p' e) (hnew' p' e), put_at, ite_eq_right e]; exact k.sellers
      · rw [put_at, ite_eq_right e] at hi; exact k.fills i hi
  · exact h.owed.set p (fun p' hp => by simp only [put_at, hp, ite_false]) (by simp only [put_at, ite_true]; exact hO)
  · exact h.mia.set p (fun p' hp => by simp only [put_at, hp, ite_false]) (by simp only [put_at, ite_true]; exact hM)
  · simp only [Abs.put] at hy
    split at hy
    · have := hnew y hy; rw [put_at, ite_eq_left this.1]; exact this.2
    · have := h.next q' y hy
      rw [put_at]; split
      · rename_i e; rw [e] at this; rw [hf]; exact this
      · exact this
  · simp only [Abs.put]; split
    · rename_i e; exact hq e.symm
    · exact h.self

/-- **The last seller leaves** the pool `p`: nobody else has anything in it, so what is left goes back. -/
theorem Core.last (h : Core b O M) {p : Nat} {q : Principal} {x : Pos} {O' M' : Nat} (hx : b.pos q = some x) (hp : x.pool = p)
    (h1 : (b.now p).sellers ≤ 1) (hO : O ≤ O' + (b.now p).owed) (hM : M ≤ M' + (b.now p).mia) :
    Core (b.put p ⟨0, (b.now p).fills, 0, 0⟩ q none) O' M' := by
  have alone : ∀ q', q' ≠ q → b.here p q' = 0 := by
    intro q' hq
    have := (h.pools p).sellers [q, q'] (by simp [Ne.symm hq])
    simp only [List.map_cons, List.map_nil, List.sum_cons, List.sum_nil] at this
    have hh : b.here p q = 1 := by simp [Abs.here, hereOf, hx, hp]
    omega
  have hold : ∀ p', p' ≠ p → hereOf p' (b.pos q) = 0 := by intro p' e; simp [hereOf, hx, hp, Ne.symm e]
  have hh : ∀ q', (b.put p ⟨0, (b.now p).fills, 0, 0⟩ q none).here p q' = 0 := by
    intro q'; simp only [Abs.here, Abs.put]; split
    · rfl
    · exact alone q' ‹_›
  have hsh : ∀ q', (b.put p ⟨0, (b.now p).fills, 0, 0⟩ q none).share p q' = (0, 0) := fun q' => shareOf_other (hh q')
  refine ⟨fun p' => ?_, ?_, ?_, fun q' y hy => ?_, ?_⟩
  · by_cases e : p' = p
    · subst e
      refine ⟨.zero fun q' => by rw [hsh], .zero fun q' => by rw [hsh], .zero hh, fun i hi => ?_⟩
      rw [put_at, ite_eq_left rfl] at hi; exact (h.pools p').fills i hi
    · have k := h.pools p'
      refine ⟨?_, ?_, ?_, fun i hi => ?_⟩
      · rw [put_share_other e (hold p' e) rfl, put_at, ite_eq_right e]; exact k.mia
      · rw [put_share_other e (hold p' e) rfl, put_at, ite_eq_right e]; exact k.ustx
      · rw [put_here_other (hold p' e) rfl, put_at, ite_eq_right e]; exact k.sellers
      · rw [put_at, ite_eq_right e] at hi; exact k.fills i hi
  · exact h.owed.set p (fun p' hp => by simp only [put_at, hp, ite_false]) (by simp only [put_at, ite_true]; exact hO)
  · exact h.mia.set p (fun p' hp => by simp only [put_at, hp, ite_false]) (by simp only [put_at, ite_true]; exact hM)
  · simp only [Abs.put] at hy
    split at hy
    · cases hy
    · have := h.next q' y hy
      rw [put_at]; split
      · rename_i e; rw [e] at this; exact this
      · exact this
  · simp only [Abs.put]; split
    · rfl
    · exact h.self
end

end Ccd015
