-- ============================================================================
-- BTL2 - DEMO / TEST DRIVER: goi cac doi tuong hien co (muc 2.1, 2.2.1) va moi
--   (2.2.2 luu tru, 2.3.1, 2.3.2, 2.4). Chay file nay de BIEEU DIEN + kiem tra
--   khi bao cao. Day la TEST DRIVER CO MACHINE GATE, khong con la script
--   "doc bang mat" o cac muc da co oracle tinh duoc:
--     * Moi check deu tang bien @Pass / @Fail (va @Skip khi chua co dieu kien).
--     * Cuoi file PRINT 'DEMO RESULT: X PASS, Y FAIL, Z SKIP' va THROW 59999
--       neu Y > 0 -> sqlcmd -b thoat khong khong (nonzero). THROW cung mang
--       dong tong ket de client tu doc duoc so PASS/FAIL.
--     * Cac muc co SELECT hien thi PASS/FAIL theo dong van giu lai de trinh
--       bay, nhung quyet dinh pass/fail cua gate tinh bang counter/oracle,
--       khong dua vao viec nguoi doc nhin cot KetQua.
--     * Cac oracle dung so lieu tinh dong tu DB (COUNT(*) tren LICH_HEN,
--       COUNT(*) tren KHUNG_GIO_HEN/TAI_KHOAN ...) thay cho so cung
--       (vd TongBanGhi cua search): seed doi thi demo van dung.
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
--   (Hoac cai ca bo bang BTL_merged.sql roi chay file nay ngay sau.)
--   (Muc 4 dung dynamic SQL co chu dich de viec SKIP khi chua chay migration
--    2.2.2 chay that: batch thuong se loi bien dich "Invalid column name"
--    ngay ca khi nam trong IF khong chay, nen khong the viet SELECT tinh.)
--
-- CAU TRUC BATCH: file nay co dung MOT batch chinh (sau batch SET/USE dau tien)
--   de cac bien counter @Pass/@Fail song qua moi muc. Dung chen GO vao giua
--   file neu sua tiep -- GO se cat batch va lam mat bien.
--
-- AN TOAN DU LIEU:
--   * Cac test DUONG tinh (muc 4 sua CHI_TIET_DON_THUOC, muc 5 goi
--     sp_LichHen_Them/Sua/Xoa, regression 7a/7d) nam trong TRANSACTION va
--     ROLLBACK o cuoi muc -> chay lai nhieu lan khong lam ban du lieu mau.
--   * Cac test AM (muc 6 va 7b/7c/7e) nam NGOAI transaction tuong minh: cac
--     trigger tu ROLLBACK TRANSACTION truoc khi THROW nen se pha transaction
--     bao quanh (va mo ra sau) neu dat chung. Mot vai muc 6 can dung trigger
--     ("phong thu theo chieu sau") chi thay duoc khi ta tam tat trigger phia
--     truoc (51001, 52013) -- muc do dung ALTER TABLE ... DISABLE/ENABLE
--     TRIGGER roi bat lai ngay sau buoc setup, kem doan don sach.
--   * Regression muc 7 phai FAIL tren SQL truoc fix (a-d) va PASS sau khi
--     nhanh fix SQL song song duoc merge; (e) PASS ca truoc lan sau. Xem
--     ghi chu o dau muc 7.
--
-- *** GIA DINH DU LIEU MAU (seed cua BTL.sql hien tai):
--   Benh nhan 1..5, bac si 6..10, chuyen khoa 1..5, lich hen 1..6,
--   lich su y te 1..5, hoa don 1..5, don thuoc 1..5 (don 1 co dong thuoc 1).
--   Ngay kham mau: 2026-12-01..2026-12-09. Cac oracle dem dong tinh tu DB
--   nen khong phu thuoc TongBanGhi cung nhu truoc; cac ma id cu the (bac si
--   6, chuyen khoa 2...) van la gia dinh seed da ghi o tren.
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

SET NOCOUNT ON;
DECLARE @Pass INT = 0, @Fail INT = 0, @Skip INT = 0;
DECLARE @Cnt INT = 0, @Cnt2 INT = 0, @Err INT = NULL;
DECLARE @ErrMsg NVARCHAR(400) = NULL;
DECLARE @Id1 INT = NULL, @Id2 INT = NULL, @Id3 INT = NULL,
        @Id4 INT = NULL, @Id5 INT = NULL, @Id6 INT = NULL;
DECLARE @Sl1 INT = NULL, @Sl2 INT = NULL, @Sl3 INT = NULL,
        @Sl4 INT = NULL, @Sl5 INT = NULL, @Sl6 INT = NULL;
DECLARE @Tmp1 INT = NULL, @Tmp2 INT = NULL, @Tmp3 INT = NULL, @Tmp4 INT = NULL;
DECLARE @ApptDone INT = NULL, @ApptConf INT = NULL;
DECLARE @Val1 DECIMAL(12, 2) = NULL, @Val2 DECIMAL(12, 2) = NULL;
DECLARE @ValTxt NVARCHAR(400) = NULL, @Txt2 NVARCHAR(400) = NULL;
DECLARE @Stage INT = 0;
DECLARE @Date1 DATE = NULL, @Date2 DATE = NULL, @Time1 TIME = NULL;
DECLARE @Dt1 DATETIME = NULL, @Dt2 DATETIME = NULL, @Dt3 DATETIME = NULL;
DECLARE @Sql222 NVARCHAR(MAX) = NULL;
DECLARE @Pass222 INT = 0, @Fail222 INT = 0;

-- ============================================================================
-- MUC 0: DOI TUONG HIEN CO (VIEW muc 2.2.2 ban goc + muc 2.1)
-- ============================================================================
PRINT N'=== MUC 0: VIEW hien co v_KhungGioHen, v_BacSi ===';
SELECT * FROM dbo.v_KhungGioHen ORDER BY MA_KHUNG_GIO_HEN;
SELECT * FROM dbo.v_BacSi ORDER BY MA_BAC_SI;

SELECT @Cnt = COUNT(*) FROM dbo.KHUNG_GIO_HEN;
SELECT @Cnt2 = COUNT(*) FROM dbo.v_KhungGioHen;
IF @Cnt > 0 AND @Cnt = @Cnt2
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0a: v_KhungGioHen co ', @Cnt, N' dong = so dong KHUNG_GIO_HEN'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0a: v_KhungGioHen ', @Cnt2, N' dong, KHUNG_GIO_HEN ', @Cnt, N' dong'); END;

SELECT @Cnt = COUNT(*) FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ';
SELECT @Cnt2 = COUNT(*) FROM dbo.v_BacSi;
IF @Cnt > 0 AND @Cnt = @Cnt2
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0b: v_BacSi co ', @Cnt, N' dong = so bac si trong TAI_KHOAN'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0b: v_BacSi ', @Cnt2, N' dong, bac si ', @Cnt, N' dong'); END;

-- ============================================================================
-- MUC 1: 2.3.1 TIM KIEM NANG CAO (sp_LichHen_TimKiemNangCao)
--   Moi muc 1x: hien thi ket qua EXEC (trinh bay) + INSERT EXEC vao bang tam
--   de doi chieu so dong voi oracle tinh dong tu DB.
-- ============================================================================
DROP TABLE IF EXISTS #SearchRes;
CREATE TABLE #SearchRes (
    MA_LICH_HEN INT, NGAY_DAT DATETIME, TRIEU_CHUNG NVARCHAR(500),
    TRANG_THAI NVARCHAR(30), MA_BENH_NHAN INT, HoTenBenhNhan NVARCHAR(100),
    NHOM_MAU VARCHAR(5), MA_KHUNG_GIO_HEN INT, NgayKham DATE, GioKham TIME,
    NgayGioKham DATETIME, MA_BAC_SI INT, HoTenBacSi NVARCHAR(100),
    MA_CHUYEN_KHOA INT, TEN_CHUYEN_KHOA NVARCHAR(100), SO_SAO INT, TongBanGhi INT);

PRINT N'=== MUC 1a: Tim theo khoang ngay kham, sap xep tang dan ===';
EXEC dbo.sp_LichHen_TimKiemNangCao
     @NgayKhamTu = '2026-12-01', @NgayKhamDen = '2026-12-31',
     @SapXep = N'NgayKhamAsc';
DELETE FROM #SearchRes;
INSERT INTO #SearchRes EXEC dbo.sp_LichHen_TimKiemNangCao
     @NgayKhamTu = '2026-12-01', @NgayKhamDen = '2026-12-31',
     @SapXep = N'NgayKhamAsc';
