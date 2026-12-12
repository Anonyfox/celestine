import Principles
import Lean.Util.CollectAxioms

/- Check the full transitive axiom dependencies of the new theory. -/
open Lean in
run_cmd do
  let env ← getEnv
  let mut state : CollectAxioms.State := {}
  let mut count := 0
  let allowed := [`propext, `Classical.choice, `Quot.sound]
  for (name, _) in env.constants do
    if (`Principles).isPrefixOf (privateToUserName name) then
      count := count + 1
      state := (((CollectAxioms.collect name).run env).run state).2
      for ax in state.axioms do
        unless allowed.contains ax do
          throwError "{name} relies on {ax}"
  if count == 0 then throwError "Principles was not loaded"
  logInfo m!"Checked {count} declarations in Principles"
