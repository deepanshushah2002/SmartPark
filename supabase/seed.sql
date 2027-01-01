-- Demo parking locations (Delhi NCR). Safe to run once; skipped if locations already exist.
do $$
declare rec record; l uuid; i int;
begin
  if exists (select 1 from parking_locations) then return; end if;
  for rec in select * from (values
    ('Connaught Place Plaza Parking', 'Block N, Connaught Place, New Delhi 110001', 28.6315, 77.2167, 24, 12,
       array['CCTV', 'Security', 'Covered Parking', 'EV Charging']),
    ('India Gate Visitor Parking', 'Kartavya Path, India Gate, New Delhi 110001', 28.6129, 77.2295, 30, 15,
       array['CCTV', 'Security']),
    ('Select Citywalk Parking', 'Saket District Centre, Saket, New Delhi 110017', 28.5286, 77.2194, 36, 18,
       array['CCTV', 'Security', 'Covered Parking', 'EV Charging', 'Valet']),
    ('Sector 18 Noida Multilevel Parking', 'Sector 18, Noida, Uttar Pradesh 201301', 28.5708, 77.3260, 28, 20,
       array['CCTV', 'Covered Parking']),
    ('Raj Nagar Ghaziabad Parking', 'Raj Nagar District Centre, Ghaziabad, Uttar Pradesh 201002', 28.6692, 77.4538, 18, 14,
       array['CCTV', 'Security'])
  ) as t(name, address, lat, lng, four, two, facilities)
  loop
    insert into parking_locations(name, address, lat, lng, facilities)
    values (rec.name, rec.address, rec.lat, rec.lng, rec.facilities)
    returning id into l;
    for i in 1..rec.four loop
      insert into parking_slots(location_id, code, vehicle_type)
      values (l, 'A' || lpad(i::text, 2, '0'), 'four_wheeler');
    end loop;
    for i in 1..rec.two loop
      insert into parking_slots(location_id, code, vehicle_type)
      values (l, 'B' || lpad(i::text, 2, '0'), 'two_wheeler');
    end loop;
  end loop;
end $$;
