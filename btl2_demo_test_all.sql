-- ============================================================================
-- BTL2 - DEMO / TEST SQL: goi cac doi tuong hien co (muc 2.1, 2.2.1) va moi
--   (2.2.2 luu tru, 2.3.1, 2.3.2, 2.4). Chay file nay de BIEEU DIEN khi bao cao.
--
-- THU TU BAT BUOC TRUOC FILE NAY:
--   1) BTL.sql
--   2) btl2_lich_hen_2.1_2.2.sql     (sp_LichHen_Them/Sua/Xoa, VIEW dan xuat)
--   3) btl2_222_stored_derived_triggers_optional.sql   (tuy chon, cho muc 4;
--      neu khong chay thi muc 4 tu dong SKIP, cac muc khac van chay)
--   4) btl2_231_lichhen_advanced_search.sql
--   5) btl2_232_dashboard_statistics.sql
--   6) btl2_24_functions.sql
--   7) FILE NAY
--   (Muc 4 dung dynamic SQL co chu dich de viec SKIP khi chua chay migration
--    2.2.2 chay that: batch thuong se loi bien dich "Invalid column name"
--    ngay ca khi nam trong IF khong chay, nen khong the viet SELECT tinh.)
--
-- AN TOAN DU LIEU: cac muc co sua du lieu (muc 4 sua CHI_TIET_DON_THUOC,
--   muc 5 goi sp_LichHen_Them/Sua/Xoa) deu nam trong TRANSACTION va ROLLBACK
--   o cuoi muc -> chay lai nhieu lan cung khong lam ban du lieu mau.
--   Chi expected-failure o muc 6 dung TRY/CATCH de in thong bao loi cu the.
--
-- *** GIA DINH DU LIEU MAU (seed cua BTL.sql hien tai):
--   Benh nhan 1..5, bac si 6..10, chuyen khoa 1..5, lich hen 1..6,
--   lich su y te 1..5, hoa don 1..5, don thuoc 1..5 (don 1 co dong thuoc 1).
--   Ngay kham mau: 2026-12-01..2026-12-09. Neu nhanh schema doi du lieu mau
--   (id khac) thi chi can sua cac gia tri demo o duoi, logic khong doi.
--   Cac dong PRINT/SELECT bat dau bang 'PASS'/'FAIL'/'SKIP' de doc ket qua.
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

-- ============================================================================
-- MUC 0: DOI TUONG HIEN CO (VIEW muc 2.2.2 ban goc + muc 2.1)
-- ============================================================================
PRINT N'=== MUC 0: VIEW hien co v_KhungGioHen, v_BacSi ===';
SELECT * FROM dbo.v_KhungGioHen ORDER BY MA_KHUNG_GIO_HEN;
SELECT * FROM dbo.v_BacSi ORDER BY MA_BAC_SI;

-- ============================================================================
-- MUC 1: 2.3.1 TIM KIEM NANG CAO (sp_LichHen_TimKiemNangCao)
-- ============================================================================
PRINT N'=== MUC 1a: Tim theo khoang ngay kham, sap xep tang dan ===';
EXEC dbo.sp_LichHen_TimKiemNangCao
     @NgayKhamTu = '2026-12-01', @NgayKhamDen = '2026-12-31',
     @SapXep = N'NgayKhamAsc';

PRINT N'=== MUC 1b: Tim theo bac si (6) + trang thai Hoan thanh, sao >= 5 ===';
EXEC dbo.sp_LichHen_TimKiemNangCao
     @MaBacSi = 6, @TrangThai = N'Hoàn thành', @SoSaoTu = 5;

PRINT N'=== MUC 1c: Tim theo chuyen khoa tu bang khac (2 = Tim mach) ===';
EXEC dbo.sp_LichHen_TimKiemNangCao @MaChuyenKhoa = 2;

PRINT N'=== MUC 1d: Tim theo ten bac si + tu khoa trieu chung ===';
EXEC dbo.sp_LichHen_TimKiemNangCao
     @HoTenBacSi = N'Võ', @TuKhoaTrieuChung = N'Đau';

PRINT N'=== MUC 1e: Phan trang: trang 2, moi trang 2 dong (TongBanGhi = 6) ===';
EXEC dbo.sp_LichHen_TimKiemNangCao
     @SapXep = N'MaLichHenAsc', @Trang = 2, @KichThuocTrang = 2;

