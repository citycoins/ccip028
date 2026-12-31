import Ccd015.Fuel
import Ccd015.Mild
import Ccd015.Inside
import Clarity.Guards

/-!
# What only the DAO can do

The settings of the book and the vault, the recalls, and the vault's sales at a chosen size work only if the DAO itself is the sender, or if the caller is an extension that the DAO has enabled. A call by anyone else fails
and changes nothing.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

abbrev dao : Principal := Dao.contract.id
/-- Neither the DAO nor an enabled extension. An extension that was disabled has the entry `false`. -/
def Stranger (sender caller : Principal) (s : State) : Prop := sender ≠ dao ∧ s.map dao "Extensions" (.principal caller) ≠ some (.bool true)

/-- What may come before the check: it changes nothing but STX, for the price, and two clocks. -/
def before (w : World) (me : Principal) : Mild :=
  let cells := [.stx, .var me "batch-start", .var me "last-router-swap"]
  ⟨fun op => (op.writes me).isEmpty, fun f => changesOnly w me f cells, fun p f => changesOnly w p f cells, fun _ => false, false⟩
/-- `(try! (is-dao-or-extension))` -/
def _root_.Clarity.Expr.isDaoCheck : Expr → Bool
  | .tryE (.call f []) => f == "is-dao-or-extension"
  | _ => false
/-- The function checks who calls before it does anything else that lasts. -/
def _root_.Clarity.Expr.daoFirst (w : World) (me : Principal) : Expr → Bool
  | .let1 _ a b => a.isDaoCheck || (a.returnsErr && a.mild (before w me) && b.daoFirst w me)
  | .seq a _ => a.isDaoCheck
  | _ => false