SELECT @Cnt = COUNT(*) FROM #SearchRes;
SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
WHERE k.NGAY BETWEEN '2026-12-01' AND '2026-12-31';
IF @Cnt = @Cnt2
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1a: so dong khop oracle (', @Cnt, N' dong)'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1a: search tra ', @Cnt, N' dong, oracle ', @Cnt2); END;

PRINT N'=== MUC 1b: Tim theo bac si (6) + trang thai Hoan thanh, sao >= 5 ===';
EXEC dbo.sp_LichHen_TimKiemNangCao
     @MaBacSi = 6, @TrangThai = N'Hoàn thành', @SoSaoTu = 5;
DELETE FROM #SearchRes;
INSERT INTO #SearchRes EXEC dbo.sp_LichHen_TimKiemNangCao
     @MaBacSi = 6, @TrangThai = N'Hoàn thành', @SoSaoTu = 5;
SELECT @Cnt = COUNT(*) FROM #SearchRes;
SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
WHERE l.MA_BAC_SI = 6 AND lh.TRANG_THAI = N'Hoàn thành' AND dg.SO_SAO >= 5;
IF @Cnt = @Cnt2
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1b: so dong khop oracle (', @Cnt, N' dong)'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1b: search tra ', @Cnt, N' dong, oracle ', @Cnt2); END;

PRINT N'=== MUC 1c: Tim theo chuyen khoa tu bang khac (2 = Tim mach) ===';
EXEC dbo.sp_LichHen_TimKiemNangCao @MaChuyenKhoa = 2;
DELETE FROM #SearchRes;
INSERT INTO #SearchRes EXEC dbo.sp_LichHen_TimKiemNangCao @MaChuyenKhoa = 2;
SELECT @Cnt = COUNT(*) FROM #SearchRes;
SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = l.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N'Bác sĩ'
WHERE bs.MA_CHUYEN_KHOA = 2;
IF @Cnt = @Cnt2
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1c: so dong khop oracle (', @Cnt, N' dong)'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1c: search tra ', @Cnt, N' dong, oracle ', @Cnt2); END;

PRINT N'=== MUC 1d: Tim theo ten bac si + tu khoa trieu chung ===';
EXEC dbo.sp_LichHen_TimKiemNangCao
     @HoTenBacSi = N'Võ', @TuKhoaTrieuChung = N'Đau';
DELETE FROM #SearchRes;
INSERT INTO #SearchRes EXEC dbo.sp_LichHen_TimKiemNangCao
     @HoTenBacSi = N'Võ', @TuKhoaTrieuChung = N'Đau';
SELECT @Cnt = COUNT(*) FROM #SearchRes;
SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = l.MA_BAC_SI
WHERE bs.HO_TEN LIKE N'%Võ%' AND lh.TRIEU_CHUNG LIKE N'%Đau%';
IF @Cnt = @Cnt2
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1d: so dong khop oracle (', @Cnt, N' dong)'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1d: search tra ', @Cnt, N' dong, oracle ', @Cnt2); END;

PRINT N'=== MUC 1e: Phan trang: trang 2, moi trang 2 dong (TongBanGhi tinh dong tu LICH_HEN) ===';
EXEC dbo.sp_LichHen_TimKiemNangCao
     @SapXep = N'MaLichHenAsc', @Trang = 2, @KichThuocTrang = 2;
DELETE FROM #SearchRes;
INSERT INTO #SearchRes EXEC dbo.sp_LichHen_TimKiemNangCao
     @SapXep = N'MaLichHenAsc', @Trang = 2, @KichThuocTrang = 2;
SET @Id1 = (SELECT COUNT(*) FROM dbo.LICH_HEN);
SET @Id3 = (SELECT COUNT(*) FROM #SearchRes);
SET @Id4 = CASE WHEN @Id1 <= 2 THEN 0 WHEN @Id1 < 4 THEN @Id1 - 2 ELSE 2 END;
SELECT @Cnt = COUNT(*) FROM #SearchRes s
WHERE NOT EXISTS (SELECT 1 FROM (SELECT MA_LICH_HEN FROM dbo.LICH_HEN ORDER BY MA_LICH_HEN OFFSET 2 ROWS FETCH NEXT 2 ROWS ONLY) o
                  WHERE o.MA_LICH_HEN = s.MA_LICH_HEN);
SELECT @Cnt2 = COUNT(*) FROM (SELECT MA_LICH_HEN FROM dbo.LICH_HEN ORDER BY MA_LICH_HEN OFFSET 2 ROWS FETCH NEXT 2 ROWS ONLY) o
WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = o.MA_LICH_HEN);
IF @Id3 = @Id4 AND @Cnt = 0 AND @Cnt2 = 0
   AND NOT EXISTS (SELECT 1 FROM #SearchRes WHERE TongBanGhi <> @Id1)
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1e: TongBanGhi = ', @Id1, N' (COUNT(*) LICH_HEN), trang 2 dung tap ma lich hen'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1e: dong trang=', @Id3, N' ky vong=', @Id4, N' lech-thua=', @Cnt, N' lech-thieu=', @Cnt2, N' tong-oracle=', @Id1); END;

-- ============================================================================
-- MUC 2: 2.3.2 DASHBOARD (sp_ThongKe_Dashboard) - 2 tap ket qua
--   Proc tra 2 result set nen khong INSERT EXEC doi chieu tung dong duoc;
--   gate dem "EXEC chay khong loi" cho tung muc hien thi.
-- ============================================================================
PRINT N'=== MUC 2a: Dashboard toan bo (RS1 theo chuyen khoa, RS2 theo thang) ===';
BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard;
    SET @Pass += 1; PRINT N'PASS Muc 2a: sp_ThongKe_Dashboard chay khong loi';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2a: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

PRINT N'=== MUC 2b: Dashboard thang 12/2026, HAVING >= 1 lich hen ===';
BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard
         @TuNgay = '2026-12-01', @DenNgay = '2026-12-31', @SoLichHenToiThieu = 1;
    SET @Pass += 1; PRINT N'PASS Muc 2b: Dashboard theo ky chay khong loi';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2b: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

PRINT N'=== MUC 2c: Dashboard chi chuyen khoa 3 ===';
BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @MaChuyenKhoa = 3;
    SET @Pass += 1; PRINT N'PASS Muc 2c: Dashboard theo chuyen khoa chay khong loi';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2c: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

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

SELECT @Cnt = COUNT(*) FROM dbo.LICH_SU_Y_TE lsyt
LEFT JOIN dbo.v_DonThuoc vd ON vd.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
WHERE dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE) <> ISNULL(vd.TONG_TIEN_THUOC, 0);
IF @Cnt = 0
BEGIN SET @Pass += 1; PRINT N'PASS Muc 3a: scalar khop VIEW tren moi lich su y te'; END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3a: ', @Cnt, N' lich su lech scalar/VIEW'); END;

IF dbo.fn_TongTienThuocTheoLichSuYTe(1) = 70000
   AND dbo.fn_TongTienThuocTheoLichSuYTe(1) = (SELECT TONG_TIEN_THUOC FROM dbo.v_DonThuoc WHERE MA_LICH_SU_Y_TE = 1)
BEGIN SET @Pass += 1; PRINT N'PASS Muc 3a-oracle: fn(1) = 70000 va khop v_DonThuoc'; END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3a-oracle: fn(1) = ', ISNULL(CAST(dbo.fn_TongTienThuocTheoLichSuYTe(1) AS NVARCHAR(30)), N'NULL')); END;

PRINT N'=== MUC 3b: Scalar validate: NULL / ma khong ton tai -> NULL ===';
IF dbo.fn_TongTienThuocTheoLichSuYTe(NULL) IS NULL
   AND dbo.fn_TongTienThuocTheoLichSuYTe(999999) IS NULL
   AND dbo.fn_TongTienThuocTheoLichSuYTe(1) = 70000
BEGIN SET @Pass += 1; PRINT N'PASS Muc 3b: validate scalar dung quy uoc NULL'; END
ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 3b: scalar validate sai quy uoc NULL'; END;

PRINT N'=== MUC 3c: TVF lich hen cua bac si 6 trong thang 12/2026 ===';
SELECT * FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-01', '2026-12-31', NULL)
ORDER BY NgayGioKham;

SELECT @Cnt = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-01', '2026-12-31', NULL);
SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
WHERE l.MA_BAC_SI = 6 AND k.NGAY BETWEEN '2026-12-01' AND '2026-12-31';
IF @Cnt = @Cnt2
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3c: TVF khop oracle (', @Cnt, N' dong)'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3c: TVF ', @Cnt, N' dong, oracle ', @Cnt2); END;

