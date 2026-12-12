type t = {
  longitude : float;
  latitude : float;
  distance : float;
  longitude_speed : float; [@mel.as "longitudeSpeed"]
  is_retrograde : bool; [@mel.as "isRetrograde"]
}
