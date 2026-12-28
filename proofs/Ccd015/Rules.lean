import Ccd015.Settle

/-!
# The rules of `deposit`, `withdraw` and `move`

What each call asks for, in one list. If all of it holds, the call works (`Leave.lean`, `Enter.lean`), and if any of it doesn't, the call is refused (`Refused.lean`).
-/
namespace Ccd015
open Clarity

/-- No freeze now: no epoch has started, or the window closes in more than 144 Bitcoin blocks. -/
def Unfrozen (s : State) : Prop := s.var book "epoch" = some (.uint 0) ∨ ∃ n, s.var book "closes-at" = some (.uint n) ∧ s.burnHeight + 144 < n
theorem Unfrozen.same {s t : State} (h : Unfrozen t) (hv : t.var = s.var) (hb : t.burnHeight = s.burnHeight) : Unfrozen s :=
  h.imp (fun e => by rw [← hv]; exact e) fun ⟨n, e1, e2⟩ => ⟨n, by rw [← hv]; exact e1, by rw [← hb]; exact e2⟩

/-- The unsold MIA of a seller, and the STX earned but not claimed, both after the next 50 fills at most. A seller without a position has none. -/
def Abs.unsold (b : Abs) (q : Principal) : Nat := match b.pos q with | none => 0 | some x => (b.pays x).1
def Abs.earned (b : Abs) (q : Principal) : Nat := match b.pos q with | none => 0 | some x => (b.pays x).2

/-- What `deposit` of `a` micro-MIA into the pool `p` asks for, from the seller `q`. -/
structure DepositRules (s : State) (b : Abs) (q : Principal) (p a : Nat) : Prop where
  /-- The book isn't paused, and par is set. -/
  running : s.var book "paused" = .some (.bool false) ∧ 0 < b.par
  pool : p < 50
  /-- More than nothing, at most 10 million MIA, and the seller has it. -/
  amount : 0 < a ∧ a ≤ 10000000000000 ∧ a ≤ s.ft mia "miamicoin" q
  /-- A seller who is in the book already: at most 50 fills behind, and with unsold MIA only in this pool. -/
  before : ∀ x, b.pos q = .some x → b.left x = 0 ∧ (x.pool = p ∨ (b.pays x).1 = 0)
  /-- With it, the position has at least the minimum deposit. -/
  least : ∃ m, s.var book "min-deposit" = .some (.uint m) ∧ m ≤ b.unsold q + a

/-- What `withdraw` of `a` micro-MIA asks for, from the seller `q` with the position `x`. -/
structure MayLeave (s : State) (b : Abs) (q : Principal) (x : Pos) (a : Nat) : Prop where
  pos : b.pos q = some x
  /-- At most 50 fills behind. -/
  near : b.left x = 0
  some : 0 < a
  most : a ≤ (b.pays x).1
  /-- What stays is nothing, or at least the minimum deposit. -/
  rest : a = (b.pays x).1 ∨ ∃ m, s.var book "min-deposit" = .some (.uint m) ∧ m ≤ (b.pays x).1 - a
  /-- The book is paused, or not frozen. -/
  time : s.var book "paused" = .some (.bool true) ∨ Unfrozen s

/-- What `move` to the pool `p` asks for, from the seller `q` with the position `x`. -/
structure MoveRules (s : State) (b : Abs) (q : Principal) (x : Pos) (p : Nat) : Prop where
  pos : b.pos q = .some x
  running : s.var book "paused" = .some (.bool false)
  pool : p < 50 ∧ x.pool ≠ p
  /-- At most 50 fills behind, with something unsold. -/
  near : b.left x = 0
  some : 0 < (b.pays x).1
  /-- No freeze, or the new pool is a cheaper one. -/
  time : Unfrozen s ∨ x.pool < p
end Ccd015