PRINT N'=== MUC 3d: TVF dung trong JOIN voi CHUYEN_KHOA (bang khac) ===';
SELECT ck.TEN_CHUYEN_KHOA, tvf.*
FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-01', '2026-12-31', NULL) tvf
JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = 6
JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA
ORDER BY tvf.NgayGioKham;

SELECT @Cnt = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-01', '2026-12-31', NULL);
SELECT @Cnt2 = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-01', '2026-12-31', NULL) tvf
JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = 6
JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA;
IF @Cnt = @Cnt2
BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3d: JOIN TVF khop so dong TVF (', @Cnt, N' dong)'); END
ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3d: TVF ', @Cnt, N' dong, JOIN ', @Cnt2); END;

PRINT N'=== MUC 3e: TVF validate: khoang ngay nguoc / bac si khong ton tai -> bang rong ===';
SELECT (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-31', '2026-12-01', NULL)) AS SoDongNgayNguoc,
       (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(999999, '2026-12-01', '2026-12-31', NULL)) AS SoDongBacSiAo,
       (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(NULL, '2026-12-01', '2026-12-31', NULL)) AS SoDongNull;
IF (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(6, '2026-12-31', '2026-12-01', NULL)) = 0
   AND (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(999999, '2026-12-01', '2026-12-31', NULL)) = 0
   AND (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(NULL, '2026-12-01', '2026-12-31', NULL)) = 0
BEGIN SET @Pass += 1; PRINT N'PASS Muc 3e: TVF validate dung quy uoc bang rong'; END
ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 3e: TVF validate tra dong khi tham so sai'; END;

-- ============================================================================
-- MUC 4: 2.2.2 TRIGGER LUU TRU - cot luu khop VIEW + sua dong thuoc (ROLLBACK)
--   Neu chua chay file 2.2.2 thi muc nay SKIP (khong loi, khong tinh FAIL).
--   Toan bo muc 4 nam trong dynamic SQL de viec kiem tra COL_LENGTH o tren
--   quyet dinh chay hay khong ma khong loi bien dich khi cot chua ton tai.
--   Counter cua muc 4 di qua output parameter cua sp_executesql (bien thuong
--   khong thay tu dynamic SQL, va gia tri bien song qua ROLLBACK trong muc).
-- ============================================================================
PRINT N'=== MUC 4: Trigger tinh thuoc tinh dan xuat luu tru (2.2.2) ===';
IF COL_LENGTH(N'dbo.DON_THUOC', N'TONG_TIEN_THUOC') IS NULL
   OR COL_LENGTH(N'dbo.HOA_DON', N'TONG_THANH_TOAN') IS NULL
BEGIN
    SET @Skip += 1;
    PRINT N'SKIP Muc 4: chua chay btl2_222_stored_derived_triggers_optional.sql';
END
ELSE
BEGIN
    SET @Sql222 = N'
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
        DECLARE @LechDon INT, @LechHoa INT;
        SELECT @LechDon = COUNT(*) FROM dbo.DON_THUOC dt
          JOIN dbo.v_DonThuoc vd ON vd.MA_DON_THUOC = dt.MA_DON_THUOC
          WHERE dt.TONG_TIEN_THUOC <> vd.TONG_TIEN_THUOC;
        IF @LechDon = 0 SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
        SELECT @LechHoa = COUNT(*) FROM dbo.HOA_DON hd
          JOIN dbo.v_HoaDon vh ON vh.MA_HOA_DON = hd.MA_HOA_DON
          WHERE hd.TONG_THANH_TOAN <> vh.TONG_THANH_TOAN;
        IF @LechHoa = 0 SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
        BEGIN TRANSACTION;
            DECLARE @TongDonTruoc DECIMAL(12, 2), @TongHoaTruoc DECIMAL(12, 2);
            SELECT @TongDonTruoc = TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = 1;
            SELECT @TongHoaTruoc = TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = 1;
            INSERT INTO dbo.CHI_TIET_DON_THUOC
                (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
            VALUES (1, 99, 3, 2, N''Demo trigger 2.2.2'', 5, 1500);
            IF (SELECT TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = 1) = @TongDonTruoc + 3000
                          AND (SELECT TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = 1) = @TongHoaTruoc + 3000
                SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
            UPDATE dbo.CHI_TIET_DON_THUOC SET SO_LUONG = 5
            WHERE MA_DON_THUOC = 1 AND SO_THU_TU = 99;
            IF (SELECT TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = 1) = @TongDonTruoc + 7500
                SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
            DELETE FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = 1 AND SO_THU_TU = 99;
            IF (SELECT TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = 1) = @TongDonTruoc
                          AND (SELECT TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = 1) = @TongHoaTruoc
                SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
        ROLLBACK TRANSACTION;
        PRINT N''MUC 4: da ROLLBACK, du lieu mau khong doi.'';
    ';
    EXEC sp_executesql @Sql222,
         N'@Pass222 INT OUTPUT, @Fail222 INT OUTPUT',
         @Pass222 = @Pass222 OUTPUT, @Fail222 = @Fail222 OUTPUT;
    PRINT CONCAT(N'MUC 4: ', @Pass222, N' sub-check PASS, ', @Fail222, N' FAIL (cot luu khop VIEW + delta INSERT/UPDATE/DELETE)');
    SET @Pass = @Pass + @Pass222;
    SET @Fail = @Fail + @Fail222;
    SET @Pass222 = 0; SET @Fail222 = 0;
END;

-- ============================================================================
-- MUC 5: DOI TUONG HIEN CO 2.1 - sp_LichHen_Them / Sua / Xoa (ROLLBACK)
--   Tao lich lam viec + khung gio tuong lai (ngay+7) nen khong phu thuoc
--   ngay he thong; toan bo nam trong transaction roi ROLLBACK.
--   sp_LichHen_Them da truyen LOAI_BENH_NHAN khi INSERT vao LICH_HEN nen
--   flow nay chay PASS tron (khong con loi NOT NULL nhu ban demo cu).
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

    SET @Stage = 1;
    BEGIN TRY
    EXEC dbo.sp_LichHen_Them
         @MaBenhNhan = 1, @MaKhungGioHen = @MaKhungGioMoi,
         @TrieuChung = N'Demo goi thu tuc Them muc 2.1 trong transaction',
         @MaLichHenMoi = @MaLichHenMoi OUTPUT;
    IF @MaLichHenMoi IS NOT NULL
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 5-Them: sp_LichHen_Them tao duoc lich hen ', @MaLichHenMoi); END
    ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Them: Them khong tra ve ma lich hen'; END;

    SET @Stage = 2;
    IF @MaLichHenMoi IS NOT NULL
    BEGIN
        EXEC dbo.sp_LichHen_Sua
             @MaLichHen = @MaLichHenMoi, @TrangThaiMoi = N'Đã xác nhận';
        IF EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi AND TRANG_THAI = N'Đã xác nhận')
        BEGIN SET @Pass += 1; PRINT N'PASS Muc 5-Sua: sp_LichHen_Sua doi trang thai dung thu tu'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Sua: trang thai khong phai Da xac nhan'; END;

        SET @Stage = 3;
        EXEC dbo.sp_LichHen_Xoa @MaLichHen = @MaLichHenMoi;
        IF EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi AND TRANG_THAI = N'Đã hủy')
        BEGIN SET @Pass += 1; PRINT N'PASS Muc 5-Xoa: sp_LichHen_Xoa la xoa mem (soft delete)'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Xoa: trang thai khong phai Da huy'; END;
        SET @Stage = 4;
    END
    ELSE
    BEGIN
        SET @Fail = @Fail + 2;
        PRINT N'FAIL Muc 5-Sua/Xoa: bo qua vi Them khong tao duoc lich hen';
        SET @Stage = 4;
    END;
    END TRY
    BEGIN CATCH
        SET @ErrMsg = ERROR_MESSAGE();
        SET @Fail = @Fail + CASE WHEN @Stage BETWEEN 1 AND 3 THEN 4 - @Stage ELSE 1 END;
        PRINT CONCAT(N'FAIL Muc 5 (stage ', @Stage, N'): ', ERROR_NUMBER(), N' - ', @ErrMsg);
    END CATCH;
-- sp_LichHen_Them co transaction noi bo tu ROLLBACK khi loi (keo theo
-- transaction ngoai cua demo); chi ROLLBACK khi transaction con ton tai.
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'MUC 5: da ROLLBACK (neu transaction con ton tai), du lieu mau khong doi.';

