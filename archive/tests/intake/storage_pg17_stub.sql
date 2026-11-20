-- Disposable PostgreSQL 17 CI-only stub for the relevant Supabase
-- Storage catalogue columns. Never deploy to hosted Supabase.
create schema storage;
create table storage.buckets(
 id text primary key,
 name text not null,
 public boolean not null default false,
 file_size_limit bigint,
 allowed_mime_types text[]
);
create table storage.objects(
 id uuid primary key default gen_random_uuid(),
 bucket_id text not null references storage.buckets(id),
 name text not null,
 metadata jsonb,
 constraint storage_stub_object_unique unique(bucket_id,name)
);
