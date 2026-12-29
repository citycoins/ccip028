import Clarity.Auto

/-!
# What a function can change, next to any other contracts

`callN_changesOnly_append` is about calls from other contracts. This is the same for a call inside the contract, so also for its private functions.
-/
namespace Ccd015
open Clarity

theorem changes_only {w : World} {p : Principal} {f : String} {cells : List Cell} (h : changesOnly w p f cells = true) (o : World) (d : Nat) (ctx : Ctx) (args : List Value) (s : State) :
    (callN (w ++ o) d true ctx p f args s).Keeps cells s := callN_changesOnly_append h o d ctx args s

theorem changes_only' {w : World} {p : Principal} {f : String} {cells : List Cell} (h : changesOnly w p f cells = true) (o : World) (d : Nat) (inter : Bool) (ctx : Ctx) (hi : inter = true ∨ ctx.self = p)
    (args : List Value) (s : State) : (callN (w ++ o) d inter ctx p f args s).Keeps cells s :=
  callN_leaves (l := { cells }) (.changedOnly cells) (fun _ _ h => absurd h (by simp)) 30 d inter ctx p f [] args s ⟨by simp, by simp, by simp⟩ (fun _ _ _ => callInside_append rfl _ _ _ _ h) trivial hi
end Ccd015
