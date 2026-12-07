-- Safe to rerun; existing notes are preserved.
CREATE TABLE IF NOT EXISTS public.sample_table (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    content text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);