-- ============================================================================
-- MUC 6: TEST AM - moi duong chan (trigger/CHECK/proc validate) phai THROW
--   dung ma loi (ho viet: dung ho ma loi, ghi ro ly do). Cac test nam NGOAI
--   transaction tuong minh vi trigger tu ROLLBACK TRANSACTION truoc THROW.
--   Ma loi doi so tu BTL_merged.sql:
--     51001-51007 trg_LICH_HEN_KiemTraRangBuoc | 51008-51011 trg_KHUNG_GIO_HEN
--     / trg_LICH_LAM_VIEC bao ve | 52011-52013 chi lich Hoan thanh moi sinh
--     du lieu | 52020-52021 ton kho | 52030 ca chong lan | 52040-52043 +
--     52014 giam sat/kiem duyet | 531xx search | 532xx dashboard.
--   Snapshot gia 52050/52051 nam o muc 7e (vung regression ca truoc/sau fix).
--   CHECK (547) kiem theo ten constraint trong ERROR_MESSAGE.
-- ============================================================================
PRINT N'=== MUC 6: Test am theo tung duong chan ===';

-- ----------------------------------------------------------------------------
-- 6A: trg_LICH_HEN_KiemTraRangBuoc 51001-51007
--   51007/51002/51006 dung mot setup chung: 2 ca thu Hai moi (bac si khong co
--   ca thu Hai) + 6 khung gio tuong lai, dat xong se don sach. Setup nay doc
--   lap trang thai seed (khong can lich hen tuong lai san co).
-- ----------------------------------------------------------------------------
PRINT N'--- 6A: trg_LICH_HEN_KiemTraRangBuoc (51001-51007) ---';
SET @Date1 = CAST(GETDATE() AS DATE);
SET @Date2 = @Date1;
WHILE dbo.fn_ThuTrongTuan(@Date2) <> 1 OR DATEDIFF(DAY, @Date1, @Date2) < 7
    SET @Date2 = DATEADD(DAY, 1, @Date2);
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' AND NOT EXISTS (SELECT 1 FROM dbo.LICH_LAM_VIEC l WHERE l.MA_BAC_SI = MA_TAI_KHOAN AND l.THU_TRONG_TUAN = 1) ORDER BY MA_TAI_KHOAN);
SET @Id2 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' AND MA_TAI_KHOAN > @Id1 AND NOT EXISTS (SELECT 1 FROM dbo.LICH_LAM_VIEC l WHERE l.MA_BAC_SI = MA_TAI_KHOAN AND l.THU_TRONG_TUAN = 1) ORDER BY MA_TAI_KHOAN);
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Id4 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' AND MA_TAI_KHOAN > @Id3 ORDER BY MA_TAI_KHOAN);
INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN) VALUES (1, '18:00:00', '21:00:00', @Id1, N'Bác sĩ');
SET @Id5 = SCOPE_IDENTITY();
INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN) VALUES (1, '18:00:00', '21:00:00', @Id2, N'Bác sĩ');
SET @Id6 = SCOPE_IDENTITY();
INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date2, '18:00:00', @Id5); SET @Sl1 = SCOPE_IDENTITY();
INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date2, '18:30:00', @Id5); SET @Sl2 = SCOPE_IDENTITY();
INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date2, '19:00:00', @Id5); SET @Sl3 = SCOPE_IDENTITY();
INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date2, '19:30:00', @Id5); SET @Sl4 = SCOPE_IDENTITY();
INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date2, '20:00:00', @Id5); SET @Sl5 = SCOPE_IDENTITY();
INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date2, '18:00:00', @Id6); SET @Sl6 = SCOPE_IDENTITY();
INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
VALUES (@Id3, N'Bệnh nhân', @Sl1, GETDATE(), GETDATE(), N'Demo setup test am trung gio', N'Chờ xác nhận');
SET @Tmp1 = SCOPE_IDENTITY();

-- 51007: cung benh nhan, cung ngay, cung gio bat dau (khac khung gio)
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id3, N'Bệnh nhân', @Sl6, GETDATE(), GETDATE(), N'Demo trung gio cung ngay', N'Chờ xác nhận');
    SET @Fail += 1; PRINT N'FAIL N-51007: dat trung gio cung ngay van tao duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51007 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51007: trung gio bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51007: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51002: khung gio da co lich con hieu luc (filtered unique index UX_LH_KHUNG_GIO_HIEN_HUU
--   thuong chan truoc trigger voi 2601; chap nhan 51002/2601/2627 cung ho chan trung khung)
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id4, N'Bệnh nhân', @Sl1, GETDATE(), GETDATE(), N'Demo dat lai khung da dat', N'Chờ xác nhận');
    SET @Fail += 1; PRINT N'FAIL N-51002: dat lai khung gio da co lich van tao duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err IN (51002, 2601, 2627) BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51002: khung gio da dat bi chan (', @Err, N') - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51002: ma loi ', @Err, N' khong dung ho - ', @ErrMsg); END;
END CATCH;

-- 51006: toi da 3 lich con hieu luc / benh nhan / ngay (dat 3 xong thu dat thu 4)
INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
VALUES (@Id4, N'Bệnh nhân', @Sl2, GETDATE(), GETDATE(), N'Demo setup lich ngay thu nhat', N'Chờ xác nhận');
INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
VALUES (@Id4, N'Bệnh nhân', @Sl3, GETDATE(), GETDATE(), N'Demo setup lich ngay thu hai', N'Chờ xác nhận');
INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
VALUES (@Id4, N'Bệnh nhân', @Sl4, GETDATE(), GETDATE(), N'Demo setup lich ngay thu ba', N'Chờ xác nhận');
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id4, N'Bệnh nhân', @Sl5, GETDATE(), GETDATE(), N'Demo lich thu tu trong ngay', N'Chờ xác nhận');
    SET @Fail += 1; PRINT N'FAIL N-51006: lich thu 4 trong ngay van tao duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51006 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51006: vuot 3 lich/ngay bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51006: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

DELETE FROM dbo.LICH_HEN WHERE MA_KHUNG_GIO_HEN IN (@Sl1, @Sl2, @Sl3, @Sl4, @Sl5, @Sl6);
DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_LICH_LAM_VIEC IN (@Id5, @Id6);
DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC IN (@Id5, @Id6);
PRINT N'6A setup: da don sach ca/khung gio/lich hen thu Hai dung de test.';

-- 51003: chuyen trang thai nguoc thu tu (Da xac nhan -> Cho xac nhan)
SET @ApptConf = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Đã xác nhận' ORDER BY MA_LICH_HEN);
BEGIN TRY
    UPDATE dbo.LICH_HEN SET TRANG_THAI = N'Chờ xác nhận' WHERE MA_LICH_HEN = @ApptConf;
    SET @Fail += 1; PRINT N'FAIL N-51003: chuyen trang thai nguoc thu tu van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51003 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51003: chuyen trang thai sai thu tu bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51003: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51004: doi benh nhan cua lich da chot (Hoan thanh)
SET @ApptDone = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Hoàn thành' ORDER BY MA_LICH_HEN);
BEGIN TRY
    UPDATE dbo.LICH_HEN SET MA_BENH_NHAN = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' AND MA_TAI_KHOAN <> (SELECT MA_BENH_NHAN FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @ApptDone) ORDER BY MA_TAI_KHOAN)
    WHERE MA_LICH_HEN = @ApptDone;
    SET @Fail += 1; PRINT N'FAIL N-51004: doi benh nhan lich Hoan thanh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51004 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51004: sua lich da chot bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51004: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51005: thoi diem kham (khung gio) truoc thoi diem dat (NGAY_DAT sau khung gio)
SET @Sl1 = (SELECT TOP (1) MA_KHUNG_GIO_HEN FROM dbo.v_KhungGioHen WHERE TRANG_THAI_KHUNG_GIO = N'Trống' AND CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) >= GETDATE() ORDER BY NGAY, GIO);
SET @Dt3 = (SELECT CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl1);
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES ((SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN), N'Bệnh nhân', @Sl1, DATEADD(HOUR, 1, @Dt3), DATEADD(HOUR, 1, @Dt3), N'Demo dat sau thoi diem kham', N'Chờ xác nhận');
    SET @Fail += 1; PRINT N'FAIL N-51005: dat sau thoi diem kham van tao duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51005 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51005: dat sau thoi diem kham bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51005: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51001: khung gio khong thuoc ca (sai thu). Trigger 51009 chan ngay khi tao
--   khung gio sai, nen de thay truc tiep 51001 ta tam tat 51009 khi tao khung
--   gio xau, bat lai ngay, roi dat lich tren khung do (trigger LICH_HEN van bat).
SET @Id1 = (SELECT TOP (1) MA_LICH_LAM_VIEC FROM dbo.LICH_LAM_VIEC ORDER BY MA_LICH_LAM_VIEC);
SET @Time1 = (SELECT GIO_BAT_DAU FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1);
SET @Date1 = (SELECT TOP (1) d FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7)) v(n)
              CROSS JOIN (SELECT CAST(GETDATE() AS DATE) AS homnay) h
              CROSS APPLY (SELECT DATEADD(DAY, v.n, h.homnay) AS d) x
              WHERE dbo.fn_ThuTrongTuan(x.d) <> (SELECT THU_TRONG_TUAN FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1)
              ORDER BY v.n);
