import Ccd015.Paid
import Ccd015.ClearAlways
import Ccd015.DaoOnly

/-!
# What rounding costs a seller over many fills

The book rounds a seller's MIA and STX down in every fill. A micro-MIA lost that way would also have earned STX in later fills, so the
losses of the single fills don't simply add up. `rounding` counts both together: it values lost MIA at the highest price of the fills.
Then `n` fills cost less than `n * (1 + price)` uSTX, whatever other sellers deposit or withdraw in between.

The idea to count both losses together is from an entry of the swarm sw_796r3y5q on this repository (Radiant Raptor, "103 partial fills on the MIA pool book").
-/
namespace Ccd015
open Clarity

/-- What a fill would do to a position without rounding. Compare `Fill.step`. -/
def Fill.exact (f : Fill) (a : Rat × Rat) : Rat × Rat := (a.1 * f.after / f.before, a.2 + a.1 * f.ustx / f.before)
/-- The next `n` fills without rounding, from number `i` on. Compare `replay`. -/
def exact (F : Nat → Fill) : Nat → Nat → Rat × Rat → Rat × Rat
  | 0, _, a => a
  | n + 1, i, a => exact F n (i + 1) ((F i).exact a)

/-- The price `p` in uSTX per micro-MIA. -/
def rate (p : Nat) : Rat := p / 100000000

theorem rate_nonneg (p : Nat) : 0 ≤ rate p := by
  have : (0 : Rat) ≤ p := Rat.natCast_nonneg
  unfold rate; grind

/-- Rounding down loses less than one. -/
theorem floor_loss (n b : Nat) (hb : 0 < b) : ((n / b : Nat) : Rat) ≤ (n : Rat) / b ∧ (n : Rat) / b < ((n / b : Nat) : Rat) + 1 := by
  have h0 : (0 : Rat) < b := Rat.natCast_pos.2 hb
  have h1 : (n : Rat) = b * ((n / b : Nat) : Rat) + ((n % b : Nat) : Rat) := by
    rw [← Rat.natCast_mul, ← Rat.natCast_add, Nat.div_add_mod]
  have h2 : (0 : Rat) ≤ ((n % b : Nat) : Rat) := Rat.natCast_nonneg
  have h3 : ((n % b : Nat) : Rat) < b := Rat.natCast_lt_natCast.2 (Nat.mod_lt _ hb)
  generalize ((n / b : Nat) : Rat) = k at *
  generalize ((n % b : Nat) : Rat) = r at *
  refine ⟨?_, (Rat.div_lt_iff h0).2 (by grind)⟩
  refine Rat.not_lt.1 fun h => ?_
  have := (Rat.div_lt_iff h0).1 h
  grind

/-- After `n` fills at `p` uSTX per micro-MIA or less, the seller has `r` and would have `e` without rounding. No share is rounded up. The uSTX that are missing, and the value of the micro-MIA that are missing,
are together less than `n * (1 + p)`; without a fill, nothing is missing. -/
structure Loss (p : Rat) (n : Nat) (e : Rat × Rat) (r : Nat × Nat) : Prop where
  mia : (r.1 : Rat) ≤ e.1
  ustx : (r.2 : Rat) ≤ e.2
  most : (e.2 - r.2) + p * (e.1 - r.1) ≤ n * (1 + p)
  less : 0 < n → (e.2 - r.2) + p * (e.1 - r.1) < n * (1 + p)

