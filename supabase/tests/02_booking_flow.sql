\pset tuples_only on
\set ON_ERROR_STOP 0
select set_config('t.loc',(select id::text from parking_locations order by name limit 1),false);
select set_config('t.slot',(select id::text from parking_slots where location_id=current_setting('t.loc')::uuid and vehicle_type='four_wheeler' order by code limit 1),false);
select set_config('t.slot2',(select id::text from parking_slots where location_id=current_setting('t.loc')::uuid and vehicle_type='four_wheeler' order by code offset 1 limit 1),false);
create or replace function pg_temp.try(q text) returns text language plpgsql as $$ begin execute q; return 'OK'; exception when others then return 'ERR: '||sqlerrm; end $$;
create or replace function pg_temp.as_user(u text) returns void language sql as $$ select set_config('request.jwt.claim.sub',u,false) $$;
create or replace function pg_temp.bk(slot text, s interval, e interval, pm text default 'upi', veh text default 'DL1CAB1234') returns text language plpgsql as $$
declare r jsonb; begin
 r := create_booking(current_setting('t.loc')::uuid, nullif(slot,'')::uuid,'four_wheeler',veh,'','','Cust','9000000001','',now()+s,now()+e,pm);
 return 'OK '||(r->>'booking_code'); exception when others then return 'ERR: '||sqlerrm; end $$;
set role authenticated;
select pg_temp.as_user('a0000000-0000-0000-0000-00000000000a');
\echo T1 first booking (UPI, slot A)
select pg_temp.bk(current_setting('t.slot'),'2 hours','5 hours');
\echo T2 same slot overlapping, other user
select pg_temp.as_user('b0000000-0000-0000-0000-00000000000b');
select pg_temp.bk(current_setting('t.slot'),'3 hours','6 hours','card','DL2CXY9999');
\echo T3 adjacent slot time (back-to-back) same slot
select pg_temp.bk(current_setting('t.slot'),'5 hours','7 hours','card','DL2CXY9999');
\echo T4 auto-assign slot
select pg_temp.bk('','2 hours','5 hours','card','DL3CZZ1111');
\echo T5 past start
select pg_temp.bk('','-3 hours','1 hour','card','DL3CZZ1111');
\echo T6 end before start
select pg_temp.bk('','4 hours','3 hours','card','DL3CZZ1111');
\echo T7 empty vehicle number
select pg_temp.bk('','2 hours','4 hours','card','  ');
\echo T8 payment status of the UPI booking (as user A) and B cannot see A bookings
select pg_temp.as_user('b0000000-0000-0000-0000-00000000000b');
select 'B sees '||count(*)||' bookings, of which A-owned: '||count(*) filter (where user_id='a0000000-0000-0000-0000-00000000000a') from bookings;
reset role;
select booking_code, payment_method, payment_status, status from bookings order by created_at;
\echo T9 customer tries confirm_payment
set role authenticated; select pg_temp.as_user('a0000000-0000-0000-0000-00000000000a');
select pg_temp.try('select confirm_payment((select id from bookings where payment_method=''upi'' limit 1))');
\echo T10 admin confirm, then confirm twice
select pg_temp.as_user('ad000000-0000-0000-0000-0000000000ad');
select pg_temp.try('select confirm_payment((select id from bookings where payment_method=''upi'' limit 1))');
select pg_temp.try('select confirm_payment((select id from bookings where payment_method=''upi'' limit 1))');
\echo T11 check-in too early / checkout without check-in
select pg_temp.try('select check_in((select id from bookings where payment_method=''upi'' limit 1))');
select pg_temp.try('select check_out((select id from bookings where payment_method=''upi'' limit 1))');
reset role;
update bookings set start_time=now()-interval '3 hours', end_time=now()-interval '1 hour' where payment_method='upi';
\echo (moved booking to the past, ended 1h ago)
set role authenticated; select pg_temp.as_user('ad000000-0000-0000-0000-0000000000ad');
select pg_temp.try('select check_in((select id from bookings where payment_method=''upi'' limit 1))');
reset role;
update bookings set end_time=now()+interval '30 minutes' where payment_method='upi';
set role authenticated; select pg_temp.as_user('ad000000-0000-0000-0000-0000000000ad');
\echo T12 check-in OK then duplicate
select pg_temp.try('select check_in((select id from bookings where payment_method=''upi'' limit 1))');
select pg_temp.try('select check_in((select id from bookings where payment_method=''upi'' limit 1))');
reset role;
update bookings set end_time=now()-interval '2 hours 20 minutes', start_time=now()-interval '5 hours', checked_in_at=now()-interval '4 hours 50 minutes' where payment_method='upi';
set role authenticated; select pg_temp.as_user('ad000000-0000-0000-0000-0000000000ad');
\echo T13 checkout after overstay (2h20m over, grace?)
select checkout_calc((select id from bookings where payment_method='upi' limit 1));
select check_out((select id from bookings where payment_method='upi' limit 1));
select pg_temp.try('select check_out((select id from bookings where payment_method=''upi'' limit 1))');
reset role;
select booking_code,status,final_amount,extra_charge,payment_status from bookings where payment_method='upi';
select method,amount,status from payments order by created_at;
\echo T14 cancel frees the slot
set role authenticated; select pg_temp.as_user('b0000000-0000-0000-0000-00000000000b');
select cancel_booking((select id from bookings where user_id='b0000000-0000-0000-0000-00000000000b' limit 1));
select pg_temp.bk(current_setting('t.slot'),'5 hours','7 hours','card','DL2CXY9999');