SET @Err = NULL; SET @Sl2 = NULL;
ALTER TABLE dbo.KHUNG_GIO_HEN DISABLE TRIGGER trg_KHUNG_GIO_HEN_ThuocLichLamViec;
BEGIN TRY
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, @Time1, @Id1);
    SET @Sl2 = SCOPE_IDENTITY();
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
END CATCH;
ALTER TABLE dbo.KHUNG_GIO_HEN ENABLE TRIGGER trg_KHUNG_GIO_HEN_ThuocLichLamViec;
IF @Err IS NOT NULL
BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51001 setup: tao khung gio xau loi ', @Err, N' - ', @ErrMsg); END
ELSE
BEGIN
    BEGIN TRY
        INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
        VALUES ((SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN), N'Bệnh nhân', @Sl2, GETDATE(), GETDATE(), N'Demo dat vao khung ngoai ca', N'Chờ xác nhận');
        SET @Fail += 1; PRINT N'FAIL N-51001: dat vao khung gio khong thuoc ca van duoc';
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 51001 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51001: dat vao khung ngoai ca bi chan - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51001: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
    END CATCH;
    DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl2;
END;

-- ----------------------------------------------------------------------------
-- 6B: trg_KHUNG_GIO_HEN_* / trg_LICH_LAM_VIEC_BaoVeKhungGio (51008-51011)
-- ----------------------------------------------------------------------------
PRINT N'--- 6B: Bao ve khung gio / ca lam viec (51008-51011) ---';

-- 51008: doi GIO cua khung da co lich con hieu luc (van trong ca nen chi 51008 bat;
--   chon gio moi +15 phut chua bi khung nao cua cung ca dung de khong cham
--   UNIQUE(MA_LICH_LAM_VIEC, NGAY, GIO) truoc trigger)
SET @Sl1 = (SELECT TOP (1) k.MA_KHUNG_GIO_HEN FROM dbo.KHUNG_GIO_HEN k
            JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
            JOIN dbo.LICH_HEN h ON h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy'
            WHERE DATEADD(MINUTE, 15, CAST(k.GIO AS DATETIME)) < CAST(l.GIO_KET_THUC AS DATETIME)
              AND NOT EXISTS (SELECT 1 FROM dbo.KHUNG_GIO_HEN k2
                              WHERE k2.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC AND k2.NGAY = k.NGAY
                                AND k2.GIO = CAST(DATEADD(MINUTE, 15, CAST(k.GIO AS DATETIME)) AS TIME))
            ORDER BY k.MA_KHUNG_GIO_HEN);
SET @Time1 = (SELECT CAST(DATEADD(MINUTE, 15, CAST(GIO AS DATETIME)) AS TIME) FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl1);
BEGIN TRY
    UPDATE dbo.KHUNG_GIO_HEN SET GIO = @Time1 WHERE MA_KHUNG_GIO_HEN = @Sl1;
    SET @Fail += 1; PRINT N'FAIL N-51008: doi gio khung da dat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51008 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51008: doi gio khung da dat bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51008: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51009: tao khung gio khong thuoc ca (sai thu trong tuan) = slot-in-shift
SET @Id1 = (SELECT TOP (1) MA_LICH_LAM_VIEC FROM dbo.LICH_LAM_VIEC ORDER BY MA_LICH_LAM_VIEC);
SET @Time1 = (SELECT GIO_BAT_DAU FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1);
SET @Date1 = (SELECT TOP (1) d FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7)) v(n)
              CROSS JOIN (SELECT CAST(GETDATE() AS DATE) AS homnay) h
              CROSS APPLY (SELECT DATEADD(DAY, v.n, h.homnay) AS d) x
              WHERE dbo.fn_ThuTrongTuan(x.d) <> (SELECT THU_TRONG_TUAN FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1)
              ORDER BY v.n);
BEGIN TRY
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, @Time1, @Id1);
    SET @Fail += 1; PRINT N'FAIL N-51009: tao khung gio ngoai ca van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51009 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51009: khung gio ngoai ca bi chan (slot-in-shift) - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51009: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51010: sua ca lam viec thanh lam khung gio da sinh khong con thuoc ca
SET @Id1 = (SELECT TOP (1) k.MA_LICH_LAM_VIEC FROM dbo.KHUNG_GIO_HEN k
            JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
            WHERE k.GIO = l.GIO_BAT_DAU ORDER BY k.MA_KHUNG_GIO_HEN);
SET @Time1 = (SELECT GIO_BAT_DAU FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1);
BEGIN TRY
    UPDATE dbo.LICH_LAM_VIEC SET GIO_BAT_DAU = CAST(DATEADD(HOUR, 1, CAST(@Time1 AS DATETIME)) AS TIME) WHERE MA_LICH_LAM_VIEC = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-51010: sua ca lam hong khung gio da sinh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51010 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51010: sua ca lam hong khung gio bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51010: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51011: doi bac si cua ca da co lich hen con hieu luc
SET @Id1 = (SELECT TOP (1) k.MA_LICH_LAM_VIEC FROM dbo.KHUNG_GIO_HEN k
            JOIN dbo.LICH_HEN h ON h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy'
            ORDER BY k.MA_KHUNG_GIO_HEN);
SET @Id2 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN t WHERE LOAI_TAI_KHOAN = N'Bác sĩ'
            AND MA_TAI_KHOAN <> (SELECT MA_BAC_SI FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1)
            AND NOT EXISTS (SELECT 1 FROM dbo.LICH_LAM_VIEC o JOIN dbo.LICH_LAM_VIEC me ON me.MA_LICH_LAM_VIEC = @Id1
                            WHERE o.MA_BAC_SI = t.MA_TAI_KHOAN AND o.THU_TRONG_TUAN = me.THU_TRONG_TUAN
                              AND me.GIO_BAT_DAU < o.GIO_KET_THUC AND me.GIO_KET_THUC > o.GIO_BAT_DAU)
            ORDER BY MA_TAI_KHOAN);
BEGIN TRY
    UPDATE dbo.LICH_LAM_VIEC SET MA_BAC_SI = @Id2 WHERE MA_LICH_LAM_VIEC = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-51011: doi bac si cua ca da dat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51011 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51011: doi bac si ca da dat bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51011: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6C: Chi lich Hoan thanh moi sinh du lieu kham (52011-52013)
-- ----------------------------------------------------------------------------
PRINT N'--- 6C: Chi lich Hoan thanh moi sinh du lieu kham (52011-52013) ---';
SET @ApptConf = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN h WHERE TRANG_THAI = N'Đã xác nhận' AND NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_Y_TE ls WHERE ls.MA_LICH_HEN = h.MA_LICH_HEN) ORDER BY MA_LICH_HEN);

-- 52011: DANH_GIA cho lich chua Hoan thanh
BEGIN TRY
    INSERT INTO dbo.DANH_GIA (MA_LICH_HEN, SO_SAO, NHAN_XET) VALUES (@ApptConf, 5, N'Demo danh gia lich chua hoan thanh');
    SET @Fail += 1; PRINT N'FAIL N-52011: danh gia lich chua Hoan thanh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52011 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52011: danh gia lich chua Hoan thanh bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52011: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52012: LICH_SU_Y_TE cho lich chua Hoan thanh
BEGIN TRY
    INSERT INTO dbo.LICH_SU_Y_TE (MA_LICH_HEN, DUONG_HUYET, CAN_NANG, THAN_NHIET, HUYET_AP, CHAN_DOAN)
    VALUES (@ApptConf, 5.0, 60.0, 36.80, '120/80', N'Demo lich su chua hoan thanh');
    SET @Fail += 1; PRINT N'FAIL N-52012: lich su y te lich chua Hoan thanh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52012 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52012: lich su y te lich chua Hoan thanh bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52012: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52013: HOA_DON cho lich su cua lich chua Hoan thanh. 52012 chan viec tao lich
