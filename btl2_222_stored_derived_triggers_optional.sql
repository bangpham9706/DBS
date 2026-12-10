-- ============================================================================
-- BTL2 - MUC 2.2.2: TRIGGER TINH THUOC TINH DAN XUAT DUOC LUU TRU (STORED)
--   Phat bieu bai: "Dung trigger de tinh toan, cap nhe thuoc tinh dan xuat"
--   Chuoi dan xuat duoc chon (theo mo ta 1.3, tinh B truoc A):
--     THANH_TIEN(dong) = SO_LUONG x DON_GIA_KHI_KE              (chi tiet don)
--     B: DON_THUOC.TONG_TIEN_THUOC   = SUM(THANH_TIEN cac dong)  (cot luu moi)
--     A: HOA_DON.TONG_THANH_TOAN     = PHI_KHAM_KHI_LAP + B      (cot luu moi)
--   Neu mot luot kham khong co don thuoc: B = 0, A = PHI_KHAM_KHI_LAP.
--
-- *** TRANG THAI: OPTIONAL ADDITIVE MIGRATION - KHONG PHAI DIEU KIEN DE HE THONG
--     VAN HANH. Ban goc (BTL.sql + btl2_lich_hen_2.1_2.2.sql) da tinh dung cac
--     gia tri nay qua VIEW v_DonThuoc / v_HoaDon ma khong luu cot. File nay chi
--     them duong luu tru (stored) de dam bao yeu cau "trigger tinh thuoc tinh
--     dan xuat" o muc 2.2.2 khi bao cao/demo. Khong chay file nay thi he thong
--     van dung; chay file nay thi VIEW van la nguon doi chieu doc lap.
--
-- NO DUOC LAM (additive, khong doi semantics hien co):
--   * Khong sua/xoa cot, rang buoc (PK/FK/CK/UQ) hay du lieu hien co nao.
--   * Chi ADD 2 cot NULLABLE moi (DON_THUOC.TONG_TIEN_THUOC,
--     HOA_DON.TONG_THANH_TOAN) + CHECK rang buoc gia tri khong am/duong tuong ung,
--     backfill tu du lieu hien co, va 3 AFTER trigger duy tri gia tri.
--   * INSERT cu khong truyen 2 cot nay van hop le (cot NULL tam thoi trong
--     cau lenh, trigger AFTER cua chinh cau lenh do dien ngay truoc khi ket thuc).
--   * Co the hoan tac bang block ROLLBACK o cuoi file (chi la chu thich).
--
-- DEPENDENCIES / THU TU CHAY:
--   1) BTL.sql                         (tao bang + du lieu mau)
--   2) btl2_lich_hen_2.1_2.2.sql       (VIEW v_DonThuoc/v_HoaDon doi chieu,
--                                       trigger ton kho CHI_TIET... doi chieu)
--   3) FILE NAY (tuy chon, cho muc 2.2.2)
--   4) Cac file 2.3.1 / 2.3.2 / 2.4 / demo (doc file rieng)
--
-- *** GIA DINH TEN SCHEMA (QUAN TRONG KHI MERGE Voi nhanh sua schema):
--   Script nay khoa vao dung cac ten hien tai tren nhanh main:
--     DON_THUOC(MA_DON_THUOC, MA_LICH_SU_Y_TE, GHI_CHU)
--     CHI_TIET_DON_THUOC(MA_DON_THUOC, SO_THU_TU, SO_LUONG, DON_GIA_KHI_KE, MA_THUOC)
--     HOA_DON(MA_HOA_DON, MA_LICH_SU_Y_TE, PHI_KHAM_KHI_LAP, ...)
--     LICH_SU_Y_TE(MA_LICH_SU_Y_TE, MA_LICH_HEN)
--     Unique 1:1 DON_THUOC<->LICH_SU_Y_TE va HOA_DON<->LICH_SU_Y_TE
--     (UQ_DT_LICH_SU / UQ_HD_LICH_SU) - neu nhanh schema doi ten bang/cot hay
--     bo cac unique nay thi phai sua lai cac trigger duoi day truoc khi merge.
--   Ten trigger co hau to _222 de tranh trung ten voi cac trigger hien co
--   (trg_CHI_TIET_DON_THUOC_TonKho, trg_HOA_DON_HoanThanh da co o file 2.1/2.2).
--   Thu tu chay giua cac AFTER trigger cung bang la khong xac dinh: trigger
--   ton kho co the chay truoc/sau trigger nay; ca hai deu dung (neu vuot ton,
--   TonKho THROW + rollback toan cau lenh nen ca cap nhat tong tien cung bi huy).
--
-- CAC THAO TAC DML NAO LAM THAY GIA TRI DAN XUAT (bao phu het):
--   * INSERT/UPDATE/DELETE tren CHI_TIET_DON_THUOC (them/sua/xoa dong thuoc,
--     ke ca chuyen dong sang don khac) -> tinh lai B, lan truyen sang A.
--   * INSERT/UPDATE/DELETE tren DON_THUOC (tao don rong, doi MA_LICH_SU_Y_TE,
--     xoa don) -> khoi tao/cap nhat B truoc, roi tinh lai A cua hoa don lien quan.
--   * INSERT/UPDATE tren HOA_DON (lap hoa don, doi PHI_KHAM_KHI_LAP hoac doi
--     MA_LICH_SU_Y_TE) -> tinh lai A tu B hien co.
--   Trigger viet set-based (xu ly nhieu dong trong 1 cau lenh), co guard
--   "chi UPDATE khi gia tri khac" de khong lap vo han khi trigger tu cap nhat
--   bang cua chinh no (ke ca neu bat recursive triggers o muc server).
--   Luu y: lien ket DON_THUOC.MA_LICH_SU_Y_TE / HOA_DON.MA_LICH_SU_Y_TE bat
--   bien sau khi tao (trigger core 52017/52018), nen doi lien ket bi chan o
--   muc core; cac trigger duoi day van tinh lai ca hai phia lien quan de
--   phong thu neu duoc goi trong cac duong khac.
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

