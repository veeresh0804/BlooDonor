-- Run only in a disposable local database after 001–017 and the timestamped follow-ups:
-- psql "$LOCAL_TEST_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/adversarial.sql
-- Entire fixture and assertion transaction rolls back; no HTTP providers are invoked.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'bloodonor_audit_test' THEN RAISE EXCEPTION 'Refusing to run outside bloodonor_audit_test disposable database'; END IF;
END $$;
CREATE FUNCTION pg_temp.expect_denied(statement text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE denied boolean := false;
BEGIN
 BEGIN EXECUTE statement; EXCEPTION WHEN OTHERS THEN denied := true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Expected denial: %', statement; END IF;
END $$;
CREATE FUNCTION pg_temp.assert_true(ok boolean, label text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'Assertion failed: %', label; END IF; END $$;
INSERT INTO public.users(id,name,phone,role) VALUES
 ('00000000-0000-4000-8000-000000000001','Test donor A','+919000000001','donor'),
 ('00000000-0000-4000-8000-000000000002','Test donor B','+919000000002','donor'),
 ('00000000-0000-4000-8000-000000000003','Test hospital','+919000000003','hospital');
INSERT INTO public.donor_profiles(id,user_id,blood_group,rh_factor) VALUES
 ('10000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000001','o','positive'),
 ('10000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000002','a','negative');
INSERT INTO public.hospitals(id,user_id,hospital_name,address,verified) VALUES
 ('20000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000003','Test hospital','Test address',false);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated","phone":"919000000001"}',true);
SELECT pg_temp.assert_true((SELECT count(*) = 1 FROM public.donor_profiles),'own donor read, no recursive RLS and no cross-account row');
SELECT pg_temp.expect_denied($s$UPDATE public.users SET role='hospital' WHERE id='00000000-0000-4000-8000-000000000001'$s$);
SELECT pg_temp.expect_denied($s$UPDATE public.users SET phone='+919000000002' WHERE id='00000000-0000-4000-8000-000000000001'$s$);
SELECT pg_temp.expect_denied($s$UPDATE public.donor_profiles SET points=999 WHERE user_id='00000000-0000-4000-8000-000000000001'$s$);
SELECT pg_temp.expect_denied($s$UPDATE public.donor_profiles SET cooldown_active=true WHERE user_id='00000000-0000-4000-8000-000000000001'$s$);
SELECT pg_temp.expect_denied($s$INSERT INTO public.hospitals(user_id,hospital_name,address) VALUES ('00000000-0000-4000-8000-000000000001','Forged hospital','Test')$s$);
SELECT pg_temp.expect_denied($s$SELECT * FROM public.find_compatible_donors('o','positive',0,0,10)$s$);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000003","role":"authenticated","phone":"919000000003"}',true);
SELECT pg_temp.expect_denied($s$UPDATE public.hospitals SET verified=true WHERE id='20000000-0000-4000-8000-000000000003'$s$);
SELECT pg_temp.expect_denied($s$INSERT INTO public.blood_requests(hospital_id,blood_group,rh_factor) VALUES ('20000000-0000-4000-8000-000000000003','o','positive')$s$);
RESET ROLE;
-- New APIs: a real open request, with private content that must not be projected.
UPDATE public.hospitals SET verified=true WHERE id='20000000-0000-4000-8000-000000000003';
INSERT INTO public.blood_requests(id,hospital_id,blood_group,rh_factor,units,patient_story)
VALUES('30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000003','o','positive',2,'PRIVATE PATIENT STORY');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated","phone":"919000000001"}',true);
SELECT pg_temp.assert_true((SELECT count(*)=0 FROM public.blood_requests),'unmatched donor cannot read raw request');
SELECT pg_temp.assert_true((SELECT count(*)=1 FROM public.get_community_sos('30000000-0000-4000-8000-000000000001')),'unmatched donor gets minimal SOS');
SELECT pg_temp.assert_true((SELECT NOT(to_jsonb(s) ? 'patient_story') AND NOT(to_jsonb(s) ? 'lat') FROM public.get_community_sos('30000000-0000-4000-8000-000000000001') s),'SOS excludes story and location');
SELECT pg_temp.expect_denied($s$SELECT public.submit_community_lead('30000000-0000-4000-8000-000000000001','Test referral','+919000000009',false)$s$);
SELECT pg_temp.expect_denied($s$SELECT public.submit_community_lead('30000000-0000-4000-8000-000000000001','Test referral','invalid',true)$s$);
SELECT public.submit_community_lead('30000000-0000-4000-8000-000000000001','Test referral','+919000000009',true);
SELECT public.submit_community_lead('30000000-0000-4000-8000-000000000001','Test referral','+919000000009',true);
SELECT pg_temp.assert_true((SELECT count(*)=1 FROM public.leads),'referral persisted once on retry');
SELECT public.register_device_token('fixture-device-token-01');
SELECT pg_temp.assert_true((SELECT fcm_token='fixture-device-token-01' FROM public.users WHERE id=auth.uid()),'token registration persisted');
SELECT pg_temp.expect_denied($s$UPDATE public.users SET fcm_token='forged-direct-token' WHERE id=auth.uid()$s$);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000002","role":"authenticated","phone":"919000000002"}',true);
SELECT pg_temp.assert_true((SELECT count(*)=0 FROM public.leads),'unrelated donor cannot read referred phone');
SELECT pg_temp.expect_denied($s$SELECT public.register_device_token('fixture-device-token-01')$s$);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated","phone":"919000000001"}',true);
SELECT public.revoke_device_token();
SELECT pg_temp.assert_true((SELECT fcm_token IS NULL FROM public.users WHERE id=auth.uid()),'token revoked before account switch');
RESET ROLE;
INSERT INTO public.donor_responses(request_id,donor_id,status) VALUES('30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','notified');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000003","role":"authenticated","phone":"919000000003"}',true);
SELECT pg_temp.assert_true((SELECT count(*)=0 FROM public.donor_profiles),'hospital cannot read donor base rows');
SELECT pg_temp.assert_true((SELECT count(*)=1 FROM public.get_hospital_donor_summaries('30000000-0000-4000-8000-000000000001')),'hospital gets minimal matched donor');
SELECT pg_temp.assert_true((SELECT NOT(to_jsonb(s) ? 'emergency_contact_phone') AND NOT(to_jsonb(s) ? 'lat') FROM public.get_hospital_donor_summaries('30000000-0000-4000-8000-000000000001') s),'hospital projection excludes contacts and coordinates');
RESET ROLE;
UPDATE public.blood_requests SET status='cancelled' WHERE id='30000000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000002","role":"authenticated","phone":"919000000002"}',true);
SELECT pg_temp.expect_denied($s$SELECT public.submit_community_lead('30000000-0000-4000-8000-000000000001','Test referral','+919000000008',true)$s$);
SELECT pg_temp.assert_true((SELECT count(*)=0 FROM public.get_community_sos('30000000-0000-4000-8000-000000000001')),'closed SOS hidden');
RESET ROLE;
-- Date-based eligibility regression cases. Administrative fixtures only.
SELECT set_config('request.jwt.claims','{}',true);
UPDATE public.donor_profiles SET lat=17,lng=78,availability=true,dnd_mode=false,
 cooldown_active=true,cooldown_end_date=CURRENT_DATE-1
 WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(
 EXISTS(SELECT 1 FROM public.find_compatible_donors('o','positive',17,78,10) WHERE id='10000000-0000-4000-8000-000000000001')
 AND NOT EXISTS(SELECT 1 FROM public.find_cooldown_donors('o','positive',17,78,30) WHERE id='10000000-0000-4000-8000-000000000001'),
 'expired true flag enters ordinary matching, not override matching');
UPDATE public.donor_profiles SET cooldown_end_date=CURRENT_DATE WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(EXISTS(SELECT 1 FROM public.find_compatible_donors('o','positive',17,78,10) WHERE id='10000000-0000-4000-8000-000000000001'),'end date today is expired');
UPDATE public.donor_profiles SET cooldown_end_date=CURRENT_DATE+1 WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(
 NOT EXISTS(SELECT 1 FROM public.find_compatible_donors('o','positive',17,78,10) WHERE id='10000000-0000-4000-8000-000000000001')
 AND EXISTS(SELECT 1 FROM public.find_cooldown_donors('o','positive',17,78,30) WHERE id='10000000-0000-4000-8000-000000000001'),
 'future date belongs only to cooldown discovery');
UPDATE public.donor_profiles SET cooldown_active=false WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(
 NOT EXISTS(SELECT 1 FROM public.find_compatible_donors('o','positive',17,78,10) WHERE id='10000000-0000-4000-8000-000000000001')
 AND EXISTS(SELECT 1 FROM public.find_cooldown_donors('o','positive',17,78,30) WHERE id='10000000-0000-4000-8000-000000000001'),
 'future date wins over stale false flag');
UPDATE public.donor_profiles SET cooldown_active=true,cooldown_end_date=NULL WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(
 NOT EXISTS(SELECT 1 FROM public.find_compatible_donors('o','positive',17,78,10) WHERE id='10000000-0000-4000-8000-000000000001')
 AND NOT EXISTS(SELECT 1 FROM public.find_cooldown_donors('o','positive',17,78,30) WHERE id='10000000-0000-4000-8000-000000000001'),
 'active cooldown with unknown date fails closed');
UPDATE public.donor_profiles SET cooldown_active=NULL WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.find_compatible_donors('o','positive',17,78,10) WHERE id='10000000-0000-4000-8000-000000000001'),'unknown flag and date fail closed');
UPDATE public.donor_profiles SET cooldown_active=false WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(EXISTS(SELECT 1 FROM public.find_compatible_donors('o','positive',17,78,10) WHERE id='10000000-0000-4000-8000-000000000001'),'no cooldown history remains eligible for matching');
UPDATE public.donor_profiles SET cooldown_active=true,cooldown_end_date=CURRENT_DATE+1,availability=false WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.find_cooldown_donors('o','positive',17,78,30) WHERE id='10000000-0000-4000-8000-000000000001'),'unavailable donor excluded from override discovery');
UPDATE public.donor_profiles SET availability=true,dnd_mode=true WHERE id='10000000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.find_cooldown_donors('o','positive',17,78,30) WHERE id='10000000-0000-4000-8000-000000000001'),'DND donor excluded from override discovery');
SELECT pg_temp.assert_true(
 NOT has_function_privilege('authenticated','public.find_compatible_donors(blood_group,rh_factor,numeric,numeric,integer)','EXECUTE')
 AND NOT has_function_privilege('anon','public.find_cooldown_donors(blood_group,rh_factor,numeric,numeric,integer)','EXECUTE'),
 'replacement functions preserve server-only discovery');

