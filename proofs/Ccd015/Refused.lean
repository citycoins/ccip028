import Ccd015.ClearAlways

/-!
# The book refuses what its rules don't allow

`Enter.lean`, `Leave.lean` and `ClearAlways.lean` prove that a call works if its rules hold. Here is the other direction: if one of the rules doesn't hold, the call fails. So no `withdraw`
works in a freeze unless the book is paused, no deposit is over 10 million MIA, and no `clear` comes early.

The state `s` is any for which `Inv` holds. That's every state of the chain (`Reached.inv`), and every call keeps it (`all_keep`), so it also holds when a contract calls
the book in the middle of a transaction. The caller `c` is the sender, or any contract that
the sender called.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- The call failed: it returned an error and the state is as before, or it was aborted. The chain undoes a transaction that is aborted. -/
def Refused (s : State) (y : Out Value) : Prop := (∃ e, y = .ok (.err e) s) ∨ ∃ e t, y = .abort e t

theorem EndsBy.refused {P : Prop} {s : State} {y : Out Value} (h : y.Runs False (EndsBy P s)) (no : ¬ P) : Refused s y := by
  cases y with
  | ok r t => rcases h with ⟨⟨e, rfl⟩, rfl⟩ | ⟨-, p⟩ <;> first | exact .inl ⟨e, rfl⟩ | exact absurd p no
  | abort e t => exact .inr ⟨e, t, rfl⟩
  | ret => exact h.elim
  | stuck => exact h.elim