-- | 0. THEM COT LUU TRU (chi khi chua co; NULLABLE nen khong pha du lieu cu) |
IF COL_LENGTH(N'dbo.DON_THUOC', N'TONG_TIEN_THUOC') IS NULL
BEGIN
    ALTER TABLE dbo.DON_THUOC
    ADD TONG_TIEN_THUOC DECIMAL(12, 2) NULL
        CONSTRAINT CK_DT_TONGTHUOC_STORED CHECK (TONG_TIEN_THUOC IS NULL OR TONG_TIEN_THUOC >= 0);
END
GO
IF COL_LENGTH(N'dbo.HOA_DON', N'TONG_THANH_TOAN') IS NULL
BEGIN
    ALTER TABLE dbo.HOA_DON
    ADD TONG_THANH_TOAN DECIMAL(12, 2) NULL
        CONSTRAINT CK_HD_TONGTT_STORED CHECK (TONG_THANH_TOAN IS NULL OR TONG_THANH_TOAN > 0);
END
GO

-- | 1. TRIGGER CUA CHI TIET: tinh lai B (TONG_TIEN_THUOC) cho don bi anh huong |
--    Cong viec nay UPDATE sang DON_THUOC nen se kich hoat trigger muc 2 (lan
--    truyen B -> A). Thanh tien tung dong duoc tinh trong SUM o day (SO_LUONG x
--    DON_GIA_KHI_KE) - day la buoc "tinh B truoc" theo luu y muc 2.2.2.
CREATE OR ALTER TRIGGER dbo.trg_CTDT_222_TongTienThuoc
ON dbo.CHI_TIET_DON_THUOC
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @DonBiAnhHuong TABLE (MA_DON_THUOC INT PRIMARY KEY);

    INSERT INTO @DonBiAnhHuong (MA_DON_THUOC)
    SELECT MA_DON_THUOC FROM inserted
    UNION
    SELECT MA_DON_THUOC FROM deleted;
    IF NOT EXISTS (SELECT 1 FROM @DonBiAnhHuong) RETURN;

    UPDATE dt
    SET dt.TONG_TIEN_THUOC = s.TongTienThuoc
    FROM dbo.DON_THUOC dt
    JOIN @DonBiAnhHuong a ON a.MA_DON_THUOC = dt.MA_DON_THUOC
    CROSS APPLY (
        SELECT ISNULL(SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE), 0) AS TongTienThuoc
        FROM dbo.CHI_TIET_DON_THUOC ct
        WHERE ct.MA_DON_THUOC = dt.MA_DON_THUOC) s
    WHERE dt.TONG_TIEN_THUOC IS NULL OR dt.TONG_TIEN_THUOC <> s.TongTienThuoc;
END
GO