-- Confirmation uses the same date boundary even if the boolean is stale.
UPDATE public.donor_profiles SET dnd_mode=false,cooldown_active=false WHERE id='10000000-0000-4000-8000-000000000001';
INSERT INTO public.blood_requests(id,hospital_id,blood_group,rh_factor,units)
 VALUES('30000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000003','o','positive',1);
INSERT INTO public.donor_responses(request_id,donor_id,status,health_check_passed)
 VALUES('30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','arrived',true);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000000003","role":"authenticated","phone":"919000000003"}',true);
SELECT pg_temp.expect_denied($s$SELECT public.confirm_donation_complete('30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','whole_blood',1)$s$);
RESET ROLE;
UPDATE public.donor_profiles SET cooldown_active=true,cooldown_end_date=NULL WHERE id='10000000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT pg_temp.expect_denied($s$SELECT public.confirm_donation_complete('30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','whole_blood',1)$s$);
RESET ROLE;
UPDATE public.donor_profiles SET cooldown_active=true,cooldown_end_date=CURRENT_DATE WHERE id='10000000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT public.confirm_donation_complete('30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','whole_blood',1);
SELECT pg_temp.assert_true((SELECT status='fulfilled' AND units_fulfilled=1 FROM public.blood_requests WHERE id='30000000-0000-4000-8000-000000000002'),'confirmation credits once and auto-fulfils');
SELECT pg_temp.expect_denied($s$SELECT public.confirm_donation_complete('30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','whole_blood',1)$s$);
RESET ROLE;
SELECT pg_temp.assert_true((SELECT count(*)=1 FROM public.donation_certificates WHERE donor_id='10000000-0000-4000-8000-000000000001'),'one certificate record after repeat denial');
SELECT pg_temp.assert_true((SELECT total_donations=1 FROM public.donor_achievements WHERE donor_id='10000000-0000-4000-8000-000000000001'),'achievement credited once');
ROLLBACK;
\echo 'Adversarial SQL assertions passed; fixtures rolled back.'
