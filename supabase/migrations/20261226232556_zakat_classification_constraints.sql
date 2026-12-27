-- Enforce meaningful, profile-specific classification records.
alter table zakat_private.source_classifications
 add constraint source_classifications_category_key_nonblank
 check (length(trim(zakat_category_key))>0),
 add constraint source_classifications_inventory_no_manual_adjustment
 check (source_type<>'inventory_category' or treatment<>'manual_adjustment');
