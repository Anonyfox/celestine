/-
Celestine formal specification: one file per engine module, bottom up.
See ../REWRITE.md for the ladder. Every Spec module is imported here so
`lake build` checks all of them.
-/
import Spec.Numerics
import Spec.TimeCalendar
import Spec.Time
import Spec.Dynamics
