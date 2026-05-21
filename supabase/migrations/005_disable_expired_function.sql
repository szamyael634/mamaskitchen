-- 005_disable_expired_function.sql
BEGIN;

-- Function to disable expired products. Can be called from a scheduler (pg_cron) or via a periodic job.
CREATE OR REPLACE FUNCTION public.disable_expired_products()
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  UPDATE public.products
  SET is_active = false
  WHERE expiration_date IS NOT NULL
    AND expiration_date < now()
    AND is_active = true;
END;
$$;

COMMIT;
