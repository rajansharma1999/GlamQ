-- ==============================================================================
-- GlamQ Database Test Suite: Shop Partner Registration & Application Workflow
-- File: supabase/tests/database/shop_partner_registration_test.sql
-- Framework: pgTAP (PostgreSQL 15+ / Supabase Test Runner)
-- ==============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap;

SELECT plan(24);

-- ==============================================================================
-- TEST HELPERS
-- ==============================================================================
CREATE OR REPLACE FUNCTION test_set_auth_user(p_uid UUID, p_role TEXT DEFAULT 'authenticated')
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
    v_role TEXT := COALESCE(NULLIF(TRIM(p_role), ''), 'authenticated');
BEGIN
    EXECUTE 'RESET ROLE';
    IF p_uid IS NULL THEN
        PERFORM set_config('request.jwt.claims', '', true);
        PERFORM set_config('request.jwt.claim.sub', '', true);
        EXECUTE format('SET ROLE %I', v_role);
    ELSE
        PERFORM set_config('request.jwt.claims', json_build_object(
            'sub', p_uid::text,
            'role', v_role,
            'email', 'user_' || SUBSTRING(p_uid::text FROM 1 FOR 8) || '@glamq-test.internal'
        )::text, true);
        PERFORM set_config('request.jwt.claim.sub', p_uid::text, true);
        EXECUTE format('SET ROLE %I', v_role);
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION test_reset_admin()
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    EXECUTE 'RESET ROLE';
    PERFORM set_config('request.jwt.claims', '', true);
    PERFORM set_config('request.jwt.claim.sub', '', true);
END;
$$;

-- Test UIDs
DO $$
BEGIN
    PERFORM test_reset_admin();
    -- Insert test auth users into auth.users if not present
    INSERT INTO auth.users (id, email)
    VALUES
        ('11111111-1111-4111-8111-111111111111'::uuid, 'applicant_a@glamq-test.internal'),
        ('22222222-2222-4222-8222-222222222222'::uuid, 'applicant_b@glamq-test.internal'),
        ('33333333-3333-4333-8333-333333333333'::uuid, 'applicant_c@glamq-test.internal')
    ON CONFLICT (id) DO NOTHING;
END;
$$;

-- 1. SCHEMA VERIFICATION
SELECT has_table('public', 'shop_applications', 'public.shop_applications table exists');
SELECT has_column('public', 'shop_applications', 'id', 'id column exists');
SELECT has_column('public', 'shop_applications', 'owner_id', 'owner_id column exists');
SELECT has_column('public', 'shop_applications', 'shop_name', 'shop_name column exists');
SELECT has_column('public', 'shop_applications', 'category', 'category column exists');
SELECT has_column('public', 'shop_applications', 'status', 'status column exists');

-- 2. ANONYMOUS CALLER RESTRICTIONS
SELECT test_set_auth_user(NULL, 'anon');

SELECT throws_ok(
    $$ SELECT public.submit_shop_application('Anon User', '9876543210', 'anon@test.com', 'Anon Salon', 'Salon', 'Street 1, Area', '10 AM - 8 PM') $$,
    '42501',
    NULL,
    'Anonymous user cannot execute submit_shop_application'
);

SELECT throws_ok(
    $$ SELECT public.get_my_shop_application() $$,
    '42501',
    NULL,
    'Anonymous user cannot execute get_my_shop_application'
);

SELECT is_empty(
    $$ SELECT * FROM public.shop_applications $$,
    'Anonymous caller cannot read any applications from public.shop_applications'
);

-- 3. AUTHENTICATED APPLICANT A SUBMITS APPLICATION
SELECT test_set_auth_user('11111111-1111-4111-8111-111111111111'::uuid, 'authenticated');

SELECT lives_ok(
    $$
    SELECT public.submit_shop_application(
        'Ramesh Kumar',
        '9876500001',
        'ramesh@glamq-test.internal',
        'Apex Hair Lounge',
        'Salon',
        '42 Indiranagar 100ft Road, Bangalore',
        '09:00 AM - 08:00 PM, Mon-Sat',
        '[{"name": "Haircut", "category": "Salon", "price_paise": 40000, "duration_minutes": 30}]'::jsonb,
        '{"doc_type": "GSTIN", "doc_number": "29ABCDE1234F1Z5"}'::jsonb
    )
    $$,
    'Applicant A can submit shop application successfully'
);

-- Check status returned by get_my_shop_application
SELECT is(
    (SELECT (public.get_my_shop_application()->>'status')),
    'submitted',
    'Application status is initially "submitted"'
);

-- Check role resolution still resolves to customer while pending
SELECT is(
    (SELECT (public.get_current_user_role()->>'role')),
    'customer',
    'Role resolution remains "customer" while application is pending review'
);

-- 4. DUPLICATE SUBMISSION PREVENTION
SELECT throws_ok(
    $$
    SELECT public.submit_shop_application(
        'Ramesh Kumar',
        '9876500001',
        'ramesh@glamq-test.internal',
        'Another Salon',
        'Barber',
        '99 MG Road, Bangalore',
        '10 AM - 7 PM'
    )
    $$,
    'An application for this account is already under review.',
    'Duplicate pending application submission is rejected'
);

