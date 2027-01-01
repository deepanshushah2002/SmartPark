\set ON_ERROR_STOP 0
\pset tuples_only on
create or replace function pg_temp.try(q text) returns text language plpgsql as $$
begin execute q; return 'OK'; exception when others then return 'ERR: '||sqlerrm; end $$;
grant all on all tables in schema public to authenticated; grant all on all sequences in schema public to authenticated;
grant execute on all functions in schema public to authenticated, anon;
insert into auth.users(id,email,raw_user_meta_data) values
 ('a0000000-0000-0000-0000-00000000000a','9000000001@smartpark.app','{"mobile":"9000000001","full_name":"Asha"}'),
 ('b0000000-0000-0000-0000-00000000000b','9000000002@smartpark.app','{"mobile":"9000000002","full_name":"Bob"}'),
 ('ad000000-0000-0000-0000-0000000000ad','staff@x.com','{}');
insert into admins(id,full_name,email,role) values ('ad000000-0000-0000-0000-0000000000ad','Boss','staff@x.com','super_admin');
update parking_locations set upi_id='park@okbank', upi_name='SmartPark' where id=(select id from parking_locations order by name limit 1);
select 'users:'||count(*) from users;
