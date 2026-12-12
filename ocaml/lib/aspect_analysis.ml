let signed_angle a b =
  if not (Float.is_finite a && Float.is_finite b) then invalid_arg "expected finite longitude";
  let open Angular_geometry in
  let d = difference_of_principals (principal a) (principal b) in
  if d = -180. then 180. else d

let separation a b = abs_float (signed_angle a b)

let midpoint a b =
  Angular_geometry.wrap (Angular_geometry.principal a +. (signed_angle a b *. 0.5))

let iter_groups ~body ~kind aspects =
  Array.iter
    (fun (a : Aspect_kernel.aspect) ->
      body a.body1 a [@u];
      if a.body1 <> a.body2 then body a.body2 a [@u];
      kind a.kind a [@u])
    aspects
