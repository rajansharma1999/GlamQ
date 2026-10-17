-- ==============================================================================
-- GlamQ Database Migration: Server-Authoritative Role Resolution RPC
-- Migration: 20261011000004_server_authoritative_role_resolution.sql
-- Framework: Supabase (PostgreSQL 15+)
--
-- Security Controls & Design:
-- 1. Server-authoritative resolution: Derive caller identity strictly from auth.uid().
--    No caller ID or role is accepted as an argument, preventing caller spoofing.
-- 2. Shop Owner verification: Returns 'shop_owner' ONLY when public.shops has at least
--    one record where owner_id = auth.uid().
-- 3. Fail-safe customer role: If no shop record is found, returns 'customer'.
-- 4. Admin role is NEVER granted or returned through this RPC.
-- 5. Untrusted client metadata (user_metadata.role) is completely ignored.
-- 6. Read-only: Does not insert, update, or delete records.
-- 7. Multiple shops: Selects deterministic primary shop ordered by (created_at ASC, id ASC)
--    and includes shop_count without assuming unique ownership.
-- 8. SECURITY DEFINER with empty search_path (search_path = '') and fully qualified
--    table names (public.shops) prevents search_path injection attacks.
-- 9. Execution REVOKED from PUBLIC and anon; granted exclusively to authenticated.
-- ==============================================================================

CREATE OR REPLACE FUNCTION public.get_current_user_role()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop_count INTEGER;
    v_primary_shop RECORD;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Count active shops owned by this user
    SELECT COUNT(*) INTO v_shop_count
    FROM public.shops
    WHERE owner_id IS NOT NULL AND owner_id = v_caller_id;

    IF v_shop_count > 0 THEN
        -- Deterministically select primary shop (earliest created shop)
        SELECT id, name INTO v_primary_shop
        FROM public.shops
        WHERE owner_id IS NOT NULL AND owner_id = v_caller_id
        ORDER BY created_at ASC, id ASC
        LIMIT 1;

        RETURN jsonb_build_object(
            'role', 'shop_owner',
            'shop_id', v_primary_shop.id,
            'shop_name', v_primary_shop.name,
            'shop_count', v_shop_count
        );
    ELSE
        RETURN jsonb_build_object(
            'role', 'customer',
            'shop_id', NULL,
            'shop_name', NULL,
            'shop_count', 0
        );
    END IF;
END;
$$;

-- Function permission grants & revocations
REVOKE ALL ON FUNCTION public.get_current_user_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_current_user_role() TO authenticated;
