-- 007_rpc_apply_discount.sql
BEGIN;

-- RPC to apply a discount. This function is SECURITY DEFINER and intended
-- to be called from a trusted server-side environment (Edge Function) after
-- verifying permissions. Do NOT expose the service role key to clients.
CREATE OR REPLACE FUNCTION public.apply_discount_rpc(
  in_product_id uuid,
  in_discount_pct int,
  in_discount_price numeric DEFAULT NULL,
  in_actor_id uuid DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  -- Update product with discount
  UPDATE public.products
  SET discount_pct = in_discount_pct,
      discount_price = in_discount_price
  WHERE id = in_product_id;

  -- Record commission change (example logic)
  INSERT INTO public.commission_records (product_id, commission_pct, amount, created_at)
  VALUES (in_product_id, CASE WHEN in_discount_pct >= 25 THEN 0.05 ELSE 0.10 END, NULL, now());
END;
$$;

COMMIT;