-- ============================================================================
-- MUC 2: 2.3.2 DASHBOARD (sp_ThongKe_Dashboard) - 2 tap ket qua
-- ============================================================================
PRINT N'=== MUC 2a: Dashboard toan bo (RS1 theo chuyen khoa, RS2 theo thang) ===';
EXEC dbo.sp_ThongKe_Dashboard;

PRINT N'=== MUC 2b: Dashboard thang 12/2026, HAVING >= 1 lich hen ===';
EXEC dbo.sp_ThongKe_Dashboard
     @TuNgay = '2026-12-01', @DenNgay = '2026-12-31', @SoLichHenToiThieu = 1;

PRINT N'=== MUC 2c: Dashboard chi chuyen khoa 3 ===';
EXEC dbo.sp_ThongKe_Dashboard @MaChuyenKhoa = 3;

-- ============================================================================
-- MUC 3: 2.4 HAM - scalar fn_TongTienThuocTheoLichSuYTe + TVF fn_LichHenCuaBacSi
-- ============================================================================
PRINT N'=== MUC 3a: Scalar so sanh voi VIEW v_DonThuoc (ky vong: khop tung lich su) ===';
SELECT lsyt.MA_LICH_SU_Y_TE,
       dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE) AS ScalarTongTienThuoc,
       ISNULL(vd.TONG_TIEN_THUOC, 0) AS ViewTongTienThuoc,
       CASE WHEN dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE)
                 = ISNULL(vd.TONG_TIEN_THUOC, 0)
            THEN N'PASS' ELSE N'FAIL' END AS KetQua
FROM dbo.LICH_SU_Y_TE lsyt
LEFT JOIN dbo.v_DonThuoc vd ON vd.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
ORDER BY lsyt.MA_LICH_SU_Y_TE;

PRINT N'=== MUC 3b: Scalar validate: NULL / ma khong ton tai -> NULL ===';
SELECT CASE WHEN dbo.fn_TongTienThuocTheoLichSuYTe(NULL) IS NULL
             AND dbo.fn_TongTienThuocTheoLichSuYTe(999999) IS NULL
             AND dbo.fn_TongTienThuocTheoLichSuYTe(1) = 70000
            THEN N'PASS: validate scalar dung quy uoc NULL'
            ELSE N'FAIL' END AS KetQuaScalarValidate;

PRINT N'=== MUC 3c: TVF lich hen cua bac si 6 trong thang 12/2026 ===';
SELECT * FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-01', '2026-12-31', NULL)
ORDER BY NgayGioKham;

PRINT N'=== MUC 3d: TVF dung trong JOIN voi CHUYEN_KHOA (bang khac) ===';
SELECT ck.TEN_CHUYEN_KHOA, tvf.*
FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-01', '2026-12-31', NULL) tvf
JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = 6
JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA
ORDER BY tvf.NgayGioKham;

