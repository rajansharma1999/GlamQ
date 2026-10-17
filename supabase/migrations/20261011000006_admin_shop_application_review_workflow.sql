-- ==============================================================================
-- GlamQ Database Migration: Secure Administrative Shop Application Review Workflow
-- Migration: 20261011000006_admin_shop_application_review_workflow.sql
-- Framework: Supabase (PostgreSQL 15+)
--
-- Security Controls & Design:
-- 1. Server-side Administrator Identity:
--    - Table: public.platform_admins records authorized platform administrators linked to auth.users.
--    - Strict default-deny RLS: ordinary users cannot INSERT, UPDATE, or DELETE platform_admins.
--    - Client-supplied metadata or client role flags are NEVER trusted.
-- 2. Server-Authoritative Role Resolution:
--    - public.get_current_user_role() verifies caller in public.platform_admins and returns 'admin'
--      strictly when verified server-side.
-- 3. Row Level Security on shop_applications:
--    - Authorized platform admins can SELECT all applications for review.
--    - Applicants continue to SELECT only their own applications.
-- 4. Concurrency Protection & Duplicate Prevention:
--    - review_shop_application acquires row-level lock (FOR UPDATE) on the application.
--    - Prevents race conditions, concurrent duplicate approvals, or double-provisioning shops.
-- 5. Privileged Execution & Role-Gated RPC:
--    - public.admin_review_shop_application is granted to authenticated callers, but strictly
--      aborts with 42501 if auth.uid() is not in public.platform_admins.
--    - Provisions live shop and proposed services atomically upon approval.
--    - Requires rejection reason upon rejection.
-- ==============================================================================

