import Ccd015.Fuel

/-!
# The developer pay

`ccd015-dev-pay-mia`: nothing is paid before block 1,006,600, then half goes to each developer, and only the developer can move their half to another address, which has to confirm.
-/
namespace Ccd015
open Clarity
set_option maxRecDepth 20000
variable (o : World)

abbrev VESTS : Nat := 1006600

/-- **Nothing is paid before block 1,006,600**, whoever asks: `pay-devs` returns an error or aborts, and changes nothing. -/
theorem locked (d : Nat) (u v : Principal) {s : State} (h : s.burnHeight < VESTS) :
    (callN (all ++ o) (d + 3) false ⟨u, v, devPay⟩ devPay "pay-devs" [] s).May fun r t => (∃ e, r = .err e) ∧ t = s := by
  have h' : ¬ 1006600 ≤ s.burnHeight := by unfold VESTS at h; omega
  have h2 := Nat.div_le_self (s.ft mia "miamicoin" devPay) 2
  simp only [clar_find] at h2
  run_may [h', h2]
  exact ⟨⟨_, rfl⟩, rfl⟩

/-- **From block 1,006,600 on, `pay-devs` pays out all the MIA held, half to each developer.** With an odd number of micro-MIA, Friedger's half has the one more. -/
theorem pays_half (d : Nat) (u v : Principal) {s : State} (h : VESTS ≤ s.burnHeight) (hb : Balanced s) {r f : Principal} (h1 : s.var devPay "dev-rapha" = some (.principal r))
    (h2 : s.var devPay "dev-friedger" = some (.principal f)) (hr : r ≠ devPay) (hf : f ≠ devPay) {half rest : Nat} (hh : s.ft mia "miamicoin" devPay = half + rest) (h3 : half ≤ rest) (h4 : rest ≤ half + 1) (h5 : 0 < half) :
    ∃ x t, callN (all ++ o) (d + 3) false ⟨u, v, devPay⟩ devPay "pay-devs" [] s = .ok (.ok x) t ∧
      ∀ q, t.ft mia "miamicoin" q = if q = devPay then 0 else s.ft mia "miamicoin" q + (if q = r then half else 0) + (if q = f then rest else 0) := by
  have c1 : 1006600 ≤ s.burnHeight := h
  have e1 : (half + rest) / 2 = half := by omega
  have e2 : half + rest - half = rest := by omega
  have e3 : half ≤ half + rest := by omega
  have two := hb.two mia "miamicoin" hr
  have two' := hb.two mia "miamicoin" hf
  have most := hb.supply mia "miamicoin"
  rw [hh] at two two'
  have c2 : ¬ half + rest < half := by omega
  have c3 : s.ft mia "miamicoin" r + half ≤ maxUint := by omega
  have c4 : ¬ half = 0 := by omega
  have c5 : ¬ rest = 0 := by omega
  have hr' := Ne.symm hr
  have hf' := Ne.symm hf
  have big : half + rest ≤ maxUint := by omega
  -- the first payout
  obtain ⟨x1, t1, k1, ⟨rfl, m1, -, -, g1⟩ | ⟨-, -, hn⟩⟩ := (transfer_run (around o) (d + 1) devPay devPay r half s.clearMoved (me := devPay)).must
    ⟨c3, by simp [tooMuchMoved, State.clearMoved, movedTotal]; omega⟩
  case inr => exact absurd ⟨c4, hr', by show _ ≤ s.ft mia "miamicoin" devPay; omega⟩ hn
  have b1 : t1.ft mia "miamicoin" devPay = rest := by rw [g1, ite_eq_right hr', ite_eq_left rfl]; show s.ft mia "miamicoin" devPay - half = rest; omega
  have b2 : t1.ft mia "miamicoin" f + rest ≤ maxUint := by
    rw [g1]; split
    · rename_i e; subst e; show s.ft mia "miamicoin" f + half + rest ≤ _; omega
    · show s.ft mia "miamicoin" f + rest ≤ _; omega
  -- the second
  have v1 : t1.var = s.var := m1.var
  have n1 : t1.moved = [(devPay, mia, "miamicoin", half)] := m1.moved
  obtain ⟨x2, t2, k2, ⟨rfl, m2, -, -, g2⟩ | ⟨-, -, hn⟩⟩ := (transfer_run (around o) (d + 1) devPay devPay f rest t1 (me := devPay)).must
    ⟨b2, by simp [tooMuchMoved, n1, movedTotal]; omega⟩
  case inr => exact absurd ⟨c5, hf', by omega⟩ hn
  have n2 : t2.moved = [(devPay, mia, "miamicoin", rest), (devPay, mia, "miamicoin", half)] := by rw [m2.moved, n1]
  have n3 : t2.nftMoved = [] := m2.others.1.trans m1.others.1
  have n4 : t2.stxMoved = [] := m2.others.2.trans m1.others.2
  rw [all_eq] at k1 k2
  have h2' : t1.var devPay "dev-friedger" = some (.principal f) := by rw [v1]; exact h2
  have c6 : ¬ half + rest < rest + half := by omega
  simp only [clar_find] at hh c3 k1 k2 n2 ⊢
  run_step [hh, c1, e1, e2, e3, h1, h2, h5]
  generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
  obtain rfl := hy.symm.trans k1
  run_step [h2']
  generalize hy : callN _ _ _ _ _ "transfer" _ _ = y
  obtain rfl := hy.symm.trans k2
  run_step [n2, n3, n4, c6]
  refine ⟨_, _, rfl, fun q => ?_⟩
  have e : ∀ q, t2.ft mia "miamicoin" q = if q = f then t1.ft mia "miamicoin" f + rest else if q = devPay then t1.ft mia "miamicoin" devPay - rest else t1.ft mia "miamicoin" q := g2
  show t2.ft mia "miamicoin" q = _
  rw [e, b1, g1 f, g1 q]
  by_cases q1 : q = devPay
  · subst q1; simp only [hf', ↓reduceIte]; omega
  · by_cases q2 : q = r
    · subst q2
      by_cases q3 : q = f
      · subst q3; simp only [q1, ↓reduceIte]; rfl
      · simp only [q1, q3, ↓reduceIte]; rfl
    · by_cases q3 : q = f
      · subst q3; simp only [q1, q2, ↓reduceIte]; rfl
      · simp only [q1, q2, q3, ↓reduceIte]; rfl

/-- **Only the current developer can propose an address** for their half, and that changes nothing but the proposal. -/
theorem propose_rapha (d : Nat) (u v next : Principal) {s : State} {dev : Principal} (h : s.var devPay "dev-rapha" = some (.principal dev)) :
    ∃ r t, callN (all ++ o) (d + 3) false ⟨u, v, devPay⟩ devPay "propose-rapha" [.principal next] s = .ok r t ∧
      if v = dev then (∃ x, r = .ok x) ∧ t.var = (s.setVar devPay "next-rapha" (if next = v then .none else .some (.principal next))).var ∧ t.ft = s.ft
      else (∃ e, r = .err e) ∧ t = s := by
  by_cases c1 : v = dev
  · subst c1
    by_cases c2 : next = v
    · run_step [h, c2]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl, rfl⟩
    · run_step [h, c2]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl, rfl⟩
  · run_step [h, c1]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl⟩

/-- **Only the proposed address can confirm.** It then is the developer, and the proposal is gone. -/
theorem confirm_rapha (d : Nat) (u v : Principal) {s : State} {p : Option Principal} (h : s.var devPay "next-rapha" = some (match p with | none => .none | some q => .some (.principal q))) :
    ∃ r t, callN (all ++ o) (d + 3) false ⟨u, v, devPay⟩ devPay "confirm-rapha" [] s = .ok r t ∧
      if p = some v then (∃ x, r = .ok x) ∧ t.var = ((s.setVar devPay "dev-rapha" (.principal v)).setVar devPay "next-rapha" .none).var ∧ t.ft = s.ft
      else (∃ e, r = .err e) ∧ t = s := by
  cases p with
  | none => run_step [h]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl⟩
  | some q =>
    by_cases c1 : v = q
    · subst c1; run_step [h]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl, rfl⟩
    · have c2 : ¬ q = v := fun e => c1 e.symm
      run_step [h, c1, c2]
      refine ⟨_, _, rfl, ?_⟩
      rw [ite_eq_right (fun e => c2 (Option.some.inj e))]
      exact ⟨⟨_, rfl⟩, rfl⟩

/-- **Only the current developer can propose an address** for their half, and that changes nothing but the proposal. -/
theorem propose_friedger (d : Nat) (u v next : Principal) {s : State} {dev : Principal} (h : s.var devPay "dev-friedger" = some (.principal dev)) :
    ∃ r t, callN (all ++ o) (d + 3) false ⟨u, v, devPay⟩ devPay "propose-friedger" [.principal next] s = .ok r t ∧
      if v = dev then (∃ x, r = .ok x) ∧ t.var = (s.setVar devPay "next-friedger" (if next = v then .none else .some (.principal next))).var ∧ t.ft = s.ft
      else (∃ e, r = .err e) ∧ t = s := by
  by_cases c1 : v = dev
  · subst c1
    by_cases c2 : next = v
    · run_step [h, c2]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl, rfl⟩
    · run_step [h, c2]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl, rfl⟩
  · run_step [h, c1]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl⟩

/-- **Only the proposed address can confirm.** It then is the developer, and the proposal is gone. -/
theorem confirm_friedger (d : Nat) (u v : Principal) {s : State} {p : Option Principal} (h : s.var devPay "next-friedger" = some (match p with | none => .none | some q => .some (.principal q))) :
    ∃ r t, callN (all ++ o) (d + 3) false ⟨u, v, devPay⟩ devPay "confirm-friedger" [] s = .ok r t ∧
      if p = some v then (∃ x, r = .ok x) ∧ t.var = ((s.setVar devPay "dev-friedger" (.principal v)).setVar devPay "next-friedger" .none).var ∧ t.ft = s.ft
      else (∃ e, r = .err e) ∧ t = s := by
  cases p with
  | none => run_step [h]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl⟩
  | some q =>
    by_cases c1 : v = q
    · subst c1; run_step [h]; exact ⟨_, _, rfl, ⟨_, rfl⟩, rfl, rfl⟩
    · have c2 : ¬ q = v := fun e => c1 e.symm
      run_step [h, c1, c2]
      refine ⟨_, _, rfl, ?_⟩
      rw [ite_eq_right (fun e => c2 (Option.some.inj e))]
      exact ⟨⟨_, rfl⟩, rfl⟩

end Ccd015
