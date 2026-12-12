let geometricHorizon x : Celestine.Ephemeris.horizon = `Altitude x

let namedHorizon : string -> Celestine.Ephemeris.horizon = function
  | "sunrise" -> `Sunrise
  | "moonrise" -> `Moonrise
  | "civil" -> `Civil
  | "nautical" -> `Nautical
  | "astronomical" -> `Astronomical
  | _ -> invalid_arg "unknown horizon convention"