--   su sai trang thai ngay tu dau, nen de thay truc tiep 52013 ta tam tat
--   52012 khi tao lich su setup, bat lai ngay, roi lap hoa don (don sach sau).
SET @Err = NULL; SET @Tmp2 = NULL;
ALTER TABLE dbo.LICH_SU_Y_TE DISABLE TRIGGER trg_LICH_SU_Y_TE_HoanThanh;
BEGIN TRY
    INSERT INTO dbo.LICH_SU_Y_TE (MA_LICH_HEN, DUONG_HUYET, CAN_NANG, THAN_NHIET, HUYET_AP, CHAN_DOAN)
    VALUES (@ApptConf, 5.0, 60.0, 36.80, '120/80', N'Demo setup hoa don chua hoan thanh');
    SET @Tmp2 = SCOPE_IDENTITY();
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
END CATCH;
ALTER TABLE dbo.LICH_SU_Y_TE ENABLE TRIGGER trg_LICH_SU_Y_TE_HoanThanh;
IF @Err IS NOT NULL
BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52013 setup: tao lich su loi ', @Err, N' - ', @ErrMsg); END
ELSE
BEGIN
    SET @Val1 = (SELECT bs.PHI_KHAM FROM dbo.LICH_SU_Y_TE ls
                 JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = ls.MA_LICH_HEN
                 JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                 JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                 JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI
                 WHERE ls.MA_LICH_SU_Y_TE = @Tmp2);
    BEGIN TRY
        INSERT INTO dbo.HOA_DON (MA_LICH_SU_Y_TE, PHUONG_THUC_TT, TRANG_THAI_TT, PHI_KHAM_KHI_LAP)
        VALUES (@Tmp2, N'Tiền mặt', N'Chưa thanh toán', @Val1);
        SET @Fail += 1; PRINT N'FAIL N-52013: hoa don lich chua Hoan thanh van duoc';
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52013 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52013: hoa don lich chua Hoan thanh bi chan - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52013: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
    END CATCH;
    DELETE FROM dbo.LICH_SU_Y_TE WHERE MA_LICH_SU_Y_TE = @Tmp2;
END;

-- ----------------------------------------------------------------------------
-- 6D: Ton kho thuoc (52020/52021)
-- ----------------------------------------------------------------------------
PRINT N'--- 6D: Ton kho thuoc (52020-52021) ---';
SET @Id2 = (SELECT TOP (1) MA_DON_THUOC FROM dbo.DON_THUOC ORDER BY MA_DON_THUOC);
SET @Id1 = (SELECT TOP (1) MA_THUOC FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @Id2 ORDER BY SO_THU_TU);

