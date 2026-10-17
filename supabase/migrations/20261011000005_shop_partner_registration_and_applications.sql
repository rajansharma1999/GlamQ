-- ==============================================================================
-- GlamQ Database Migration: Shop Partner Registration & Application Workflow
-- Migration: 20261011000005_shop_partner_registration_and_applications.sql
-- Framework: Supabase (PostgreSQL 15+)
--
-- Security Controls & Design:
-- 1. Dedicated Shop Applications Table: public.shop_applications tracks partner onboarding
--    with server-verified owner_id linked to auth.users.
-- 2. Explicit lifecycle status: 'draft', 'submitted', 'under_review', 'approved', 'rejected'.
-- 3. Row Level Security (RLS) with Default-Deny:
--    - Applicants can SELECT only their own applications (auth.uid() = owner_id).
--    - Applicants can INSERT only their own applications in 'draft' or 'submitted' state.
--    - Applicants CANNOT forge status ('approved', 'under_review'), reviewer, or approved_shop_id.
--    - Applicants CANNOT update applications once submitted (only drafts or rejected upon resubmission).
-- 4. Server-Authoritative RPCs with SECURITY DEFINER and search_path = '':
--    - submit_shop_application: Validates inputs, verifies caller identity from auth.uid(),
--      prevents duplicate active applications, prevents already approved owners from resubmitting.
--    - get_my_shop_application: Retrieves the authenticated applicant's latest application.
--    - resubmit_shop_application: Validates rejected status and allows resubmitting.
--    - review_shop_application: Privileged administrative review function.
--      REVOKED from PUBLIC, anon, and authenticated. ONLY granted to service_role.
--      On approval, creates the live shop in public.shops with owner_id = applicant's uid,
--      seeding initial services, and linking approved_shop_id.
-- ==============================================================================