section
variable {w : World} {me : Principal} (o : World)
theorem before_keeps {v : Principal} (d : Nat) (ctx : Ctx) (hc : ctx.self = me) (env : List (String × Value)) {e : Expr} (he : e.mild (before w me) = true) {s : State}
    (h : s.map dao "Extensions" (.principal v) ≠ some (.bool true)) : (eval ⟨callN (w ++ o) d, (w ++ o).fit⟩ ctx env e s).Then fun t => t.map dao "Extensions" (.principal v) ≠ some (.bool true) := by
  have same : ∀ {cells : List Cell} {s t : State}, Cell.map dao "Extensions" ∉ cells → ChangedOnly cells s t → s.map dao "Extensions" (.principal v) ≠ some (.bool true) → t.map dao "Extensions" (.principal v) ≠ some (.bool true) :=
    fun hn k h => by rw [k.map _ _ hn]; exact h
  refine eval_then (me := me) (who := fun _ => True) (m := before w me) ⟨fun ctx op vs s h1 _ h3 h => ?_, fun s h => h, fun s t h => h, fun ctx f vs s h1 _ hf h => ?_, fun ctx q f vs s _ _ hf h => ?_,
    fun _ _ _ _ _ _ _ hf => (by cases hf), fun h => (by cases h)⟩ ctx hc trivial env e s he h
  · have hn : op.writes ctx.self = [] := by rw [h1]; simpa [before] using h3
    exact Out.Then.imp (P := ChangedOnly [] s) (.of_leaves (evalOp_leaves (.changedOnly []) (fun c hc => by rw [hn] at hc; exact hc) .refl)) fun t ht => same (by simp) ht h
  · exact Out.Then.imp (.of_leaves (changes_only' hf o d false ctx (.inr h1) vs s)) fun t ht => same (by simp) ht h
  · exact Out.Then.imp (.of_leaves (changes_only' hf o d true ctx (.inl rfl) vs s)) fun t ht => same (by simp) ht h

/-- The check itself fails for a stranger. -/
theorem check_fails {u v : Principal} (d : Nat) (hg : ∀ t, Stranger u v t → (callN (w ++ o) d false ⟨u, v, me⟩ me "is-dao-or-extension" [] t).Fails) (hu : u ≠ dao) {a : Expr} (ha : a.isDaoCheck = true)
    (env : List (String × Value)) {s : State} (h : s.map dao "Extensions" (.principal v) ≠ some (.bool true)) :
    ∃ y : Out Value, eval ⟨callN (w ++ o) d, (w ++ o).fit⟩ ⟨u, v, me⟩ env a s = y ∧ y.Fails ∧ ∀ v t, y ≠ .ok v t := by
  obtain rfl : a = .tryE (.call "is-dao-or-extension" []) := by
    unfold Expr.isDaoCheck at ha
    split at ha <;> first | exact absurd ha Bool.false_ne_true | rw [beq_iff_eq.1 ha]
  have := hg s ⟨hu, h⟩
  refine ⟨_, rfl, ?_⟩
  simp only [eval, evalArgs, bind_ok]
  generalize callN _ _ _ _ _ _ _ _ = y at this
  cases y with
  | ok v t => rcases this with rfl | ⟨e, rfl⟩ <;> first | exact ⟨.inl rfl, fun _ _ => nofun⟩ | exact ⟨.inr ⟨_, rfl⟩, fun _ _ => nofun⟩
  | ret v t => exact ⟨this, fun _ _ => nofun⟩
  | abort => exact ⟨trivial, fun _ _ => nofun⟩
  | stuck => exact ⟨trivial, fun _ _ => nofun⟩

theorem stranger_fails {u v : Principal} (d : Nat) (hg : ∀ t, Stranger u v t → (callN (w ++ o) d false ⟨u, v, me⟩ me "is-dao-or-extension" [] t).Fails) (hu : u ≠ dao) :
    ∀ (e : Expr) (env : List (String × Value)) (s : State), Expr.daoFirst w me e = true → s.map dao "Extensions" (.principal v) ≠ some (.bool true) →
      (eval ⟨callN (w ++ o) d, (w ++ o).fit⟩ ⟨u, v, me⟩ env e s).Fails
  | .let1 n a b, env, s, he, h => by
    simp only [Expr.daoFirst, Bool.or_eq_true, Bool.and_eq_true] at he
    rcases he with ha | he
    · obtain ⟨y, hy, hf, hn⟩ := check_fails o d hg hu ha env h
      rw [eval, hy]
      cases y <;> first | exact absurd rfl (hn _ _) | exact hf
    have h1 := eval_returnsErr (callN_closes (w ++ o) d) (fit := (w ++ o).fit) ⟨u, v, me⟩ env a s he.1.1
    have h2 := before_keeps o d ⟨u, v, me⟩ rfl env he.1.2 h
    rw [eval]
    cases hy : eval ⟨callN (w ++ o) d, (w ++ o).fit⟩ ⟨u, v, me⟩ env a s <;> rw [hy] at h1 h2 <;> first | exact stranger_fails d hg hu b _ _ he.2 h2 | exact h1 | trivial
  | .seq a b, env, s, he, h => by
    obtain rfl : a = .tryE (.call "is-dao-or-extension" []) := by
      simp only [Expr.daoFirst] at he
      unfold Expr.isDaoCheck at he
      split at he <;> first | exact absurd he Bool.false_ne_true | rw [beq_iff_eq.1 he]
    have := hg s ⟨hu, h⟩
    simp only [eval, evalArgs, bind_ok]
    generalize callN _ _ _ _ _ _ _ _ = y at this
    cases y with
    | ok v t => rcases this with rfl | ⟨e, rfl⟩ <;> first | exact .inl rfl | exact .inr ⟨_, rfl⟩
    | ret v t => exact this
    | abort => trivial
    | stuck => trivial
end

theorem body_fails {w : World} {d : Nat} {inter : Bool} {ctx : Ctx} {p : Principal} {f : String} {args : List Value} {s : State} {fd : FnDef} (hf : w.find p f = some fd)
    (h : ∀ d env, (eval ⟨callN w d, w.fit⟩ (callee inter ctx p) env fd.body s).Fails) : (callN w d inter ctx p f args s).Fails := by
  cases d with
  | zero => rw [callN_zero]; trivial
  | succ d =>
    rw [callN_succ, hf]
    dsimp only
    repeat' first | trivial | split
    rename_i env _ _
    have := h d env
    generalize eval _ _ _ _ _ = r at this
    cases r <;> cases fd.kind <;> first | trivial | (rcases this with rfl | ⟨e, rfl⟩ <;> simp only [closeCall, finish] <;> (repeat' split) <;> first | trivial | exact .inl rfl | exact .inr ⟨_, rfl⟩)

/-- The DAO's own answer about someone who is not an enabled extension: anything but `true`, and nothing changes. -/
theorem ext_lookup {w : World} {ctx : Ctx} {x : Principal} {t : State} (hf : w.find dao "is-extension" = some Dao.«is-extension») (h : t.map dao "Extensions" (.principal x) ≠ some (.bool true)) (d : Nat) :
    (callN w d true ctx dao "is-extension" [.principal x] t).May fun r t' => t' = t ∧ r ≠ .bool true := by
  cases d with
  | zero => rw [callN_zero]; trivial
  | succ d =>
    rw [callN_succ, hf]
    cases hm : t.map dao "Extensions" (.principal x) with
    | none => simp [Dao.«is-extension», bindParams, takes, Shape.holds, eval, evalArgs, evalOp, bind_ok, lookup, callee, closeCall, finish, hm, Out.May]
    | some b =>
      have hb : b ≠ .bool true := fun e => h (by rw [hm, e])
      simp [Dao.«is-extension», bindParams, takes, Shape.holds, eval, evalArgs, evalOp, bind_ok, lookup, callee, closeCall, finish, hm, hb, Out.May]

/-- The check, written the same way in the book and in the vault. -/
theorem guard_body {w : World} {me u v : Principal} {n : Nat} {t : State} {env : List (String × Value)} (hf : w.find dao "is-extension" = some Dao.«is-extension») (h : Stranger u v t) (d : Nat) :
    (eval ⟨callN w d, w.fit⟩ ⟨u, v, me⟩ env (.op .mkOk [.ite (.ite (.op .isEq [.op .txSender [], .lit (.principal dao)]) (.lit (.bool true)) (.callContract dao "is-extension" [.op .contractCaller []])) (.lit (.bool true)) (.ret (.lit (.err (.uint n))))]) t).Fails := by
  have key := ext_lookup (ctx := ⟨u, v, me⟩) hf h.2 d
  have hne : allEq (Value.principal u) [.principal dao] = false := by simp [allEq, h.1]
  simp only [eval, evalArgs, evalOp, bind_ok, hne, Bool.false_eq_true, ite_false]
  generalize callN _ _ _ _ _ "is-extension" _ _ = y at key ⊢
  cases y with
  | ok r t' =>
    cases r <;> first | trivial | skip
    rename_i b
    cases b
    · exact .inr ⟨_, rfl⟩
    · exact absurd rfl key.2
  | ret => exact key.elim
  | abort => trivial
  | stuck => trivial

theorem vault_guard (o : World) (d : Nat) (u v : Principal) (t : State) (h : Stranger u v t) : (callN (all ++ o) d false ⟨u, v, vault⟩ vault "is-dao-or-extension" [] t).Fails :=
  body_fails (all.found.Vault.«is-dao-or-extension» o) fun d _ => guard_body (all.found.Dao.«is-extension» o) h d

/-- The vault's functions that are for the DAO. -/
def daoVault : List String := ["set-no-pyth-slippage-bps", "set-pyth-fee-budget", "set-maker-spread-bps", "set-window-blocks", "set-leeway-bps", "set-slippage-bps", "set-max-chunk-sats", "set-dia-band-bps",
  "set-router-cooldown", "dao-recall-sbtc", "dao-reclaim", "jing-refloor", "jing-take", "router-swap-split", "router-swap-split-dia", "sweep"]
/-- The function `f` is there, public, and checks for the DAO first. -/
def daoOnly (w : World) (me : Principal) (f : String) : Bool := match w.find me f with
  | some fd => decide (fd.kind = .pub) && fd.body.daoFirst w me
  | none => false
theorem daoVault_first : ∀ f ∈ daoVault, daoOnly all vault f = true := by decide +kernel

theorem dao_only {w : World} {me : Principal} (o : World) {f : String} (hf : daoOnly w me f = true) (hg : ∀ d u v t, Stranger u v t → (callN (w ++ o) d false ⟨u, v, me⟩ me "is-dao-or-extension" [] t).Fails)
    (d : Nat) (ctx : Ctx) (args : List Value) (s : State) (h : Stranger ctx.sender ctx.self s) :
    (callN (w ++ o) d true ctx me f args s).Fails ∧ (callN (w ++ o) d true ctx me f args s).Leaves (· = s) := by
  unfold daoOnly at hf
  split at hf
  · rename_i fd hfd
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hf
    have hfd := find_append (o := o) hfd
    have : (callN (w ++ o) d true ctx me f args s).Fails := body_fails hfd fun d env => stranger_fails o d (hg d ctx.sender ctx.self) h.1 _ _ s hf.2 h.2
    exact ⟨this, this.unchanged fun fd' e => by rw [hfd] at e; cases e; exact hf.1⟩
  · cases hf

/-- **Only the DAO can change the vault's settings, recall its sBTC, sweep it, or choose what it sells and how.** Anyone else's call fails and changes nothing. -/
theorem vault_dao_only (o : World) {f : String} (hf : f ∈ daoVault) (d : Nat) (ctx : Ctx) (args : List Value) (s : State) (h : Stranger ctx.sender ctx.self s) :
    (callN (all ++ o) d true ctx vault f args s).Fails ∧ (callN (all ++ o) d true ctx vault f args s).Leaves (· = s) :=
  dao_only o (daoVault_first f hf) (vault_guard o) d ctx args s h

/-! ## The book -/

clarity_contract Old from "mainnet/SP466FNC0P7JWTNM2R9T199QRZN1MYEDTAR0KP27.miamicoin-token.clar" at "SP466FNC0P7JWTNM2R9T199QRZN1MYEDTAR0KP27.miamicoin-token" version 1
-- `update-par` also asks the first MIA token for its supply.
clarity_world withOld := [Book, Mia, Dao, Old]
clarity_found withOld Book
clarity_found withOld Dao

def daoBook : List String := ["set-paused", "dao-recall-stx", "set-min-deposit", "update-par"]
theorem daoBook_first : ∀ f ∈ daoBook, daoOnly withOld book f = true := by decide +kernel

/-- **Only the DAO can pause the book, recall its STX, set the smallest deposit or update par.** -/
theorem book_dao_only (o : World) {f : String} (hf : f ∈ daoBook) (d : Nat) (ctx : Ctx) (args : List Value) (s : State) (h : Stranger ctx.sender ctx.self s) :
    (callN (withOld ++ o) d true ctx book f args s).Fails ∧ (callN (withOld ++ o) d true ctx book f args s).Leaves (· = s) :=
  dao_only o (daoBook_first f hf) (fun _ _ _ _ h => body_fails (withOld.found.Book.«is-dao-or-extension» o) fun d _ => guard_body (withOld.found.Dao.«is-extension» o) h d) d ctx args s h

theorem bought_cells : ∀ x ∈ Book.contract.fns, x.2.kind = .pub → x.1 ≠ "clear" →
    (.var book "total-bought-mia" : Cell) ∉ cellsWritten withOld book x.1 ∧ changesOnly withOld book x.1 (cellsWritten withOld book x.1) = true := by decide +kernel
/-- **Only `clear` changes the count of what was bought**, from which the developers' share is worked out (`dev_cap`). -/
theorem bought_only_clear (o : World) {f : String} {fd : FnDef} (hf : (f, fd) ∈ Book.contract.fns) (hk : fd.kind = .pub) (hc : f ≠ "clear") (d : Nat) (ctx : Ctx) (args : List Value) (s : State) :
    (callN (withOld ++ o) d true ctx book f args s).Then fun t => t.var book "total-bought-mia" = s.var book "total-bought-mia" := by
  have h := bought_cells _ hf hk hc
  exact Out.Then.imp (.of_leaves (changes_only' h.2 o d true ctx (.inl rfl) args s)) fun t k => k.var _ _ h.1
end Ccd015
