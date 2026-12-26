-- Suppress batch expiry claims when unbatched outbound movements make batch balances uncertain.
CREATE OR REPLACE FUNCTION public.check_expiring_products_and_notify()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    prod RECORD;
BEGIN
    -- Product-level expiry is used only when no active batch ledger exists.
    FOR prod IN
        SELECT p.id, p.name, p.expiry_date, p.company_id
        FROM public.products p
        WHERE p.expiry_date IS NOT NULL
          AND p.expiry_date BETWEEN current_date AND current_date + 7
          AND NOT EXISTS (
              SELECT 1 FROM public.product_batches pb
              WHERE pb.product_id = p.id AND pb.is_active = true
          )
    LOOP
        INSERT INTO public.notifications (
            company_id, user_id, type, title, message, data, is_read
        )
        SELECT
            prod.company_id,
            up.id,
            'expiry_alert',
            'تنبيه: منتج على وشك الانتهاء',
            'المنتج "' || prod.name || '" سينتهي بتاريخ ' ||
                TO_CHAR(prod.expiry_date, 'YYYY-MM-DD'),
            jsonb_build_object(
                'source', 'product',
                'product_id', prod.id,
                'expiry_date', TO_CHAR(prod.expiry_date, 'YYYY-MM-DD')
            ),
            false
        FROM public.user_profiles up
        WHERE up.company_id = prod.company_id
          AND up.is_active = true
          AND NOT EXISTS (
              SELECT 1
              FROM public.notifications n
              WHERE n.company_id = prod.company_id
                AND n.user_id = up.id
                AND n.type = 'expiry_alert'
                AND n.data->>'source' = 'product'
                AND n.data->>'product_id' = prod.id::text
                AND n.data->>'expiry_date' = TO_CHAR(prod.expiry_date, 'YYYY-MM-DD')
          );
    END LOOP;

    -- Batch expiry is notified only while a positive quantity remains in stock.
    FOR prod IN
        SELECT
            pb.id AS batch_id,
            pb.product_id,
            p.name,
            pb.company_id,
            pb.batch_no,
            pb.expiry_date,
            SUM(CASE WHEN d.direction = 'in' THEN sm.quantity ELSE -sm.quantity END) AS remaining_quantity
        FROM public.product_batches pb
        JOIN public.products p ON p.id = pb.product_id AND p.company_id = pb.company_id
        JOIN public.stock_movements sm ON sm.batch_id = pb.id
        JOIN public.movement_type_direction d ON d.type = sm.type
        WHERE pb.is_active = true
          AND pb.expiry_date IS NOT NULL
          AND pb.expiry_date BETWEEN current_date AND current_date + 7
          -- Do not claim a batch balance when outbound movements for the
          -- same product/warehouse were not linked to a batch.
          AND NOT EXISTS (
              SELECT 1
              FROM public.stock_movements untracked_out
              JOIN public.movement_type_direction out_direction
                ON out_direction.type = untracked_out.type
               AND out_direction.direction = 'out'
              WHERE untracked_out.product_id = pb.product_id
                AND untracked_out.warehouse_id = sm.warehouse_id
                AND untracked_out.batch_id IS NULL
                AND untracked_out.created_at >= (
                    SELECT MIN(batch_movement.created_at)
                    FROM public.stock_movements batch_movement
                    WHERE batch_movement.batch_id = pb.id
                )
          )
        GROUP BY pb.id, pb.product_id, p.name, pb.company_id, pb.batch_no, pb.expiry_date
        HAVING SUM(CASE WHEN d.direction = 'in' THEN sm.quantity ELSE -sm.quantity END) > 0
    LOOP
        INSERT INTO public.notifications (
            company_id, user_id, type, title, message, data, is_read
        )
        SELECT
            prod.company_id,
            up.id,
            'expiry_alert',
            'تنبيه: دفعة صنف على وشك الانتهاء',
            'الدفعة "' || COALESCE(prod.batch_no, prod.batch_id::text) ||
                '" للصنف "' || prod.name || '" ستنتهي بتاريخ ' ||
                TO_CHAR(prod.expiry_date, 'YYYY-MM-DD'),
            jsonb_build_object(
                'source', 'batch',
                'batch_id', prod.batch_id,
                'product_id', prod.product_id,
                'batch_no', prod.batch_no,
                'remaining_quantity', prod.remaining_quantity,
                'expiry_date', TO_CHAR(prod.expiry_date, 'YYYY-MM-DD')
            ),
            false
        FROM public.user_profiles up
        WHERE up.company_id = prod.company_id
          AND up.is_active = true
          AND NOT EXISTS (
              SELECT 1
              FROM public.notifications n
              WHERE n.company_id = prod.company_id
                AND n.user_id = up.id
                AND n.type = 'expiry_alert'
                AND n.data->>'source' = 'batch'
                AND n.data->>'batch_id' = prod.batch_id::text
                AND n.data->>'expiry_date' = TO_CHAR(prod.expiry_date, 'YYYY-MM-DD')
          );
    END LOOP;
END;
$function$