PRINT N'=== MUC 3e: TVF validate: khoang ngay nguoc / bac si khong ton tai -> bang rong ===';
SELECT (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-31', '2026-12-01', NULL)) AS SoDongNgayNguoc,
       (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(999999, '2026-12-01', '2026-12-31', NULL)) AS SoDongBacSiAo,
       (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(NULL, '2026-12-01', '2026-12-31', NULL)) AS SoDongNull,
       CASE WHEN (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-31', '2026-12-01', NULL)) = 0
             THEN N'PASS: TVF validate dung quy uoc bang rong'
            ELSE N'FAIL' END AS KetQuaTVFValidate;

-- ============================================================================
-- MUC 4: 2.2.2 TRIGGER LUU TRU - cot luu khop VIEW + sua dong thuoc (ROLLBACK)
--   Neu chua chay file 2.2.2 thi muc nay SKIP (khong loi). Toan bo muc 4 nam
--   trong chuoi dynamic SQL de viec kiem tra COL_LENGTH o tren quyet dinh
--   chay hay khong ma khong loi bien dich khi cot chua ton tai.
-- ============================================================================
PRINT N'=== MUC 4: Trigger tinh thuoc tinh dan xuat luu tru (2.2.2) ===';
IF COL_LENGTH(N'dbo.DON_THUOC', N'TONG_TIEN_THUOC') IS NULL
   OR COL_LENGTH(N'dbo.HOA_DON', N'TONG_THANH_TOAN') IS NULL
BEGIN
    PRINT N'SKIP Muc 4: chua chay btl2_222_stored_derived_triggers_optional.sql';
END
ELSE
BEGIN
    DECLARE @Sql222 NVARCHAR(MAX) = N'
        SELECT dt.MA_DON_THUOC, dt.TONG_TIEN_THUOC AS CotLuuTongTienThuoc,
               vd.TONG_TIEN_THUOC AS ViewTongTienThuoc,
               CASE WHEN dt.TONG_TIEN_THUOC = vd.TONG_TIEN_THUOC THEN N''PASS'' ELSE N''FAIL'' END AS KetQua
        FROM dbo.DON_THUOC dt JOIN dbo.v_DonThuoc vd ON vd.MA_DON_THUOC = dt.MA_DON_THUOC
        ORDER BY dt.MA_DON_THUOC;
        SELECT hd.MA_HOA_DON, hd.TONG_THANH_TOAN AS CotLuuTongThanhToan,
               vh.TONG_THANH_TOAN AS ViewTongThanhToan,
               CASE WHEN hd.TONG_THANH_TOAN = vh.TONG_THANH_TOAN THEN N''PASS'' ELSE N''FAIL'' END AS KetQua
        FROM dbo.HOA_DON hd JOIN dbo.v_HoaDon vh ON vh.MA_HOA_DON = hd.MA_HOA_DON
        ORDER BY hd.MA_HOA_DON;
        BEGIN TRANSACTION;
            DECLARE @TongDonTruoc DECIMAL(12, 2), @TongHoaTruoc DECIMAL(12, 2);
            SELECT @TongDonTruoc = TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = 1;
            SELECT @TongHoaTruoc = TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = 1;
            INSERT INTO dbo.CHI_TIET_DON_THUOC
                (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
            VALUES (1, 99, 3, 2, N''Demo trigger 2.2.2'', 5, 1500);
            SELECT CASE WHEN (SELECT TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = 1) = @TongDonTruoc + 3000
                         AND (SELECT TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = 1) = @TongHoaTruoc + 3000
                        THEN N''PASS: INSERT dong thuoc -> B va A cung +3000''
                        ELSE N''FAIL'' END AS KetQuaThemDong;
            UPDATE dbo.CHI_TIET_DON_THUOC SET SO_LUONG = 5
            WHERE MA_DON_THUOC = 1 AND SO_THU_TU = 99;
            SELECT CASE WHEN (SELECT TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = 1) = @TongDonTruoc + 7500
                        THEN N''PASS: UPDATE dong thuoc -> B = gia tri goc + 7500''
                        ELSE N''FAIL'' END AS KetQuaSuaDong;
            DELETE FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = 1 AND SO_THU_TU = 99;
            SELECT CASE WHEN (SELECT TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = 1) = @TongDonTruoc
                         AND (SELECT TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = 1) = @TongHoaTruoc
                        THEN N''PASS: DELETE dong thuoc -> B, A tro lai gia tri goc''
                        ELSE N''FAIL'' END AS KetQuaXoaDong;
        ROLLBACK TRANSACTION;
        PRINT N''MUC 4: da ROLLBACK, du lieu mau khong doi.'';
    ';
    EXEC (@Sql222);
END
GO

-- ============================================================================
-- MUC 5: DOI TUONG HIEN CO 2.1 - sp_LichHen_Them / Sua / Xoa (ROLLBACK)
--   Tao lich lam viec + khung gio tuong lai (ngay+7) nen khong phu thuoc
--   ngay he thong; toan bo nam trong transaction roi ROLLBACK.
-- ============================================================================
PRINT N'=== MUC 5: sp_LichHen_Them -> Sua -> Xoa (soft) trong transaction ===';
BEGIN TRANSACTION;
    DECLARE @NgayTuongLai DATE = DATEADD(DAY, 7, CAST(GETDATE() AS DATE));
    DECLARE @ThuTu TINYINT = dbo.fn_ThuTrongTuan(@NgayTuongLai);
    DECLARE @MaLichLamViecMoi INT, @MaKhungGioMoi INT, @MaLichHenMoi INT;

    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (@ThuTu, '18:00:00', '19:00:00', 6, N'Bác sĩ');
    SET @MaLichLamViecMoi = SCOPE_IDENTITY();

    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC)
    VALUES (@NgayTuongLai, '18:30:00', @MaLichLamViecMoi);
    SET @MaKhungGioMoi = SCOPE_IDENTITY();

    -- *** LUU Y: tren nhanh main hien tai, sp_LichHen_Them INSERT vao
    --     LICH_HEN nhung khong truyen LOAI_BENH_NHAN (NOT NULL, khong DEFAULT)
    --     nen se THROW 515. Day la loi cua file 2.1/schema do child khac so
    --     huu (se duoc sua o nhanh schema-fix). Demo bat loi nay bang
    --     TRY/CATCH de bao FAIL ro rang va tiep tuc cac muc con lai; sau khi
    --     nhanh do merge (Them truyen typed-key hoac cot co DEFAULT), muc 5
    --     se tu PASS ma khong can sua file demo.
    BEGIN TRY
    EXEC dbo.sp_LichHen_Them
         @MaBenhNhan = 1, @MaKhungGioHen = @MaKhungGioMoi,
         @TrieuChung = N'Demo goi thu tuc Them muc 2.1 trong transaction',
         @MaLichHenMoi = @MaLichHenMoi OUTPUT;
    SELECT @MaLichHenMoi AS MaLichHenMoi,
           CASE WHEN @MaLichHenMoi IS NOT NULL THEN N'PASS: sp_LichHen_Them tao duoc lich hen'
                ELSE N'FAIL' END AS KetQuaThem;

    EXEC dbo.sp_LichHen_Sua
         @MaLichHen = @MaLichHenMoi, @TrangThaiMoi = N'Đã xác nhận';
    SELECT TRANG_THAI,
           CASE WHEN TRANG_THAI = N'Đã xác nhận' THEN N'PASS: sp_LichHen_Sua doi trang thai dung thu tu'
                ELSE N'FAIL' END AS KetQuaSua
    FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi;

    EXEC dbo.sp_LichHen_Xoa @MaLichHen = @MaLichHenMoi;
    SELECT TRANG_THAI,
           CASE WHEN TRANG_THAI = N'Đã hủy' THEN N'PASS: sp_LichHen_Xoa la xoa mem (soft delete)'
                ELSE N'FAIL' END AS KetQuaXoa
    FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi;
    END TRY
    BEGIN CATCH
        PRINT CONCAT(N'FAIL MUC 5 (known issue o nhanh schema 2.1 hien tai): ',
                     ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
        PRINT N'FAIL MUC 5: sp_LichHen_Them/Sua/Xoa chua chay duoc tren schema main; xem ghi chu o dau muc 5.';
    END CATCH;
-- sp_LichHen_Them co transaction noi bo tu ROLLBACK khi loi (keo theo
-- transaction ngoai cua demo); chi ROLLBACK khi transaction con ton tai.
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'MUC 5: da ROLLBACK (neu transaction con ton tai), du lieu mau khong doi.';

-- ============================================================================
-- MUC 6: EXPECTED FAILURES - validate cua 2.3.1 / 2.3.2 phai THROW cu the
-- ============================================================================
PRINT N'=== MUC 6: Loi mong doi khi goi sai tham so ===';
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SapXep = N'SapXepKhongTonTai';
    PRINT N'FAIL Muc 6a: le ra phai THROW 53105';
END TRY
BEGIN CATCH
    PRINT CONCAT(N'PASS Muc 6a: nhan duoc loi ',
                 ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @TuNgay = '2026-12-31', @DenNgay = '2026-01-01';
    PRINT N'FAIL Muc 6b: le ra phai THROW 53201';
END TRY
BEGIN CATCH
    PRINT CONCAT(N'PASS Muc 6b: nhan duoc loi ',
                 ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SoSaoTu = 9;
    PRINT N'FAIL Muc 6c: le ra phai THROW 53103';
END TRY
BEGIN CATCH
    PRINT CONCAT(N'PASS Muc 6c: nhan duoc loi ',
                 ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;
GO

PRINT N'=== DEMO KET THUC: kiem tra cac cot KetQua deu PASS (tru SKIP o Muc 4 neu chua chay 2.2.2, va FAIL Muc 5 known issue tren schema main) ===';
