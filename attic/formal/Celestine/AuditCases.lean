import Celestine.Root
import Celestine.StateTables
import Celestine.LunarTable

/-! Regression cases for the certificate checkers. Exercise acceptance
    and rejection independently of the generated table proofs. -/
namespace Celestine.AuditCases
open Machine Packed

-- Halfway on either side of the binade boundary at 1.
example : round64 (1-1/2^54) = some 1 ∧ round64 (1+1/2^53) = some 1 ∧
    round64 (1+3/2^53) = some (1+1/2^51) ∧ round64 (-1-1/2^53) = some (-1) := by
  decide +kernel

-- The zero here represents either sign. Half the smallest subnormal
-- rounds to zero. At the top binade the tie carries into overflow.
example : round64 (1/2^1075) = some 0 ∧ round64 (3/2^1075) = some (1/2^1073) ∧
    round64 ((2^53-1)*2^971) = some ((2^53-1)*2^971) ∧
    round64 (2^1024-2^970) = none ∧ execute .div 1 0 = none := by decide +kernel

example : root 0 = some 0 ∧ root 2 = some (6369051672525773/4503599627370496) ∧
    root (1/2^1074) = some (1/2^537) ∧ root (-1) = none ∧
    sqrtOK 2 ⟨6369051672525772,-52⟩ = false := by native_decide

example : execute .fma (1+1/2^27) (1-1/2^27) (-1) = some (-1/2^54) ∧
    execute .mul (1+1/2^27) (1-1/2^27) = some 1 := by decide +kernel

-- Truncated continuation, invalid character, oversized continuation,
-- false witness and wrong coefficient respectively.
example : wide 24 "#" = none ∧ wide 24 " " = none ∧
    wide 48 "###################" = none ∧
    literalsOK "1 1 4607182418800017409" 1 = false ∧
    Spectra.agrees (some #[1,2]) "1/1 3/1" = false := by native_decide

example : (Spectra.complete Spectra.dictionary (some #[1,0])) = none ∧
    (Spectra.complete Spectra.dictionary (some #[1,4,0])) = none ∧
    (Spectra.complete Spectra.dictionary (some #[1,4])) = some #[0] := by native_decide

example : (Spectra.close 0 0 1 = true ∧ Spectra.close 0 0 (1-1/10^15) = false) := by
  decide +kernel

example : allJoins [⟨1,#[[0],[0],[0]]⟩,⟨1,#[[0],[0],[1,1]]⟩] = false ∧
    allJoins [⟨1,#[[0],[0],[0]]⟩,⟨1,#[[0],[0],[1]]⟩] = false := by decide +kernel
end Celestine.AuditCases