-- 1. PLATFORM ADMINS TABLE
CREATE TABLE IF NOT EXISTS public.platform_admins (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'super_admin' CHECK (role IN ('super_admin', 'operations_admin', 'reviewer')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Enable RLS with default-deny
ALTER TABLE public.platform_admins ENABLE ROW LEVEL SECURITY;

-- Admins can verify their own record
CREATE POLICY "Admins read own admin status"
    ON public.platform_admins FOR SELECT TO authenticated
    USING (auth.uid() = user_id);

-- 2. RLS POLICY FOR ADMINS TO VIEW ALL SHOP APPLICATIONS
CREATE POLICY "Platform admins can view all shop applications"
    ON public.shop_applications FOR SELECT TO authenticated
    USING (EXISTS (SELECT 1 FROM public.platform_admins WHERE user_id = auth.uid()));

-- 3. UPDATE SERVER-AUTHORITATIVE ROLE RESOLUTION TO RECOGNIZE ADMINS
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
    v_is_admin BOOLEAN;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- 1. Check if caller is an authorized platform admin
    SELECT EXISTS (
        SELECT 1 FROM public.platform_admins WHERE user_id = v_caller_id
    ) INTO v_is_admin;

    IF v_is_admin THEN
        RETURN jsonb_build_object(
            'role', 'admin',
            'shop_id', NULL,
            'shop_name', NULL,
            'shop_count', 0
        );
    END IF;

    -- 2. Check if caller owns active approved shops
    SELECT COUNT(*) INTO v_shop_count
    FROM public.shops
    WHERE owner_id IS NOT NULL AND owner_id = v_caller_id;

    IF v_shop_count > 0 THEN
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
        -- 3. Failsafe default to customer
        RETURN jsonb_build_object(
            'role', 'customer',
            'shop_id', NULL,
            'shop_name', NULL,
            'shop_count', 0
        );
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.get_current_user_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_current_user_role() TO authenticated;

DROP FUNCTION IF EXISTS public.review_shop_application(TEXT, TEXT, TEXT, UUID);

-- 4. CONCURRENCY-PROTECTED APPLICATION REVIEW FUNCTION
CREATE OR REPLACE FUNCTION public.review_shop_application(
    p_application_id TEXT,
    p_action TEXT,
    p_rejection_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_app RECORD;
    v_new_shop_id TEXT;
    v_service RECORD;
    v_result RECORD;
    v_existing_shop_count INTEGER;
    v_reviewer_id UUID;
BEGIN
    IF p_action NOT IN ('approved', 'rejected') THEN
        RAISE EXCEPTION 'Invalid review action. Must be "approved" or "rejected".';
    END IF;

    v_reviewer_id := (SELECT auth.uid());

    -- Concurrency Protection: Acquire row-level lock FOR UPDATE
    SELECT * INTO v_app
    FROM public.shop_applications
    WHERE id = p_application_id
    FOR UPDATE;

    IF v_app.id IS NULL THEN
        RAISE EXCEPTION 'Application not found.';
    END IF;

    IF v_app.status = 'approved' THEN
        RAISE EXCEPTION 'Application has already been approved.';
    END IF;

    IF v_app.status NOT IN ('submitted', 'under_review') THEN
        RAISE EXCEPTION 'Application cannot be reviewed in status: %', v_app.status;
    END IF;

    IF p_action = 'rejected' THEN
        IF TRIM(COALESCE(p_rejection_reason, '')) = '' THEN
            RAISE EXCEPTION 'Rejection reason is required when rejecting an application.';
        END IF;

        UPDATE public.shop_applications
        SET
            status = 'rejected',
            rejection_reason = TRIM(p_rejection_reason),
            reviewed_by = v_reviewer_id,
            reviewed_at = now(),
            updated_at = now()
        WHERE id = p_application_id
        RETURNING * INTO v_result;

        RETURN to_jsonb(v_result);
    ELSE
        -- Action is 'approved': Check owner doesn't already own an active shop
        SELECT COUNT(*) INTO v_existing_shop_count
        FROM public.shops
        WHERE owner_id = v_app.owner_id;

        IF v_existing_shop_count > 0 THEN
            RAISE EXCEPTION 'Account already owns an approved shop.';
        END IF;

        v_new_shop_id := 'shop_' || SUBSTRING(REPLACE(gen_random_uuid()::text, '-', '') FROM 1 FOR 12);

        -- Atomically create live storefront in public.shops
        INSERT INTO public.shops (
            id,
            owner_id,
            name,
            address,
            rating,
            interaction_model,
            created_at,
            updated_at
        ) VALUES (
            v_new_shop_id,
            v_app.owner_id,
            v_app.shop_name,
            v_app.business_address,
            '4.8',
            'appointment_queue',
            now(),
            now()
        );

        -- Seed initial services atomically into public.services
        IF v_app.services IS NOT NULL AND jsonb_array_length(v_app.services) > 0 THEN
            FOR v_service IN SELECT * FROM jsonb_to_recordset(v_app.services) AS x(
                name TEXT,
                category TEXT,
                price_paise BIGINT,
                duration_minutes INTEGER,
                description TEXT
            )
            LOOP
                INSERT INTO public.services (
                    id,
                    shop_id,
                    name,
                    category,
                    price_paise,
                    duration_minutes,
                    description,
                    is_active,
                    created_at
                ) VALUES (
                    'srv_' || SUBSTRING(REPLACE(gen_random_uuid()::text, '-', '') FROM 1 FOR 12),
                    v_new_shop_id,
                    v_service.name,
                    COALESCE(v_service.category, v_app.category),
                    COALESCE(v_service.price_paise, 30000),
                    COALESCE(v_service.duration_minutes, 30),
                    v_service.description,
                    true,
                    now()
                );
            END LOOP;
        END IF;

        -- Update application status
        UPDATE public.shop_applications
        SET
            status = 'approved',
            approved_shop_id = v_new_shop_id,
            rejection_reason = NULL,
            reviewed_by = v_reviewer_id,
            reviewed_at = now(),
            updated_at = now()
        WHERE id = p_application_id
        RETURNING * INTO v_result;

        RETURN to_jsonb(v_result);
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.review_shop_application(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.review_shop_application(TEXT, TEXT, TEXT) TO service_role;

-- 5. AUTHENTICATED ADMIN REVIEW RPC
CREATE OR REPLACE FUNCTION public.admin_review_shop_application(
    p_application_id TEXT,
    p_action TEXT,
    p_rejection_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- SERVER-SIDE AUTHORIZATION: Verify caller is an active platform admin
    IF NOT EXISTS (SELECT 1 FROM public.platform_admins WHERE user_id = v_caller_id) THEN
        RAISE EXCEPTION 'Access denied: Caller is not an authorized administrator.'
            USING ERRCODE = '42501';
    END IF;

    -- Execute the review action recording the admin caller ID
    RETURN public.review_shop_application(
        p_application_id,
        p_action,
        p_rejection_reason
    );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_review_shop_application(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_shop_application(TEXT, TEXT, TEXT) TO authenticated;

-- 6. AUTHENTICATED ADMIN APPLICATIONS QUEUE RPC
CREATE OR REPLACE FUNCTION public.get_admin_shop_applications(
    p_status TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- SERVER-SIDE AUTHORIZATION: Verify caller is an active platform admin
    IF NOT EXISTS (SELECT 1 FROM public.platform_admins WHERE user_id = v_caller_id) THEN
        RAISE EXCEPTION 'Access denied: Caller is not an authorized administrator.'
            USING ERRCODE = '42501';
    END IF;

    SELECT COALESCE(jsonb_agg(to_jsonb(a) ORDER BY a.created_at DESC), '[]'::jsonb)
    INTO v_result
    FROM public.shop_applications a
    WHERE (p_status IS NULL OR a.status = p_status);

    RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_admin_shop_applications(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_admin_shop_applications(TEXT) TO authenticated;
