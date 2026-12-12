let planet_positions ?include_speed ?include_nutation bodies ut =
  Ephemeris.get_all_positions ?include_speed ?include_nutation bodies (Time.to_tt ut)

type lots = Natal_kernel.lots = { fortune : float; spirit : float }

let lots = Natal_kernel.lots

include Natal_observation

let planets = Body_catalog.major ()

type placement = {
  body : Ephemeris.body;
  position : Ephemeris.position;
  sign : string;
  degree : float;
  house : int;
}

type snapshot = {
  houses : Houses.division;
  tt : Time.tt;
  angles : Houses.angles;
  planets : placement array;
  lots : lots;
}

let snapshot ?(system = `placidus) ~latitude ~longitude ut =
  let tt = Time.to_tt ut in
  let houses = Houses.divide (Houses.at_ut ~latitude ~longitude ut) system in
  let at = Ephemeris.positions_at tt in
  let planets =
    Array.map
      (fun body ->
        let position = at body in
        {
          body;
          position;
          house = Houses.house_of houses position.longitude;
          sign = Zodiac.sign_name position.longitude;
          degree = Zodiac.degree_in_sign position.longitude;
        })
      planets
  in
  let angles = houses.angles in
  let day = (Ephemeris.observe `Sun tt { latitude; longitude; elevation = 0. }).altitude > 0. in
  {
    houses;
    tt;
    angles;
    planets;
    lots =
      lots ~ascendant:angles.ascendant ~sun:planets.(0).position.longitude
        ~moon:planets.(1).position.longitude ~day;
  }

let aspects config snapshot =
  Aspects.within config
    (Array.map
       (fun p ->
         Aspects.
           {
             name = Ephemeris.body_name p.body;
             longitude = p.position.longitude;
             speed = Some p.position.longitude_speed;
           })
       snapshot.planets)

let transits_at ?bodies ?config (chart : Natal.t) tt =
  let targets =
    chart_targets
      (Array.map
         (fun (p : Natal.planet) -> { name = p.name; longitude = p.position.longitude })
         chart.planets)
      (Array.map
         (fun (p : Natal.point) -> { name = p.name; longitude = p.place.zodiac.longitude })
         chart.nodes)
      chart.angles.ascendant.longitude chart.angles.midheaven.longitude
  in
  observe_transits ?bodies ?config chart.division targets tt