/-- One more fill, for a seller with `a` micro-MIA and `c` uSTX who would have `x` and `y` without rounding. Of each micro-MIA, `k` stays and `w` uSTX is paid, together worth at most `p`. So what the missing
`x - a` would have got now is worth no more than itself, and only the rounding of this fill, `a'` and `c'`, is new. -/
theorem loss_step {p a c x y k w a' c' n : Rat} (p0 : 0 ≤ p) (h1 : a ≤ x) (h2 : c ≤ y) (h3 : (y - c) + p * (x - a) ≤ n * (1 + p)) (worth : w + p * k ≤ p) (k0 : 0 ≤ k) (w0 : 0 ≤ w)
    (m1 : a' ≤ a * k) (m2 : a * k < a' + 1) (u1 : c' ≤ a * w) (u2 : a * w < c' + 1) :
    a' ≤ x * k ∧ c + c' ≤ y + x * w ∧ (y + x * w - (c + c')) + p * (x * k - a') < (n + 1) * (1 + p) := by
  have d0 : 0 ≤ x - a := by grind
  have q1 := Rat.mul_le_mul_of_nonneg_left worth d0
  have q2 := Rat.mul_nonneg d0 k0
  have q3 := Rat.mul_nonneg d0 w0
  have q4 : p * (a * k) ≤ p * (a' + 1) := Rat.mul_le_mul_of_nonneg_left (Rat.le_of_lt m2) p0
  exact ⟨by grind, by grind, by grind⟩

/-- What one micro-MIA of the pool gets in the fill `f`, in uSTX and in MIA that stays, is worth at most the price. -/
theorem Fill.AtMost.worth {p : Nat} {f : Fill} (hb : 0 < f.before) (ha : f.after ≤ f.before) (hp : f.AtMost p) : (f.ustx : Rat) / f.before + rate p * (f.after / f.before) ≤ rate p := by
  have h0 : (0 : Rat) < f.before := Rat.natCast_pos.2 hb
  have h1 : (f.ustx : Rat) * 100000000 + f.after * p ≤ f.before * p := by
    have : f.ustx * 100000000 + f.after * p ≤ f.before * p := by
      refine Nat.le_trans (Nat.add_le_add_right hp _) ?_
      rw [← Nat.add_mul, Nat.sub_add_cancel ha]; exact Nat.le_refl _
    have := Rat.natCast_le_natCast.2 this
    simpa only [Rat.natCast_add, Rat.natCast_mul, Rat.natCast_ofNat] using this
  have h2 : (f.ustx : Rat) + rate p * f.after ≤ rate p * f.before := by unfold rate; grind
  have h3 := Rat.mul_le_mul_of_nonneg_right h2 (Rat.le_of_lt (Rat.inv_pos.2 h0))
  have h4 : (f.before : Rat) * (f.before : Rat)⁻¹ = 1 := Rat.mul_inv_cancel _ (by grind)
  simp only [Rat.div_def]
  grind

/-- **One more fill** costs less than `1 + p`. -/
theorem Loss.step {p n : Nat} {e : Rat × Rat} {r : Nat × Nat} (h : Loss (rate p) n e r) {f : Fill} (hb : 0 < f.before) (ha : f.after ≤ f.before) (hp : f.AtMost p) :
    Loss (rate p) (n + 1) (f.exact e) (f.step r) := by
  have h0 : (0 : Rat) ≤ (f.before : Rat)⁻¹ := Rat.le_of_lt (Rat.inv_pos.2 (Rat.natCast_pos.2 hb))
  obtain ⟨m1, m2⟩ := floor_loss (r.1 * f.after) f.before hb
  obtain ⟨u1, u2⟩ := floor_loss (r.1 * f.ustx) f.before hb
  have worth := hp.worth hb ha
  simp only [Rat.natCast_mul, Rat.div_def, Rat.mul_assoc] at m1 m2 u1 u2 worth
  have key := loss_step (rate_nonneg p) h.mia h.ustx h.most worth (Rat.mul_nonneg Rat.natCast_nonneg h0) (Rat.mul_nonneg Rat.natCast_nonneg h0) m1 m2 u1 u2
  have e1 : ((f.step r).2 : Rat) = r.2 + ((r.1 * f.ustx / f.before : Nat) : Rat) := Rat.natCast_add ..
  have e2 : ((n + 1 : Nat) : Rat) = n + 1 := Rat.natCast_add ..
  refine ⟨?_, ?_, ?_, fun _ => ?_⟩ <;> simp only [e1, e2, Fill.exact, Rat.div_def, Rat.mul_assoc]
  · exact key.1
  · exact key.2.1
  · exact Rat.le_of_lt key.2.2
  · exact key.2.2

/-- **The rounding bound over many fills**, whatever the fills are: `n` of them, from number `i` on, for a position of `m` micro-MIA. `p` is a price that none of them is above, as in `par-scaled`. How often the
seller claims in between makes no difference (`replay_add`). -/
theorem rounding (F : Nat → Fill) (p m : Nat) (n i : Nat) (h : ∀ j, i ≤ j → j < i + n → 0 < (F j).before ∧ (F j).after ≤ (F j).before ∧ (F j).AtMost p) :
    Loss (rate p) n (exact F n i (m, 0)) (replay F n i (m, 0)) := by
  have go : ∀ (n i k : Nat) (e : Rat × Rat) (r : Nat × Nat), (∀ j, i ≤ j → j < i + n → 0 < (F j).before ∧ (F j).after ≤ (F j).before ∧ (F j).AtMost p) → Loss (rate p) k e r →
      Loss (rate p) (k + n) (exact F n i e) (replay F n i r) := by
    intro n
    induction n with
    | zero => exact fun _ _ _ _ _ l => l
    | succ n ih =>
      intro i k e r h l
      obtain ⟨h1, h2, h3⟩ := h i (Nat.le_refl _) (by omega)
      rw [show k + (n + 1) = (k + 1) + n by omega]
      exact ih (i + 1) (k + 1) _ _ (fun j a b => h j (by omega) (by omega)) (l.step h1 h2 h3)
  have := go n i 0 (m, 0) (m, 0) h ⟨Rat.le_refl, Rat.le_refl, by grind, fun h => absurd h (Nat.lt_irrefl 0)⟩
  rwa [Nat.zero_add] at this

variable (o : World)

/-- **What rounding costs a seller**, in every state that the chain can get to. Of all the pool's fills since the seller's last deposit, withdrawal, move or claim, `n`, let `p` be the highest price, or any price above it. What the
book gives the seller for them (`Abs.share`, which the claims pay: `every_seller_can_be_paid`) is less than the exact share by less than `n * (1 + p)` uSTX, with the missing MIA valued at `p`. -/
theorem rounding_loss {s : State} (h : Reached o s) {b : Abs} (hr : Rep s.var s.map b) {q : Principal} {x : Pos} (hx : b.pos q = some x) (p : Nat)
    (hp : ∀ i f, x.next ≤ i → b.fill x.pool i = some f → f.AtMost p) :
    Loss (rate p) ((b.now x.pool).fills - x.next) (exact (b.rec' x.pool) ((b.now x.pool).fills - x.next) x.next (x.amount, 0)) (b.share x.pool q) := by
  obtain ⟨⟨b', O, M, g, -⟩, -⟩ := h.inv
  obtain rfl := g.rep.unique hr
  rw [share_mine hx]
  refine rounding _ p _ _ _ fun j h1 h2 => ?_
  obtain ⟨f, e, k1, k2⟩ := (g.core.pools x.pool).fills j (by omega)
  have : b'.rec' x.pool j = f := by simp [Abs.rec', e]
  rw [this]; exact ⟨k1, k2, hp j f h1 e⟩

/-! ## The price of a fill is at most par -/

/-- **`clear` never buys above par**, and it changes no earlier fill. In every state that the chain can get to, whoever calls `clear`, and whether it works or fails: each fill that is new after it paid at most
the par that the book had before (`AtPar`). -/
theorem clear_at_par {s : State} (h : Reached (around o) s) (d : Nat) (ctx : Ctx) (hu : ctx.sender ≠ book) (args : List Value) :
    (callN (all ++ o) d true ctx book "clear" args s).Then (AtPar s) := by
  rw [← all_eq]
  have hi := h.inv.1
  have hf := world.found.Book.«clear» (around o)
  cases d with
  | zero => rw [callN_zero]; trivial
  | succ d =>
    rw [callN_ext _ _ _ _ _ _ _ (fun fd h' => by cases hf.symm.trans h'; simp [Book.«clear»])]
    refine called hf fun h1 _ => ?_
    obtain rfl := args0 h1
    show (callN (world ++ around o) (d + 1) false ⟨ctx.sender, ctx.self, book⟩ book "clear" [] s).Then (AtPar s)
    rw [call0 (p := book) hf rfl rfl rfl clear_body]
    simp only [eval, evalArgs, bind_ok]
    -- the vault's call changes nothing in the book
    have key : (callN (world ++ around o) d true ⟨ctx.sender, ctx.self, book⟩ vault "fuel-fair-book" [] s).Then fun t => Inv t ∧ t.var book = s.var book ∧ t.map book = s.map book := by
      have k1 := all_keep (around o) d true ⟨ctx.sender, ctx.self, book⟩ vault "fuel-fair-book" [] s (.inl rfl) hu hi
      have k2 := fuel_changes o d ⟨ctx.sender, ctx.self, book⟩ [] s
      rw [← all_eq] at k2
      have same : ∀ t, ChangedOnly fuelCells s t → t.var book = s.var book ∧ t.map book = s.map book := fun t k =>
        ⟨funext fun n => k.var _ _ (by simp [fuelCells, vault, Vault.contract, book, Book.contract]), funext fun n => k.map _ _ (by simp [fuelCells])⟩
      generalize callN _ _ _ _ _ _ _ _ = y at k1 k2 ⊢
      cases y <;> first | exact ⟨k1, same _ k2⟩ | trivial
    refine vault_answer (AtPar.refl s) key (fun t ⟨_, e1, e2⟩ b b' r r' => ?_) fun x t ⟨ht, e1, e2⟩ => ?_
    · exact (MoreFills.refl _ b).same r r' e2
    · refine .upto (closeCall_upto (eval_upto (callN_upto _ d 5) _ _ _ _)) ((clear_rest (around o) d ctx.sender ctx.self x s ht).thn fun _ _ e => ?_)
      rcases e with ⟨-, rfl⟩ | ⟨-, e⟩
      · exact AtPar.refl _
      · exact fun b b' r r' => e b b' (r.same e1 e2) r'

theorem fill_cells : ∀ x ∈ Book.contract.fns, x.2.kind = .pub → x.1 ≠ "clear" →
    (.map book "fills" : Cell) ∉ cellsWritten withOld book x.1 ∧ changesOnly withOld book x.1 (cellsWritten withOld book x.1) = true := by decide +kernel
/-- **Only `clear` writes fills.** No other function of the book adds, changes or removes one. -/
theorem fills_only_clear (o : World) {f : String} {fd : FnDef} (hf : (f, fd) ∈ Book.contract.fns) (hk : fd.kind = .pub) (hc : f ≠ "clear") (d : Nat) (ctx : Ctx) (args : List Value) (s : State) :
    (callN (withOld ++ o) d true ctx book f args s).Then fun t => t.map book "fills" = s.map book "fills" := by
  have h := fill_cells _ hf hk hc
  exact Out.Then.imp (.of_leaves (changes_only' h.2 o d true ctx (.inl rfl) args s)) fun t k => k.map _ _ h.1
end Ccd015
