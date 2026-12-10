# BTL2 deliverables — new SQL files (Sections 2.2.2, 2.3.1, 2.3.2, 2.4 + demo)

These files are **additions only**. They do not modify `BTL.sql`,
`btl2_lich_hen_2.1_2.2.sql`, or `BTL_merged.sql` (owned by the schema-fix strand).
Nothing here was tested against `QL_PHONG_KHAM`; all testing used the scratch
database `QL_PHONG_KHAM_FIX2` (and `QL_PHONG_KHAM_FIX2B` for the no-migration run).

## Files and install order

Run in this order inside the target database:

1. `BTL.sql` — schema + seed (existing)
2. `btl2_lich_hen_2.1_2.2.sql` — §2.1 procedures, §2.2.1 triggers, derived views (existing)
3. `btl2_222_stored_derived_triggers_optional.sql` — **§2.2.2, OPTIONAL additive migration**
4. `btl2_231_lichhen_advanced_search.sql` — **§2.3.1** advanced search on `LICH_HEN`
5. `btl2_232_dashboard_statistics.sql` — **§2.3.2** dashboard statistics (2 result sets)
6. `btl2_24_functions.sql` — **§2.4** scalar + table-valued functions
7. `btl2_demo_test_all.sql` — demo/test driver for existing + new objects

Each file starts with `USE QL_PHONG_KHAM;` like the existing files. For scratch
testing the name was text-transformed to the scratch database; re-transform (or
just run in the intended database) when installing.

## Object / dependency contract (for the merge)

| File | Object | Kind | Depends on | § |
|---|---|---|---|---|
| `btl2_222_…sql` | `DON_THUOC.TONG_TIEN_THUOC` (new col) | stored derived (B) | tables only | 2.2.2 |
| | `HOA_DON.TONG_THANH_TOAN` (new col) | stored derived (A = fee + B) | B + `HOA_DON.PHI_KHAM_KHI_LAP` | 2.2.2 |
| | `trg_CTDT_222_TongTienThuoc` | AFTER I/U/D on `CHI_TIET_DON_THUOC` | — | 2.2.2 |
| | `trg_DT_222_TongThanhToan` | AFTER I/U/D on `DON_THUOC` | computes B first, then A | 2.2.2 |
| | `trg_HD_222_TongThanhToan` | AFTER I/U on `HOA_DON` | B | 2.2.2 |
| `btl2_231_…sql` | `sp_LichHen_TimKiemNangCao` | search proc (whitelist sort, paging, `TongBanGhi`) | base tables + `DANH_GIA` | 2.3.1 |
| `btl2_232_…sql` | `sp_ThongKe_Dashboard` | stats proc, GROUP BY/HAVING, 2 result sets | `v_HoaDon`, `v_DonThuoc` views | 2.3.2 |
| `btl2_24_…sql` | `fn_TongTienThuocTheoLichSuYTe` | scalar UDF, cursor + IF/WHILE | `LICH_SU_Y_TE`, `DON_THUOC`, `CHI_TIET_DON_THUOC` | 2.4 |
| | `fn_LichHenCuaBacSi` | multi-stmt TVF, cursor + IF/WHILE | appt chain + `DANH_GIA` | 2.4 |
| `btl2_demo_test_all.sql` | — (driver) | calls existing §2.1/§2.2.1 objects + all above | all of the above (§4 skips gracefully without the §2.2.2 migration; §5 is wrapped for the known §2.1 bug below) | demo |

