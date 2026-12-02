-- ==============================================================================
-- GlamQ Database Migration: Customer Persistence Privileges & Concurrency Hardening
-- Migration: 20261019000001_customer_persistence_privileges_and_concurrency.sql
-- Framework: Supabase (PostgreSQL 15+)
--
-- Security Controls & Design:
-- 1. Table Privilege Hardening (Least Privilege Enforcement):
--    - In PostgreSQL/Supabase, pg_default_acl grants default table privileges (including TRUNCATE)
--      on relations in schema public to role authenticated.
--    - This migration explicitly revokes ALL table privileges from authenticated, anon, and public
--      on public.customer_saved_shops, public.customer_addresses, and public.customer_notification_preferences.
--    - Re-grants strictly the minimal necessary DML privileges to authenticated:
--        * customer_saved_shops: SELECT, INSERT, DELETE
--        * customer_addresses: SELECT, INSERT, UPDATE, DELETE
--        * customer_notification_preferences: SELECT, INSERT, UPDATE, DELETE
--    - TRUNCATE, TRIGGER, and REFERENCES privileges are strictly withheld from authenticated and anon.
-- 2. Function Execution Privilege Hardening:
--    - Revokes EXECUTE on trigger function public.handle_customer_default_address() from anon and public.
--      Grants EXECUTE strictly to authenticated (required for trigger execution on insert/update).
--    - Revokes EXECUTE on RPC function public.set_customer_default_address(UUID) from anon and public.
--      Grants EXECUTE strictly to authenticated.
-- 3. Concurrency Serialization & Advisory Lock in set_customer_default_address:
--    - Uses pg_advisory_xact_lock(420101, hashtext(v_caller_id::text)) to serialize concurrent
--      default-address requests for the same authenticated customer.
--    - Lock key strategy:
--        * Subsystem / Class ID: 420101 (dedicated GlamQ default-address namespace).
--        * Object ID: hashtext(v_caller_id::text) (signed 32-bit integer bucket derived from caller UUID).
--    - Collision implications:
--        * In the rare event of a 32-bit hash collision between two distinct users, one transaction
--          waits a few milliseconds for the colliding transaction to commit. No false errors or
--          data contamination occur because customer_id is verified inside the transaction.
--    - Streamlined update:
--        * Eliminates redundant prior-clear statement; relies safely on BEFORE UPDATE trigger
--          trg_customer_default_address to unset prior defaults within the serialized transaction.
--        * Preserves partial unique index uq_customer_addresses_single_default as the final
--          database-level invariant guarantee.
-- ==============================================================================

-- ==============================================================================
-- 1. HARDEN TABLE PRIVILEGES (REVOKE DEFAULT ACL EXCESS PRIVILEGES)
-- ==============================================================================
REVOKE ALL ON public.customer_saved_shops FROM authenticated, anon, public;
REVOKE ALL ON public.customer_addresses FROM authenticated, anon, public;
REVOKE ALL ON public.customer_notification_preferences FROM authenticated, anon, public;

-- Grant strictly minimal DML privileges to authenticated users
GRANT SELECT, INSERT, DELETE ON public.customer_saved_shops TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.customer_addresses TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.customer_notification_preferences TO authenticated;

-- ==============================================================================
-- 2. HARDEN FUNCTION PRIVILEGES
-- ==============================================================================
REVOKE ALL ON FUNCTION public.handle_customer_default_address() FROM authenticated, anon, public;
REVOKE ALL ON FUNCTION public.set_customer_default_address(UUID) FROM authenticated, anon, public;

GRANT EXECUTE ON FUNCTION public.handle_customer_default_address() TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_customer_default_address(UUID) TO authenticated;

-- ==============================================================================
-- 3. SERIALIZE DEFAULT-ADDRESS RPC WITH TRANSACTION ADVISORY LOCK
-- ==============================================================================
CREATE OR REPLACE FUNCTION public.set_customer_default_address(p_address_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_addr_exists BOOLEAN;
    v_lock_subsystem CONSTANT INTEGER := 420101; -- Dedicated namespace for GlamQ customer default address
    v_lock_key INTEGER;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF p_address_id IS NULL THEN
        RAISE EXCEPTION 'Address ID cannot be null' USING ERRCODE = '22004';
    END IF;

    -- Compute deterministic lock key for this customer and acquire transaction-scoped advisory lock.
    -- This serializes concurrent requests for the same customer without deadlocking across tables.
    v_lock_key := hashtext(v_caller_id::text);
    PERFORM pg_advisory_xact_lock(v_lock_subsystem, v_lock_key);

    -- Verify caller owns the address
    SELECT EXISTS (
        SELECT 1 FROM public.customer_addresses
        WHERE id = p_address_id AND customer_id = v_caller_id
    ) INTO v_addr_exists;

    IF NOT v_addr_exists THEN
        RAISE EXCEPTION 'Address not found or unauthorized' USING ERRCODE = 'P0002';
    END IF;

    -- Atomically set new default.
    -- The BEFORE UPDATE trigger trg_customer_default_address automatically unsets any prior
    -- default address for this customer within this serialized transaction.
    UPDATE public.customer_addresses
    SET is_default = true, updated_at = now()
    WHERE id = p_address_id AND customer_id = v_caller_id;

    RETURN jsonb_build_object('success', true, 'address_id', p_address_id);
END;
$$;
