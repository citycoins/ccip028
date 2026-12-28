import Ccd015.Walk

/-! # `settle`: a seller is paid for up to 50 fills -/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000

/-- `a` uSTX went from the book to `q`, and storage is as it was. -/
structure Paid (s s' : State) (q : Principal) (a : Nat) : Prop where
  var : s'.var = s.var
  map : s'.map = s.map
  ft : s'.ft = s.ft
  clock : s'.burnHeight = s.burnHeight
  /-- No MIA was sent. -/
  moved : s'.moved = s.moved
  stx : ∀ p, s'.stx p = if p = q then s.stx q + a else if p = book then s.stx book - a else s.stx p

def heldValue (src : Option Nat) (st : Pool) (m u left : Nat) : Value :=
  .tuple [("fills-left", .uint left), ("from", match src with | some p => .some (.uint p) | none => .none), ("mia", .uint m), ("state", st.value), ("ustx", .uint u)]

namespace Abs
/-- What `x` gets now: up to 50 fills. -/
def pays (b : Abs) (x : Pos) : Nat × Nat := walked (b.rec' x.pool) (b.now x.pool).fills x
def left (b : Abs) (x : Pos) : Nat := fillsLeft (b.rec' x.pool) (b.now x.pool).fills x
end Abs

/-- Nothing about the numbers can stop a claim for `q`: no step comes near the largest `uint`. -/
structure Easy (b : Abs) (s : State) (q : Principal) : Prop where
  fits : ∀ x, b.pos q = some x → Fits (b.rec' x.pool) (b.now x.pool).fills x
  room : ∀ a, a ≤ s.stx book → s.stx q + a ≤ maxUint
  mia : ∀ p, b.unowned + (b.now p).mia ≤ maxUint

section
variable {s : State} {b : Abs} {O pend M : Nat}

theorem Core.rec_le (h : Core b O M) (p i : Nat) : i < (b.now p).fills → (b.rec' p i).after ≤ (b.rec' p i).before := by
  intro hi
  obtain ⟨f, hf, _, h2⟩ := (h.pools p).fills i hi
  simp only [Abs.rec', hf]; exact h2

theorem Core.share_owed (h : Core b O M) (p q) : (b.share p q).2 ≤ O := Nat.le_trans ((h.pools p).ustx.one q) (h.owed.one p)

theorem share_mine {q x} (hx : b.pos q = some x) : b.share x.pool q = replay (b.rec' x.pool) ((b.now x.pool).fills - x.next) x.next (x.amount, 0) := by
  simp [Abs.share, shareOf, hx]

/-- What a claim pays is part of what the seller still gets. -/
theorem pays_le {q x} (hx : b.pos q = some x) : (b.pays x).2 ≤ (b.share x.pool q).2 := by
  rw [share_mine hx]; exact replay_part (Nat.min_le_right ..) _ _
end

clar_stop "ccd015-redemption-book-mia-stx.walk"

variable (o : World)

theorem settle_run (d : Nat) (u v : Principal) {s : State} {b : Abs} {O pend M : Nat} (h : Good s b O pend M) (q : Principal) :
    (callN (world ++ o) (d + 4) false ⟨u, v, book⟩ book "settle" [.principal q] s).Runs (Easy b s q)
      fun r s' => match b.pos q with
        | none => s' = s ∧ r = .ok (heldValue none ⟨0, 0, 0, 0⟩ 0 0 0)
        | some x => Paid s s' q (b.pays x).2 ∧ r = .ok (heldValue (some x.pool) { b.now x.pool with owed := (b.now x.pool).owed - (b.pays x).2 } (b.pays x).1 (b.pays x).2 (b.left x)) := by
  have hp := h.rep.pos q
  cases hx : b.pos q with
  | none =>
    rw [hx] at hp
    simp only [Option.map_none, clar_find] at hp ⊢
    run_step [hp]
    exact ⟨rfl, rfl⟩
  | some x =>
    have hq : q ≠ book := fun e => by have := h.core.self; rw [e] at hx; rw [this] at hx; cases hx
    have hq' : ¬ book = q := fun e => hq e.symm
    have hs := pays_le hx
    have hs2 := Nat.le_trans hs ((h.core.pools x.pool).ustx.one q)
    have hs3 : (b.pays x).2 ≤ s.stx book := Nat.le_trans hs (Nat.le_trans (h.core.share_owed _ _) h.stx)
    have key := walk_run o d u v (b.fill x.pool) (b.rec' x.pool) rfl (b.now x.pool).fills x s (h.rep.fill x.pool)
      (fun i hi => (((h.core.pools x.pool).fills i hi).imp fun f hf => ⟨hf.1, hf.2.1⟩)) (fun i hi => h.core.rec_le _ _ hi)
    have easy : Easy b s q → Fits (b.rec' x.pool) (b.now x.pool).fills x := fun e => e.fits x hx
    have room : Easy b s q → s.stx q + (b.pays x).2 ≤ maxUint := fun e => e.room _ hs3
    rw [hx] at hp
    have hn := h.rep.now x.pool
    have e1 : walked (b.rec' x.pool) (b.now x.pool).fills x = b.pays x := rfl
    have e2 : fillsLeft (b.rec' x.pool) (b.now x.pool).fills x = b.left x := rfl
    simp only [e1, e2] at key
    dsimp only
    clear e1 e2 hs h hx
    generalize b.pays x = w at *
    generalize b.left x = l at *
    generalize b.now x.pool = st at *
    generalize b.rec' x.pool = G at *
    generalize Easy b s q = A at *
    simp only [Option.map_some, Pos.value, clar_find] at *
    rcases hn with ⟨hn, rfl⟩ | hn
    all_goals
      simp only [Pool.value] at *
      run_step [hp, hn]
      generalize hx : callN _ _ _ _ _ "walk" _ _ = y
      rcases Out.Runs.use hx key with ⟨r, t, rfl, rfl, rfl⟩ | ⟨⟨e, t, rfl⟩, h⟩
      case inr => run_step; exact fun e => h (easy e)
      clear hx key
      by_cases h0 : w.2 = 0
      · run_step [h0]
        simp only [heldValue, Pool.value, h0, Nat.sub_zero, and_true]
        refine ⟨rfl, rfl, rfl, rfl, rfl, fun p => ?_⟩
        by_cases e : p = q
        · subst e; simp
        · rw [ite_eq_right e]; by_cases e' : p = book
          · subst e'; simp
          · rw [ite_eq_right e']
      · have h1 : 0 < w.2 := by omega
        have h2 : ¬ t.stx (Principal.contract 32153036021279864200481066319758226432430515945472 "ccd015-redemption-book-mia-stx") < w.2 := by omega
        by_cases h3 : t.stx q + w.2 ≤ maxUint
        case neg => run_step [h0, h1, h2, h3, hq', hq]; exact fun a => h3 (room a)
        run_step [h0, h1, h2, h3, hq', hq, hs2]
        simp only [heldValue, Pool.value, and_true]
        refine ⟨rfl, rfl, rfl, rfl, rfl, fun p => ?_⟩
        simp only [State.addMoved, State.moveStx, State.setStx, State.clearMoved]
        by_cases e : p = q
        · simp [e]
        · rw [ite_eq_right e, ite_eq_right e]; rfl
end Ccd015
