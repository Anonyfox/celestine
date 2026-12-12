let scan nutation =
  let observer = Queries.observer nutation in
  fun body jd ->
    let series, extension =
      match body with
      | 10 -> (Small_body_series.chiron, Small_body_extensions.chiron)
      | 11 -> (Small_body_series.ceres, Small_body_extensions.ceres)
      | 12 -> (Small_body_series.pallas, Small_body_extensions.pallas)
      | 13 -> (Small_body_series.juno, Small_body_extensions.juno)
      | 14 -> (Small_body_series.vesta, Small_body_extensions.vesta)
      | _ -> invalid_arg "invalid small body"
    in
    Minor_planet.apparent_position
      (Small_body_orbit.trajectory extension series jd)
      (observer jd)
