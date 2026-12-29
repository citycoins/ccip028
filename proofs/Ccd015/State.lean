import Ccd015.Runs
import Ccd015.Model

/-! # How the book's storage holds the records of `Model.lean` -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

abbrev book : Principal := Book.contract.id
abbrev mia : Principal := Mia.contract.id

def Pool.value (x : Pool) : Value := .tuple [("fills", .uint x.fills), ("mia", .uint x.mia), ("owed", .uint x.owed), ("sellers", .uint x.sellers)]
def Fill.value (x : Fill) : Value := .tuple [("mia-after", .uint x.after), ("mia-before", .uint x.before), ("ustx", .uint x.ustx)]
def Pos.value (x : Pos) : Value := .tuple [("amount", .uint x.amount), ("next-fill", .uint x.next), ("pool", .uint x.pool)]
def fillKey (p i : Nat) : Value := .tuple [("index", .uint i), ("pool", .uint p)]

/-- The book's variables and maps hold the records `b`. -/
structure Rep (var : Principal → String → Option Value) (map : Principal → String → Value → Option Value) (b : Abs) : Prop where
  pool : ∀ p, map book "pools" (.uint p) = (b.pool p).map Pool.value
  fill : ∀ p i, map book "fills" (fillKey p i) = (b.fill p i).map Fill.value
  pos : ∀ q, map book "positions" (.principal q) = (b.pos q).map Pos.value
  owed : var book "owed-ustx" = some (.uint b.owed)
  spent : var book "total-spent-ustx" = some (.uint b.spent)
  unowned : var book "unowned-mia" = some (.uint b.unowned)
  par : var book "par-scaled" = some (.uint b.par)
  paused : ∃ x, var book "paused" = some (.bool x)
  minDeposit : ∃ n, var book "min-deposit" = some (.uint n)
  epoch : ∃ n, var book "epoch" = some (.uint n)
  closes : ∃ n, var book "closes-at" = some (.uint n)
  bought : ∃ n, var book "total-bought-mia" = some (.uint n)
  burned : ∃ n, var book "total-unowned-burned" = some (.uint n)

/-- Storage holds only one set of records. -/
theorem Rep.unique {v m} {b b' : Abs} (h : Rep v m b) (h' : Rep v m b') : b = b' := by
  have pool : b.pool = b'.pool := funext fun p => by
    have := (h.pool p).symm.trans (h'.pool p)
    cases e : b.pool p <;> cases e' : b'.pool p <;> simp only [e, e', Option.map_none, Option.map_some, reduceCtorEq, Option.some.injEq] at this ⊢
    rename_i x y; cases x; cases y; simp only [Pool.value, Value.tuple.injEq, List.cons.injEq, Prod.mk.injEq, Value.uint.injEq, true_and, and_true] at this; simp [this]
  have fill : b.fill = b'.fill := funext fun p => funext fun i => by
    have := (h.fill p i).symm.trans (h'.fill p i)
    cases e : b.fill p i <;> cases e' : b'.fill p i <;> simp only [e, e', Option.map_none, Option.map_some, reduceCtorEq, Option.some.injEq] at this ⊢
    rename_i x y; cases x; cases y; simp only [Fill.value, Value.tuple.injEq, List.cons.injEq, Prod.mk.injEq, Value.uint.injEq, true_and, and_true] at this; simp [this]
  have pos : b.pos = b'.pos := funext fun q => by
    have := (h.pos q).symm.trans (h'.pos q)
    cases e : b.pos q <;> cases e' : b'.pos q <;> simp only [e, e', Option.map_none, Option.map_some, reduceCtorEq, Option.some.injEq] at this ⊢
    rename_i x y; cases x; cases y; simp only [Pos.value, Value.tuple.injEq, List.cons.injEq, Prod.mk.injEq, Value.uint.injEq, true_and, and_true] at this; simp [this]
  have o := h.owed.symm.trans h'.owed; have t := h.spent.symm.trans h'.spent; have u := h.unowned.symm.trans h'.unowned; have p := h.par.symm.trans h'.par
  simp only [Option.some.injEq, Value.uint.injEq] at o t u p
  cases b; cases b'; simp_all

/-- **What is kept.** `O` uSTX is owed to sellers and `pend` has been paid but not yet taken off `owed-ustx`; the pools have `M` micro-MIA.
The book holds the STX it owes. -/
structure Good (s : State) (b : Abs) (O pend M : Nat) : Prop where
  rep : Rep s.var s.map b
  core : Core b O M
  owed : O + pend ≤ b.owed
  stx : O ≤ s.stx book
  spent : b.owed ≤ b.spent
  par : b.par ≠ 1

/-- The property of all states: the above with nothing pending, and the book holds the MIA of its pools and the MIA to burn. -/
def Inv (s : State) : Prop := ∃ b O M, Good s b O 0 M ∧ M + b.unowned ≤ s.ft mia "miamicoin" book

theorem Rep.now {v m b} (h : Rep v m b) (p : Nat) : m book "pools" (.uint p) = none ∧ b.now p = ⟨0, 0, 0, 0⟩ ∨ m book "pools" (.uint p) = some (b.now p).value := by
  rw [h.pool]; simp only [Abs.now]; cases b.pool p with
  | none => exact .inl ⟨rfl, rfl⟩
  | some x => exact .inr rfl

/-- The records are far from the limits of a `uint`: no position, no fill and no number of fills reaches 10^19. In millionths
that is 10 trillion MIA, or 10 trillion STX. -/
structure Small (b : Abs) (q : Principal) : Prop where
  amount : ∀ x, b.pos q = some x → x.amount < 10 ^ 19
  fill : ∀ x i, b.pos q = some x → i < (b.now x.pool).fills → (b.rec' x.pool i).before < 10 ^ 19 ∧ (b.rec' x.pool i).ustx < 10 ^ 19
  fills : ∀ x, b.pos q = some x → (b.now x.pool).fills < 10 ^ 19

end Ccd015
