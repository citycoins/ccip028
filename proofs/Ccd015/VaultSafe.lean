import Ccd015.Spends
import Ccd015.DaoOnly

/-!
# What anyone can take from the vault

`fuel-fair-book`, `jing-place` and `router-swap` have their own theorems (`fuel_run`, `place_costs`, `router_costs`). The other functions that anyone can call take nothing.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- `quiet_then`, for an expression that may also call the vault's functions `xs`, which keep `P` as well. -/
theorem quiet_then' {P : State → Prop} (hP : ∀ s t, P s → ChangedOnly clocks s t → P t) (d : Nat) (xs : List String) (ys : List Fn)
    (hx : ∀ f ∈ xs, ∀ ctx vs s, ctx.self = vault → P s → (callN (all ++ o) d false ctx vault f vs s).Then P) (hy : ∀ x ∈ ys, ∀ ctx vs s, ctx.self = vault → P s → (callN (all ++ o) d true ctx x.1 x.2 vs s).Then P)
    (u v : Principal) (env : List (String × Value)) {e : Expr} (he : e.mild ⟨quietly'.op, fun f => quietOwn.contains f || xs.contains f, fun p f => quietOther.contains (p, f) || ys.contains (p, f), fun _ => false, false⟩ = true)
    {s : State} (h : P s) : (eval ⟨callN (all ++ o) d, (all ++ o).fit⟩ ⟨u, v, vault⟩ env e s).Then P := by
  refine eval_then (me := vault) (who := fun _ => True) (m := ⟨_, _, _, _, _⟩) ⟨fun ctx op vs s h1 _ h3 h => ?_, fun s h => hP _ _ h (ChangedOnly.clearMoved .refl), fun s t h => hP _ _ h (ChangedOnly.addMoved .refl), fun ctx f vs s h1 _ hf h => ?_,
    fun ctx q f vs s h1 _ hf h => ?_, fun _ _ _ _ _ _ _ hf => (by cases hf), fun h => (by cases h)⟩ ⟨u, v, vault⟩ rfl trivial env e s he h
  · refine Out.Then.imp (P := ChangedOnly clocks s) (.of_leaves (evalOp_leaves (.changedOnly clocks) (fun c hc => ?_) .refl)) fun t ht => hP _ _ h ht
    rw [h1] at hc
    simpa using List.all_eq_true.1 h3 c hc
  · rcases Bool.or_eq_true_iff.1 hf with hf | hf
    · exact Out.Then.imp (P := ChangedOnly clocks s) (.of_leaves (changes_only' (quiet_own f (by simpa using hf)) o d false ctx (.inr h1) vs s)) fun t ht => hP _ _ h ht
    · exact hx f (by simpa using hf) ctx vs s h1 h
  · rcases Bool.or_eq_true_iff.1 hf with hf | hf
    · exact Out.Then.imp (P := ChangedOnly clocks s) (.of_leaves (changes_only' (quiet_other (q, f) (by simpa using hf)) o d true ctx (.inl rfl) vs s)) fun t ht => hP _ _ h ht
    · exact hy (q, f) (by simpa using hf) ctx vs s h1 h

/-- To bring the vault's sBTC home from the market costs it nothing. -/
theorem reclaim_free {s0 : State} (d : Nat) (ctx : Ctx) (hc : ctx.self = vault) (args : List Value) {s : State} (h0 : Purse s0 0 0 s) : (callN (all ++ o) d false ctx vault "reclaim-core" args s).Then (Purse s0 0 0) := by
  cases d with
  | zero => rw [callN_zero]; trivial
  | succ d =>
    refine body_then (all.found.Vault.«reclaim-core» o) h0 fun env he => ?_
    have hc' : callee false ctx vault = ⟨ctx.sender, ctx.caller, vault⟩ := by rw [← hc]; rfl
    rw [hc']
    have q := fun (e : Expr) (he : e.mild quietly' = true) env t (h : Purse s0 0 0 t) => fin_of (quiet_then o (P := Purse s0 0 0) Purse.quiet d ctx.sender ctx.caller env he h)
    simp only [Vault.«reclaim-core»]
    refine then_let (q _ (by decide) _ _ h0) fun _ t1 h1 => ?_
    refine then_let (q _ (by decide) _ _ h1) fun _ t2 h2 => ?_
    refine then_let (q _ (by decide) _ _ h2) fun _ t3 h3 => ?_
    refine then_let (q _ (by decide) _ _ h3) fun _ t4 h4 => ?_
    refine then_ite (q _ (by decide) _ _ h4) (fun t5 h5 => ?_) fun t5 h5 => ?_
    · refine then_let (fin_try (fin_of (purse_block o h5 (vs := []) rfl fun as e => by cases e; exact ⟨rfl, Nat.le_refl _, .inl (Nat.le_refl _)⟩))) fun _ t6 h6 => ?_
      exact quiet_then o Purse.quiet d _ _ _ (by decide) h6
    · exact quiet_then o Purse.quiet d _ _ _ (by decide) h5

/-- An expression in the contract `me` that writes nothing. -/
def reads (me : Principal) : Mild := ⟨fun op => (op.writes me).isEmpty, fun f => changesOnly all me f [], fun p f => changesOnly all p f [], fun _ => false, false⟩
theorem reads_only {me : Principal} (d : Nat) (u v : Principal) (env : List (String × Value)) {e : Expr} (he : e.mild (reads me) = true) (s : State) :
    (eval ⟨callN (all ++ o) d, (all ++ o).fit⟩ ⟨u, v, me⟩ env e s).Then (ChangedOnly [] s) := by
  refine eval_then (me := me) (who := fun _ => True) (m := reads me) ⟨fun ctx op vs t h1 _ h3 h => ?_, fun t h => h.trans (.clearMoved .refl), fun t _ h => h.trans (.addMoved .refl), fun ctx f vs t h1 _ hf h => ?_, fun ctx q f vs t _ _ hf h => ?_,
    fun _ _ _ _ _ _ _ hf => (by cases hf), fun h => (by cases h)⟩ ⟨u, v, me⟩ rfl trivial env e s he .refl
  · have hn : op.writes ctx.self = [] := by rw [h1]; simpa [reads] using h3
    exact Out.Then.imp (P := ChangedOnly [] t) (.of_leaves (evalOp_leaves (.changedOnly []) (fun c hc => by rw [hn] at hc; exact hc) .refl)) fun _ ht => h.trans ht
  · exact Out.Then.imp (.of_leaves (changes_only' hf o d false ctx (.inr h1) vs t)) fun _ ht => h.trans ht
  · exact Out.Then.imp (.of_leaves (changes_only' hf o d true ctx (.inl rfl) vs t)) fun _ ht => h.trans ht

theorem close_then {P : State → Prop} {r : Out Value} {s : State} (k : Fit) (h : r.Then P) : (k.close r s).Then P := by
  cases k with
  | declared => exact h
  | fits t => cases r <;> first
    | exact h
    | (show Out.Then P (if _ then _ else _); split <;> first | exact h | trivial)
  | _ => trivial

/-- sBTC that somebody sends to the vault. -/
theorem sbtc_in (d : Nat) (ctx : Ctx) (am : Value) (t : State) :
    (callN (all ++ o) d true ctx sbtc "transfer" [am, .principal rewards, .principal vault, .none] t).Then fun t' => t.ft sbtc "sbtc-token" vault ≤ t'.ft sbtc "sbtc-token" vault := by
  cases d with
  | zero => rw [callN_zero]; trivial
  | succ d =>
    refine body_then (all.found.Sbtc.«transfer» o) (Nat.le_refl _) fun env he => ?_
    cases he
    have r := fun (e : Expr) (he : e.mild (reads sbtc) = true) env t1 (h : t.ft sbtc "sbtc-token" vault ≤ t1.ft sbtc "sbtc-token" vault) =>
      fin_of (P := fun t' => t.ft sbtc "sbtc-token" vault ≤ t'.ft sbtc "sbtc-token" vault) ((reads_only o d ctx.sender ctx.self env he t1).imp fun _ k => by rw [k.ft _ _ (by simp)]; exact h)
    simp only [callee, ite_true, Sbtc.«transfer»]
    refine then_seq (r _ (by decide +kernel) _ _ (Nat.le_refl _)) fun _ t1 h1 => ?_
    refine then_seq (Q := fun _ t' => t.ft sbtc "sbtc-token" vault ≤ t'.ft sbtc "sbtc-token" vault) (fin_try (fin_of ?_)) fun _ t2 h2 => ?_
    · have hne : rewards ≠ vault := by simp [rewards, vault, Rewards.contract, Vault.contract]
      cases am <;> simp only [eval, evalArgs, lookup, bind_ok, evalOp, String.reduceEq, ite_true, ite_false] <;> first | trivial | skip
      repeat' split
      all_goals first | exact h1 | trivial | skip
      simp only [Out.Then, State.move, State.setFt, and_self, true_and, hne.symm, ite_true, ite_false]
      simp
      omega
    · exact Out.Then.imp (P := ChangedOnly [] t2) (reads_only o d _ _ _ (by decide +kernel) t2) fun _ k => by rw [k.ft _ _ (by simp)]; exact h2

/-- The rewards treasury sends sBTC to the vault, and takes none. -/
theorem treasury_gives (d : Nat) (u v : Principal) (am : Value) (t : State) :
    (callN (all ++ o) d true ⟨u, v, vault⟩ rewards "withdraw-ft" [.principal sbtc, am, .principal vault] t).Then fun t' => t.ft sbtc "sbtc-token" vault ≤ t'.ft sbtc "sbtc-token" vault := by
  cases d with
  | zero => rw [callN_zero]; trivial
  | succ d =>
    have r := fun (e : Expr) (he : e.mild (reads rewards) = true) env t1 (h : ChangedOnly [] t t1) => fin_weaken (fin_of ((reads_only o d u vault env he t1).imp fun _ k => h.trans k)) (P' := fun t' => t.ft sbtc "sbtc-token" vault ≤ t'.ft sbtc "sbtc-token" vault) fun _ k => by rw [k.ft _ _ (by simp)]; exact Nat.le_refl _
    refine body_then (all.found.Rewards.«withdraw-ft» o) (Nat.le_refl _) fun env he => ?_
    cases he
    simp only [callee, ite_true, Rewards.«withdraw-ft»]
    refine then_seq (r _ (by decide +kernel) _ _ .refl) fun _ t1 h1 => ?_
    refine then_seq (r _ (by decide +kernel) _ _ h1) fun _ t2 h2 => ?_
    refine then_seq (r _ (by decide +kernel) _ _ h2) fun _ t3 h3 => ?_
    simp only [eval, evalArgs, lookup, bind_ok, String.reduceEq, ite_true, ite_false]
    have h0 : t.ft sbtc "sbtc-token" vault ≤ t3.ft sbtc "sbtc-token" vault := by rw [h3.ft _ _ (by simp)]; exact Nat.le_refl _
    split
    · trivial
    · exact close_then _ ((sbtc_in o d ⟨rewards, rewards, rewards⟩ am t3).imp fun _ k => Nat.le_trans h0 k)

/-- Functions that anyone can call and that take nothing from the vault. -/
def freeOnes : List String := ["is-dao-or-extension", "callback", "jing-reclaim", "close-batch"]
theorem free_mild : ∀ f ∈ freeOnes, ((all.find vault f).map fun fd => fd.body.mild ⟨quietly'.op, fun f => quietOwn.contains f || ["reclaim-core"].contains f, fun p f => quietOther.contains (p, f) || (([] : List Fn).contains (p, f)), fun _ => false, false⟩) = some true := by decide +kernel
theorem free_ones {f : String} (hf : f ∈ freeOnes) (d : Nat) (ctx : Ctx) (args : List Value) (s : State) : (callN (all ++ o) d true ctx vault f args s).Then (Purse s 0 0) := by
  have h := free_mild f hf
  cases d with
  | zero => rw [callN_zero]; trivial
  | succ d =>
    simp only [Option.map_eq_some_iff] at h
    obtain ⟨fd, hfd, he⟩ := h
    refine body_then (find_append (o := o) hfd) Purse.start fun env _ => ?_
    exact quiet_then' o Purse.quiet d ["reclaim-core"] [] (fun g hg ctx vs s hc h => by obtain rfl := List.mem_singleton.1 hg; exact reclaim_free o d ctx hc vs h) (by simp) _ _ env he Purse.start

/-- `fund-from-treasury` takes nothing either. -/
theorem fund_free (d : Nat) (ctx : Ctx) (args : List Value) (s : State) : (callN (all ++ o) d true ctx vault "fund-from-treasury" args s).Then (Purse s 0 0) := by
  have only := changes_only' (show changesOnly all vault "fund-from-treasury" [.var vault "batch-start", .ft sbtc "sbtc-token"] = true by decide +kernel) o d true ctx (.inl rfl) args s
  have gain : (callN (all ++ o) d true ctx vault "fund-from-treasury" args s).Then fun t => s.ft sbtc "sbtc-token" vault ≤ t.ft sbtc "sbtc-token" vault := by
    cases d with
    | zero => rw [callN_zero]; trivial
    | succ d =>
      refine body_then (all.found.Vault.«fund-from-treasury» o) (Nat.le_refl _) fun env _ => ?_
      have r := fun (e : Expr) (he : e.mild quietly' = true) env (t1 : State) (h : s.ft sbtc "sbtc-token" vault ≤ t1.ft sbtc "sbtc-token" vault) =>
        fin_of (P := fun t => s.ft sbtc "sbtc-token" vault ≤ t.ft sbtc "sbtc-token" vault) (quiet_then o (fun (a b : State) h k => by rw [k.ft _ _ (by simp [clocks])]; exact h) d ctx.sender ctx.self env he h)
      simp only [callee, ite_true, Vault.«fund-from-treasury»]
      refine then_let (r _ (by decide +kernel) _ _ (Nat.le_refl _)) fun am t1 h1 => ?_
      refine then_let (r _ (by decide +kernel) _ _ h1) fun co t2 h2 => ?_
      refine then_seq (r _ (by decide +kernel) _ _ h2) fun _ t3 h3 => ?_
      refine then_seq (Q := fun _ t => s.ft sbtc "sbtc-token" vault ≤ t.ft sbtc "sbtc-token" vault) (fin_try (fin_of ?_)) fun _ t4 h4 => ?_
      · simp only [eval, evalArgs, evalOp, evalPure, lookup, bind_ok, String.reduceEq, ite_true, ite_false]
        exact (treasury_gives o d ctx.sender ctx.self am t3).imp fun _ k => Nat.le_trans h3 k
      · exact quiet_then o (P := fun t => s.ft sbtc "sbtc-token" vault ≤ t.ft sbtc "sbtc-token" vault) (fun (a b : State) h k => by rw [k.ft _ _ (by simp [clocks])]; exact h) d _ _ _ (by decide +kernel) h4
  generalize callN _ _ _ _ _ _ _ _ = y at only gain
  cases y <;> first | exact ⟨by rw [only.stx (by simp)]; exact Nat.le_refl _, gain⟩ | trivial

/-- What anyone else than the DAO can call: `fuel-fair-book` sends STX to the book, `jing-place` offers the sBTC on the market, `router-swap` sells a chunk, and the others take nothing. -/
def anyones : List String := freeOnes ++ ["fund-from-treasury", "fuel-fair-book", "jing-place", "router-swap"]
/-- These and the DAO's are all: every other function of the vault is private or changes nothing. -/
theorem all_listed : ∀ x ∈ Vault.contract.fns, x.2.kind = .priv ∨ x.1 ∈ anyones ∨ x.1 ∈ daoVault ∨ changesOnly all vault x.1 [] = true := by decide +kernel

/-- **What one call by anyone else than the DAO can take from the vault, whatever they call and whatever the router and other unknown contracts do.**
STX: at most two oracle fee budgets, unless the call is `fuel-fair-book`, which sends all but one budget to the book. sBTC: at most one chunk and twice the market's minimum, unless the call is `jing-place`, which offers it on
the market in the vault's name. -/
theorem anyone_takes (d : Nat) (ctx : Ctx) (f : String) (args : List Value) {s : State} {keep c m n : Nat} (hs : Stranger ctx.sender ctx.self s) (hk : s.var vault "pyth-fee-budget" = some (.uint keep)) (hc : s.var vault "max-chunk-sats" = some (.uint c))
    (hm : s.var market "min-token-x-deposit" = some (.uint m)) (hn : s.var market "min-token-y-deposit" = some (.uint n)) :
    (callN (all ++ o) (d + 2) true ctx vault f args s).Then fun t =>
      (f ≠ "fuel-fair-book" → s.stx vault ≤ t.stx vault + 2 * keep) ∧ (f ≠ "jing-place" → s.ft sbtc "sbtc-token" vault ≤ t.ft sbtc "sbtc-token" vault + (c + 2 * m)) := by
  have same : ∀ t, Purse s 0 0 t → (f ≠ "fuel-fair-book" → s.stx vault ≤ t.stx vault + 2 * keep) ∧ (f ≠ "jing-place" → s.ft sbtc "sbtc-token" vault ≤ t.ft sbtc "sbtc-token" vault + (c + 2 * m)) :=
    fun t h => ⟨fun _ => by have := h.stx; omega, fun _ => by have := h.ft; omega⟩
  cases hf : all.find vault f with
  | none =>
    rw [callN_succ, show (all ++ o).find vault f = none by rw [find_ours (by simp [all]), hf]]
    trivial
  | some fd =>
    obtain ⟨c', hc', hid, hl⟩ := find_some hf
    have hv : c' = Vault.contract := by
      simp only [all, List.mem_cons, List.not_mem_nil, or_false] at hc'
      rcases hc' with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> first | rfl | exact absurd hid (by decide +kernel)
    subst hv
    rcases all_listed _ (lookup_mem hl) with h | h | h | h
    · rw [callN_succ, find_append hf]
      have h' : fd.kind = .priv := h
      simp [h', Out.Then]
    · simp only [anyones, List.mem_append, List.mem_cons, List.not_mem_nil, or_false] at h
      rcases h with h | rfl | rfl | rfl | rfl
      · exact (free_ones o h (d + 2) ctx args s).imp same
      · exact (fund_free o (d + 2) ctx args s).imp same
      · have := changes_only' (show changesOnly all vault "fuel-fair-book" [.var vault "batch-start", .stx] = true by decide +kernel) o (d + 2) true ctx (.inl rfl) args s
        exact Out.Then.imp (.of_leaves this) fun t k => ⟨fun h => absurd rfl h, fun _ => by rw [k.ft _ _ (by simp)]; exact Nat.le_add_right ..⟩
      · exact (place_costs o d ctx args hk).imp fun t k => ⟨fun _ => by omega, fun h => absurd rfl h⟩
      · exact (router_costs o d ctx args hk hc hm hn).imp fun t k => ⟨fun _ => k.stx, fun _ => k.ft⟩
    · exact Out.Then.imp (.of_leaves (vault_dao_only o h (d + 2) ctx args s hs).2) fun t e => same t (by rw [e]; exact Purse.start)
    · exact Out.Then.imp (.of_leaves (changes_only' h o (d + 2) true ctx (.inl rfl) args s)) fun t k => same t (Purse.quiet _ _ Purse.start (k.mono (by simp)))
end Ccd015
