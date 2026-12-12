let scan step nutation = Propagation_trial.Trial.scan ~nutation step
let fit = Propagation_trial.Fitted.scan
let batch = Propagation_trial.Trial.batch
