-- Dustin & Diesel synthetic demo seed entrypoint.
-- Requires migrations 202608260001–202608260003.
-- This reset is scoped to fixture_key = 'org:perth-training'.

select public.dd_reset_demo();
