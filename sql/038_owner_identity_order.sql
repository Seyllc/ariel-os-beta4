-- Canonical clean-build migration 038 / Ariel OS Beta 4.
-- Fix for 037 found by tests/w8: recorded_at defaulted to now() (transaction
-- time), so two owner rows written in one transaction tied and "latest row
-- wins" was not deterministic. Use clock_timestamp() so each row is ordered.
alter table foundation.owner_identity alter column recorded_at set default clock_timestamp();
