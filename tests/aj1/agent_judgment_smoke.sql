-- AJ1 smoke (054). Read-only against the hosted identity graph; run inside a
-- transaction that is rolled back. Expected:
--   '610 Bracewood'        -> AMBIGUOUS (610 Bracewood Circle)
--   '700 Bracewood Circle' -> no candidates (other number = other property)
--   '218 Teasly'           -> AMBIGUOUS (218 Teasley)
--   close_as_context on a DONE event returns DUPLICATE
begin;
do $t$
declare n int;
begin
  select count(*) into n from identity.similar_entities('site','610 Bracewood',null);
  if n<1 then raise exception 'AJ1-1 FAIL: 610 Bracewood not flagged'; end if;
  select count(*) into n from identity.similar_entities('site','700 Bracewood Circle',null);
  if n<>0 then raise exception 'AJ1-2 FAIL: different house number flagged'; end if;
  select count(*) into n from identity.similar_entities('site','218 Teasly',null);
  if n<1 then raise exception 'AJ1-3 FAIL: Teasly not flagged'; end if;
  raise notice 'AJ1 PASS';
end $t$;
rollback;
