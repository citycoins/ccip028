import Ccd015.Fuel
import Ccd015.Flow
import Ccd015.Mild

/-!
# What the vault can lose in one call

The vault's STX and sBTC leave only inside its `as-contract?` blocks, and there by no more than the allowances (`block_caps`). This adds up the blocks of each function that does not empty the vault on purpose.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- What the parts of the vault outside its `as-contract?` blocks change: two clocks. -/
def clocks : List Cell := [.var vault "batch-start", .var vault "last-router-swap"]
/-- The vault's functions without such a block, and what it calls outside of one. -/
def quietOwn : List String := ["is-dao-or-extension", "sbtc-balance", "ask-of", "floor-of", "phase-limit", "window-open", "window-elapsed", "check-amount", "close-if-empty", "chunk-amount", "sweep-amount", "cooldown-tick",
  "floor-out", "is-empty", "open-window", "market-total", "restarts-window", "zest-route", "get-no-pyth-price", "get-dia-price"]
def quietOther : List Fn := [(market, "get-current-cycle"), (market, "get-token-x-deposit"), (market, "get-token-x-parked"), (market, "get-token-x-pending-deposit"), (market, "get-min-deposits"),
  (market, "get-taker-rebate-bps-for"), (sbtc, "get-balance"), (Dao.contract.id, "is-extension")]
/-- An expression outside the blocks. -/
def quietly' : Mild := ⟨fun op => (op.writes vault).all (clocks.contains ·), (quietOwn.contains ·), fun p f => quietOther.contains (p, f), fun _ => false, false⟩

theorem quiet_own : ∀ f ∈ quietOwn, changesOnly all vault f clocks = true := by decide +kernel
theorem quiet_other : ∀ x ∈ quietOther, changesOnly all x.1 x.2 clocks = true := by decide +kernel

/-- It keeps whatever the clocks have nothing to do with. -/
theorem quiet_then {P : State → Prop} (hP : ∀ s t, P s → ChangedOnly clocks s t → P t) (d : Nat) (u v : Principal) (env : List (String × Value)) {e : Expr} (he : e.mild quietly' = true) {s : State} (h : P s) :
    (eval ⟨callN (all ++ o) d, (all ++ o).fit⟩ ⟨u, v, vault⟩ env e s).Then P := by
  refine eval_then (me := vault) (who := fun _ => True) (m := quietly') ⟨fun ctx op vs s h1 _ h3 h => ?_, fun s h => hP _ _ h (ChangedOnly.clearMoved .refl), fun s t h => hP _ _ h (ChangedOnly.addMoved .refl), fun ctx f vs s h1 _ hf h => ?_,
    fun ctx q f vs s _ _ hf h => ?_, fun _ _ _ _ _ _ _ hf => (by cases hf), fun h => (by cases h)⟩ ⟨u, v, vault⟩ rfl trivial env e s he h
  · refine Out.Then.imp (P := ChangedOnly clocks s) (.of_leaves (evalOp_leaves (.changedOnly clocks) (fun c hc => ?_) .refl)) fun t ht => hP _ _ h ht
    rw [h1] at hc
    simpa using List.all_eq_true.1 h3 c hc
  · exact Out.Then.imp (P := ChangedOnly clocks s) (.of_leaves (changes_only' (quiet_own f (by simpa [quietly'] using hf)) o d false ctx (.inr h1) vs s)) fun t ht => hP _ _ h ht
  · exact Out.Then.imp (P := ChangedOnly clocks s) (.of_leaves (changes_only' (quiet_other (q, f) (by simpa [quietly'] using hf)) o d true ctx (.inl rfl) vs s)) fun t ht => hP _ _ h ht