/-- **A deposit that breaks a rule is refused**: if the book is paused or par isn't set, into a pool that doesn't exist, of nothing or more than 10 million MIA or more than the sender has, into a second
pool, or if the position stays below the minimum deposit. -/
theorem deposit_refused {s : State} (h : Inv s) {b : Abs} (hr : Rep s.var s.map b) {q : Principal} (hq : q ≠ book) {p a : Nat} (no : ¬ DepositRules s b q p a) (d : Nat) (c : Principal) :
    Refused s (contractCall (world ++ o) (d + 6) q c book "deposit" [.uint p, .uint a] s) := by
  have hf := world.found.Book.«deposit» o
  rw [contractCall, callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hf.symm.trans h'; simp [Book.«deposit»]]
  exact EndsBy.refused (deposit_run o d q c h hq p a) fun f => no (f b hr)

/-- **A withdrawal that breaks a rule is refused**: in a freeze (unless the book is paused), of nothing or more than the unsold MIA, or if less than the minimum deposit would stay. -/
theorem withdraw_refused {s : State} (h : Inv s) {b : Abs} (hr : Rep s.var s.map b) {q : Principal} {a : Nat} (no : ∀ x, ¬ MayLeave s b q x a) (d : Nat) (c : Principal) :
    Refused s (contractCall (world ++ o) (d + 6) q c book "withdraw" [.uint a] s) := by
  have hf := world.found.Book.«withdraw» o
  rw [contractCall, callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hf.symm.trans h'; simp [Book.«withdraw»]]
  exact EndsBy.refused (withdraw_run o d q c h a) fun f => (f b hr).elim no

/-- **A move that breaks a rule is refused**: if the book is paused, to the same pool or one that doesn't exist, with nothing unsold, or in a freeze to a more expensive pool. -/
theorem move_refused {s : State} (h : Inv s) {b : Abs} (hr : Rep s.var s.map b) {q : Principal} {p : Nat} (no : ∀ x, ¬ MoveRules s b q x p) (d : Nat) (c : Principal) :
    Refused s (contractCall (world ++ o) (d + 6) q c book "move" [.uint p] s) := by
  have hf := world.found.Book.«move» o
  rw [contractCall, callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hf.symm.trans h'; simp [Book.«move»]]
  exact EndsBy.refused (move_run o d q c h p) fun f => (f b hr).elim no

/-- `clear` after the vault's call: not due, so an error. -/
theorem clear_rest_refused (d : Nat) (u v : Principal) (x : Bool) (s0 : State) {s : State} (h : Inv s) (no : ∀ n, ¬ Due s n) :
    ∃ e, closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩ [("fueled", .bool x)] clearRest s) = .ok (.err e) s0 := by
  suffices H : (closeCall .pub s0 (eval ⟨callN (world ++ o) (d + 5), (world ++ o).fit⟩ ⟨u, v, book⟩ [("fueled", .bool x)] clearRest s)).Runs True fun r t => (∃ e, r = .err e) ∧ t = s0 by
    obtain ⟨r, t, e, ⟨w, rfl⟩, rfl⟩ := H.must trivial; exact ⟨w, e⟩
  obtain ⟨b, O, M, h, -⟩ := h
  have k1 := budget_run o (d + 4) u v h.rep
  obtain ⟨c1, h1⟩ := h.rep.paused
  obtain ⟨n2, h2⟩ := h.rep.epoch
  obtain ⟨n3, h3⟩ := h.rep.closes
  have w1 := h1
  have w2 := h2
  have w3 := h3
  rw [clearRest_cut]
  simp only [clearRest, Book.«clear»]
  simp only [clar_find] at h1 h2 h3 k1 ⊢
  run_step
  generalize hy : callN _ _ _ _ _ "get-budget" _ _ = y
  obtain rfl := hy.symm.trans k1
  cases c1
  case true => run_step [h1, h2]; exact ⟨⟨_, rfl⟩, rfl⟩
  by_cases c2 : 0 < n2
  case neg => run_step [h1, h2, c2]; exact ⟨⟨_, rfl⟩, rfl⟩
  by_cases c3 : n3 ≤ s.burnHeight
  case neg => run_step [h1, h2, h3, c2, c3]; exact ⟨⟨_, rfl⟩, rfl⟩
  exact absurd ⟨w1, w2, c2, n3, w3, c3⟩ (no n2)

/-- **A clear that isn't due is refused**: if the book is paused, before the first par, or while the window is open. It changes nothing: the vault keeps its STX too. -/
theorem clear_refused {s : State} (h : Inv s) (hb : Balanced s) {keep : Nat} (up : VaultUp s keep) (no : ∀ n, ¬ Due s n) (d : Nat) (u c : Principal) :
    ∃ e, contractCall (all ++ o) (d + 6) u c book "clear" [] s = .ok (.err e) s := by
  have ext : callN (all ++ o) (d + 5) true ⟨u, c, book⟩ vault "fuel-fair-book" [] s = callN (all ++ o) (d + 5) false ⟨u, book, vault⟩ vault "fuel-fair-book" [] s :=
    callN_ext _ (d + 4) _ _ _ _ _ fun fd h' => by cases (all.found.Vault.«fuel-fair-book» o).symm.trans h'; simp [Vault.«fuel-fair-book»]
  have only := fuel_changes o (d + 5) ⟨u, c, book⟩ [] s
  have run := fuel_run o d u book up hb
  rw [← all_eq] at ext only run ⊢
  have hf := world.found.Book.«clear» (around o)
  rw [contractCall, callN_ext _ (d + 5) _ _ _ _ _ fun fd h' => by cases hf.symm.trans h'; simp [Book.«clear»], call0 (p := book) hf rfl rfl rfl clear_body]
  simp only [eval, evalArgs, bind_ok]
  have go : ∀ r t, callN (world ++ around o) (d + 5) true ⟨u, c, book⟩ vault "fuel-fair-book" [] s = .ok r t → ((∃ v, r = .ok v) ∨ ∃ v, r = .err v) → Inv t → (∀ n, ¬ Due t n) →
      ∃ e, closeCall .pub s (((callN (world ++ around o) (d + 5) true ⟨u, c, book⟩ vault "fuel-fair-book" [] s).bind fun v s => match v with | .ok _ => .ok (.bool true) s | .err _ => .ok (.bool false) s | _ => .stuck (.illTyped "match")).bind
        fun v s => eval ⟨callN (world ++ around o) (d + 5), (world ++ around o).fit⟩ ⟨u, c, book⟩ [("fueled", v)] clearRest s) = .ok (.err e) s := fun r t e hr ht hn =>
    vault_answered (P := fun z => ∃ e, z = .ok (.err e) s) e hr fun x => clear_rest_refused (around o) d u c x s ht hn
  rcases run with ⟨-, e⟩ | ⟨-, r, t, e, h1, -⟩
  · exact go _ _ (ext.trans e) (.inr ⟨_, rfl⟩) h no
  · rw [ext, e] at only
    have hv : t.var book = s.var book := funext fun n => only.var _ _ (by simp [fuelCells, vault, Vault.contract, book, Book.contract])
    have hm : t.map book = s.map book := funext fun n => only.map _ _ (by simp [fuelCells])
    have hft : t.ft = s.ft := funext fun c => funext fun n => only.ft _ _ (by simp [fuelCells])
    have hbook : s.stx book ≤ t.stx book := by rw [h1]; simp only [↓reduceIte]; exact Nat.le_add_right _ _
    refine go _ _ (ext.trans e) (.inl ⟨_, rfl⟩) (h.kept hv hm hbook (by rw [hft]; exact Nat.le_refl _)) fun n due => no n ?_
    exact ⟨by rw [← hv]; exact due.paused, by rw [← hv]; exact due.epoch, due.started, by rw [← hv, ← only.block.2.2.1]; exact due.over⟩
end Ccd015