-- 52020: tong so luong cung thuoc trong mot don vuot ton
SET @Val2 = (SELECT DON_GIA FROM dbo.THUOC WHERE MA_THUOC = @Id1);
SET @Cnt = (SELECT SO_LUONG_TON FROM dbo.THUOC WHERE MA_THUOC = @Id1);
BEGIN TRY
    INSERT INTO dbo.CHI_TIET_DON_THUOC (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
    VALUES (@Id2, 99, @Id1, @Cnt + 100, N'Demo ke vuot ton kho', 5, @Val2);
    SET @Fail += 1; PRINT N'FAIL N-52020: ke vuot ton kho van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52020 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52020: ke vuot ton kho bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52020: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52021: giam ton xuong duoi tong da ke trong mot don
SET @Cnt = (SELECT SUM(ct.SO_LUONG) FROM dbo.CHI_TIET_DON_THUOC ct WHERE ct.MA_DON_THUOC = @Id2 AND ct.MA_THUOC = @Id1);
BEGIN TRY
    UPDATE dbo.THUOC SET SO_LUONG_TON = @Cnt - 1 WHERE MA_THUOC = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-52021: giam ton duoi muc da ke van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52021 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52021: giam ton duoi muc da ke bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52021: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6E: Ca lam viec chong lan (52030)
-- ----------------------------------------------------------------------------
PRINT N'--- 6E: Ca lam viec chong lan (52030) ---';
SET @Id1 = (SELECT TOP (1) MA_BAC_SI FROM dbo.LICH_LAM_VIEC ORDER BY MA_LICH_LAM_VIEC);
SET @Cnt = (SELECT TOP (1) THU_TRONG_TUAN FROM dbo.LICH_LAM_VIEC WHERE MA_BAC_SI = @Id1 ORDER BY MA_LICH_LAM_VIEC);
SET @Dt1 = (SELECT CAST(GIO_BAT_DAU AS DATETIME) FROM dbo.LICH_LAM_VIEC WHERE MA_BAC_SI = @Id1 AND THU_TRONG_TUAN = @Cnt);
SET @Dt2 = (SELECT CAST(GIO_KET_THUC AS DATETIME) FROM dbo.LICH_LAM_VIEC WHERE MA_BAC_SI = @Id1 AND THU_TRONG_TUAN = @Cnt);
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (@Cnt, CAST(@Dt1 AS TIME), CAST(@Dt2 AS TIME), @Id1, N'Bác sĩ');
    SET @Fail += 1; PRINT N'FAIL N-52030: ca chong lan van tao duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52030 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52030: ca chong lan bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52030: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6F: Giam sat / kiem duyet / chu trinh (52040-52043, them 52014)
-- ----------------------------------------------------------------------------
PRINT N'--- 6F: Giam sat / kiem duyet / chu trinh (52040-52043) ---';
SET @Id1 = NULL; SET @Id2 = NULL;
SELECT TOP (1) @Id1 = a.MA_TAI_KHOAN, @Id2 = a.MA_BS_GIAM_SAT
FROM dbo.TAI_KHOAN a JOIN dbo.TAI_KHOAN b ON b.MA_TAI_KHOAN = a.MA_BS_GIAM_SAT
WHERE a.MA_BS_GIAM_SAT IS NOT NULL AND b.MA_BS_GIAM_SAT IS NULL ORDER BY a.MA_TAI_KHOAN;

-- 52040: chu trinh giam sat (B giam sat A trong khi A da giam sat B)
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Id1 WHERE MA_TAI_KHOAN = @Id2;
    SET @Fail += 1; PRINT N'FAIL N-52040: chu trinh giam sat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52040 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52040: chu trinh giam sat bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52040: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52041: nguoi giam sat khong phai bac si
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Id3 WHERE MA_TAI_KHOAN = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-52041: gan benh nhan lam giam sat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52041 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52041: giam sat khong phai bac si bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52041: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52042: nguoi kiem duyet khong giu vai tro NGƯỜI_KIỂM_DUYỆT (quan tri vien chi-quan-ly)
SET @Id4 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Quản trị viên' AND LA_NGUOI_QUAN_LY = 1 AND LA_NGUOI_KIEM_DUYET = 0 ORDER BY MA_TAI_KHOAN);
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_NGUOI_KIEM_DUYET = @Id4, LOAI_NGUOI_KIEM_DUYET = N'Quản trị viên' WHERE MA_TAI_KHOAN = @Id3;
    SET @Fail += 1; PRINT N'FAIL N-52042: gan nguoi kiem duyet khong co vai tro van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52042 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52042: kiem duyet khong co vai tro bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52042: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52043: go vai tro kiem duyet cua tai khoan dang duoc nguoi khac tro toi
SET @Id5 = (SELECT TOP (1) MA_NGUOI_KIEM_DUYET FROM dbo.TAI_KHOAN WHERE MA_NGUOI_KIEM_DUYET IS NOT NULL ORDER BY MA_TAI_KHOAN);
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET LA_NGUOI_KIEM_DUYET = 0 WHERE MA_TAI_KHOAN = @Id5;
    SET @Fail += 1; PRINT N'FAIL N-52043: go vai tro kiem duyet dang duoc dung van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52043 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52043: go vai tro kiem duyet dang dung bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52043: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52014: tao quan tri vien khong co vai tro nao (validate cua sp_TaiKhoan_TaoQuanTriVien)
BEGIN TRY
    EXEC dbo.sp_TaiKhoan_TaoQuanTriVien
         @TenDangNhap = N'demo_no_role_admin', @MatKhau = N'hash_demo',
         @HoTen = N'Demo no role', @GioiTinh = N'Khác', @DiaChiLienHe = N'Demo',
         @LaNguoiQuanLy = 0, @LaNguoiKiemDuyet = 0;
    SET @Fail += 1; PRINT N'FAIL N-52014: tao quan tri vien khong vai tro van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52014 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52014: quan tri vien khong vai tro bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52014: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6G: CHECK violations (ma 547 + dung ten constraint)
-- ----------------------------------------------------------------------------
PRINT N'--- 6G: CHECK constraints (547) ---';

-- Stars 1-5
BEGIN TRY
    UPDATE dbo.DANH_GIA SET SO_SAO = 6 WHERE MA_DANH_GIA = (SELECT TOP (1) MA_DANH_GIA FROM dbo.DANH_GIA ORDER BY MA_DANH_GIA);
    SET @Fail += 1; PRINT N'FAIL N-CK stars: SO_SAO = 6 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_DG_SOSAO%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK stars: bi chan dung CK_DG_SOSAO - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK stars: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- Nhom mau trong domain
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET NHOM_MAU = 'X+' WHERE MA_TAI_KHOAN = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
    SET @Fail += 1; PRINT N'FAIL N-CK blood: NHOM_MAU = X+ van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_TK_NHOMMAU%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK blood: bi chan dung CK_TK_NHOMMAU - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK blood: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- Huyet ap: dinh dang + tam thu > tam truong > 0
BEGIN TRY
    UPDATE dbo.LICH_SU_Y_TE SET HUYET_AP = '80/120' WHERE MA_LICH_SU_Y_TE = (SELECT TOP (1) MA_LICH_SU_Y_TE FROM dbo.LICH_SU_Y_TE ORDER BY MA_LICH_SU_Y_TE);
    SET @Fail += 1; PRINT N'FAIL N-CK BP: HUYET_AP 80/120 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_LSYT_HUYETAP%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK BP: bi chan dung CK_LSYT_HUYETAP - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK BP: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- Than nhiet 30..45
BEGIN TRY
    UPDATE dbo.LICH_SU_Y_TE SET THAN_NHIET = 50 WHERE MA_LICH_SU_Y_TE = (SELECT TOP (1) MA_LICH_SU_Y_TE FROM dbo.LICH_SU_Y_TE ORDER BY MA_LICH_SU_Y_TE);
    SET @Fail += 1; PRINT N'FAIL N-CK temp: THAN_NHIET = 50 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_LSYT_THANNHIET%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK temp: bi chan dung CK_LSYT_THANNHIET - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK temp: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- Dang xuat >= dang nhap
BEGIN TRY
    INSERT INTO dbo.NHAT_KY_DANG_NHAP (THOI_DIEM_DANG_NHAP, THOI_DIEM_DANG_XUAT, MA_TAI_KHOAN)
    VALUES ('2026-12-01 10:00:00', '2026-12-01 09:00:00',
            (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN));
    SET @Fail += 1; PRINT N'FAIL N-CK logout: dang xuat truoc dang nhap van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_NK_KHOANG%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK logout: bi chan dung CK_NK_KHOANG - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK logout: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- Phan loai tai khoan nhat quan: bac si khong duoc mang NHOM_MAU (CK_TK_PHAN_LOAI)
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET NHOM_MAU = 'O+' WHERE MA_TAI_KHOAN = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' ORDER BY MA_TAI_KHOAN);
    SET @Fail += 1; PRINT N'FAIL N-CK branch: bac si mang NHOM_MAU van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_TK_PHAN_LOAI%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK branch: bi chan dung CK_TK_PHAN_LOAI - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK branch: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6H: Search validate 53101-53107 (sp_LichHen_TimKiemNangCao)
-- ----------------------------------------------------------------------------
PRINT N'--- 6H: Search validate (53101-53107) ---';
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @TrangThai = N'KhongHopLe';
    SET @Fail += 1; PRINT N'FAIL N-53101: trang thai sai van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53101 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53101: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53101: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @NgayKhamTu = '2026-12-31', @NgayKhamDen = '2026-12-01';
    SET @Fail += 1; PRINT N'FAIL N-53102: khoang ngay nguoc van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53102 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53102: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53102: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SoSaoTu = 9;
    SET @Fail += 1; PRINT N'FAIL N-53103: SoSaoTu = 9 van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53103 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53103: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53103: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SoSaoTu = 5, @SoSaoDen = 1;
    SET @Fail += 1; PRINT N'FAIL N-53104: khoang sao nguoc van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53104 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53104: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53104: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SapXep = N'SapXepKhongTonTai';
    SET @Fail += 1; PRINT N'FAIL N-53105: SapXep sai van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53105 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53105: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53105: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @Trang = 0;
    SET @Fail += 1; PRINT N'FAIL N-53106: Trang = 0 van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53106 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53106: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53106: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @KichThuocTrang = 101;
    SET @Fail += 1; PRINT N'FAIL N-53107: KichThuocTrang = 101 van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53107 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53107: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53107: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6I: Dashboard validate 53201-53203 (sp_ThongKe_Dashboard)
-- ----------------------------------------------------------------------------
PRINT N'--- 6I: Dashboard validate (53201-53203) ---';
BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @TuNgay = '2026-12-31', @DenNgay = '2026-01-01';
    SET @Fail += 1; PRINT N'FAIL N-53201: khoang ngay nguoc van thong ke duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53201 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53201: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53201: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @SoLichHenToiThieu = -1;
    SET @Fail += 1; PRINT N'FAIL N-53202: SoLichHenToiThieu am van thong ke duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53202 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53202: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53202: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @DoanhThuToiThieu = -1;
    SET @Fail += 1; PRINT N'FAIL N-53203: DoanhThuToiThieu am van thong ke duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53203 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53203: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53203: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ============================================================================
-- MUC 7: REGRESSION cho cac fix SQL song song (viet theo hanh vi DA FIX)
--   *** Tren BTL_merged.sql truoc fix (main @88e13a1) cac muc 7a/7b/7c/7d
--   FAIL (6 sub-check) -- day la dung ky vong, gate se THROW 59999 co chu dich.
--   Sau khi nhanh fix SQL duoc merge thi toan bo muc 7 PASS (ke ca 7e).
--   7a/7d: transaction-wrapped, moi sub-check mot transaction rieng vi
--   trigger tu ROLLBACK se pha transaction bao quanh khi van loi.
--   7b/7c/7e: ngoai transaction tuong minh; 7b/7c tu don sach neu (truoc fix)
--   lenh xau van thanh cong.
-- ============================================================================
PRINT N'=== MUC 7: Regression tests cho fix SQL song song ===';

-- 7a1: doi PHI_KHAM cua bac si, sau do chi sua TRANG_THAI_TT cua HOA_DON
--   (khong dung toi PHI_KHAM_KHI_LAP) phai THANH CONG (snapshot khong ban lai).
SET @Id1 = (SELECT TOP (1) MA_HOA_DON FROM dbo.HOA_DON ORDER BY MA_HOA_DON);
SET @ValTxt = (SELECT TRANG_THAI_TT FROM dbo.HOA_DON WHERE MA_HOA_DON = @Id1);
SET @Id2 = (SELECT llv.MA_BAC_SI FROM dbo.HOA_DON hd
            JOIN dbo.LICH_SU_Y_TE ls ON ls.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
            JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = ls.MA_LICH_HEN
            JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
            JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
            WHERE hd.MA_HOA_DON = @Id1);
SET @Val1 = (SELECT PHI_KHAM FROM dbo.TAI_KHOAN WHERE MA_TAI_KHOAN = @Id2);
BEGIN TRANSACTION;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET PHI_KHAM = @Val1 + 10000 WHERE MA_TAI_KHOAN = @Id2;
    UPDATE dbo.HOA_DON SET TRANG_THAI_TT = CASE WHEN @ValTxt = N'Đã thanh toán' THEN N'Chưa thanh toán' ELSE N'Đã thanh toán' END
    WHERE MA_HOA_DON = @Id1;
    IF EXISTS (SELECT 1 FROM dbo.HOA_DON WHERE MA_HOA_DON = @Id1 AND TRANG_THAI_TT <> @ValTxt)
    BEGIN SET @Pass += 1; PRINT N'PASS R-7a1: doi PHI_KHAM roi chi sua TRANG_THAI_TT thanh cong'; END
    ELSE BEGIN SET @Fail += 1; PRINT N'FAIL R-7a1: TRANG_THAI_TT khong doi duoc'; END;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL R-7a1 (ky vong truoc fix): loi ', @Err, N' - ', @ErrMsg);
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'R-7a1: da ROLLBACK (phi kham + trang thai duoc khoi phuc).';

-- 7a2: doi DON_GIA cua thuoc, sau do chi sua SO_LUONG cua chi tiet don
--   (khong dung toi DON_GIA_KHI_KE) phai THANH CONG.
SET @Id2 = (SELECT TOP (1) MA_DON_THUOC FROM dbo.DON_THUOC ORDER BY MA_DON_THUOC);
SELECT TOP (1) @Id1 = MA_THUOC, @Id3 = SO_THU_TU, @Cnt = SO_LUONG
FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @Id2 ORDER BY SO_THU_TU;
SET @Val1 = (SELECT DON_GIA FROM dbo.THUOC WHERE MA_THUOC = @Id1);
BEGIN TRANSACTION;
BEGIN TRY
    UPDATE dbo.THUOC SET DON_GIA = @Val1 + 1000 WHERE MA_THUOC = @Id1;
    UPDATE dbo.CHI_TIET_DON_THUOC SET SO_LUONG = @Cnt + 1 WHERE MA_DON_THUOC = @Id2 AND SO_THU_TU = @Id3;
    IF EXISTS (SELECT 1 FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @Id2 AND SO_THU_TU = @Id3 AND SO_LUONG = @Cnt + 1)
    BEGIN SET @Pass += 1; PRINT N'PASS R-7a2: doi DON_GIA roi chi sua SO_LUONG thanh cong'; END
    ELSE BEGIN SET @Fail += 1; PRINT N'FAIL R-7a2: SO_LUONG khong doi duoc'; END;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL R-7a2 (ky vong truoc fix): loi ', @Err, N' - ', @ErrMsg);
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'R-7a2: da ROLLBACK (don gia + so luong duoc khoi phuc).';

-- 7b: INSERT truc tiep LICH_HEN voi TRANG_THAI = Hoan thanh phai BI CHAN.
SET @Sl1 = (SELECT TOP (1) MA_KHUNG_GIO_HEN FROM dbo.v_KhungGioHen WHERE TRANG_THAI_KHUNG_GIO = N'Trống' AND CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) >= GETDATE() ORDER BY NGAY, GIO);
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id1, N'Bệnh nhân', @Sl1, GETDATE(), GETDATE(), N'Demo regression insert hoan thanh', N'Hoàn thành');
    SET @Tmp1 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT CONCAT(N'FAIL R-7b (ky vong truoc fix): INSERT Hoan thanh truc tiep van duoc, ma lich = ', @Tmp1);
    DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp1;
    PRINT N'R-7b: da xoa lich hen vua tao de khoi phuc du lieu mau.';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Pass += 1; PRINT CONCAT(N'PASS R-7b: INSERT Hoan thanh truc tiep bi chan (', @Err, N') - ', @ErrMsg);