/-- One of the vault's functions without a block. -/
theorem own_then {P : State → Prop} (hP : ∀ s t, P s → ChangedOnly clocks s t → P t) (d : Nat) (u v : Principal) {f : String} (hf : f ∈ quietOwn) (args : List Value) {s : State} (h : P s) :
    (callN (all ++ o) d false ⟨u, v, vault⟩ vault f args s).Then P :=
  Out.Then.imp (P := ChangedOnly clocks s) (.of_leaves (changes_only' (quiet_own f hf) o d false ⟨u, v, vault⟩ (.inr rfl) args s)) fun _ ht => hP _ _ h ht

/-- If the run goes on with a value, `Q` holds; if it ends the function early, `P`. -/
def _root_.Clarity.Out.Fin (Q : Value → State → Prop) (P : State → Prop) : Out Value → Prop
  | .ok v s => Q v s
  | .ret _ s => P s
  | .abort _ _ | .stuck _ => True

section
variable {h : Handler} {ctx : Ctx} {env : List (String × Value)} {P : State → Prop} {Q : Value → State → Prop} {s : State}
theorem fin_of {x : Out Value} (h : x.Then P) : x.Fin (fun _ => P) P := by cases x <;> first | exact h | trivial
theorem fin_weaken {x : Out Value} {P' : State → Prop} (h : x.Fin Q P) (hi : ∀ t, P t → P' t) : x.Fin Q P' := by cases x <;> first | exact hi _ h | exact h | trivial
theorem fin_imp {x : Out Value} {Q' : Value → State → Prop} (h : x.Fin Q P) (hi : ∀ v t, Q v t → Q' v t) : x.Fin Q' P := by cases x <;> first | exact hi _ _ h | exact h | trivial
theorem then_let {n : String} {a b : Expr} (h1 : (eval h ctx env a s).Fin Q P) (h2 : ∀ v t, Q v t → (eval h ctx ((n, v) :: env) b t).Then P) : (eval h ctx env (.let1 n a b) s).Then P := by
  rw [eval]; cases hy : eval h ctx env a s <;> rw [hy] at h1 <;> first | exact h2 _ _ h1 | exact h1 | trivial
theorem then_seq {a b : Expr} (h1 : (eval h ctx env a s).Fin Q P) (h2 : ∀ v t, Q v t → (eval h ctx env b t).Then P) : (eval h ctx env (.seq a b) s).Then P := by
  rw [eval]; cases hy : eval h ctx env a s <;> rw [hy] at h1 <;> first | exact h2 _ _ h1 | exact h1 | trivial
theorem call1_fin {f : String} {a : Expr} {Q' : Value → State → Prop} (h1 : (eval h ctx env a s).Fin Q P) (h2 : ∀ v t, Q v t → (h.call false ctx ctx.self f [v] t).Fin Q' P) : (eval h ctx env (.call f [a]) s).Fin Q' P := by
  simp only [eval, evalArgs]
  cases hy : eval h ctx env a s <;> rw [hy] at h1 <;> first | exact h2 _ _ h1 | exact h1 | trivial
theorem then_ite {a b c : Expr} {Q' : State → Prop} (h1 : (eval h ctx env a s).Fin (fun _ => Q') P) (h2 : ∀ t, Q' t → (eval h ctx env b t).Then P) (h3 : ∀ t, Q' t → (eval h ctx env c t).Then P) : (eval h ctx env (.ite a b c) s).Then P := by
  rw [eval]
  cases hy : eval h ctx env a s <;> rw [hy] at h1 <;> first | exact h1 | trivial | skip
  rename_i v t
  cases v <;> first | trivial | skip
  rename_i b'
  cases b' <;> first | exact h2 _ h1 | exact h3 _ h1
theorem fin_try {a : Expr} (h1 : (eval h ctx env a s).Fin (fun _ t => P t) P) : (eval h ctx env (.tryE a) s).Fin (fun _ t => P t) P := by
  rw [eval]; cases hy : eval h ctx env a s with
  | ok v t => rw [hy] at h1; cases v <;> first | exact h1 | trivial
  | ret v t => rw [hy] at h1; exact h1
  | abort => trivial
  | stuck => trivial
end

theorem body_then {w : World} {d : Nat} {inter : Bool} {ctx : Ctx} {p : Principal} {f : String} {args : List Value} {s : State} {fd : FnDef} {P : State → Prop} (hf : w.find p f = some fd) (hs : P s)
    (h : ∀ env, bindParams fd.params args = some env → (eval ⟨callN w d, w.fit⟩ (callee inter ctx p) env fd.body s).Then P) : (callN w (d + 1) inter ctx p f args s).Then P := by
  rw [callN_succ, hf]
  dsimp only
  split
  · trivial
  · split
    · trivial
    · rename_i env he
      split
      · exact Out.Then.closeCall (h env he) hs
      · trivial

/-- Since `s0`, the vault lost at most `a` uSTX and `b` satoshi. -/
structure Purse (s0 : State) (a b : Nat) (t : State) : Prop where
  stx : s0.stx vault ≤ t.stx vault + a
  ft : s0.ft sbtc "sbtc-token" vault ≤ t.ft sbtc "sbtc-token" vault + b
theorem Purse.quiet {s0 : State} {a b : Nat} (s t : State) (h : Purse s0 a b s) (k : ChangedOnly clocks s t) : Purse s0 a b t :=
  ⟨by rw [k.stx (by simp [clocks])]; exact h.stx, by rw [k.ft _ _ (by simp [clocks])]; exact h.ft⟩
theorem Purse.mono {s0 : State} {a b a' b' : Nat} {t : State} (h : Purse s0 a b t) (h1 : a ≤ a') (h2 : b ≤ b') : Purse s0 a' b' t := ⟨by have := h.stx; omega, by have := h.ft; omega⟩
theorem Purse.start {s : State} {a b : Nat} : Purse s a b s := ⟨Nat.le_add_right .., Nat.le_add_right ..⟩

/-- A block in the middle of a function: whatever its allowances `as` turn out to be, the total stays within `a'` and `b'`. -/
theorem purse_block {d : Nat} {u v : Principal} {env : List (String × Value)} {ks : List Allow} {es : List Expr} {body : Expr} {s0 s : State} {a b a' b' : Nat} {vs : List Value}
    (h : Purse s0 a b s) (h1 : evalArgs ⟨callN (all ++ o) d, (all ++ o).fit⟩ ⟨u, v, vault⟩ env es s = .ok vs s)
    (h2 : ∀ as, mkAllowances ks vs = some as → hasAll as = false ∧ a + capStx as ≤ a' ∧ (b + capFt sbtc "sbtc-token" as ≤ b' ∨ s0.ft sbtc "sbtc-token" vault ≤ b')) :
    (eval ⟨callN (all ++ o) d, (all ++ o).fit⟩ ⟨u, v, vault⟩ env (.asContract ks es body) s).Then (Purse s0 a' b') := by
  rw [eval, h1]
  simp only [bind_ok]
  split
  · rename_i as e
    obtain ⟨h3, h4, h5⟩ := h2 as e
    exact (block_caps h3 s).imp fun t k => ⟨by have := h.stx; have := k.1; omega, by have := h.ft; have := k.2 sbtc "sbtc-token"; rcases h5 with h5 | h5 <;> omega⟩
  · trivial

/-- `vault-mid` pays the oracle no more than the fee budget, and changes nothing but STX. -/
theorem mid_pays (d : Nat) (u v : Principal) (upd : Value) (k : Nat) (s : State) :
    (callN (all ++ o) (d + 1) false ⟨u, v, vault⟩ vault "vault-mid" [upd, .uint k] s).Then fun t => ChangedOnly [.stx] s t ∧ s.stx vault ≤ t.stx vault + k := by
  have only := changes_only' (show changesOnly all vault "vault-mid" [.stx] = true by decide +kernel) o (d + 1) false ⟨u, v, vault⟩ (.inr rfl) [upd, .uint k] s
  have cost : (callN (all ++ o) (d + 1) false ⟨u, v, vault⟩ vault "vault-mid" [upd, .uint k] s).Then (Purse s (0 + k) (0 + 0)) :=
    body_then (all.found.Vault.«vault-mid» o) Purse.start fun env he => by
      cases he; exact purse_block o (vs := [.uint k]) (Purse.start (a := 0) (b := 0)) rfl fun as e => by cases e; exact ⟨rfl, Nat.le_refl _, .inl (Nat.le_refl _)⟩
  generalize callN _ _ _ _ _ _ _ _ = y at only cost
  cases y <;> first | exact ⟨only, by have := cost.stx; omega⟩ | trivial

/-- The price as the functions of the vault ask for it: what they do next starts with at most the fee budget less. -/
theorem mid_try (d : Nat) (u v : Principal) {env : List (String × Value)} {upd : Value} {e : Expr} {keep : Nat} {s : State} (h1 : lookup env "update" = some upd)
    (h2 : eval ⟨callN (all ++ o) (d + 1), (all ++ o).fit⟩ ⟨u, v, vault⟩ env e s = .ok (.uint keep) s) :
    (eval ⟨callN (all ++ o) (d + 1), (all ++ o).fit⟩ ⟨u, v, vault⟩ env (.tryE (.call "vault-mid" [.var "update", e])) s).Fin (fun _ => Purse s keep 0) (Purse s keep 0) := by
  refine fin_try (fin_of ?_)
  have hq := mid_pays o d u v upd keep s
  simp only [eval, evalArgs, h1, h2, bind_ok]
  exact hq.imp fun t ht => ⟨ht.2, by rw [ht.1.ft _ _ (by simp)]; exact Nat.le_add_right ..⟩

/-- **`jing-place` costs the vault no STX but the oracle fee**, which is at most the fee budget. -/
theorem place_costs (d : Nat) (ctx : Ctx) (args : List Value) {s : State} {keep : Nat} (hk : s.var vault "pyth-fee-budget" = some (.uint keep)) :
    (callN (all ++ o) (d + 2) true ctx vault "jing-place" args s).Then fun t => s.stx vault ≤ t.stx vault + keep := by
  refine Out.Then.imp (P := Purse s keep (s.ft sbtc "sbtc-token" vault)) ?_ fun t h => h.stx
  refine body_then (all.found.Vault.«jing-place» o) Purse.start fun env he => ?_
  rcases args with _ | ⟨upd, _ | ⟨y, l⟩⟩ <;> try (cases he; done)
  cases he
  simp only [callee, Vault.«jing-place», ite_true]
  have wide : ∀ t, Purse s keep 0 t → Purse s keep (s.ft sbtc "sbtc-token" vault) t := fun t h => h.mono (Nat.le_refl _) (Nat.zero_le _)
  have q1 : ∀ (e : Expr), e.mild quietly' = true → ∀ env t, Purse s keep 0 t → (eval ⟨callN (all ++ o) (d + 1), (all ++ o).fit⟩ ⟨ctx.sender, ctx.self, vault⟩ env e t).Fin (fun _ => Purse s keep 0) (Purse s keep (s.ft sbtc "sbtc-token" vault)) :=
    fun e he env t h => fin_weaken (fin_of (quiet_then o (P := Purse s keep 0) Purse.quiet (d + 1) ctx.sender ctx.self env he h)) wide
  -- the price, for which the vault pays the oracle
  refine then_let (Q := fun _ => Purse s keep 0) ?_ fun fl t1 h1 => ?_
  · exact call1_fin (fin_weaken (mid_try o d _ _ rfl (by simp only [eval, evalArgs, bind_ok, evalOp, hk])) wide) fun v t h => fin_weaken (fin_of (own_then o Purse.quiet (d + 1) _ _ (by decide) [v] h)) wide
  -- the balance and the checks
  refine then_let (q1 _ (by decide) _ _ h1) fun am t2 h2 => ?_
  refine then_seq (q1 _ (by decide) _ _ h2) fun _ t3 h3 => ?_
  refine then_seq (q1 _ (by decide) _ _ h3) fun _ t4 h4 => ?_
  refine then_seq (q1 _ (by decide) _ _ h4) fun _ t5 h5 => ?_
  -- the deposit: no STX, and any amount of sBTC
  refine then_seq (Q := fun _ => Purse s keep (s.ft sbtc "sbtc-token" vault)) (fin_try (fin_of (purse_block o h5 (vs := [.principal sbtc, am]) rfl fun as e => ?_))) fun _ t6 h6 => ?_
  · cases am <;> first | (cases e; exact ⟨rfl, Nat.le_refl _, .inr (Nat.le_refl _)⟩) | cases e
  exact quiet_then o Purse.quiet (d + 1) _ _ _ (by decide) h6

/-! ## `router-swap` -/

theorem cap_one (p : Principal) (n : String) (a k : Nat) : capFt p n [.ft p n a, .stx k] = a := by simp [capFt, Allowance.ftLimit]
theorem cap_stx (p : Principal) (n : String) (a k : Nat) : capStx [.ft p n a, .stx k] = k := by simp [capStx, Allowance.stxLimit]

/-- One chunk at most. -/
theorem chunk_small (d : Nat) (u v : Principal) (bal : Value) {s : State} {c : Nat} (hc : s.var vault "max-chunk-sats" = some (.uint c)) :
    (callN (all ++ o) (d + 1) false ⟨u, v, vault⟩ vault "chunk-amount" [bal] s).Fin (fun r t => t = s ∧ ∀ a, r = .uint a → a ≤ c) (fun t => t = s) := by
  rw [callN_succ, show (all ++ o).find vault "chunk-amount" = some Vault.«chunk-amount» from all.found.Vault.«chunk-amount» o]
  by_cases ht : takes Vault.«chunk-amount».types [bal] = true
  · obtain ⟨b, rfl⟩ : ∃ b, bal = .uint b := by cases bal <;> first | exact ⟨_, rfl⟩ | (exfalso; revert ht; simp [takes, Vault.«chunk-amount», Shape.holds, Shape.holdsFields]; try (split <;> simp))
    by_cases h : b ≤ c <;> simp [Vault.«chunk-amount», bindParams, eval, evalArgs, evalOp, bind_ok, lookup, hc, callee, closeCall, h, Out.Fin, takes, finish, Shape.holds]
  · simp [Vault.«chunk-amount», bindParams, Out.Fin] at ht ⊢
    simp [ht]

/-- After the price: only STX and the clocks have changed, and at most the fee budget is gone. -/
structure Priced (s : State) (keep : Nat) (t : State) : Prop where
  only : ChangedOnly (.stx :: clocks) s t
  stx : s.stx vault ≤ t.stx vault + keep
theorem Priced.quiet {s0 : State} {keep : Nat} (s t : State) (h : Priced s0 keep s) (k : ChangedOnly clocks s t) : Priced s0 keep t :=
  ⟨h.only.trans (k.mono fun _ => List.mem_cons_of_mem _), by rw [k.stx (by simp [clocks])]; exact h.stx⟩
theorem Priced.purse {s0 : State} {keep : Nat} {t : State} (h : Priced s0 keep t) : Purse s0 keep 0 t := ⟨h.stx, by rw [h.only.ft _ _ (by simp [clocks])]; exact Nat.le_add_right ..⟩

theorem priced_try (d : Nat) (u v : Principal) {env : List (String × Value)} {upd : Value} {e : Expr} {keep : Nat} {s0 s : State} (h0 : ChangedOnly clocks s0 s) (h1 : lookup env "update" = some upd)
    (h2 : eval ⟨callN (all ++ o) (d + 1), (all ++ o).fit⟩ ⟨u, v, vault⟩ env e s = .ok (.uint keep) s) :
    (eval ⟨callN (all ++ o) (d + 1), (all ++ o).fit⟩ ⟨u, v, vault⟩ env (.tryE (.call "vault-mid" [.var "update", e])) s).Fin (fun _ => Priced s0 keep) (Priced s0 keep) := by
  refine fin_try (fin_of ?_)
  have hq := mid_pays o d u v upd keep s
  simp only [eval, evalArgs, h1, h2, bind_ok]
  exact hq.imp fun t ht => ⟨(h0.mono fun _ => List.mem_cons_of_mem _).trans (ht.1.mono (by simp)), by rw [← h0.stx (by simp [clocks])]; exact ht.2⟩

theorem mins_are (d : Nat) (ctx : Ctx) {s : State} {m n : Nat} (hm : s.var market "min-token-x-deposit" = some (.uint m)) (hn : s.var market "min-token-y-deposit" = some (.uint n)) :
    callN (all ++ o) (d + 1) true ctx market "get-min-deposits" [] s = .ok (.tuple [("min-token-x", .uint m), ("min-token-y", .uint n)]) s := by
  rw [callN_succ, show (all ++ o).find market "get-min-deposits" = some Market.«get-min-deposits» from all.found.Market.«get-min-deposits» o]
  simp [Market.«get-min-deposits», bindParams, eval, evalArgs, evalOp, bind_ok, callee, closeCall, takes, hm, hn]
  rfl

/-- **`router-swap` costs the vault at most two fee budgets of STX, and at most one chunk and twice the market's minimum of sBTC**, whoever calls it and whatever the router does. -/
theorem router_costs (d : Nat) (ctx : Ctx) (args : List Value) {s : State} {keep c m n : Nat} (hk : s.var vault "pyth-fee-budget" = some (.uint keep)) (hc : s.var vault "max-chunk-sats" = some (.uint c))
    (hm : s.var market "min-token-x-deposit" = some (.uint m)) (hn : s.var market "min-token-y-deposit" = some (.uint n)) :
    (callN (all ++ o) (d + 2) true ctx vault "router-swap" args s).Then (Purse s (2 * keep) (c + 2 * m)) := by
  refine body_then (all.found.Vault.«router-swap» o) Purse.start fun env he => ?_
  rcases args with _ | ⟨upd, _ | ⟨y, l⟩⟩ <;> try (cases he; done)
  cases he
  simp only [callee, Vault.«router-swap», ite_true]
  have w0 : ∀ t, ChangedOnly clocks s t → Purse s (2 * keep) (c + 2 * m) t := fun t h => Purse.quiet s t Purse.start h
  have w1 : ∀ t, Priced s keep t → Purse s (2 * keep) (c + 2 * m) t := fun t h => h.purse.mono (by omega) (Nat.zero_le _)
  have q0 : ∀ (e : Expr), e.mild quietly' = true → ∀ env t, ChangedOnly clocks s t → (eval ⟨callN (all ++ o) (d + 1), (all ++ o).fit⟩ ⟨ctx.sender, ctx.self, vault⟩ env e t).Fin (fun _ => ChangedOnly clocks s) (Purse s (2 * keep) (c + 2 * m)) :=
    fun e he env t h => fin_weaken (fin_of (quiet_then o (P := ChangedOnly clocks s) (fun _ _ => ChangedOnly.trans) (d + 1) ctx.sender ctx.self env he h)) w0
  have q1 : ∀ (e : Expr), e.mild quietly' = true → ∀ env t, Priced s keep t → (eval ⟨callN (all ++ o) (d + 1), (all ++ o).fit⟩ ⟨ctx.sender, ctx.self, vault⟩ env e t).Fin (fun _ => Priced s keep) (Purse s (2 * keep) (c + 2 * m)) :=
    fun e he env t h => fin_weaken (fin_of (quiet_then o (P := Priced s keep) Priced.quiet (d + 1) ctx.sender ctx.self env he h)) w1
  -- balance, amount, budget
  refine then_let (q0 _ (by decide) _ _ .refl) fun bal t1 h1 => ?_
  refine then_let (Q := fun r t => ChangedOnly clocks s t ∧ ∀ a, r = .uint a → a ≤ c) ?_ fun am t2 ⟨h2, ha⟩ => ?_
  · have := chunk_small o d ctx.sender ctx.self bal (s := t1) (c := c) (by rw [h1.var _ _ (by simp [clocks])]; exact hc)
    simp only [eval, evalArgs, lookup, bind_ok, ite_true]
    exact fin_weaken (fin_imp this fun r t h => ⟨h.1 ▸ h1, h.2⟩) fun t h => w0 t (h ▸ h1)
  refine then_let (Q := fun r t => ChangedOnly clocks s t ∧ r = .uint keep) ?_ fun bu t3 ⟨h3, hb⟩ => ?_
  · simp only [eval, evalArgs, evalOp, bind_ok, h2.var vault "pyth-fee-budget" (by simp [clocks]), hk]
    exact ⟨h2, rfl⟩
  subst hb
  -- the price
  refine then_let (fin_weaken (priced_try o d ctx.sender ctx.self h3 rfl rfl) w1) fun mid t4 h4 => ?_
  refine then_let (q1 _ (by decide) _ _ h4) fun lim t5 h5 => ?_
  refine then_let (Q := fun r t => Priced s keep t ∧ r = .tuple [("min-token-x", .uint m), ("min-token-y", .uint n)]) ?_ fun mins t6 ⟨h6, hmin⟩ => ?_
  · simp only [eval, evalArgs, bind_ok]
    erw [mins_are o d _ (by rw [h5.only.var _ _ (by simp [clocks])]; exact hm) (by rw [h5.only.var _ _ (by simp [clocks])]; exact hn)]
    exact ⟨h5, rfl⟩
  subst hmin
  refine then_seq (q1 _ (by decide) _ _ h6) fun _ t7 h7 => ?_
  refine then_seq (q1 _ (by decide) _ _ h7) fun _ t8 h8 => ?_
  refine then_seq (q1 _ (by decide) _ _ h8) fun _ t9 h9 => ?_
  refine then_seq (q1 _ (by decide) _ _ h9) fun _ t10 h10 => ?_
  -- the sale
  refine then_let (Q := fun _ => Purse s (2 * keep) (c + 2 * m)) (fin_try (fin_of ?_)) fun res t11 h11 => ?_
  · by_cases hu : ∃ a, am = .uint a
    · obtain ⟨a, rfl⟩ := hu
      have hac := ha a rfl
      by_cases h2m : 2 * m ≤ maxUint
      · by_cases hs : a + 2 * m ≤ maxUint
        · refine purse_block o h10.purse (vs := [.principal sbtc, .uint (a + 2 * m), .uint keep]) ?_ fun as e => ?_
          · simp [evalArgs, eval, evalOp, bind_ok, lookup, arith, step, h2m, hs]; rfl
          · cases e; exact ⟨rfl, by rw [cap_stx]; omega, .inl (by show 0 + capFt sbtc "sbtc-token" [.ft sbtc "sbtc-token" (a + 2 * m), .stx keep] ≤ _; rw [cap_one]; omega)⟩
        · simp [evalArgs, eval, evalOp, lookup, arith, step, h2m, hs, Out.Then, Out.bind]
      · simp [evalArgs, eval, evalOp, lookup, arith, step, h2m, Out.Then, Out.bind]
    · cases am <;> first
        | exact absurd ⟨_, rfl⟩ hu
        | (by_cases h2m : 2 * m ≤ maxUint <;> simp [evalArgs, eval, evalOp, lookup, arith, step, arithInt, h2m, Out.Then, Out.bind])
  exact quiet_then o Purse.quiet (d + 1) _ _ _ (by decide) h11
end Ccd015