-- 5. APPLICANT DATA ISOLATION (APPLICANT B CANNOT SEE APPLICANT A)
SELECT test_set_auth_user('22222222-2222-4222-8222-222222222222'::uuid, 'authenticated');

SELECT is_empty(
    $$ SELECT * FROM public.shop_applications $$,
    'Applicant B cannot see Applicant A application via direct SELECT'
);

SELECT is(
    public.get_my_shop_application(),
    NULL,
    'Applicant B gets NULL from get_my_shop_application'
);

-- 6. SELF-APPROVAL AND PRIVILEGE ESCALATION PREVENTION
SELECT test_set_auth_user('11111111-1111-4111-8111-111111111111'::uuid, 'authenticated');

-- Direct SQL update on submitted application affects 0 rows due to RLS USING filter
DO $$
BEGIN
    UPDATE public.shop_applications SET status = 'approved' WHERE owner_id = '11111111-1111-4111-8111-111111111111'::uuid;
END;
$$;

SELECT is(
    (SELECT status FROM public.shop_applications WHERE owner_id = '11111111-1111-4111-8111-111111111111'::uuid),
    'submitted',
    'Applicant cannot self-approve; status remains "submitted" due to RLS filter'
);

-- Applicant cannot execute review_shop_application
SELECT throws_ok(
    $$ SELECT public.review_shop_application((SELECT id FROM public.shop_applications LIMIT 1), 'approved') $$,
    '42501',
    NULL,
    'Applicant cannot execute review_shop_application (permission denied)'
);

-- 7. PRIVILEGED REVIEW & APPROVAL TRANSITION
SELECT test_reset_admin();

-- Administrative reviewer approves application
DO $$
DECLARE
    v_app_id TEXT;
BEGIN
    SELECT id INTO v_app_id FROM public.shop_applications WHERE owner_id = '11111111-1111-4111-8111-111111111111'::uuid;
    PERFORM public.review_shop_application(v_app_id, 'approved');
END;
$$;

-- Switch to Applicant A: role resolution MUST now resolve to 'shop_owner' with new shop!
SELECT test_set_auth_user('11111111-1111-4111-8111-111111111111'::uuid, 'authenticated');

SELECT is(
    (SELECT (public.get_current_user_role()->>'role')),
    'shop_owner',
    'Applicant A role resolves to "shop_owner" after approval'
);

SELECT is(
    (SELECT (public.get_current_user_role()->>'shop_name')),
    'Apex Hair Lounge',
    'Primary shop name is set to approved shop name'
);

-- 8. REJECTION AND RESUBMISSION WORKFLOW FOR APPLICANT C
SELECT test_set_auth_user('33333333-3333-4333-8333-333333333333'::uuid, 'authenticated');

SELECT lives_ok(
    $$
    SELECT public.submit_shop_application(
        'Kavita Devi',
        '9876500003',
        'kavita@glamq-test.internal',
        'Glow Beauty Bar',
        'Beauty Parlour',
        '10 Jayanagar 4th Block, Bangalore',
        '10:00 AM - 07:00 PM, All Days'
    )
    $$,
    'Applicant C submits application'
);

-- Admin rejects application with reason
SELECT test_reset_admin();

DO $$
DECLARE
    v_app_id TEXT;
BEGIN
    SELECT id INTO v_app_id FROM public.shop_applications WHERE owner_id = '33333333-3333-4333-8333-333333333333'::uuid;
    PERFORM public.review_shop_application(v_app_id, 'rejected', 'Trade license number could not be verified.');
END;
$$;

-- Applicant C inspects rejection and resubmits
SELECT test_set_auth_user('33333333-3333-4333-8333-333333333333'::uuid, 'authenticated');

SELECT is(
    (SELECT (public.get_my_shop_application()->>'status')),
    'rejected',
    'Applicant C application is marked "rejected"'
);

SELECT is(
    (SELECT (public.get_my_shop_application()->>'rejection_reason')),
    'Trade license number could not be verified.',
    'Applicant C receives specific rejection reason'
);

SELECT lives_ok(
    $$
    SELECT public.resubmit_shop_application(
        (SELECT id FROM public.shop_applications WHERE owner_id = '33333333-3333-4333-8333-333333333333'::uuid),
        'Glow Beauty Bar',
        'Beauty Parlour',
        '10 Jayanagar 4th Block, Bangalore',
        '10:00 AM - 07:00 PM, All Days',
        '[]'::jsonb,
        '{"doc_type": "Trade License", "doc_number": "TL-KA-2026-998811"}'::jsonb
    )
    $$,
    'Applicant C can resubmit rejected application with updated details'
);

SELECT is(
    (SELECT (public.get_my_shop_application()->>'status')),
    'submitted',
    'Resubmitted application status transitions back to "submitted"'
);

ROLLBACK;