END CATCH;

-- 7c: UPDATE LICH_HEN set NGAY_DAT sau thoi diem kham (ca cap nhat kem) phai BI CHAN.
SET @Tmp1 = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Đã xác nhận' ORDER BY MA_LICH_HEN);
SET @Dt1 = (SELECT NGAY_DAT FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp1);
SET @Dt2 = (SELECT NGAY_CAP_NHAT FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp1);
SET @Dt3 = (SELECT CAST(k.NGAY AS DATETIME) + CAST(k.GIO AS DATETIME) FROM dbo.LICH_HEN lh
            JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN WHERE lh.MA_LICH_HEN = @Tmp1);
BEGIN TRY
    UPDATE dbo.LICH_HEN SET NGAY_DAT = DATEADD(DAY, 1, @Dt3), NGAY_CAP_NHAT = DATEADD(DAY, 1, @Dt3) WHERE MA_LICH_HEN = @Tmp1;
    SET @Fail += 1; PRINT N'FAIL R-7c (ky vong truoc fix): doi NGAY_DAT sau thoi diem kham van duoc';
    UPDATE dbo.LICH_HEN SET NGAY_DAT = @Dt1, NGAY_CAP_NHAT = @Dt2 WHERE MA_LICH_HEN = @Tmp1;
    PRINT N'R-7c: da khoi phuc NGAY_DAT/NGAY_CAP_NHAT goc.';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Pass += 1; PRINT CONCAT(N'PASS R-7c: doi NGAY_DAT sau thoi diem kham bi chan (', @Err, N') - ', @ErrMsg);
END CATCH;

-- 7d1: re-point LICH_SU_Y_TE.MA_LICH_HEN sang lich Hoan thanh khac (chua co lich su)
--   phai BI CHAN. Dung transaction rieng: setup lich Hoan thanh bang Them/Sua
--   hop le trong transaction, thu re-point, rollback ca setup.
SET @Sl1 = (SELECT TOP (1) MA_KHUNG_GIO_HEN FROM dbo.v_KhungGioHen WHERE TRANG_THAI_KHUNG_GIO = N'Trống' AND CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) >= GETDATE() ORDER BY NGAY, GIO);
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
BEGIN TRANSACTION;
SET @Tmp1 = NULL; SET @Stage = 1;
BEGIN TRY
    EXEC dbo.sp_LichHen_Them @MaBenhNhan = @Id1, @MaKhungGioHen = @Sl1, @TrieuChung = N'Demo regression 7d setup hoan thanh', @MaLichHenMoi = @Tmp1 OUTPUT;
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Tmp1, @TrangThaiMoi = N'Đã xác nhận';
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Tmp1, @TrangThaiMoi = N'Hoàn thành';
    SET @Stage = 2;
    UPDATE dbo.LICH_SU_Y_TE SET MA_LICH_HEN = @Tmp1
    WHERE MA_LICH_SU_Y_TE = (SELECT TOP (1) MA_LICH_SU_Y_TE FROM dbo.LICH_SU_Y_TE ORDER BY MA_LICH_SU_Y_TE);
    SET @Fail += 1; PRINT N'FAIL R-7d1 (ky vong truoc fix): re-point LICH_SU_Y_TE sang lich Hoan thanh khac van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Stage >= 2
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7d1: re-point LICH_SU_Y_TE bi chan (', @Err, N') - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7d1 setup: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'R-7d1: da ROLLBACK (setup + re-point duoc huy).';

-- 7d2: re-point DANH_GIA.MA_LICH_HEN sang lich Hoan thanh khac (chua co danh gia)
SET @Sl1 = (SELECT TOP (1) MA_KHUNG_GIO_HEN FROM dbo.v_KhungGioHen WHERE TRANG_THAI_KHUNG_GIO = N'Trống' AND CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) >= GETDATE() ORDER BY NGAY, GIO);
BEGIN TRANSACTION;
SET @Tmp1 = NULL; SET @Stage = 1;
BEGIN TRY
    EXEC dbo.sp_LichHen_Them @MaBenhNhan = @Id1, @MaKhungGioHen = @Sl1, @TrieuChung = N'Demo regression 7d2 setup hoan thanh', @MaLichHenMoi = @Tmp1 OUTPUT;
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Tmp1, @TrangThaiMoi = N'Đã xác nhận';
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Tmp1, @TrangThaiMoi = N'Hoàn thành';
    SET @Stage = 2;
    UPDATE dbo.DANH_GIA SET MA_LICH_HEN = @Tmp1
    WHERE MA_DANH_GIA = (SELECT TOP (1) MA_DANH_GIA FROM dbo.DANH_GIA ORDER BY MA_DANH_GIA);
    SET @Fail += 1; PRINT N'FAIL R-7d2 (ky vong truoc fix): re-point DANH_GIA sang lich Hoan thanh khac van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Stage >= 2
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7d2: re-point DANH_GIA bi chan (', @Err, N') - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7d2 setup: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'R-7d2: da ROLLBACK (setup + re-point duoc huy).';

-- 7e: chi sua chinh gia tri snapshot thanh gia sai phai VAN BI CHAN (52050/52051)
PRINT N'--- R-7e: Snapshot sai van bi chan (52050/52051) ---';
BEGIN TRY
    UPDATE dbo.HOA_DON SET PHI_KHAM_KHI_LAP = PHI_KHAM_KHI_LAP + 1
    WHERE MA_HOA_DON = (SELECT TOP (1) MA_HOA_DON FROM dbo.HOA_DON ORDER BY MA_HOA_DON);
    SET @Fail += 1; PRINT N'FAIL R-7e-52050: sua PHI_KHAM_KHI_LAP sai van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52050 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7e-52050: snapshot phi sai bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7e-52050: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Id2 = (SELECT TOP (1) MA_DON_THUOC FROM dbo.DON_THUOC ORDER BY MA_DON_THUOC);
SET @Id3 = (SELECT TOP (1) SO_THU_TU FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @Id2 ORDER BY SO_THU_TU);
BEGIN TRY
    UPDATE dbo.CHI_TIET_DON_THUOC SET DON_GIA_KHI_KE = DON_GIA_KHI_KE + 1
    WHERE MA_DON_THUOC = @Id2 AND SO_THU_TU = @Id3;
    SET @Fail += 1; PRINT N'FAIL R-7e-52051: sua DON_GIA_KHI_KE sai van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52051 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7e-52051: snapshot don gia sai bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7e-52051: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ============================================================================
-- KET THUC: machine gate
-- ============================================================================
SET @ValTxt = CONCAT(N'DEMO RESULT: ', @Pass, N' PASS, ', @Fail, N' FAIL, ', @Skip, N' SKIP');
PRINT @ValTxt;
IF @Fail > 0 THROW 59999, @ValTxt, 1;
PRINT N'DEMO GATE: OK - tat ca check PASS.';

