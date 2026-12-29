import Ccd015.Vaults
import Ccd015.ClearRun
import Ccd015.Inside

/-!
# `fuel-fair-book`

The vault's STX goes to the book, except what the vault keeps for the oracle fee. The call never aborts, so it can't stop a clear.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
clarity_found all Vault
clarity_found all DevPay
clarity_found all Sbtc
clarity_found all Market
clarity_found all Rewards
clarity_found all Mia
clarity_found all Dao
variable (o : World)

/-- The vault and the market are deployed (so `batch-start` is `none` or a block), and the balances of sBTC, free and locked together, fit in a `uint`. -/
structure VaultUp (s : State) (keep : Nat) : Prop where
  keep : s.var vault "pyth-fee-budget" = some (.uint keep)
  start : s.var vault "batch-start" = some .none ∨ ∃ n, s.var vault "batch-start" = some (.some (.uint n))
  market : ∃ c, s.var market "current-cycle" = some (.uint c)
  sbtc : s.ft sbtc "sbtc-token" vault + s.ft sbtc "sbtc-token-locked" vault ≤ maxUint

theorem sbtc_balance (d : Nat) (u v : Principal) (s : State) (h : s.ft sbtc "sbtc-token" vault + s.ft sbtc "sbtc-token-locked" vault ≤ maxUint) :
    callN (all ++ o) (d + 2) false ⟨u, v, vault⟩ vault "sbtc-balance" [] s = .ok (.uint (s.ft sbtc "sbtc-token" vault + s.ft sbtc "sbtc-token-locked" vault)) s := by
  simp only [clar_find] at h ⊢
  run_step [h]

theorem is_empty (d : Nat) (u v : Principal) {s : State} {keep : Nat} (h : VaultUp s keep) :
    ∃ b, callN (all ++ o) (d + 3) false ⟨u, v, vault⟩ vault "is-empty" [] s = .ok (.bool b) s := by
  have h1 := h.sbtc
  obtain ⟨c, h2⟩ := h.market
  by_cases c1 : s.ft sbtc "sbtc-token" vault + s.ft sbtc "sbtc-token-locked" vault ≤ 72
  · simp only [clar_find] at h1 h2 c1 ⊢
    cases m1 : s.map market "token-x-deposits" (.tuple [("cycle", .uint c), ("depositor", .principal vault)]) with
    | none =>
      cases m2 : s.map market "token-x-parked" (.principal vault) with
      | none =>
        cases m3 : s.map market "token-x-pending-deposits" (.principal vault) <;> simp only [clar_find] at m1 m2 m3 <;> run_step [h1, c1, h2, m1, m2, m3] <;> exact ⟨_, rfl⟩
      | some x =>
        simp only [clar_find] at m1 m2
        by_cases c2 : x = .uint 0
        · cases m3 : s.map market "token-x-pending-deposits" (.principal vault) <;> simp only [clar_find] at m3 <;> run_step [h1, c1, h2, m1, m2, m3, c2] <;> exact ⟨_, rfl⟩
        · run_step [h1, c1, h2, m1, m2, c2]; exact ⟨_, rfl⟩
    | some y =>
      simp only [clar_find] at m1
      by_cases c3 : y = .uint 0
      · cases m2 : s.map market "token-x-parked" (.principal vault) with
        | none =>
          cases m3 : s.map market "token-x-pending-deposits" (.principal vault) <;> simp only [clar_find] at m2 m3 <;> run_step [h1, c1, h2, m1, m2, m3, c3] <;> exact ⟨_, rfl⟩
        | some x =>
          simp only [clar_find] at m2
          by_cases c2 : x = .uint 0
          · cases m3 : s.map market "token-x-pending-deposits" (.principal vault) <;> simp only [clar_find] at m3 <;> run_step [h1, c1, h2, m1, m2, m3, c2, c3] <;> exact ⟨_, rfl⟩
          · run_step [h1, c1, h2, m1, m2, c2, c3]; exact ⟨_, rfl⟩
      · run_step [h1, c1, h2, m1, c3]; exact ⟨_, rfl⟩
  · simp only [clar_find] at h1 c1 ⊢
    run_step [h1, c1]
    exact ⟨_, rfl⟩

clar_stop "ccd016-swap-vault-mia-v2.is-empty"

