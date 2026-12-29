import Ccd015.Contracts
import Clarity.Auto

/-!
# Running the book's functions

`x.Runs A Q`: the run `x` ends in a value and a state for which `Q` holds, or it aborts, which it can't if `A` holds. So one statement says
both what a call does and when it can't fail; `False` for `A` says nothing about aborts.

The world is the book, the MIA token, the DAO core and any other contracts `o`, of which nothing is known.
-/
namespace Clarity
open Lean Meta Simp

def Out.Runs (A : Prop) (Q : Value → State → Prop) : Out Value → Prop
  | .ok v s => Q v s
  | .abort _ _ => ¬A
  | .ret _ _ => False
  | .stuck _ => False

namespace Out
variable {A : Prop} {Q : Value → State → Prop}
@[clar] theorem runs_ok {v s} : (Out.ok v s).Runs A Q = Q v s := rfl
@[clar] theorem runs_abort {e s} : (Out.abort e s).Runs A Q = ¬A := rfl
@[clar] theorem runs_ret {v s} : (Out.ret v s).Runs A Q = False := rfl
@[clar] theorem runs_stuck {w} : (Out.stuck w).Runs A Q = False := rfl
theorem runs_congr {x y : Out Value} (h : x = y) : x.Runs A Q = y.Runs A Q := by rw [h]

theorem Runs.use {x y : Out Value} (hx : y = x) (h : y.Runs A Q) : (∃ v s, x = .ok v s ∧ Q v s) ∨ (∃ e s, x = .abort e s) ∧ ¬A := by
  subst hx
  cases y with
  | ok v s => exact .inl ⟨v, s, rfl, h⟩
  | abort e s => exact .inr ⟨⟨e, s, rfl⟩, h⟩
  | ret => exact h.elim
  | stuck => exact h.elim
theorem Runs.imp {B : Prop} {R : Value → State → Prop} {x : Out Value} (h : x.Runs A Q) (ha : B → A) (hi : ∀ v s, Q v s → R v s) : x.Runs B R := by
  cases x <;> first | exact hi _ _ h | exact fun b => h (ha b) | exact h
theorem Runs.must {x : Out Value} (h : x.Runs A Q) (ha : A) : ∃ v s, x = .ok v s ∧ Q v s := by
  cases x <;> first | exact ⟨_, _, rfl, h⟩ | exact (h ha).elim | exact h.elim
end Out

