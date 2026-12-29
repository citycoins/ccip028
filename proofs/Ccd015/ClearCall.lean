import Ccd015.Others

/-!
# The book's own functions, and all calls together
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

/-- A call to a public function without arguments, in terms of its body. -/
theorem call0 {w : World} {d : Nat} {ctx : Ctx} {p : Principal} {f : String} {s : State} {fd : FnDef} {b : Expr} (hf : w.find p f = some fd) (hk : fd.kind = .pub) (hp : fd.params = []) (ht : fd.types = [])
    (hb : fd.body = b) : callN w (d + 1) false ctx p f [] s = closeCall .pub s (eval ⟨callN w d, w.fit⟩ ctx [] b s) := by
  subst hb
  rw [callN_succ, hf]
  simp [hk, hp, ht, bindParams, takes, callee]

theorem clear_body : Book.«clear».body = .let1 "fueled" (.matchRes (.callContract (.contract 32153036021279864200481066319758226432430515945472 "ccd016-swap-vault-mia-v2") "fuel-fair-book" [])
    "pushed" (.lit (.bool true)) "no-stx" (.lit (.bool false))) clearRest := rfl

/-- What the book makes of the vault's answer: whatever it is, the rest runs with `fueled` true or false. -/
theorem vault_answer {P Q : State → Prop} {y : Out Value} {s : State} {g : Value → State → Out Value} (h : Q s) (key : y.Then P) (hi : ∀ t, P t → Q t)
    (rest : ∀ (x : Bool) t, P t → (closeCall .pub s (g (.bool x) t)).Then Q) :
    (closeCall .pub s ((y.bind fun v s => match v with | .ok _ => .ok (.bool true) s | .err _ => .ok (.bool false) s | _ => .stuck (.illTyped "match")).bind g)).Then Q := by
  cases y with
  | ok r t => cases r <;> first | exact rest _ t key | trivial
  | ret r t => exact Out.Then.closeCall (P := Q) (hi _ key) h
  | abort => trivial
  | stuck => trivial

/-- **`clear` with its call to the vault**, of which nothing is known but that it keeps the property. -/
theorem clear_keeps {d : Nat} (ih : AllKeep o d) (u v : Principal) (hw : u ≠ book) {s : State} (h : Inv s) :
    (callN (world ++ o) (d + 1) false ⟨u, v, book⟩ book "clear" [] s).Then Inv := by
  have rest : ∀ (x : Bool) (t : State), Inv t → (closeCall .pub s (eval ⟨callN (world ++ o) d, (world ++ o).fit⟩ ⟨u, v, book⟩ [("fueled", .bool x)] clearRest t)).Then Inv := fun x t ht =>
    .upto (closeCall_upto (eval_upto (callN_upto _ d 5) _ _ _ _)) ((clear_rest o d u v x s ht).thn fun _ _ e => e.ends.inv h)
  rw [call0 (p := book) (world.found.Book.«clear» o) rfl rfl rfl clear_body]
  simp only [eval, evalArgs, bind_ok]
  have key := ih true ⟨u, v, book⟩ (.contract 32153036021279864200481066319758226432430515945472 "ccd016-swap-vault-mia-v2") "fuel-fair-book" [] s (.inl rfl) hw h
  generalize callN _ _ _ _ _ _ _ _ = y at key ⊢
  exact vault_answer h key (fun _ h => h) rest
end Ccd015