/-- `close-if-empty` may stop the batch clock, and does nothing else. -/
theorem close_run (d : Nat) (u v : Principal) {s : State} {keep : Nat} (h : VaultUp s keep) :
    ∃ b t, callN (all ++ o) (d + 4) false ⟨u, v, vault⟩ vault "close-if-empty" [] s = .ok (.bool b) t ∧ (t = s ∨ t = s.setVar vault "batch-start" .none) := by
  obtain ⟨b, h1⟩ := is_empty o d u v h
  simp only [clar_find] at h1 ⊢
  run_step
  generalize hy : callN _ _ _ _ _ "is-empty" _ _ = y
  obtain rfl := hy.symm.trans h1
  cases b <;> run_step
  · exact ⟨_, _, rfl, .inl rfl⟩
  · exact ⟨_, _, rfl, .inr rfl⟩

clar_stop "ccd016-swap-vault-mia-v2.close-if-empty"

/-- **`fuel-fair-book` never aborts.** With no more STX than the fee budget it returns an error and changes nothing. Else it returns ok, and the rest of the vault's STX is with the book. -/
theorem fuel_run (d : Nat) (u v : Principal) {s : State} {keep : Nat} (h : VaultUp s keep) (hb : Balanced s) :
    (s.stx vault ≤ keep ∧ callN (all ++ o) (d + 5) false ⟨u, v, vault⟩ vault "fuel-fair-book" [] s = .ok (.err (.uint 16006)) s) ∨
    (keep < s.stx vault ∧ ∃ r t, callN (all ++ o) (d + 5) false ⟨u, v, vault⟩ vault "fuel-fair-book" [] s = .ok (.ok r) t ∧
      (t.stx = fun q => if q = book then s.stx book + (s.stx vault - keep) else if q = vault then keep else s.stx q) ∧ t.stxSupply = s.stxSupply) := by
  have hk := h.keep
  have hne : vault ≠ book := by simp [vault, Vault.contract, book, Book.contract]
  have fits := hb.stxTwo hne
  have most := hb.stxSupply
  by_cases c1 : keep < s.stx vault
  · right
    refine ⟨c1, ?_⟩
    obtain ⟨a, ha⟩ : ∃ a, s.stx vault = keep + a := ⟨s.stx vault - keep, by omega⟩
    have c2 : 0 < a := by omega
    have c3 : s.stx book + a ≤ maxUint := by omega
    have c4 : a ≤ keep + a := Nat.le_add_left ..
    have c5 : keep ≤ keep + a := Nat.le_add_right ..
    have c6 : ¬ a = 0 := by omega
    have c7 : ¬ keep + a < a := by omega
    have e : keep + a - keep = a := by omega
    have e' : keep + a - a = keep := by omega
    rw [ha] at c1
    obtain ⟨x, t, close, e2⟩ := close_run o d u v (s := ((s.clearMoved.setStx vault keep).setStx book (s.stx book + a)).moveStx vault a |>.addMoved s) (keep := keep)
      ⟨hk, h.start, h.market, h.sbtc⟩
    rcases h.start with hs | ⟨n, hs⟩
    · -- no batch: `close-if-empty` isn't called
      simp only [clar_find] at hk ha c3 hs ⊢
      run_step [hk, ha, hs, c1, c2, c3, c4, c5, c6, c7, e, e']
      exact ⟨_, _, rfl, rfl, rfl⟩
    simp only [clar_find] at hk ha c3 close e2 hs ⊢
    run_step [hk, ha, hs, c1, c2, c3, c4, c5, c6, c7, e, e']
    generalize hy : callN _ _ _ _ _ "close-if-empty" _ _ = y
    obtain rfl := hy.symm.trans close
    run_step
    refine ⟨_, _, rfl, ?_⟩
    rcases e2 with rfl | rfl
    all_goals exact ⟨rfl, rfl⟩
  · left
    refine ⟨by omega, ?_⟩
    simp only [clar_find] at c1 hk ⊢
    run_step [hk, c1]

/-- All that `fuel-fair-book` can change: STX, and the clock of the vault's batch. -/
def fuelCells : List Cell := [.var vault "batch-start", .stx]
theorem fuel_changes (d : Nat) (ctx : Ctx) (args : List Value) (s : State) : (callN (all ++ o) d true ctx vault "fuel-fair-book" args s).Keeps fuelCells s :=
  changes_only (by decide +kernel) o d ctx args s
end Ccd015