-- | 2. TRIGGER CUA DON_THUOC: tinh B truoc, roi lan truyen sang A (HOA_DON) |
CREATE OR ALTER TRIGGER dbo.trg_DT_222_TongThanhToan
ON dbo.DON_THUOC
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @LichSuBiAnhHuong TABLE (MA_LICH_SU_Y_TE INT PRIMARY KEY);

    INSERT INTO @LichSuBiAnhHuong (MA_LICH_SU_Y_TE)
    SELECT MA_LICH_SU_Y_TE FROM inserted
    UNION
    SELECT MA_LICH_SU_Y_TE FROM deleted;
    IF NOT EXISTS (SELECT 1 FROM @LichSuBiAnhHuong) RETURN;

    -- B truoc: don vua tao (chua co dong) -> 0; don da co dong -> SUM thanh tien.
    -- (Luu y: UPDATE chinh bang nay trong trigger cua no; guard <> o duoi day
    --  chan vog lap khi nested trigger chay lai.)
    UPDATE dt
    SET dt.TONG_TIEN_THUOC = s.TongTienThuoc
    FROM dbo.DON_THUOC dt
    JOIN @LichSuBiAnhHuong a ON a.MA_LICH_SU_Y_TE = dt.MA_LICH_SU_Y_TE
    CROSS APPLY (
        SELECT ISNULL(SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE), 0) AS TongTienThuoc
        FROM dbo.CHI_TIET_DON_THUOC ct
        WHERE ct.MA_DON_THUOC = dt.MA_DON_THUOC) s
    WHERE dt.TONG_TIEN_THUOC IS NULL OR dt.TONG_TIEN_THUOC <> s.TongTienThuoc;

    -- A sau: dung B vua cap nhat; khong co don -> A = PHI_KHAM_KHI_LAP.
    UPDATE hd
    SET hd.TONG_THANH_TOAN = hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0)
    FROM dbo.HOA_DON hd
    JOIN @LichSuBiAnhHuong a ON a.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.DON_THUOC dt ON dt.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
    WHERE hd.TONG_THANH_TOAN IS NULL
       OR hd.TONG_THANH_TOAN <> hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0);
END
GO

-- | 3. TRIGGER CUA HOA_DON: lap hoa don / doi phi / doi lich su y te -> tinh A |
CREATE OR ALTER TRIGGER dbo.trg_HD_222_TongThanhToan
ON dbo.HOA_DON
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE hd
    SET hd.TONG_THANH_TOAN = hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0)
    FROM dbo.HOA_DON hd
    JOIN inserted i ON i.MA_HOA_DON = hd.MA_HOA_DON
    LEFT JOIN dbo.DON_THUOC dt ON dt.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
    WHERE hd.TONG_THANH_TOAN IS NULL
       OR hd.TONG_THANH_TOAN <> hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0);
END
GO

-- | 4. BACKFILL: dien gia tri cho du lieu da co (B truoc, A sau) |
--    Backfill DON_THUOC se kich hoat trigger muc 2 (lan truyen sang HOA_DON);
--    lenh HOA_DON phia sau chi con viec lo cac hoa don chua co don thuoc.
UPDATE dt
SET dt.TONG_TIEN_THUOC = s.TongTienThuoc
FROM dbo.DON_THUOC dt
CROSS APPLY (
    SELECT ISNULL(SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE), 0) AS TongTienThuoc
    FROM dbo.CHI_TIET_DON_THUOC ct
    WHERE ct.MA_DON_THUOC = dt.MA_DON_THUOC) s
WHERE dt.TONG_TIEN_THUOC IS NULL OR dt.TONG_TIEN_THUOC <> s.TongTienThuoc;
GO
UPDATE hd
SET hd.TONG_THANH_TOAN = hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0)
FROM dbo.HOA_DON hd
LEFT JOIN dbo.DON_THUOC dt ON dt.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
WHERE hd.TONG_THANH_TOAN IS NULL
   OR hd.TONG_THANH_TOAN <> hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0);
GO

-- ============================================================================
-- HOAN TAC (ROLLBACK) - chi la chu thich, chay thu cong neu muon go migration:
--   DROP TRIGGER IF EXISTS dbo.trg_CTDT_222_TongTienThuoc;
--   DROP TRIGGER IF EXISTS dbo.trg_DT_222_TongThanhToan;
--   DROP TRIGGER IF EXISTS dbo.trg_HD_222_TongThanhToan;
--   ALTER TABLE dbo.DON_THUOC DROP CONSTRAINT CK_DT_TONGTHUOC_STORED;
--   ALTER TABLE dbo.DON_THUOC DROP COLUMN TONG_TIEN_THUOC;
--   ALTER TABLE dbo.HOA_DON   DROP CONSTRAINT CK_HD_TONGTT_STORED;
--   ALTER TABLE dbo.HOA_DON   DROP COLUMN TONG_THANH_TOAN;
-- Sau khi hoan tac, VIEW v_DonThuoc / v_HoaDon van tinh dung nhu ban goc.
-- ============================================================================