-- 1. SHOP APPLICATIONS TABLE
CREATE TABLE IF NOT EXISTS public.shop_applications (
    id TEXT PRIMARY KEY DEFAULT ('app_' || replace(gen_random_uuid()::text, '-', '')),
    owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    applicant_name TEXT NOT NULL CHECK (length(trim(applicant_name)) >= 2),
    applicant_email TEXT NOT NULL CHECK (position('@' in applicant_email) > 1),
    applicant_phone TEXT NOT NULL CHECK (length(trim(applicant_phone)) >= 7),
    shop_name TEXT NOT NULL CHECK (length(trim(shop_name)) >= 2),
    category TEXT NOT NULL CHECK (length(trim(category)) >= 2),
    business_address TEXT NOT NULL CHECK (length(trim(business_address)) >= 5),
    opening_hours TEXT NOT NULL CHECK (length(trim(opening_hours)) >= 3),
    services JSONB NOT NULL DEFAULT '[]'::jsonb,
    verification_details JSONB NOT NULL DEFAULT '{}'::jsonb,
    status TEXT NOT NULL DEFAULT 'submitted' CHECK (status IN ('draft', 'submitted', 'under_review', 'approved', 'rejected')),
    rejection_reason TEXT,
    reviewed_by UUID REFERENCES auth.users(id),
    reviewed_at TIMESTAMPTZ,
    approved_shop_id TEXT REFERENCES public.shops(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. INDEXES
CREATE INDEX IF NOT EXISTS idx_shop_applications_owner_id ON public.shop_applications(owner_id);
CREATE INDEX IF NOT EXISTS idx_shop_applications_status ON public.shop_applications(status);

-- 3. ENABLE ROW LEVEL SECURITY
ALTER TABLE public.shop_applications ENABLE ROW LEVEL SECURITY;

-- 4. RLS POLICIES FOR APPLICANTS
CREATE POLICY "Applicants read own applications"
    ON public.shop_applications FOR SELECT TO authenticated
    USING (auth.uid() = owner_id);

CREATE POLICY "Applicants insert own applications"
    ON public.shop_applications FOR INSERT TO authenticated
    WITH CHECK (
        auth.uid() = owner_id
        AND status IN ('draft', 'submitted')
        AND reviewed_by IS NULL
        AND reviewed_at IS NULL
        AND approved_shop_id IS NULL
    );

CREATE POLICY "Applicants update own draft or rejected applications"
    ON public.shop_applications FOR UPDATE TO authenticated
    USING (auth.uid() = owner_id AND status IN ('draft', 'rejected'))
    WITH CHECK (
        auth.uid() = owner_id
        AND status IN ('draft', 'submitted')
        AND reviewed_by IS NULL
        AND reviewed_at IS NULL
        AND approved_shop_id IS NULL
    );

-- 5. RPC: submit_shop_application
CREATE OR REPLACE FUNCTION public.submit_shop_application(
    p_applicant_name TEXT,
    p_applicant_phone TEXT,
    p_applicant_email TEXT,
    p_shop_name TEXT,
    p_category TEXT,
    p_business_address TEXT,
    p_opening_hours TEXT,
    p_services JSONB DEFAULT '[]'::jsonb,
    p_verification_details JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_existing_shop_count INTEGER;
    v_existing_pending_count INTEGER;
    v_app_id TEXT;
    v_result RECORD;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Input validation
    IF TRIM(COALESCE(p_applicant_name, '')) = '' OR LENGTH(TRIM(p_applicant_name)) < 2 THEN
        RAISE EXCEPTION 'Applicant name must be at least 2 characters.';
    END IF;
    IF TRIM(COALESCE(p_shop_name, '')) = '' OR LENGTH(TRIM(p_shop_name)) < 2 THEN
        RAISE EXCEPTION 'Shop name must be at least 2 characters.';
    END IF;
    IF TRIM(COALESCE(p_category, '')) = '' THEN
        RAISE EXCEPTION 'Shop category is required.';
    END IF;
    IF TRIM(COALESCE(p_business_address, '')) = '' OR LENGTH(TRIM(p_business_address)) < 5 THEN
        RAISE EXCEPTION 'Business address must be at least 5 characters.';
    END IF;
    IF TRIM(COALESCE(p_opening_hours, '')) = '' THEN
        RAISE EXCEPTION 'Opening hours are required.';
    END IF;

    -- Check if user already owns an active shop
    SELECT COUNT(*) INTO v_existing_shop_count
    FROM public.shops
    WHERE owner_id = v_caller_id;

    IF v_existing_shop_count > 0 THEN
        RAISE EXCEPTION 'Account already owns an approved shop.';
    END IF;

    -- Check if user already has an active pending/submitted/under_review application
    SELECT COUNT(*) INTO v_existing_pending_count
    FROM public.shop_applications
    WHERE owner_id = v_caller_id AND status IN ('submitted', 'under_review');

    IF v_existing_pending_count > 0 THEN
        RAISE EXCEPTION 'An application for this account is already under review.';
    END IF;

    v_app_id := 'app_' || SUBSTRING(REPLACE(gen_random_uuid()::text, '-', '') FROM 1 FOR 16);

    INSERT INTO public.shop_applications (
        id,
        owner_id,
        applicant_name,
        applicant_phone,
        applicant_email,
        shop_name,
        category,
        business_address,
        opening_hours,
        services,
        verification_details,
        status,
        created_at,
        updated_at
    ) VALUES (
        v_app_id,
        v_caller_id,
        TRIM(p_applicant_name),
        TRIM(p_applicant_phone),
        LOWER(TRIM(p_applicant_email)),
        TRIM(p_shop_name),
        TRIM(p_category),
        TRIM(p_business_address),
        TRIM(p_opening_hours),
        COALESCE(p_services, '[]'::jsonb),
        COALESCE(p_verification_details, '{}'::jsonb),
        'submitted',
        now(),
        now()
    )
    RETURNING * INTO v_result;

    RETURN to_jsonb(v_result);
END;
$$;

REVOKE ALL ON FUNCTION public.submit_shop_application(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_shop_application(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, JSONB) TO authenticated;

-- 6. RPC: get_my_shop_application
CREATE OR REPLACE FUNCTION public.get_my_shop_application()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_result RECORD;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT * INTO v_result
    FROM public.shop_applications
    WHERE owner_id = v_caller_id
    ORDER BY created_at DESC
    LIMIT 1;

    IF v_result.id IS NULL THEN
        RETURN NULL;
    END IF;

    RETURN to_jsonb(v_result);
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_shop_application() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_shop_application() TO authenticated;

-- 7. RPC: resubmit_shop_application
CREATE OR REPLACE FUNCTION public.resubmit_shop_application(
    p_application_id TEXT,
    p_shop_name TEXT,
    p_category TEXT,
    p_business_address TEXT,
    p_opening_hours TEXT,
    p_services JSONB DEFAULT '[]'::jsonb,
    p_verification_details JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_current_status TEXT;
    v_result RECORD;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT status INTO v_current_status
    FROM public.shop_applications
    WHERE id = p_application_id AND owner_id = v_caller_id;

    IF v_current_status IS NULL THEN
        RAISE EXCEPTION 'Application not found.';
    END IF;

    IF v_current_status != 'rejected' THEN
        RAISE EXCEPTION 'Only rejected applications can be resubmitted.';
    END IF;

    UPDATE public.shop_applications
    SET
        shop_name = TRIM(p_shop_name),
        category = TRIM(p_category),
        business_address = TRIM(p_business_address),
        opening_hours = TRIM(p_opening_hours),
        services = COALESCE(p_services, services),
        verification_details = COALESCE(p_verification_details, verification_details),
        status = 'submitted',
        rejection_reason = NULL,
        reviewed_by = NULL,
        reviewed_at = NULL,
        updated_at = now()
    WHERE id = p_application_id AND owner_id = v_caller_id
    RETURNING * INTO v_result;

    RETURN to_jsonb(v_result);
END;
$$;

REVOKE ALL ON FUNCTION public.resubmit_shop_application(TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resubmit_shop_application(TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, JSONB) TO authenticated;

-- 8. PRIVILEGED ADMINISTRATIVE REVIEW RPC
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
BEGIN
    IF p_action NOT IN ('approved', 'rejected') THEN
        RAISE EXCEPTION 'Invalid review action. Must be "approved" or "rejected".';
    END IF;

    SELECT * INTO v_app
    FROM public.shop_applications
    WHERE id = p_application_id;

    IF v_app.id IS NULL THEN
        RAISE EXCEPTION 'Application not found.';
    END IF;

    IF v_app.status = 'approved' THEN
        RAISE EXCEPTION 'Application has already been approved.';
    END IF;

    IF p_action = 'rejected' THEN
        IF TRIM(COALESCE(p_rejection_reason, '')) = '' THEN
            RAISE EXCEPTION 'Rejection reason is required when rejecting an application.';
        END IF;

        UPDATE public.shop_applications
        SET
            status = 'rejected',
            rejection_reason = TRIM(p_rejection_reason),
            reviewed_at = now(),
            updated_at = now()
        WHERE id = p_application_id
        RETURNING * INTO v_result;

        RETURN to_jsonb(v_result);
    ELSE
        -- Action is 'approved': Create live shop in public.shops and associate owner_id
        v_new_shop_id := 'shop_' || SUBSTRING(REPLACE(gen_random_uuid()::text, '-', '') FROM 1 FOR 12);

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

        -- If application has services in JSONB array, insert into public.services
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

        UPDATE public.shop_applications
        SET
            status = 'approved',
            approved_shop_id = v_new_shop_id,
            rejection_reason = NULL,
            reviewed_at = now(),
            updated_at = now()
        WHERE id = p_application_id
        RETURNING * INTO v_result;

        RETURN to_jsonb(v_result);
    END IF;
END;
$$;

-- Privileged execution control: Strictly REVOKE from PUBLIC, anon, and authenticated
REVOKE ALL ON FUNCTION public.review_shop_application(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.review_shop_application(TEXT, TEXT, TEXT) TO service_role;
