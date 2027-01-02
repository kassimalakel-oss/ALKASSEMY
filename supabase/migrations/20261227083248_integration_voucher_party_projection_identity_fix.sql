
do $$
declare d text; old_text text; new_text text;
begin
 select pg_get_functiondef('public.integration_import_voucher_document(uuid)'::regprocedure) into d;
 old_text:=E'select el.local_id,v_party_name';
 -- The selected local party ID must be parties.id, not the linked legacy customer/supplier row ID.
 old_text:=E'select el.local_id,v_party_name';
 new_text:=E'select p.id,v_party_name';
 if position(old_text in d)=0 then
  old_text:=E'select el.local_id,p.full_name into v_party_id,v_party_name';
  new_text:=E'select p.id,p.full_name into v_party_id,v_party_name';
 else
  old_text:=E'select el.local_id,p.full_name into v_party_id,v_party_name';
  new_text:=E'select p.id,p.full_name into v_party_id,v_party_name';
 end if;
 if position(old_text in d)=0 then raise exception 'voucher_party_projection_id_patch_not_found'; end if;
 d:=replace(d,old_text,new_text);
 execute d;
end $$;
