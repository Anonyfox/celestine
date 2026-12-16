/-
Celestine formal specification: one file per engine module, bottom up, all standing on
`Spec/Reals.lean`. See ../REWRITE.md for the ladder. `lake build` checks every file under Spec/.
-/
import Spec.Aspects
import Spec.Chart
import Spec.Dynamics
import Spec.Eclipses
import Spec.Ephemeris
import Spec.Events
import Spec.FastTrig
import Spec.Frames
import Spec.Houses
import Spec.Moon
import Spec.Numerics
import Spec.Observe
import Spec.Orbit
import Spec.Progressions
import Spec.Reals
import Spec.Search
import Spec.Time
import Spec.TimeCalendar
import Spec.Transits
import Spec.Zodiac
