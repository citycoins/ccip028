import Ccd015.ClearOk
import Ccd015.Fuel

/-!
# Nobody can block `clear`

With the real vault, next to the real sBTC token and market: a clear that is due works, in every state that the chain can get to. What sellers do can't change that.
-/
namespace Ccd015
open Clarity
variable (o : World)

theorem Rep.same {s t : State} {b : Abs} (r : Rep s.var s.map b) (hv : t.var book = s.var book) (hm : t.map book = s.map book) : Rep t.var t.map b := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> first
    | (rw [hm]; first | exact r.pool | exact r.fill | exact r.pos)
    | (rw [hv]; first | exact r.owed | exact r.spent | exact r.unowned | exact r.par | exact r.paused | exact r.minDeposit | exact r.epoch | exact r.closes | exact r.bought | exact r.burned)
theorem Counters.same {s t : State} {b : Abs} (h : Counters s b) (hv : t.var book = s.var book) (hb : t.burnHeight = s.burnHeight) : Counters t b :=
  ⟨h.spent, by rw [hv]; exact h.bought, by rw [hv]; exact h.burned, by rw [hv]; exact h.epoch, by rw [hb]; exact h.clock⟩

/-- **A clear that is due always works.** `s` is any state that the chain can get to; the book isn't paused, an epoch has started and its window is over (`Due`); the vault is deployed (`VaultUp`);
and no amount or counter is astronomically large (`Sizes`). Then `clear`, sent by anyone, returns `ok` and opens the next window. The developers get the first 20 million MIA of all that was ever bought and no more (`ClearedFrom`). -/
theorem clear_always_works {s : State} (h : Reached (around o) s) {n keep : Nat} (due : Due s n) (up : VaultUp s keep) (hz : ∀ b, Rep s.var s.map b → Sizes s b) (d : Nat) (u : Principal) :
    ∃ v t, transact (all ++ o) (d + 6) u book "clear" [] s = .ok (.ok v) t ∧ ClearedFrom n s (.ok v) t := by
  obtain ⟨⟨b, O, M, g, hf⟩, hb⟩ := h.inv
  have hz := hz b g.rep
  have ext : callN (all ++ o) (d + 5) true ⟨u, u, book⟩ vault "fuel-fair-book" [] s = callN (all ++ o) (d + 5) false ⟨u, book, vault⟩ vault "fuel-fair-book" [] s :=
    callN_ext _ (d + 4) _ _ _ _ _ fun fd h' => by cases (all.found.Vault.«fuel-fair-book» o).symm.trans h'; simp [Vault.«fuel-fair-book»]
  have only := fuel_changes o (d + 5) ⟨u, u, book⟩ [] s
  rw [← all_eq] at ext only ⊢
  rcases fuel_run o d u book up hb with ⟨-, e⟩ | ⟨hk, r, t, e, h1, h2⟩
  · rw [← all_eq] at e
    exact clear_answered (around o) d u (ext.trans e) (.inr ⟨_, rfl⟩) g hf hb hz due
  · rw [← all_eq] at e
    rw [ext, e] at only
    have hne : vault ≠ book := by simp [vault, Vault.contract, book, Book.contract]
    have hne' : book ≠ vault := Ne.symm hne
    have hv : t.var book = s.var book := funext fun n => only.var _ _ (by simp [fuelCells, hne'])
    have hm : t.map book = s.map book := funext fun n => only.map _ _ (by simp [fuelCells])
    have hft : t.ft = s.ft := funext fun c => funext fun n => only.ft _ _ (by simp [fuelCells])
    have hsup : t.supply = s.supply := funext fun c => funext fun n => only.supply _ _ (by simp [fuelCells])
    have hburn : t.burnHeight = s.burnHeight := only.block.2.2.1
    have hbook : s.stx book ≤ t.stx book := by rw [h1]; simp only [↓reduceIte]; exact Nat.le_add_right _ _
    have hbt : Balanced t := by
      refine ⟨by rw [hft, hsup]; exact hb.ft, by rw [hsup]; exact hb.supply, ?_, by rw [h2]; exact hb.stxSupply⟩
      rw [h2]
      refine hb.stx.transfer hne (a := s.stx vault - keep) (Nat.sub_le ..) ?_ ?_ fun q q1 q2 => ?_
      · rw [h1]; simp only [hne, ↓reduceIte]; omega
      · rw [h1]; simp only [↓reduceIte]
      · rw [h1]; simp only [q1, q2, ↓reduceIte]
    have g' : Good t b O 0 M := ⟨g.rep.same hv hm, g.core, g.owed, Nat.le_trans g.stx hbook, g.spent, g.par⟩
    have hz' : Sizes t b := ⟨hz.toCounters.same hv hburn, hz.par, hz.fills, by rw [hsup]; exact hz.mia, by rw [h2]; exact hz.stx⟩
    have due' : Due t n := ⟨by rw [hv]; exact due.paused, by rw [hv]; exact due.epoch, due.started, by rw [hv, hburn]; exact due.over⟩
    obtain ⟨v, t', e1, B, e2, e3⟩ := clear_answered (around o) d u (ext.trans e) (.inl ⟨_, rfl⟩) g' (by rw [hft]; exact hf) hbt hz' due'
    exact ⟨v, t', e1, B, by rw [← hv]; exact e2, by rw [← hft]; exact e3⟩

/-- What the developers get from clears that buy `As`, one after the other, when `B` was bought before. -/
def devShare : Nat → List Nat → Nat
  | _, [] => 0
  | B, A :: As => (min (B + A) CAP - min B CAP) + devShare (B + A) As
/-- **All clears together send the developers at most 20 million MIA**, and exactly the first 20 million that are bought. -/
theorem dev_cap : ∀ (As : List Nat), devShare 0 As = min As.sum CAP := by
  have : ∀ (As : List Nat) (B : Nat), devShare B As + min B CAP = min (B + As.sum) CAP := fun As => by
    induction As with
    | nil => intro B; simp [devShare]
    | cons A As ih => intro B; have := ih (B + A); simp only [devShare, List.sum_cons]; unfold CAP at *; omega
  intro As; have := this As 0; unfold CAP at *; omega

/-- What sellers, and anyone for them, can call. The other functions that change anything are `clear`, and `set-paused`, `dao-recall-stx`, `set-min-deposit` and `update-par`, which are the DAO's (`book_dao_only`). -/
def sellerCalls : List String := ["deposit", "withdraw", "move", "claim", "claim-for", "claim-many"]

/-- **No call of a seller can take back that a clear is due**: none changes the pause, the epoch, its end or the clock. -/
theorem sellers_cannot_block {f : String} (hf : f ∈ sellerCalls) {s t : State} {n : Nat} (due : Due s n) {d : Nat} {ctx : Ctx} {args : List Value} {r : Value}
    (e : callN (all ++ o) d true ctx book f args s = .ok r t) : Due t n := by
  have k : (callN (all ++ o) d true ctx book f args s).Keeps sellerCells s := changes_only (List.all_eq_true.1 (show (sellerCalls.all fun f => changesOnly all book f sellerCells) = true by decide +kernel) f hf) o d ctx args s
  rw [e] at k
  have var : ∀ n, n ≠ "owed-ustx" → n ≠ "total-spent-ustx" → n ≠ "unowned-mia" → t.var book n = s.var book n := fun n a1 a2 a3 => k.var _ _ (by simp [sellerCells, a1, a2, a3])
  exact ⟨by rw [var _ (by simp) (by simp) (by simp)]; exact due.paused, by rw [var _ (by simp) (by simp) (by simp)]; exact due.epoch, due.started,
    by rw [var _ (by simp) (by simp) (by simp), k.block.2.2.1]; exact due.over⟩
end Ccd015
