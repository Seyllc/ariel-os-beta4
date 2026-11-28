-- Canonical clean-build migration 039 / Ariel OS Beta 4.
-- Office: waived work (owner decision 2026-11-27, INV-00105 313 Magnolia Dr).
--
-- 1. A FLAT line may carry amount 0 (work done, no charge / waived). Negative
--    amounts stay refused; MATERIALS still need an amount above 0.
--    Applies to office.draft_invoice and office.edit_invoice (add/update).
-- 2. office.invoice_payload returns items [] and total 0 instead of JSON null
--    when no line is billed (e.g. every charge REJECTED). Before this,
--    office.invoice_email_body failed with "cannot extract elements from a
--    scalar" and tools/office/invoice_pdf.py could not sum None.
--
-- Each function is patched in place from its live definition; every
-- replacement must match exactly once or the migration aborts, so drift is
-- caught instead of silently skipped.

create or replace function pg_temp.patch(p_fn regprocedure, p_edits text[][]) returns void
language plpgsql as $$
declare d text; n integer; k integer;
begin
  d:=pg_get_functiondef(p_fn);
  for k in 1..array_length(p_edits,1) loop
    n:=(length(d)-length(replace(d,p_edits[k][1],'')))/length(p_edits[k][1]);
    if n<>1 then
      raise exception '039: % expected 1 match of [%], found %',p_fn,p_edits[k][1],n;
    end if;
    d:=replace(d,p_edits[k][1],p_edits[k][2]);
  end loop;
  execute d;
end;
$$;

select pg_temp.patch(
  'office.draft_invoice(uuid,text,text,text[],jsonb,uuid,jsonb,text,text[],integer,jsonb,uuid,jsonb,date)'::regprocedure,
  array[
    array[$s$or coalesce((x->>'amount')::numeric,0)<=0) then$s$,
          $s$or (x->>'amount') is null or (x->>'amount')::numeric<0) then$s$],
    array[$s$'Each FLAT line needs a title and an amount above 0'$s$,
          $s$'Each FLAT line needs a title and an amount of 0 or more (0 = no charge)'$s$]
  ]);

select pg_temp.patch(
  'office.edit_invoice(uuid,jsonb,uuid)'::regprocedure,
  array[
    array[$s$if l.kind not in ('FLAT','MATERIALS') or coalesce((op->>'amount')::numeric,0)<=0 then$s$,
          $s$if l.kind not in ('FLAT','MATERIALS') or (op->>'amount') is null or (op->>'amount')::numeric<0
           or (l.kind='MATERIALS' and (op->>'amount')::numeric=0) then$s$],
    array[$s$'Only FLAT and MATERIALS lines take an amount (above 0); charges take a code, labor its hours'$s$,
          $s$'Only FLAT (0 or more) and MATERIALS (above 0) lines take an amount; charges take a code, labor its hours'$s$],
    array[$s$if nullif(btrim(op->>'title'),'') is null or coalesce((op->>'amount')::numeric,0)<=0 then$s$,
          $s$if nullif(btrim(op->>'title'),'') is null or (op->>'amount') is null or (op->>'amount')::numeric<0
           or (op->>'kind'='MATERIALS' and (op->>'amount')::numeric=0) then$s$],
    array[$s$'A % line needs a title and an amount above 0'$s$,
          $s$'A % line needs a title and an amount (FLAT 0 or more, MATERIALS above 0)'$s$]
  ]);

select pg_temp.patch(
  'office.invoice_payload(uuid)'::regprocedure,
  array[
    array[$s$'items',(select jsonb_agg($s$, $s$'items',(select coalesce(jsonb_agg($s$],
    array[$s$'qty',l.quantity)) order by l.line_no)$s$, $s$'qty',l.quantity)) order by l.line_no),'[]'::jsonb)$s$],
    array[$s$'total',v_total,$s$, $s$'total',coalesce(v_total,0),$s$]
  ]);