/-- `x.Runs A Q`: run `x`, then state `Q` of its result without simplifying it. -/
simproc_decl runRuns (Out.Runs _ _ _) := fun e => do
  let e := (← instantiateMVars e).consumeMData
  let_expr Out.Runs A Q x := e | return .continue
  let r ← simpRun x
  let proof? ← r.proof?.mapM fun _ => do mkAppOptM ``Out.runs_congr #[A, Q, none, none, ← proofOf x r]
  let args := r.expr.getAppArgs
  let done (thm : Name) (rhs : Lean.Expr) : SimpM Step := do
    let step ← mkAppOptM thm (#[some A, some Q] ++ args[1:].toArray.map some)
    return .done { expr := rhs, proof? := ← match proof? with
      | none => pure step
      | some h => mkEqTrans h step }
  if r.expr.isAppOf ``Out.ok then return ← done ``Out.runs_ok (mkApp2 Q args[1]! args[2]!).headBeta
  if r.expr.isAppOf ``Out.abort then return ← done ``Out.runs_abort (mkNot A)
  if r.expr.isAppOf ``Out.ret then return ← done ``Out.runs_ret (mkConst ``False)
  if r.expr.isAppOf ``Out.stuck then return ← done ``Out.runs_stuck (mkConst ``False)
  return .done { expr := mkApp3 e.getAppFn A Q r.expr, proof? }

/-- Leave a `fold` alone, for a lemma about it. -/
simproc_decl stopFold (foldVals _ _ _ _ _ _) := fun e => return .done { expr := e }
/-- The same for a `map`. -/
simproc_decl stopMap (mapVals _ _ _ _ _) := fun e => return .done { expr := e }

/-- One step of a run, as `clar_step`, for the goals `x.Runs A Q` too. -/
syntax "run_step" ("[" (Lean.Parser.Tactic.simpStar <|> Lean.Parser.Tactic.simpErase <|> Lean.Parser.Tactic.simpLemma),* "]")? : tactic
macro_rules
  | `(tactic| run_step) => `(tactic| simp -dsimp only [clar_spec, clar, clar_find, ↓runRuns, ↓runStop, ↓runBind, ↓runIte, ↓runFit, reduceCtorEq, String.reduceEq, String.reduceLT, Nat.reduceEqDiff, Nat.reduceAdd, Nat.reduceLeDiff, ↓reduceIte, ne_eq, Nat.lt_irrefl, Nat.le_refl, Nat.zero_le, Nat.not_lt_zero, Nat.add_zero, Value.some.injEq])
  | `(tactic| run_step [$ls,*]) => `(tactic| simp -dsimp only [clar_spec, clar, clar_find, ↓runRuns, ↓runStop, ↓runBind, ↓runIte, ↓runFit, reduceCtorEq, String.reduceEq, String.reduceLT, Nat.reduceEqDiff, Nat.reduceAdd, Nat.reduceLeDiff, ↓reduceIte, ne_eq, Nat.lt_irrefl, Nat.le_refl, Nat.zero_le, Nat.not_lt_zero, Nat.add_zero, Value.some.injEq, $ls,*])

/-- If the run ends in a value, `Q` holds. This says nothing about runs that abort or get stuck. -/
def Out.May (Q : Value → State → Prop) : Out Value → Prop
  | .ok v s => Q v s
  | .ret _ _ => False
  | .abort _ _ | .stuck _ => True

namespace Out
variable {Q : Value → State → Prop}
theorem may_ok {v s} : (Out.ok v s).May Q = Q v s := rfl
theorem may_ret {v s} : (Out.ret v s).May Q = False := rfl
theorem may_abort {e s} : (Out.abort e s).May Q = True := rfl
theorem may_stuck {w} : (Out.stuck w).May Q = True := rfl
theorem may_congr {x y : Out Value} (h : x = y) : x.May Q = y.May Q := by rw [h]
theorem May.use {x y : Out Value} (hx : y = x) (h : y.May Q) : (∃ v s, x = .ok v s ∧ Q v s) ∨ (∃ e s, x = .abort e s) ∨ ∃ w, x = .stuck w := by
  subst hx
  cases y with
  | ok v s => exact .inl ⟨v, s, rfl, h⟩
  | abort e s => exact .inr (.inl ⟨e, s, rfl⟩)
  | ret => exact h.elim
  | stuck w => exact .inr (.inr ⟨w, rfl⟩)
theorem May.upto {x y : Out Value} (h : x.Upto y) (hy : y.May Q) : x.May Q := by
  rcases h with ⟨w, rfl⟩ | rfl
  · trivial
  · exact hy
theorem May.imp {R : Value → State → Prop} {x : Out Value} (h : x.May Q) (hi : ∀ v s, Q v s → R v s) : x.May R := by cases x <;> first | exact hi _ _ h | exact h | trivial
theorem Runs.may {A : Prop} {x : Out Value} (h : x.Runs A Q) : x.May Q := by cases x <;> first | exact h | trivial
end Out

/-- `x.May Q`: run `x`, then state `Q` of its result without simplifying it. -/
simproc_decl runMay (Out.May _ _) := fun e => do
  let e := (← instantiateMVars e).consumeMData
  let_expr Out.May Q x := e | return .continue
  let r ← simpRun x
  let proof? ← r.proof?.mapM fun _ => do mkAppOptM ``Out.may_congr #[Q, none, none, ← proofOf x r]
  let args := r.expr.getAppArgs
  let done (thm : Name) (rhs : Lean.Expr) : SimpM Step := do
    let step ← mkAppOptM thm (#[some Q] ++ args[1:].toArray.map some)
    return .done { expr := rhs, proof? := ← match proof? with
      | none => pure step
      | some h => mkEqTrans h step }
  if r.expr.isAppOf ``Out.ok then return ← done ``Out.may_ok (mkApp2 Q args[1]! args[2]!).headBeta
  if r.expr.isAppOf ``Out.abort then return ← done ``Out.may_abort (mkConst ``True)
  if r.expr.isAppOf ``Out.ret then return ← done ``Out.may_ret (mkConst ``False)
  if r.expr.isAppOf ``Out.stuck then return ← done ``Out.may_stuck (mkConst ``True)
  return .done { expr := mkApp2 e.getAppFn Q r.expr, proof? }

/-- `run_step` for the goals `x.May Q`. -/
syntax "run_may" ("[" (Lean.Parser.Tactic.simpStar <|> Lean.Parser.Tactic.simpErase <|> Lean.Parser.Tactic.simpLemma),* "]")? : tactic
macro_rules
  | `(tactic| run_may) => `(tactic| run_step [↓runMay])
  | `(tactic| run_may [$ls,*]) => `(tactic| run_step [↓runMay, $ls,*])

/-- A call to a read-only function has a value, or none; the state is the same. -/
theorem readOnly_run (w : World) (d inter ctx p f args s) {fd : FnDef} (h : w.find p f = some fd) (hk : fd.kind = .readOnly) :
    (callN w d inter ctx p f args s).May fun _ s' => s' = s := by
  cases d with
  | zero => rw [callN_zero]; trivial
  | succ d =>
    rw [callN_succ, h]; simp only [hk]
    split
    · trivial
    · split
      · trivial
      · split
        · generalize eval _ _ _ _ _ = r
          cases r <;> first | rfl | trivial
        · trivial

/-- For every function of the contract `C` in the world `w`: it is also found in `w ++ o`. -/
elab "clarity_found " w:ident c:ident : command => do
  let w' ← Elab.Command.liftCoreM <| realizeGlobalConstNoOverload w
  let k ← Elab.Command.liftCoreM <| realizeGlobalConstNoOverload (mkIdentFrom c (c.getId ++ `contract))
  let v ← match (unsafe Clarity.Load.evalContract k) with | m => m
  for (f, _) in v.fns do
    let thm := w' ++ `find ++ c.getId ++ Name.mkSimple f
    let new := w' ++ `found ++ c.getId ++ Name.mkSimple f
    Elab.Command.liftTermElabM do
      let info ← getConstInfo thm
      let some (_, _, rhs) := info.type.eq? | throwError "no equation"
      let value ← withLocalDeclD `o (mkConst ``World) fun o => do
        let fd := rhs.appArg!
        let pf ← mkAppOptM ``Clarity.find_append #[mkConst w', o, none, none, fd, mkConst thm]
        let lhs := mkApp3 (mkConst ``World.find) (← mkAppM ``HAppend.hAppend #[mkConst w', o]) (toExpr v.id) (toExpr f)
        let ty ← mkEq lhs rhs
        mkLambdaFVars #[o] (← mkExpectedTypeHint pf ty)
      let type ← inferType value
      addDecl <| .thmDecl { name := new, levelParams := [], type, value }
    Elab.Command.elabCommand (← `(attribute [clar_find] $(mkIdent new)))
end Clarity

namespace Ccd015
clarity_found world Book
clarity_found world Mia
clarity_found world Dao
end Ccd015