Error-code ranges used by the new procedures (no clash with §2.1's 500xx–520xx):
search `53101–53107`, dashboard `53201–53203`. Trigger names carry the `_222`
suffix to avoid colliding with existing triggers (`trg_CHI_TIET_DON_THUOC_TonKho`,
`trg_HOA_DON_HoanThanh`, …).

## §2.2.2 decision: why an explicitly optional migration

The current schema deliberately stores **no** derived columns — `v_DonThuoc` /
`v_HoaDon` compute totals correctly. A trigger-maintained stored copy can be
added cleanly (purely additive: 2 nullable columns + backfill + 3 set-based
AFTER triggers, rollback block at the end of the file, existing INSERTs keep
working), so that is what the file does — but it is marked **OPTIONAL** because
the baseline works without it and the views remain the independent cross-check.
The chain demonstrates the required ordering: line totals → `B`
(`TONG_TIEN_THUOC`) → `A` (`TONG_THANH_TOAN` = fee + B).

## Schema-name assumptions (re-check at merge!)

All new SQL is written against the **current main-branch names**: single
relation `TAI_KHOAN` for the whole account hierarchy using Step 8 per
specialization — Option 8C at level 1 (single type attribute
`LOAI_TAI_KHOAN`), Option 8D at level 2 (boolean role flags
`LA_NGUOI_QUAN_LY`/`LA_NGUOI_KIEM_DUYET`, `NOT NULL DEFAULT 0`;
`MA_CHUYEN_KHOA` on `TAI_KHOAN`),
`LICH_HEN → KHUNG_GIO_HEN → LICH_LAM_VIEC → TAI_KHOAN(bác sĩ)` chain,
`DANH_GIA.SO_SAO` 1:1, `v_HoaDon`/`v_DonThuoc` views, and the 1:1 uniques
`UQ_DT_LICH_SU`/`UQ_HD_LICH_SU`. Each file header lists the exact columns it
assumes. **If the schema-fix branch renames any table/column, changes the 8C+8D
model, drops those uniques, adds its own derived columns with the same names,
or renames the views, the affected JOINs/triggers must be adjusted before
merging** — the headers say precisely where.

## Known upstream issue found while testing — since fixed on main

On current main, `sp_LichHen_Them` INSERTs into `LICH_HEN` supplying the typed
companion column `LOAI_BENH_NHAN = N'Bệnh nhân'` (`NOT NULL` with no
default), so the old error-515 failure is
gone and the demo's §5 (`Them`/`Sua`/`Xoa`) runs end-to-end. Re-verify §5 on
every schema change: it is the first thing that breaks if the companion column
is renamed or dropped.

## Test evidence (scratch `QL_PHONG_KHAM_FIX2`, built from current main SQL)

- All 4 object files install cleanly (exit 0) and are re-runnable (idempotent).
- Demo: 24 `PASS` lines, exit 0. PASS = search (criteria incl. other-table
  specialty/doctor/star filters, paging), dashboard (both result sets, HAVING
  filter verified separately: revenue ≥ 500 000 keeps only Nhi khoa), scalar
  function matches `v_DonThuoc` for all 5 histories and returns `NULL` for
  invalid input, TVF returns the right rows / empty set for invalid input,
  stored columns match the views for all rows, and INSERT/UPDATE/DELETE of a
  prescription line moves stored B and A by exactly the line delta
  (+3000, then +7500 vs baseline, then back to baseline), all rolled back.
- Edge cases verified in rolled-back transactions: moving a detail line between
  prescriptions updates both prescriptions and both invoices; changing
  `PHI_KHAM_KHI_LAP` re-derives the invoice total; an empty prescription stores
  B = 0 and an invoice over it stores A = fee, and deleting the prescription
  returns A to the fee; a multi-row detail update recomputes correctly.
- On `QL_PHONG_KHAM_FIX2B` (built **without** the §2.2.2 migration) the demo
  prints `SKIP Muc 4`, still passes §2.3.1/§2.3.2/§2.4 checks, and exits 0 —
  proving those objects do not depend on the optional migration.
- `QL_PHONG_KHAM` was never written to (verified read-only afterwards).

## Still unverified until the schema-fix branch merges

1. `sp_LichHen_Them/Sua/Xoa` end-to-end after any schema rename (the 515 bug is fixed on main by supplying the companion flag; §5 of the demo re-verifies it).
2. Everything, if the schema-fix branch changes any assumed name/model listed
   under "Schema-name assumptions" — re-run the demo after merging and fix the
   flagged JOINs/triggers if names moved.
3. Behaviour if the schema-fix branch itself adds `TONG_TIEN_THUOC` /
   `TONG_THANH_TOAN` stored columns (the §2.2.2 file guards with `COL_LENGTH`
   but trigger-name/constraint-name collisions would need a merge decision).
