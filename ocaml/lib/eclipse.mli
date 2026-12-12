type kind = [ `Solar | `Lunar ]

type event = {
  jd : Time.tt;
  jd_ut : Time.ut; [@mel.as "jdUT"]
  kind : kind;
  classification : string;
  magnitude : float;
  gamma : float;
}

val find : Time.tt -> Time.tt -> event array

type contact = { jd : Time.tt; jd_ut : Time.ut; [@mel.as "jdUT"] altitude : float }

type lunar_local = {
  maximum : contact;
  penumbral : (contact * contact) option;
  umbral : (contact * contact) option;
  total : (contact * contact) option;
  visible : bool;
  visible_umbral : bool; [@mel.as "visibleUmbral"]
}

type solar_local = {
  maximum : contact;
  azimuth : float;
  classification : string;
  magnitude : float;
  obscuration : float;
  partial : (contact * contact) option;
  central : (contact * contact) option;
  visible : bool;
}

val local_lunar : Time.tt -> Frames.observer -> lunar_local
val local_solar : Time.tt -> Frames.observer -> solar_local
