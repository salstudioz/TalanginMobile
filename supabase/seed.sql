-- Talangin Sample Seed Data (for local Supabase dev after creating demo auth users)
-- Note: Replace UUIDs below with actual auth.users UUIDs when seeding Supabase Auth.
-- By default, the Flutter app also includes a local SQLite seeder matching Blueprint Section 05.

-- Example structure:
-- Group: "Liburan ke Bandung"
-- Members: @andi (A), @bima (B), @citra (C), @dimas (D)
-- Expenses:
--   1. Tiket masuk: Rp200.000 (paid by @andi, shared by A, B, C, D)
--   2. Makan: Rp160.000 (paid by @bima, shared by A, B, C, D)
--   3. Wahana: Rp120.000 (paid by @citra, shared by A, B, C, D)
--   4. Tour guide: Rp80.000 (paid by @dimas, shared by A, B, C, D)
-- Resulting balances: A +Rp60.000, B +Rp20.000, C -Rp20.000, D -Rp60.000.
SELECT 'See README.md for seeding Supabase Auth test users and calling seed helpers.' AS info;

