-- ============================================================================
-- BTL2 - DEMO / TEST DRIVER (BAN R2 DA SIET CHAT GATE - viet theo DAC TA DA FIX)
--   Goi cac doi tuong hien co (muc 2.1, 2.2.1) va moi (2.2.2 luu tru, 2.3.1,
--   2.3.2, 2.4) de BIEU DIEN + kiem tra khi bao cao. Day la TEST DRIVER CO
--   MACHINE GATE: moi PASS/FAIL deu do counter @Pass/@Fail tinh bang oracle
--   doc lap (so sanh GIA TRI/tap ma/thu tu, khong chi dem dong), khong dua
--   vao viec nguoi doc nhin cot KetQua o cac SELECT trinh bay.
--
-- DIEM KHAC SO VỚI BAN DEMO CU (bai hoc tu mutation-test vong 2):
--   * Gate so sanh NULL-SAFE khap noi: gia tri thuc te la NULL khi ky vong
--     khac NULL duoc tinh la MISMATCH (dieu kien "<>" bo qua NULL nen cac
--     ban cu that thoat). Moi muc 0-3 nam trong TRY/CATCH, bien gate duoc
--     RESET truoc moi check -> khong co "stale variable PASS".
--   * SKIP phai lam FAIL gate: thieu cot luu tru 2.2.2 la FAIL (khong SKIP).
--     Cuoi file THROW 59999 neu @Fail > 0 HOAC @Skip > 0.
--   * Cac buoc tam tat trigger (DISABLE TRIGGER o muc 6/7) luon bat lai o ca
--     nhanh CATCH lan nhanh binh thuong -> chay lai (rerun) an toan.
--   * §1 search doi chieu ca tap MA_LICH_HEN lan THU TU va TongBanGhi cho
--     MOI tham so loc va MOI gia tri @SapXep (ke ca mac dinh NgayKhamDesc).
--   * §3 doi chieu tung gia tri scalar/TVF voi SUM/tap ma doc lap (ca NULL
--     khi ma sai va 0 khi lich su rong).
--   * §6/§7 assert MA LOI CHINH XAC (khong chap nhan "bat ky loi nao"): ma
--     moi/da doi theo dac ta da fix duoc ghi o dau tung muc.
--
-- DAC TA DA FIX (viet theo ban SQL se merge, khong phai ban hien tai):
--   * Trigger CHI THROW (khong ROLLBACK TRANSACTION nua): cac test am dat
--     NGOAI transaction bao quanh; cac test duong nam trong transaction van
--     rollback duoc o cuoi muc nhu cu (proc tu quan ly transaction noi bo).
--   * 51013: INSERT truc tiep LICH_HEN vao khung gio DA QUA (backdated) bi chan.
--   * 50067: sp_LichHen_Sua chuyen sang 'Hoan thanh' khi thoi diem kham con
--     o tuong lai bi chan.
--   * 52044: doi LOAI_TAI_KHOAN cua mot BAC_SI dang duoc nguoi khac tro toi
--     lam nguoi giam sat (MA_BS_GIAM_SAT) bi chan; xoa con tro truoc thi duoc.
--   * 53108: phan trang search vuot gioi gioi han tinh (Trang qua lon gay
--     tran so) bi chan bang ma rieng thay vi loi overflow 8115.
--   * HOC_VI la bat buoc doi voi BAC_SI (CK_TK_PHAN_LOAI); THUOC.TEN_THUOC
--     khong con la UNIQUE; slot da co lich con hieu luc bi chan boi filtered
--     unique index UX_LH_KHUNG_GIO_HIEN_HUU (2601), nhanh trigger 51002 da bo.
--   => Tren BTL_merged.sql TRUOC fix, dung 6 check sau FAIL (co chu dich):
--      N-50067 (muc 5N), N-51013, N-52044, N-HOCVI, P-TENTHUOC-dup (muc 6N),
--      N-53108 (muc 6H). Sau khi merge ban fix, toan bo phai PASS.
--
-- MUC 2 (dashboard) - HAN CHE KY THUAT DUOC GHI RO: sp_ThongKe_Dashboard tra
--   2 result set khac shape (12 cot va 8 cot) nen T-SQL thuan khong capture
--   duoc vao bang tam de gate tung o (INSERT EXEC loi 213 va rollback ca
--   cau lenh; WITH RESULT SETS khong dung duoc trong INSERT EXEC; OPENQUERY/
--   OLE khong kha dung tren moi edition). Muc 2 do vay gate LOI THUC THI va
--   validate cua tung bien the goi, dong thoi in cac SELECT ORACLE tong hop
--   thu cong ngay sau de nguoi trinh bay doi chieu truc quan tong RS1/RS2.
--   (Truoc day muc 2 chi "EXEC khong loi" ma khong co oracle in kem.)
--
-- THU TU BAT BUOC TRUOC FILE NAY: cai BTL_merged.sql (gom ca muc 2.2.2) roi
--   chay file nay ngay. (Ban cu chay rieng tung file thi muc 4 se FAIL ro
--   rang neu chua chay migration 2.2.2 - khong con SKIP nua.)
--
-- CAU TRUC BATCH: file co MOT batch chinh (sau batch SET/USE dau tien) de
--   cac bien counter song qua moi muc. Dung chen GO vao giua file.
--
-- GIA DINH DU LIEU MAU (seed cua BTL.sql): benh nhan 1..5, bac si 6..10,
--   chuyen khoa 1..5, lich hen 1..7 (5 Hoan thanh, 1 Da xac nhan, 1 Da huy),
--   lich su/hoa don/don thuoc 1..5. Cac oracle tinh DONG TU DB (theo ma
--   nguoi dung thuc te, ngay thuc te...) thay cho so cung; ma DINH DANH cu
--   the chi dung khi khong trich tu du lieu duoc (vd ma trang thai).
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

SET NOCOUNT ON;
DECLARE @Pass INT = 0, @Fail INT = 0, @Skip INT = 0;
DECLARE @Cnt INT = NULL, @Cnt2 INT = NULL, @Cnt3 INT = NULL,
        @Err INT = NULL, @ErrMsg NVARCHAR(400) = NULL;
DECLARE @Id1 INT = NULL, @Id2 INT = NULL, @Id3 INT = NULL, @Id4 INT = NULL,
        @Id5 INT = NULL, @Id6 INT = NULL, @Id7 INT = NULL, @Id8 INT = NULL,
        @Id9 INT = NULL, @Id10 INT = NULL;
DECLARE @Sl1 INT = NULL, @Sl2 INT = NULL, @Sl3 INT = NULL, @Sl4 INT = NULL,
        @Sl5 INT = NULL, @Sl6 INT = NULL, @Sl7 INT = NULL, @Sl8 INT = NULL;
DECLARE @Tmp1 INT = NULL, @Tmp2 INT = NULL, @Tmp3 INT = NULL, @Tmp4 INT = NULL,
        @Tmp5 INT = NULL, @Tmp6 INT = NULL;
DECLARE @ApptDone INT = NULL, @ApptConf INT = NULL;
DECLARE @Val1 DECIMAL(12, 2) = NULL, @Val2 DECIMAL(12, 2) = NULL,
        @Dec1 DECIMAL(12, 2) = NULL, @Dec2 DECIMAL(12, 2) = NULL;
DECLARE @ValTxt NVARCHAR(400) = NULL, @Txt2 NVARCHAR(400) = NULL,
        @Nm1 NVARCHAR(100) = NULL;
DECLARE @Date1 DATE = NULL, @Date2 DATE = NULL, @Time1 TIME = NULL;
DECLARE @Dt1 DATETIME = NULL, @Dt2 DATETIME = NULL, @Dt3 DATETIME = NULL,
        @Dt4 DATETIME = NULL;
DECLARE @Stage INT = 0;
DECLARE @Sql NVARCHAR(MAX) = NULL, @OrderClause NVARCHAR(300) = NULL,
        @SapXepVar NVARCHAR(30) = NULL, @SortName NVARCHAR(30) = NULL,
        @SortOrder NVARCHAR(300) = NULL;
DECLARE @Pass222 INT = 0, @Fail222 INT = 0;
DECLARE @ExpectedTotal INT = NULL, @Mismatch INT = NULL;
DECLARE @TblName NVARCHAR(128) = NULL, @BadTables INT = 0;
-- Tham so loc cua search (muc 1) - luon reset ve NULL truoc moi bien the.
DECLARE @pMaLichHen INT = NULL, @pMaBenhNhan INT = NULL,
        @pHoTenBenhNhan NVARCHAR(100) = NULL, @pMaBacSi INT = NULL,
        @pHoTenBacSi NVARCHAR(100) = NULL, @pMaChuyenKhoa INT = NULL,
        @pTrangThai NVARCHAR(30) = NULL, @pNgayTu DATE = NULL,
        @pNgayDen DATE = NULL, @pTuKhoa NVARCHAR(500) = NULL,
        @pSaoTu INT = NULL, @pSaoDen INT = NULL;

-- ============================================================================
-- MUC 0: DOI TUONG HIEN CO - VIEW dan xuat + 5 VIEW lop con + do rong bang vat ly
--   Moi check nam trong TRY/CATCH; bien gate reset truoc check; so sanh
--   NULL-safe (diem sao trung binh NULL cua bac si chua co danh gia phai khop).
-- ============================================================================
PRINT N'=== MUC 0: VIEW hien co v_KhungGioHen, v_BacSi, 5 VIEW lop con ===';
BEGIN TRY
    SELECT * FROM dbo.v_KhungGioHen ORDER BY MA_KHUNG_GIO_HEN;
    SELECT * FROM dbo.v_BacSi ORDER BY MA_BAC_SI;
    SELECT * FROM dbo.BENH_NHAN ORDER BY MA_BENH_NHAN;
    SELECT * FROM dbo.BAC_SI ORDER BY MA_BAC_SI;
    SELECT * FROM dbo.QUAN_TRI_VIEN ORDER BY MA_QUAN_TRI_VIEN;
    SELECT * FROM dbo.NGUOI_QUAN_LY ORDER BY MA_NGUOI_QUAN_LY;
    SELECT * FROM dbo.NGUOI_KIEM_DUYET ORDER BY MA_NGUOI_KIEM_DUYET;
END TRY
BEGIN CATCH
    SET @Fail += 1;
    PRINT CONCAT(N'FAIL Muc 0-trinh-bay: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 0a: v_KhungGioHen so dong = KHUNG_GIO_HEN va > 0
SET @Cnt = NULL; SET @Cnt2 = NULL;
BEGIN TRY
    SELECT @Cnt = COUNT(*) FROM dbo.KHUNG_GIO_HEN;
    SELECT @Cnt2 = COUNT(*) FROM dbo.v_KhungGioHen;
    IF @Cnt IS NOT NULL AND @Cnt > 0 AND @Cnt2 = @Cnt
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0a: v_KhungGioHen co ', @Cnt2, N' dong = KHUNG_GIO_HEN'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0a: v_KhungGioHen ', ISNULL(@Cnt2, -1), N' dong, KHUNG_GIO_HEN ', ISNULL(@Cnt, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0a (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 0b: TRANG_THAI_KHUNG_GIO khop oracle doc lap tung khung (Da dat khi con lich hieu luc)
SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Mismatch = NULL;
BEGIN TRY
    SELECT @Cnt = COUNT(*) FROM dbo.v_KhungGioHen v
    WHERE v.TRANG_THAI_KHUNG_GIO <> CASE WHEN EXISTS (SELECT 1 FROM dbo.LICH_HEN h
                                                  WHERE h.MA_KHUNG_GIO_HEN = v.MA_KHUNG_GIO_HEN
                                                    AND h.TRANG_THAI <> N'Đã hủy')
                                       THEN N'Đã đặt' ELSE N'Trống' END
       OR (v.TRANG_THAI_KHUNG_GIO IS NULL AND CASE WHEN EXISTS (SELECT 1 FROM dbo.LICH_HEN h
                                                  WHERE h.MA_KHUNG_GIO_HEN = v.MA_KHUNG_GIO_HEN
                                                    AND h.TRANG_THAI <> N'Đã hủy')
                                       THEN N'Đã đặt' ELSE N'Trống' END IS NOT NULL);
    SELECT @Cnt2 = COUNT(*) FROM dbo.v_KhungGioHen;
    IF @Cnt = 0 AND @Cnt2 > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0b: trang thai khung gio khop oracle tren ', @Cnt2, N' khung'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0b: ', ISNULL(@Cnt, -1), N' khung lech trang thai / tong ', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0b (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 0c: v_BacSi so dong = so bac si trong TAI_KHOAN
SET @Cnt = NULL; SET @Cnt2 = NULL;
BEGIN TRY
    SELECT @Cnt = COUNT(*) FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ';
    SELECT @Cnt2 = COUNT(*) FROM dbo.v_BacSi;
    IF @Cnt IS NOT NULL AND @Cnt > 0 AND @Cnt2 = @Cnt
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0c: v_BacSi co ', @Cnt2, N' dong = so bac si'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0c: v_BacSi ', ISNULL(@Cnt2, -1), N' dong, bac si ', ISNULL(@Cnt, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0c (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 0d: SO_SAO_TRUNG_BINH cua v_BacSi khop AVG doc lap cho TAT CA bac si
--     (so sanh NULL-safe: bac si chua co danh gia phai co trung binh NULL o ca hai phia)
SET @Cnt = NULL; SET @Mismatch = NULL;
BEGIN TRY
    SELECT @Cnt = COUNT(*) FROM dbo.v_BacSi v
    JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = v.MA_BAC_SI
    CROSS APPLY (SELECT AVG(CAST(dg.SO_SAO AS DECIMAL(5, 2))) AS AvgSao
                 FROM dbo.DANH_GIA dg
                 JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = dg.MA_LICH_HEN
                 JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                 JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                 WHERE l.MA_BAC_SI = bs.MA_TAI_KHOAN) o
    WHERE (v.SO_SAO_TRUNG_BINH <> o.AvgSao)
       OR (v.SO_SAO_TRUNG_BINH IS NULL AND o.AvgSao IS NOT NULL)
       OR (v.SO_SAO_TRUNG_BINH IS NOT NULL AND o.AvgSao IS NULL);
    IF @Cnt = 0
    BEGIN SET @Pass += 1; PRINT N'PASS Muc 0d: SO_SAO_TRUNG_BINH khop AVG doc lap (ke ca NULL cua bac si chua co danh gia)'; END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0d: ', ISNULL(@Cnt, -1), N' bac si lech diem trung binh'); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0d (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 0d2: tap bac si chua co danh gia (oracle NULL) dung bang tap co trung binh NULL trong VIEW
SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Mismatch = NULL;
BEGIN TRY
    SELECT @Cnt = COUNT(*) FROM dbo.v_BacSi v
    WHERE v.SO_SAO_TRUNG_BINH IS NULL
      AND EXISTS (SELECT 1 FROM dbo.DANH_GIA dg
                  JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = dg.MA_LICH_HEN
                  JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                  JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                  WHERE l.MA_BAC_SI = v.MA_BAC_SI);
    SELECT @Cnt2 = COUNT(*) FROM dbo.v_BacSi v
    WHERE v.SO_SAO_TRUNG_BINH IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM dbo.DANH_GIA dg
                      JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = dg.MA_LICH_HEN
                      JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                      JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                      WHERE l.MA_BAC_SI = v.MA_BAC_SI);
    IF @Cnt = 0 AND @Cnt2 = 0
    BEGIN SET @Pass += 1; PRINT N'PASS Muc 0d2: tap bac si chua co danh gia khop dung tap trung binh NULL'; END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0d2: NULL-sai=', ISNULL(@Cnt, -1), N' khong-NULL-sai=', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0d2 (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 0e: 5 VIEW lop con/role - dem dong khop TAI_KHOAN loc theo loai/co vai tro, va tap ma khop
SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Mismatch = NULL;
BEGIN TRY
    SELECT @Mismatch = COUNT(*) FROM dbo.BENH_NHAN v
    WHERE NOT EXISTS (SELECT 1 FROM dbo.TAI_KHOAN t WHERE t.MA_TAI_KHOAN = v.MA_BENH_NHAN AND t.LOAI_TAI_KHOAN = N'Bệnh nhân');
    SELECT @Cnt = COUNT(*) FROM dbo.BENH_NHAN;
    SELECT @Cnt2 = COUNT(*) FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân';
    IF @Mismatch = 0 AND @Cnt = @Cnt2 AND @Cnt > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0e-BENH_NHAN: ', @Cnt, N' dong khop TAI_KHOAN benh nhan'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-BENH_NHAN: lech=', ISNULL(@Mismatch, -1), N' view=', ISNULL(@Cnt, -1), N' bang=', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-BENH_NHAN (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Mismatch = NULL;
BEGIN TRY
    SELECT @Mismatch = COUNT(*) FROM dbo.BAC_SI v
    WHERE NOT EXISTS (SELECT 1 FROM dbo.TAI_KHOAN t WHERE t.MA_TAI_KHOAN = v.MA_BAC_SI AND t.LOAI_TAI_KHOAN = N'Bác sĩ');
    SELECT @Cnt = COUNT(*) FROM dbo.BAC_SI;
    SELECT @Cnt2 = COUNT(*) FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ';
    IF @Mismatch = 0 AND @Cnt = @Cnt2 AND @Cnt > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0e-BAC_SI: ', @Cnt, N' dong khop TAI_KHOAN bac si'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-BAC_SI: lech=', ISNULL(@Mismatch, -1), N' view=', ISNULL(@Cnt, -1), N' bang=', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-BAC_SI (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Mismatch = NULL;
BEGIN TRY
    SELECT @Mismatch = COUNT(*) FROM dbo.QUAN_TRI_VIEN v
    WHERE NOT EXISTS (SELECT 1 FROM dbo.TAI_KHOAN t WHERE t.MA_TAI_KHOAN = v.MA_QUAN_TRI_VIEN AND t.LOAI_TAI_KHOAN = N'Quản trị viên');
    SELECT @Cnt = COUNT(*) FROM dbo.QUAN_TRI_VIEN;
    SELECT @Cnt2 = COUNT(*) FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Quản trị viên';
    IF @Mismatch = 0 AND @Cnt = @Cnt2 AND @Cnt > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0e-QUAN_TRI_VIEN: ', @Cnt, N' dong khop TAI_KHOAN quan tri vien'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-QUAN_TRI_VIEN: lech=', ISNULL(@Mismatch, -1), N' view=', ISNULL(@Cnt, -1), N' bang=', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-QUAN_TRI_VIEN (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Mismatch = NULL;
BEGIN TRY
    SELECT @Mismatch = COUNT(*) FROM dbo.NGUOI_QUAN_LY v
    WHERE NOT EXISTS (SELECT 1 FROM dbo.TAI_KHOAN t WHERE t.MA_TAI_KHOAN = v.MA_NGUOI_QUAN_LY AND t.LOAI_TAI_KHOAN = N'Quản trị viên' AND t.LA_NGUOI_QUAN_LY = 1);
    SELECT @Cnt = COUNT(*) FROM dbo.NGUOI_QUAN_LY;
    SELECT @Cnt2 = COUNT(*) FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Quản trị viên' AND LA_NGUOI_QUAN_LY = 1;
    IF @Mismatch = 0 AND @Cnt = @Cnt2 AND @Cnt > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0e-NGUOI_QUAN_LY: ', @Cnt, N' dong khop quan tri vien co co quan ly'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-NGUOI_QUAN_LY: lech=', ISNULL(@Mismatch, -1), N' view=', ISNULL(@Cnt, -1), N' bang=', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-NGUOI_QUAN_LY (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Mismatch = NULL;
BEGIN TRY
    SELECT @Mismatch = COUNT(*) FROM dbo.NGUOI_KIEM_DUYET v
    WHERE NOT EXISTS (SELECT 1 FROM dbo.TAI_KHOAN t WHERE t.MA_TAI_KHOAN = v.MA_NGUOI_KIEM_DUYET AND t.LOAI_TAI_KHOAN = N'Quản trị viên' AND t.LA_NGUOI_KIEM_DUYET = 1);
    SELECT @Cnt = COUNT(*) FROM dbo.NGUOI_KIEM_DUYET;
    SELECT @Cnt2 = COUNT(*) FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Quản trị viên' AND LA_NGUOI_KIEM_DUYET = 1;
    IF @Mismatch = 0 AND @Cnt = @Cnt2 AND @Cnt > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 0e-NGUOI_KIEM_DUYET: ', @Cnt, N' dong khop quan tri vien co co kiem duyet'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-NGUOI_KIEM_DUYET: lech=', ISNULL(@Mismatch, -1), N' view=', ISNULL(@Cnt, -1), N' bang=', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0e-NGUOI_KIEM_DUYET (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 0f: moi bang vat ly co it nhat 5 dong (danh sach bang dong (dynamic), khong so cung)
SET @BadTables = 0; SET @TblName = NULL;
BEGIN TRY
    DECLARE @TblList TABLE (TEN_BANG NVARCHAR(128) NOT NULL);
    INSERT INTO @TblList (TEN_BANG) VALUES
        (N'TAI_KHOAN'), (N'SDT_TAI_KHOAN'), (N'DI_UNG_BENH_NHAN'), (N'CHUYEN_KHOA'),
        (N'NHAT_KY_DANG_NHAP'), (N'THUOC'), (N'THUOC_THAY_THE'), (N'LICH_LAM_VIEC'),
        (N'KHUNG_GIO_HEN'), (N'LICH_HEN'), (N'DANH_GIA'), (N'LICH_SU_Y_TE'),
        (N'HOA_DON'), (N'DON_THUOC'), (N'CHI_TIET_DON_THUOC');
    DECLARE curBang CURSOR LOCAL FAST_FORWARD FOR SELECT TEN_BANG FROM @TblList ORDER BY TEN_BANG;
    OPEN curBang;
    FETCH NEXT FROM curBang INTO @TblName;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @Cnt = NULL;
        BEGIN TRY
            SET @Sql = N'SELECT @c = COUNT(*) FROM dbo.' + QUOTENAME(@TblName);
            EXEC sp_executesql @Sql, N'@c INT OUTPUT', @c = @Cnt OUTPUT;
            PRINT CONCAT(N'  Muc 0f: bang ', @TblName, N' co ', ISNULL(@Cnt, -1), N' dong');
            IF @Cnt IS NULL OR @Cnt < 5 SET @BadTables += 1;
        END TRY
        BEGIN CATCH
            SET @BadTables += 1;
            PRINT CONCAT(N'  Muc 0f: bang ', @TblName, N' loi dem dong - ', ERROR_MESSAGE());
        END CATCH;
        FETCH NEXT FROM curBang INTO @TblName;
    END;
    CLOSE curBang; DEALLOCATE curBang;
    IF @BadTables = 0
    BEGIN SET @Pass += 1; PRINT N'PASS Muc 0f: moi bang vat ly co >= 5 dong'; END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0f: ', @BadTables, N' bang < 5 dong hoac loi dem'); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 0f (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- ============================================================================
-- MUC 1: 2.3.1 TIM KIEM NANG CAO (sp_LichHen_TimKiemNangCao)
--   Moi bien the: capture ket qua EXEC vao #SearchRes, dung oracle doc lap
--   (cau lenh viet lai trong demo, tham so truyen qua sp_executesql) vao
--   #ExpectedSeq, gate = tap ma khop + THU TU khop (theo Seq) + TongBanGhi
--   khop tong oracle + so dong khop. Sap xep mac dinh NgayKhamDesc va ca 9
--   gia tri @SapXep con lai deu duoc kiem o cuoi muc nay.
-- ============================================================================
DROP TABLE IF EXISTS #SearchRes;
DROP TABLE IF EXISTS #ExpectedSeq;
CREATE TABLE #SearchRes (
    Seq INT IDENTITY(1, 1) NOT NULL,
    MA_LICH_HEN INT, NGAY_DAT DATETIME, TRIEU_CHUNG NVARCHAR(500),
    TRANG_THAI NVARCHAR(30), MA_BENH_NHAN INT, HoTenBenhNhan NVARCHAR(100),
    NHOM_MAU VARCHAR(5), MA_KHUNG_GIO_HEN INT, NgayKham DATE, GioKham TIME,
    NgayGioKham DATETIME, MA_BAC_SI INT, HoTenBacSi NVARCHAR(100),
    MA_CHUYEN_KHOA INT, TEN_CHUYEN_KHOA NVARCHAR(100), SO_SAO INT, TongBanGhi INT);
CREATE TABLE #ExpectedSeq (
    Seq INT IDENTITY(1, 1) NOT NULL,
    MA_LICH_HEN INT);

PRINT N'=== MUC 1: Tim kiem nang cao (oracle gia tri + thu tu + TongBanGhi) ===';
-- Chon cac moc dong tu du lieu that de moi bien the deu co ket qua > 0.
SET @Cnt = NULL; SET @Cnt2 = NULL;
BEGIN TRY
    SET @Date1 = (SELECT MIN(k.NGAY) FROM dbo.KHUNG_GIO_HEN k JOIN dbo.LICH_HEN lh ON lh.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN);
    SET @Date2 = (SELECT MAX(k.NGAY) FROM dbo.KHUNG_GIO_HEN k JOIN dbo.LICH_HEN lh ON lh.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN);
    SET @Id1 = (SELECT TOP (1) l.MA_BAC_SI FROM dbo.DANH_GIA dg
                JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = dg.MA_LICH_HEN
                JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                WHERE dg.SO_SAO >= 5 AND lh.TRANG_THAI = N'Hoàn thành' ORDER BY l.MA_BAC_SI);
    SET @Id6 = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Hoàn thành' ORDER BY MA_LICH_HEN);
    SET @Id7 = (SELECT MA_BENH_NHAN FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Id6);
    SET @Nm1 = (SELECT HO_TEN FROM dbo.TAI_KHOAN WHERE MA_TAI_KHOAN = @Id7);
    SET @Id8 = (SELECT MA_CHUYEN_KHOA FROM dbo.TAI_KHOAN WHERE MA_TAI_KHOAN = @Id1);
    SET @Id9 = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN ORDER BY MA_LICH_HEN);
    SET @Id10 = (SELECT MIN(SO_SAO) FROM dbo.DANH_GIA);
    IF @Date1 IS NULL OR @Date2 IS NULL OR @Id1 IS NULL OR @Id6 IS NULL OR @Id7 IS NULL
       OR @Nm1 IS NULL OR @Id8 IS NULL OR @Id9 IS NULL OR @Id10 IS NULL
    BEGIN SET @Fail += 1; PRINT N'FAIL Muc 1-setup: khong trich duoc moc dong tu du lieu mau'; END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1-setup (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1a: khoang ngay kham (MIN..MAX ngay co lich hen) + NgayKhamAsc (trinh bay + gate)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = @Date1, @pNgayDen = @Date2,
    @SapXepVar = N'NgayKhamAsc', @OrderClause = N'CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) ASC',
    @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @SapXep = @SapXepVar;
    SET @Sql = N'SELECT lh.MA_LICH_HEN FROM dbo.LICH_HEN lh JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN AND bn.LOAI_TAI_KHOAN = N''Bệnh nhân'' JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N''Bác sĩ'' JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN WHERE (@pMaLichHen IS NULL OR lh.MA_LICH_HEN = @pMaLichHen) AND (@pMaBenhNhan IS NULL OR lh.MA_BENH_NHAN = @pMaBenhNhan) AND (@pHoTenBenhNhan IS NULL OR bn.HO_TEN LIKE N''%'' + @pHoTenBenhNhan + N''%'') AND (@pMaBacSi IS NULL OR llv.MA_BAC_SI = @pMaBacSi) AND (@pHoTenBacSi IS NULL OR bs.HO_TEN LIKE N''%'' + @pHoTenBacSi + N''%'') AND (@pMaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @pMaChuyenKhoa) AND (@pTrangThai IS NULL OR lh.TRANG_THAI = @pTrangThai) AND (@pNgayTu IS NULL OR kgh.NGAY >= @pNgayTu) AND (@pNgayDen IS NULL OR kgh.NGAY <= @pNgayDen) AND (@pTuKhoa IS NULL OR lh.TRIEU_CHUNG LIKE N''%'' + @pTuKhoa + N''%'') AND (@pSaoTu IS NULL OR dg.SO_SAO >= @pSaoTu) AND (@pSaoDen IS NULL OR dg.SO_SAO <= @pSaoDen) ORDER BY ' + @OrderClause + N', lh.MA_LICH_HEN ASC';
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1a: tap ma + thu tu + TongBanGhi khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1a: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech-thu-tu/tap=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1a (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1b: bac si (dong trich) + Hoan thanh + SoSaoTu = 5 (trinh bay + gate)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = @Id1,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = N'Hoàn thành', @pTuKhoa = NULL,
    @pSaoTu = 5, @pSaoDen = NULL, @pNgayTu = NULL, @pNgayDen = NULL,
    @SapXepVar = N'NgayKhamDesc', @OrderClause = N'CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) DESC',
    @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaBacSi = @pMaBacSi, @TrangThai = @pTrangThai, @SoSaoTu = @pSaoTu;
    SET @Sql = N'SELECT lh.MA_LICH_HEN FROM dbo.LICH_HEN lh JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN AND bn.LOAI_TAI_KHOAN = N''Bệnh nhân'' JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N''Bác sĩ'' JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN WHERE (@pMaLichHen IS NULL OR lh.MA_LICH_HEN = @pMaLichHen) AND (@pMaBenhNhan IS NULL OR lh.MA_BENH_NHAN = @pMaBenhNhan) AND (@pHoTenBenhNhan IS NULL OR bn.HO_TEN LIKE N''%'' + @pHoTenBenhNhan + N''%'') AND (@pMaBacSi IS NULL OR llv.MA_BAC_SI = @pMaBacSi) AND (@pHoTenBacSi IS NULL OR bs.HO_TEN LIKE N''%'' + @pHoTenBacSi + N''%'') AND (@pMaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @pMaChuyenKhoa) AND (@pTrangThai IS NULL OR lh.TRANG_THAI = @pTrangThai) AND (@pNgayTu IS NULL OR kgh.NGAY >= @pNgayTu) AND (@pNgayDen IS NULL OR kgh.NGAY <= @pNgayDen) AND (@pTuKhoa IS NULL OR lh.TRIEU_CHUNG LIKE N''%'' + @pTuKhoa + N''%'') AND (@pSaoTu IS NULL OR dg.SO_SAO >= @pSaoTu) AND (@pSaoDen IS NULL OR dg.SO_SAO <= @pSaoDen) ORDER BY ' + @OrderClause + N', lh.MA_LICH_HEN ASC';
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1b: tap ma + thu tu + TongBanGhi khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1b: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1b (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1c: chuyen khoa trich dong (trinh bay + gate)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = @Id8, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = NULL, @pNgayDen = NULL,
    @SapXepVar = N'NgayKhamDesc', @OrderClause = N'CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) DESC',
    @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaChuyenKhoa = @pMaChuyenKhoa;
    SET @Sql = N'SELECT lh.MA_LICH_HEN FROM dbo.LICH_HEN lh JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN AND bn.LOAI_TAI_KHOAN = N''Bệnh nhân'' JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N''Bác sĩ'' JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN WHERE (@pMaLichHen IS NULL OR lh.MA_LICH_HEN = @pMaLichHen) AND (@pMaBenhNhan IS NULL OR lh.MA_BENH_NHAN = @pMaBenhNhan) AND (@pHoTenBenhNhan IS NULL OR bn.HO_TEN LIKE N''%'' + @pHoTenBenhNhan + N''%'') AND (@pMaBacSi IS NULL OR llv.MA_BAC_SI = @pMaBacSi) AND (@pHoTenBacSi IS NULL OR bs.HO_TEN LIKE N''%'' + @pHoTenBacSi + N''%'') AND (@pMaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @pMaChuyenKhoa) AND (@pTrangThai IS NULL OR lh.TRANG_THAI = @pTrangThai) AND (@pNgayTu IS NULL OR kgh.NGAY >= @pNgayTu) AND (@pNgayDen IS NULL OR kgh.NGAY <= @pNgayDen) AND (@pTuKhoa IS NULL OR lh.TRIEU_CHUNG LIKE N''%'' + @pTuKhoa + N''%'') AND (@pSaoTu IS NULL OR dg.SO_SAO >= @pSaoTu) AND (@pSaoDen IS NULL OR dg.SO_SAO <= @pSaoDen) ORDER BY ' + @OrderClause + N', lh.MA_LICH_HEN ASC';
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1c: tap ma + thu tu + TongBanGhi khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1c: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1c (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1d: ten bac si (trich dong) + tu khoa trieu chung (token dau tien trich dong)
SET @pTuKhoa = NULL;
BEGIN TRY
    SET @pHoTenBacSi = (SELECT bs.HO_TEN FROM dbo.LICH_HEN lh
                        JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                        JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                        JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = l.MA_BAC_SI
                        WHERE lh.MA_LICH_HEN = @Id9);
    SET @pTuKhoa = (SELECT CASE WHEN CHARINDEX(N' ', TRIEU_CHUNG) > 1
                                THEN LEFT(TRIEU_CHUNG, CHARINDEX(N' ', TRIEU_CHUNG) - 1)
                                ELSE TRIEU_CHUNG END
                    FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Id9);
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1d-setup (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pSaoTu = NULL, @pSaoDen = NULL,
    @pNgayTu = NULL, @pNgayDen = NULL,
    @SapXepVar = N'NgayKhamDesc', @OrderClause = N'CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) DESC',
    @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @HoTenBacSi = @pHoTenBacSi, @TuKhoaTrieuChung = @pTuKhoa;
    SET @Sql = N'SELECT lh.MA_LICH_HEN FROM dbo.LICH_HEN lh JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN AND bn.LOAI_TAI_KHOAN = N''Bệnh nhân'' JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N''Bác sĩ'' JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN WHERE (@pMaLichHen IS NULL OR lh.MA_LICH_HEN = @pMaLichHen) AND (@pMaBenhNhan IS NULL OR lh.MA_BENH_NHAN = @pMaBenhNhan) AND (@pHoTenBenhNhan IS NULL OR bn.HO_TEN LIKE N''%'' + @pHoTenBenhNhan + N''%'') AND (@pMaBacSi IS NULL OR llv.MA_BAC_SI = @pMaBacSi) AND (@pHoTenBacSi IS NULL OR bs.HO_TEN LIKE N''%'' + @pHoTenBacSi + N''%'') AND (@pMaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @pMaChuyenKhoa) AND (@pTrangThai IS NULL OR lh.TRANG_THAI = @pTrangThai) AND (@pNgayTu IS NULL OR kgh.NGAY >= @pNgayTu) AND (@pNgayDen IS NULL OR kgh.NGAY <= @pNgayDen) AND (@pTuKhoa IS NULL OR lh.TRIEU_CHUNG LIKE N''%'' + @pTuKhoa + N''%'') AND (@pSaoTu IS NULL OR dg.SO_SAO >= @pSaoTu) AND (@pSaoDen IS NULL OR dg.SO_SAO <= @pSaoDen) ORDER BY ' + @OrderClause + N', lh.MA_LICH_HEN ASC';
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1d: tap ma + thu tu + TongBanGhi khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1d: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1d (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- Cac bien the 1f-1k dung lai @Sql oracle cua 1d (cung thu tu NgayKhamDesc):
--   chi doi gia tri tham so truyen qua sp_executesql, cau oracle giu nguyen.
-- 1f: @MaLichHen trich dong
SELECT @pMaLichHen = @Id6, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = NULL, @pNgayDen = NULL,
    @SapXepVar = N'NgayKhamDesc', @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT * FROM #SearchRes ORDER BY Seq;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1f (@MaLichHen): khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1f: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1f (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1g: @MaBenhNhan trich dong
SELECT @pMaLichHen = NULL, @pMaBenhNhan = @Id7, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = NULL, @pNgayDen = NULL,
    @SapXepVar = N'NgayKhamDesc', @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT * FROM #SearchRes ORDER BY Seq;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1g (@MaBenhNhan): khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1g: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1g (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1h: @HoTenBenhNhan trich dong (ten day du cua benh nhan muc 1f)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = @Nm1, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = NULL, @pNgayDen = NULL,
    @SapXepVar = N'NgayKhamDesc', @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT * FROM #SearchRes ORDER BY Seq;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1h (@HoTenBenhNhan): khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1h: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1h (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1i: @SoSaoDen mot phia (gia tri = MIN(SO_SAO) trich dong -> loc <> rong)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = @Id10, @pNgayTu = NULL, @pNgayDen = NULL,
    @SapXepVar = N'NgayKhamDesc', @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT * FROM #SearchRes ORDER BY Seq;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1i (@SoSaoDen): khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1i: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1i (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1j: gioi han duoi mot phia (@NgayKhamTu = MIN(ngay kham co lich) + 1 ngay -> loai bo it nhat 1 dong)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayDen = NULL,
    @SapXepVar = N'NgayKhamDesc', @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    SET @pNgayTu = DATEADD(DAY, 1, @Date1);
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT * FROM #SearchRes ORDER BY Seq;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1j (@NgayKhamTu mot phia): khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1j: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1j (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1k: gioi han tren mot phia (@NgayKhamDen = MAX(ngay kham co lich) - 1 ngay)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = NULL,
    @SapXepVar = N'NgayKhamDesc', @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    SET @pNgayDen = DATEADD(DAY, -1, @Date2);
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT * FROM #SearchRes ORDER BY Seq;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1k (@NgayKhamDen mot phia): khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1k: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1k (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1-sort-default: KHONG truyen @SapXep (mac dinh NgayKhamDesc cua thu tuc)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = NULL, @pNgayDen = NULL,
    @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao;
    SET @Sql = N'SELECT lh.MA_LICH_HEN FROM dbo.LICH_HEN lh JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN AND bn.LOAI_TAI_KHOAN = N''Bệnh nhân'' JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N''Bác sĩ'' JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN WHERE (@pMaLichHen IS NULL OR lh.MA_LICH_HEN = @pMaLichHen) AND (@pMaBenhNhan IS NULL OR lh.MA_BENH_NHAN = @pMaBenhNhan) AND (@pHoTenBenhNhan IS NULL OR bn.HO_TEN LIKE N''%'' + @pHoTenBenhNhan + N''%'') AND (@pMaBacSi IS NULL OR llv.MA_BAC_SI = @pMaBacSi) AND (@pHoTenBacSi IS NULL OR bs.HO_TEN LIKE N''%'' + @pHoTenBacSi + N''%'') AND (@pMaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @pMaChuyenKhoa) AND (@pTrangThai IS NULL OR lh.TRANG_THAI = @pTrangThai) AND (@pNgayTu IS NULL OR kgh.NGAY >= @pNgayTu) AND (@pNgayDen IS NULL OR kgh.NGAY <= @pNgayDen) AND (@pTuKhoa IS NULL OR lh.TRIEU_CHUNG LIKE N''%'' + @pTuKhoa + N''%'') AND (@pSaoTu IS NULL OR dg.SO_SAO >= @pSaoTu) AND (@pSaoDen IS NULL OR dg.SO_SAO <= @pSaoDen) ORDER BY CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) DESC, lh.MA_LICH_HEN ASC';
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @Trang = 1, @KichThuocTrang = 100;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1-sort-default (NgayKhamDesc mac dinh): khop oracle (', @Cnt, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1-sort-default: search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1-sort-default (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1-sort-loop: ca 9 gia tri @SapXep con lai (khong loc, trang 100)
BEGIN TRY
    DECLARE @SortCases TABLE (SapXep NVARCHAR(30) NOT NULL, OrderClause NVARCHAR(200) NOT NULL);
    INSERT INTO @SortCases (SapXep, OrderClause) VALUES
        (N'NgayKhamAsc',       N'CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) ASC'),
        (N'NgayKhamDesc',      N'CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) DESC'),
        (N'NgayDatAsc',        N'lh.NGAY_DAT ASC'),
        (N'NgayDatDesc',       N'lh.NGAY_DAT DESC'),
        (N'HoTenBenhNhanAsc',  N'bn.HO_TEN ASC'),
        (N'HoTenBenhNhanDesc', N'bn.HO_TEN DESC'),
        (N'TrangThaiAsc',      N'lh.TRANG_THAI ASC'),
        (N'MaLichHenAsc',      N'lh.MA_LICH_HEN ASC'),
        (N'MaLichHenDesc',     N'lh.MA_LICH_HEN DESC');
    DECLARE curSort CURSOR LOCAL FAST_FORWARD FOR SELECT SapXep, OrderClause FROM @SortCases ORDER BY SapXep;
    OPEN curSort;
    FETCH NEXT FROM curSort INTO @SortName, @SortOrder;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
            @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
            @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = NULL, @pNgayDen = NULL,
            @SapXepVar = @SortName, @OrderClause = @SortOrder,
            @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
        BEGIN TRY
            SET @Sql = N'SELECT lh.MA_LICH_HEN FROM dbo.LICH_HEN lh JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN AND bn.LOAI_TAI_KHOAN = N''Bệnh nhân'' JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N''Bác sĩ'' JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN WHERE (@pMaLichHen IS NULL OR lh.MA_LICH_HEN = @pMaLichHen) AND (@pMaBenhNhan IS NULL OR lh.MA_BENH_NHAN = @pMaBenhNhan) AND (@pHoTenBenhNhan IS NULL OR bn.HO_TEN LIKE N''%'' + @pHoTenBenhNhan + N''%'') AND (@pMaBacSi IS NULL OR llv.MA_BAC_SI = @pMaBacSi) AND (@pHoTenBacSi IS NULL OR bs.HO_TEN LIKE N''%'' + @pHoTenBacSi + N''%'') AND (@pMaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @pMaChuyenKhoa) AND (@pTrangThai IS NULL OR lh.TRANG_THAI = @pTrangThai) AND (@pNgayTu IS NULL OR kgh.NGAY >= @pNgayTu) AND (@pNgayDen IS NULL OR kgh.NGAY <= @pNgayDen) AND (@pTuKhoa IS NULL OR lh.TRIEU_CHUNG LIKE N''%'' + @pTuKhoa + N''%'') AND (@pSaoTu IS NULL OR dg.SO_SAO >= @pSaoTu) AND (@pSaoDen IS NULL OR dg.SO_SAO <= @pSaoDen) ORDER BY ' + @OrderClause + CASE WHEN @SortName IN (N'MaLichHenAsc', N'MaLichHenDesc') THEN N'' ELSE N', lh.MA_LICH_HEN ASC' END;
            TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
            INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
            EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = @SapXepVar, @Trang = 1, @KichThuocTrang = 100;
            INSERT INTO #ExpectedSeq (MA_LICH_HEN)
            EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
                 @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
            SELECT @Cnt = COUNT(*) FROM #SearchRes;
            SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
            SET @ExpectedTotal = @Cnt2; SET @Mismatch = 0;
            SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
            SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
            SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
            SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
            IF @Cnt = @Cnt2 AND @Cnt2 > 0 AND @Mismatch = 0 AND @Cnt3 = 0
            BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1-sort-', @SortName, N': tap ma + thu tu + TongBanGhi khop oracle (', @Cnt, N' dong)'); END
            ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1-sort-', @SortName, N': search=', ISNULL(@Cnt, -1), N' oracle=', ISNULL(@Cnt2, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1)); END;
        END TRY
        BEGIN CATCH
            SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1-sort-', @SortName, N' (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
        END CATCH;
        FETCH NEXT FROM curSort INTO @SortName, @SortOrder;
    END;
    CLOSE curSort; DEALLOCATE curSort;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1-sort-loop (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1-col: cot gia tri cua cac dong vua capture (capture khong loc cuoi cung cua sort-loop)
--   khop bang nguon tung cot, gom SO_SAO NULL-safe.
SET @Cnt = NULL; SET @Cnt2 = NULL;
BEGIN TRY
    SELECT @Cnt = COUNT(*) FROM #SearchRes s
    JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = s.MA_LICH_HEN
    JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN
    JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
    JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = l.MA_BAC_SI
    JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA
    LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
    WHERE (s.TRANG_THAI <> lh.TRANG_THAI) OR (s.MA_BENH_NHAN <> lh.MA_BENH_NHAN)
       OR (s.HoTenBenhNhan <> bn.HO_TEN) OR (s.NHOM_MAU <> bn.NHOM_MAU)
       OR (s.NgayKham <> k.NGAY) OR (s.GioKham <> k.GIO)
       OR (s.MA_BAC_SI <> l.MA_BAC_SI) OR (s.HoTenBacSi <> bs.HO_TEN)
       OR (s.MA_CHUYEN_KHOA <> ck.MA_CHUYEN_KHOA) OR (s.TEN_CHUYEN_KHOA <> ck.TEN_CHUYEN_KHOA)
       OR (s.SO_SAO <> dg.SO_SAO)
       OR (s.SO_SAO IS NULL AND dg.SO_SAO IS NOT NULL)
       OR (s.SO_SAO IS NOT NULL AND dg.SO_SAO IS NULL)
       OR (s.TRIEU_CHUNG <> lh.TRIEU_CHUNG);
    SELECT @Cnt2 = COUNT(*) FROM #SearchRes;
    IF @Cnt = 0 AND @Cnt2 > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1-col: moi cot search khop bang nguon tren ', @Cnt2, N' dong (NULL-safe)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1-col: lech=', ISNULL(@Cnt, -1), N' dong / tong ', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1-col (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 1e: phan trang trang 2 kich thuoc 2, MaLichHenAsc (tap ma trang + TongBanGhi NULL-safe)
SELECT @pMaLichHen = NULL, @pMaBenhNhan = NULL, @pHoTenBenhNhan = NULL, @pMaBacSi = NULL,
    @pHoTenBacSi = NULL, @pMaChuyenKhoa = NULL, @pTrangThai = NULL, @pTuKhoa = NULL,
    @pSaoTu = NULL, @pSaoDen = NULL, @pNgayTu = NULL, @pNgayDen = NULL,
    @Cnt = NULL, @Cnt2 = NULL, @Cnt3 = NULL, @Mismatch = NULL, @ExpectedTotal = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SapXep = N'MaLichHenAsc', @Trang = 2, @KichThuocTrang = 2;
    SELECT @ExpectedTotal = COUNT(*) FROM dbo.LICH_HEN lh
    JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN AND bn.LOAI_TAI_KHOAN = N'Bệnh nhân'
    JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC
    JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N'Bác sĩ'
    JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA;
    SET @Sql = N'SELECT lh.MA_LICH_HEN FROM dbo.LICH_HEN lh JOIN dbo.TAI_KHOAN bn ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN AND bn.LOAI_TAI_KHOAN = N''Bệnh nhân'' JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N''Bác sĩ'' JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN WHERE (@pMaLichHen IS NULL OR lh.MA_LICH_HEN = @pMaLichHen) AND (@pMaBenhNhan IS NULL OR lh.MA_BENH_NHAN = @pMaBenhNhan) AND (@pHoTenBenhNhan IS NULL OR bn.HO_TEN LIKE N''%'' + @pHoTenBenhNhan + N''%'') AND (@pMaBacSi IS NULL OR llv.MA_BAC_SI = @pMaBacSi) AND (@pHoTenBacSi IS NULL OR bs.HO_TEN LIKE N''%'' + @pHoTenBacSi + N''%'') AND (@pMaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @pMaChuyenKhoa) AND (@pTrangThai IS NULL OR lh.TRANG_THAI = @pTrangThai) AND (@pNgayTu IS NULL OR kgh.NGAY >= @pNgayTu) AND (@pNgayDen IS NULL OR kgh.NGAY <= @pNgayDen) AND (@pTuKhoa IS NULL OR lh.TRIEU_CHUNG LIKE N''%'' + @pTuKhoa + N''%'') AND (@pSaoTu IS NULL OR dg.SO_SAO >= @pSaoTu) AND (@pSaoDen IS NULL OR dg.SO_SAO <= @pSaoDen) ORDER BY lh.MA_LICH_HEN ASC OFFSET 2 ROWS FETCH NEXT 2 ROWS ONLY';
    TRUNCATE TABLE #SearchRes; TRUNCATE TABLE #ExpectedSeq;
    INSERT INTO #SearchRes (MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN, HoTenBenhNhan, NHOM_MAU, MA_KHUNG_GIO_HEN, NgayKham, GioKham, NgayGioKham, MA_BAC_SI, HoTenBacSi, MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA, SO_SAO, TongBanGhi)
    EXEC dbo.sp_LichHen_TimKiemNangCao @MaLichHen = @pMaLichHen, @MaBenhNhan = @pMaBenhNhan, @HoTenBenhNhan = @pHoTenBenhNhan, @MaBacSi = @pMaBacSi, @HoTenBacSi = @pHoTenBacSi, @MaChuyenKhoa = @pMaChuyenKhoa, @TrangThai = @pTrangThai, @NgayKhamTu = @pNgayTu, @NgayKhamDen = @pNgayDen, @TuKhoaTrieuChung = @pTuKhoa, @SoSaoTu = @pSaoTu, @SoSaoDen = @pSaoDen, @SapXep = N'MaLichHenAsc', @Trang = 2, @KichThuocTrang = 2;
    INSERT INTO #ExpectedSeq (MA_LICH_HEN)
    EXEC sp_executesql @Sql, N'@pMaLichHen INT, @pMaBenhNhan INT, @pHoTenBenhNhan NVARCHAR(100), @pMaBacSi INT, @pHoTenBacSi NVARCHAR(100), @pMaChuyenKhoa INT, @pTrangThai NVARCHAR(30), @pNgayTu DATE, @pNgayDen DATE, @pTuKhoa NVARCHAR(500), @pSaoTu INT, @pSaoDen INT',
         @pMaLichHen = @pMaLichHen, @pMaBenhNhan = @pMaBenhNhan, @pHoTenBenhNhan = @pHoTenBenhNhan, @pMaBacSi = @pMaBacSi, @pHoTenBacSi = @pHoTenBacSi, @pMaChuyenKhoa = @pMaChuyenKhoa, @pTrangThai = @pTrangThai, @pNgayTu = @pNgayTu, @pNgayDen = @pNgayDen, @pTuKhoa = @pTuKhoa, @pSaoTu = @pSaoTu, @pSaoDen = @pSaoDen;
    SELECT @Cnt = COUNT(*) FROM #SearchRes;
    SELECT @Cnt2 = COUNT(*) FROM #ExpectedSeq;
    SET @Mismatch = 0;
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s WHERE NOT EXISTS (SELECT 1 FROM #ExpectedSeq e WHERE e.MA_LICH_HEN = s.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #ExpectedSeq e WHERE NOT EXISTS (SELECT 1 FROM #SearchRes s WHERE s.MA_LICH_HEN = e.MA_LICH_HEN);
    SELECT @Mismatch += COUNT(*) FROM #SearchRes s JOIN #ExpectedSeq e ON e.Seq = s.Seq WHERE s.MA_LICH_HEN <> e.MA_LICH_HEN;
    -- So dong ky vong cua trang vao @Id3, so dong sai TongBanGhi vao @Cnt3:
    SET @Id3 = CASE WHEN @ExpectedTotal <= 2 THEN 0 WHEN @ExpectedTotal < 4 THEN @ExpectedTotal - 2 ELSE 2 END;
    SELECT @Cnt3 = COUNT(*) FROM #SearchRes WHERE TongBanGhi IS NULL OR TongBanGhi <> @ExpectedTotal;
    IF @Cnt = @Cnt2 AND @Cnt = @Id3 AND @ExpectedTotal > 2 AND @Mismatch = 0 AND @Cnt3 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 1e: trang 2 dung tap ma + thu tu, TongBanGhi = ', @ExpectedTotal); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1e: dong=', ISNULL(@Cnt, -1), N' ky-vong-trang=', ISNULL(@Id3, -1), N' lech=', ISNULL(@Mismatch, -1), N' sai-TongBanGhi=', ISNULL(@Cnt3, -1), N' tong-oracle=', ISNULL(@ExpectedTotal, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 1e (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- ============================================================================
-- MUC 2: 2.3.2 DASHBOARD (sp_ThongKe_Dashboard) - 2 tap ket qua RS1/RS2
--   HAN CHE (da ghi o dau file): T-SQL thuan khong capture duoc 2 result set
--   khac shape cua proc vao bang tam de gate tung o. Muc nay gate viec EXEC
--   chay khong loi cho tung bien the (ke ca validate 532xx o muc 6I) va in
--   SELECT ORACLE tong hop thu cong ngay sau RS1/RS2 de doi chieu truc quan:
--   RS1 oracle = tong hop theo chuyen khoa, RS2 oracle = theo thang kham.
-- ============================================================================
PRINT N'=== MUC 2: Dashboard (EXEC gate + oracle tong hop trinh bay) ===';
BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard;
    -- Oracle RS1 (theo chuyen khoa) - trinh bay doi chieu voi RS1 o tren:
    SELECT ck.MA_CHUYEN_KHOA, ck.TEN_CHUYEN_KHOA,
           COUNT(DISTINCT bs.MA_TAI_KHOAN) AS SoBacSi,
           COUNT(lh.MA_LICH_HEN) AS SoLichHen,
           SUM(CASE WHEN lh.TRANG_THAI = N'Hoàn thành' THEN 1 ELSE 0 END) AS SoLichHoanThanh,
           COUNT(DISTINCT lh.MA_BENH_NHAN) AS SoBenhNhan,
           SUM(CASE WHEN vh.TRANG_THAI_TT = N'Đã thanh toán' THEN 1 ELSE 0 END) AS SoHoaDonDaThanhToan,
           ISNULL(SUM(vh.TONG_THANH_TOAN), 0) AS TongThanhToan,
           ISNULL(SUM(CASE WHEN vh.TRANG_THAI_TT = N'Đã thanh toán' THEN vh.TONG_THANH_TOAN ELSE 0 END), 0) AS TongThanhToanDaThu,
           ISNULL(SUM(vd.TONG_TIEN_THUOC), 0) AS TongTienThuoc,
           CAST(AVG(CAST(dg.SO_SAO AS DECIMAL(5, 2))) AS DECIMAL(5, 2)) AS DiemSaoTrungBinh
    FROM dbo.CHUYEN_KHOA ck
    LEFT JOIN dbo.TAI_KHOAN bs ON bs.MA_CHUYEN_KHOA = ck.MA_CHUYEN_KHOA AND bs.LOAI_TAI_KHOAN = N'Bác sĩ'
    LEFT JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_BAC_SI = bs.MA_TAI_KHOAN
    LEFT JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_LICH_LAM_VIEC = llv.MA_LICH_LAM_VIEC
    LEFT JOIN dbo.LICH_HEN lh ON lh.MA_KHUNG_GIO_HEN = kgh.MA_KHUNG_GIO_HEN
    LEFT JOIN dbo.LICH_SU_Y_TE lsyt ON lsyt.MA_LICH_HEN = lh.MA_LICH_HEN
    LEFT JOIN dbo.v_HoaDon vh ON vh.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.v_DonThuoc vd ON vd.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
    GROUP BY ck.MA_CHUYEN_KHOA, ck.TEN_CHUYEN_KHOA
    ORDER BY TongThanhToanDaThu DESC, ck.TEN_CHUYEN_KHOA ASC;
    -- Oracle RS2 (theo thang kham) - trinh bay doi chieu voi RS2 o tren:
    SELECT YEAR(kgh.NGAY) AS Nam, MONTH(kgh.NGAY) AS Thang,
           COUNT(lh.MA_LICH_HEN) AS SoLichHen,
           SUM(CASE WHEN lh.TRANG_THAI = N'Hoàn thành' THEN 1 ELSE 0 END) AS SoLichHoanThanh,
           ISNULL(SUM(CASE WHEN vh.TRANG_THAI_TT = N'Đã thanh toán' THEN vh.TONG_THANH_TOAN ELSE 0 END), 0) AS TongThanhToanDaThu,
           ISNULL(SUM(vh.TONG_THANH_TOAN), 0) AS TongThanhToan,
           CAST(AVG(CAST(dg.SO_SAO AS DECIMAL(5, 2))) AS DECIMAL(5, 2)) AS DiemSaoTrungBinh
    FROM dbo.LICH_HEN lh
    JOIN dbo.KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC
    JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI AND bs.LOAI_TAI_KHOAN = N'Bác sĩ'
    LEFT JOIN dbo.LICH_SU_Y_TE lsyt ON lsyt.MA_LICH_HEN = lh.MA_LICH_HEN
    LEFT JOIN dbo.v_HoaDon vh ON vh.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.v_DonThuoc vd ON vd.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
    GROUP BY YEAR(kgh.NGAY), MONTH(kgh.NGAY)
    ORDER BY Nam ASC, Thang ASC;
    SET @Pass += 1; PRINT N'PASS Muc 2a: Dashboard khong loc chay khong loi (doi chieu RS1/RS2 voi oracle o tren)';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2a: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @TuNgay = @Date1, @DenNgay = @Date2, @SoLichHenToiThieu = 1;
    SET @Pass += 1; PRINT N'PASS Muc 2b: Dashboard theo khoang ngay kham chay khong loi';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2b: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @MaChuyenKhoa = @Id8;
    SET @Pass += 1; PRINT N'PASS Muc 2c: Dashboard theo chuyen khoa chay khong loi';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2c: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @SoLichHenToiThieu = 2;
    SET @Pass += 1; PRINT N'PASS Muc 2d: Dashboard voi nguong so lich hen toi thieu chay khong loi';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2d: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

BEGIN TRY
    SET @Dec1 = (SELECT ISNULL(SUM(TONG_THANH_TOAN), 0) / 2 FROM dbo.v_HoaDon WHERE TRANG_THAI_TT = N'Đã thanh toán');
    EXEC dbo.sp_ThongKe_Dashboard @DoanhThuToiThieu = @Dec1;
    SET @Pass += 1; PRINT N'PASS Muc 2e: Dashboard voi nguong doanh thu toi thieu chay khong loi';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2e: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

BEGIN TRY
    SET @Dec1 = (SELECT ISNULL(SUM(TONG_THANH_TOAN), 0) / 2 FROM dbo.v_HoaDon WHERE TRANG_THAI_TT = N'Đã thanh toán');
    EXEC dbo.sp_ThongKe_Dashboard @TuNgay = @Date1, @DenNgay = @Date2, @MaChuyenKhoa = @Id8,
         @SoLichHenToiThieu = 1, @DoanhThuToiThieu = @Dec1;
    SET @Pass += 1; PRINT N'PASS Muc 2f: Dashboard ket hop ngay + chuyen khoa + nguong chay khong loi';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 2f: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- ============================================================================
-- MUC 3: 2.4 HAM - scalar fn_TongTienThuocTheoLichSuYTe + TVF fn_LichHenCuaBacSi
--   Gate bang GIA TRI doc lap: scalar vs SUM(so_luong * don_gia) tung lich su
--   (NULL-safe), TVF theo tap ma + cot SoSao/TrangThai/XepHangDanhGia va loc
--   @TrangThai. Ma khong ton tai / NULL phai tra NULL (scalar) hoac bang rong.
-- ============================================================================
PRINT N'=== MUC 3: Ham scalar + TVF (oracle gia tri) ===';
SET @Cnt = NULL; SET @Cnt2 = NULL;
BEGIN TRY
    SELECT lsyt.MA_LICH_SU_Y_TE,
           dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE) AS ScalarTongTienThuoc,
           Exp.OracleTong AS OracleTongTienThuoc,
           CASE WHEN dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE) = Exp.OracleTong
                     OR (dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE) IS NULL AND Exp.OracleTong IS NULL)
                THEN N'PASS' ELSE N'FAIL' END AS KetQua
    FROM dbo.LICH_SU_Y_TE lsyt
    CROSS APPLY (SELECT ISNULL((SELECT SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE)
                                FROM dbo.DON_THUOC dt
                                JOIN dbo.CHI_TIET_DON_THUOC ct ON ct.MA_DON_THUOC = dt.MA_DON_THUOC
                                WHERE dt.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE), 0) AS OracleTong) Exp
    ORDER BY lsyt.MA_LICH_SU_Y_TE;
    SELECT @Cnt = COUNT(*) FROM dbo.LICH_SU_Y_TE lsyt
    CROSS APPLY (SELECT ISNULL((SELECT SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE)
                                FROM dbo.DON_THUOC dt
                                JOIN dbo.CHI_TIET_DON_THUOC ct ON ct.MA_DON_THUOC = dt.MA_DON_THUOC
                                WHERE dt.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE), 0) AS OracleTong) Exp
    WHERE (dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE) <> Exp.OracleTong)
       OR (dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE) IS NULL AND Exp.OracleTong IS NOT NULL)
       OR (dbo.fn_TongTienThuocTheoLichSuYTe(lsyt.MA_LICH_SU_Y_TE) IS NOT NULL AND Exp.OracleTong IS NULL);
    SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_SU_Y_TE;
    IF @Cnt = 0 AND @Cnt2 > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3a: scalar khop SUM doc lap tren ', @Cnt2, N' lich su'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3a: lech=', ISNULL(@Cnt, -1), N' / tong ', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3a (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 3a-oracle: mot lich su co don thuoc (trich dong) - fn bang dung SUM doc lap
SET @Id1 = NULL; SET @Dec1 = NULL; SET @Dec2 = NULL;
BEGIN TRY
    SET @Id1 = (SELECT TOP (1) dt.MA_LICH_SU_Y_TE FROM dbo.DON_THUOC dt
                JOIN dbo.CHI_TIET_DON_THUOC ct ON ct.MA_DON_THUOC = dt.MA_DON_THUOC
                ORDER BY dt.MA_LICH_SU_Y_TE);
    SET @Dec1 = (SELECT ISNULL(SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE), 0) FROM dbo.DON_THUOC dt
                 JOIN dbo.CHI_TIET_DON_THUOC ct ON ct.MA_DON_THUOC = dt.MA_DON_THUOC
                 WHERE dt.MA_LICH_SU_Y_TE = @Id1);
    SET @Dec2 = dbo.fn_TongTienThuocTheoLichSuYTe(@Id1);
    IF @Id1 IS NOT NULL AND @Dec1 IS NOT NULL AND @Dec2 IS NOT NULL AND @Dec2 = @Dec1
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3a-oracle: fn(', @Id1, N') = ', @Dec1, N' khop SUM doc lap'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3a-oracle: fn=', ISNULL(CAST(@Dec2 AS NVARCHAR(30)), N'NULL'), N' oracle=', ISNULL(CAST(@Dec1 AS NVARCHAR(30)), N'NULL')); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3a-oracle (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 3b: quy uoc NULL cua scalar (NULL / ma khong ton tai / ma <= 0 -> NULL)
SET @Id2 = NULL;
BEGIN TRY
    SET @Id2 = (SELECT ISNULL(MAX(MA_LICH_SU_Y_TE), 0) + 100000 FROM dbo.LICH_SU_Y_TE);
    IF dbo.fn_TongTienThuocTheoLichSuYTe(NULL) IS NULL
       AND dbo.fn_TongTienThuocTheoLichSuYTe(@Id2) IS NULL
       AND dbo.fn_TongTienThuocTheoLichSuYTe(-1) IS NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_Y_TE WHERE MA_LICH_SU_Y_TE = @Id2)
    BEGIN SET @Pass += 1; PRINT N'PASS Muc 3b: scalar tra NULL cho NULL / ma khong ton tai / ma am'; END
    ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 3b: scalar sai quy uoc NULL'; END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3b (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 3c-empty: lich su sau khi xoa het dong thuoc (trong transaction) phai tra 0, khong phai NULL
SET @Dec2 = NULL;
BEGIN TRANSACTION;
BEGIN TRY
    DELETE FROM dbo.CHI_TIET_DON_THUOC
    WHERE MA_DON_THUOC IN (SELECT MA_DON_THUOC FROM dbo.DON_THUOC WHERE MA_LICH_SU_Y_TE = @Id1);
    SET @Dec2 = dbo.fn_TongTienThuocTheoLichSuYTe(@Id1);
    IF @Id1 IS NOT NULL AND @Dec2 = 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3c-empty: fn(', @Id1, N') = 0 khi lich su khong con dong thuoc'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3c-empty: fn=', ISNULL(CAST(@Dec2 AS NVARCHAR(30)), N'NULL'), N' ky vong 0'); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3c-empty (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'Muc 3c-empty: da ROLLBACK (dong thuoc khoi phuc).';

-- 3c: TVF tap ma khop oracle (bac si trich dong, khoang ngay co lich hen)
SET @Id3 = NULL; SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Cnt3 = NULL;
BEGIN TRY
    SET @Id3 = (SELECT TOP (1) l.MA_BAC_SI FROM dbo.LICH_HEN lh
                JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                ORDER BY lh.MA_LICH_HEN);
    SELECT * FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL) ORDER BY NgayGioKham;
    SELECT @Cnt = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL) t
    WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN lh
                      JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                      JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                      WHERE lh.MA_LICH_HEN = t.MA_LICH_HEN AND l.MA_BAC_SI = @Id3 AND k.NGAY BETWEEN @Date1 AND @Date2);
    SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
    JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
    WHERE l.MA_BAC_SI = @Id3 AND k.NGAY BETWEEN @Date1 AND @Date2
      AND NOT EXISTS (SELECT 1 FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL) t WHERE t.MA_LICH_HEN = lh.MA_LICH_HEN);
    SELECT @Cnt3 = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL);
    IF @Id3 IS NOT NULL AND @Cnt = 0 AND @Cnt2 = 0 AND @Cnt3 > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3c: TVF khop tap ma oracle (', @Cnt3, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3c: thua=', ISNULL(@Cnt, -1), N' thieu=', ISNULL(@Cnt2, -1), N' TVF=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3c (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 3d: cot TVF SoSao/TrangThai/XepHangDanhGia khop oracle ( tiers: >=4 Tot, >=3 Kha, con lai Trung binh; NULL -> NULL)
SET @Cnt = NULL; SET @Cnt2 = NULL;
BEGIN TRY
    SELECT @Cnt = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL) t
    JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = t.MA_LICH_HEN
    LEFT JOIN dbo.DANH_GIA dg ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
    WHERE (t.SoSao <> dg.SO_SAO)
       OR (t.SoSao IS NULL AND dg.SO_SAO IS NOT NULL)
       OR (t.SoSao IS NOT NULL AND dg.SO_SAO IS NULL)
       OR (t.TrangThai <> lh.TRANG_THAI)
       OR (t.XepHangDanhGia <> CASE WHEN dg.SO_SAO IS NULL THEN NULL WHEN dg.SO_SAO >= 4 THEN N'Tốt' WHEN dg.SO_SAO >= 3 THEN N'Khá' ELSE N'Trung bình' END)
       OR (t.XepHangDanhGia IS NULL AND dg.SO_SAO IS NOT NULL)
       OR (t.XepHangDanhGia IS NOT NULL AND dg.SO_SAO IS NULL);
    SELECT @Cnt2 = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL);
    IF @Id3 IS NOT NULL AND @Cnt = 0 AND @Cnt2 > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3d: SoSao/TrangThai/XepHangDanhGia khop oracle tren ', @Cnt2, N' dong'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3d: lech=', ISNULL(@Cnt, -1), N' / tong ', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3d (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 3d-join: TVF JOIN CHUYEN_KHOA theo tap ma oracle da JOIN chuyen khoa (thay cho phep so sanh tautology cu)
SET @Cnt = NULL; SET @Cnt2 = NULL; SET @ValTxt = NULL;
BEGIN TRY
    SELECT ck.TEN_CHUYEN_KHOA, tvf.*
    FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL) tvf
    JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = @Id3
    JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA
    ORDER BY tvf.NgayGioKham;
    SELECT @ValTxt = ck.TEN_CHUYEN_KHOA FROM dbo.TAI_KHOAN bs
    JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA WHERE bs.MA_TAI_KHOAN = @Id3;
    SELECT @Cnt = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL) t
    WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN lh
                      JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                      JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                      JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = l.MA_BAC_SI
                      JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA
                      WHERE lh.MA_LICH_HEN = t.MA_LICH_HEN AND l.MA_BAC_SI = @Id3 AND k.NGAY BETWEEN @Date1 AND @Date2);
    SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
    JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
    JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = l.MA_BAC_SI
    JOIN dbo.CHUYEN_KHOA ck ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA
    WHERE l.MA_BAC_SI = @Id3 AND k.NGAY BETWEEN @Date1 AND @Date2
      AND NOT EXISTS (SELECT 1 FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, NULL) t WHERE t.MA_LICH_HEN = lh.MA_LICH_HEN);
    IF @Id3 IS NOT NULL AND @Cnt = 0 AND @Cnt2 = 0 AND @ValTxt IS NOT NULL
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3d-join: TVF khop tap ma oracle khi JOIN CHUYEN_KHOA (', @ValTxt, N')'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3d-join: thua=', ISNULL(@Cnt, -1), N' thieu=', ISNULL(@Cnt2, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3d-join (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 3e: loc @TrangThai cua TVF khop oracle loc cung trang thai (cap bac si/trang thai trich dong)
SET @Id4 = NULL; SET @ValTxt = NULL; SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Cnt3 = NULL;
BEGIN TRY
    SELECT TOP (1) @Id4 = l.MA_BAC_SI, @ValTxt = lh.TRANG_THAI
    FROM dbo.LICH_HEN lh
    JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
    WHERE lh.TRANG_THAI = N'Hoàn thành' ORDER BY lh.MA_LICH_HEN;
    SELECT * FROM dbo.fn_LichHenCuaBacSi(@Id4, @Date1, @Date2, @ValTxt) ORDER BY NgayGioKham;
    SELECT @Cnt = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id4, @Date1, @Date2, @ValTxt) t
    WHERE t.TrangThai <> @ValTxt;
    SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
    JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
    WHERE l.MA_BAC_SI = @Id4 AND k.NGAY BETWEEN @Date1 AND @Date2 AND lh.TRANG_THAI = @ValTxt
      AND NOT EXISTS (SELECT 1 FROM dbo.fn_LichHenCuaBacSi(@Id4, @Date1, @Date2, @ValTxt) t WHERE t.MA_LICH_HEN = lh.MA_LICH_HEN);
    SELECT @Cnt3 = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id4, @Date1, @Date2, @ValTxt);
    IF @Id4 IS NOT NULL AND @Cnt = 0 AND @Cnt2 = 0 AND @Cnt3 > 0
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3e: loc @TrangThai=', @ValTxt, N' khop oracle (', @Cnt3, N' dong)'); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3e: sai-trang-thai=', ISNULL(@Cnt, -1), N' thieu=', ISNULL(@Cnt2, -1), N' TVF=', ISNULL(@Cnt3, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3e (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 3e2: loc trang thai Da huy (cap trich dong tu lich da huy neu co)
SET @Id4 = NULL; SET @Cnt = NULL; SET @Cnt2 = NULL; SET @Cnt3 = NULL;
BEGIN TRY
    SET @Id4 = (SELECT TOP (1) l.MA_BAC_SI FROM dbo.LICH_HEN lh
                JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                WHERE lh.TRANG_THAI = N'Đã hủy' ORDER BY lh.MA_LICH_HEN);
    IF @Id4 IS NULL
    BEGIN SET @Fail += 1; PRINT N'FAIL Muc 3e2: khong co lich Da huy mau de kiem loc @TrangThai'; END
    ELSE
    BEGIN
        SELECT @Cnt = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id4, @Date1, @Date2, N'Đã hủy') t WHERE t.TrangThai <> N'Đã hủy';
        SELECT @Cnt2 = COUNT(*) FROM dbo.LICH_HEN lh
        JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
        JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
        WHERE l.MA_BAC_SI = @Id4 AND k.NGAY BETWEEN @Date1 AND @Date2 AND lh.TRANG_THAI = N'Đã hủy'
          AND NOT EXISTS (SELECT 1 FROM dbo.fn_LichHenCuaBacSi(@Id4, @Date1, @Date2, N'Đã hủy') t WHERE t.MA_LICH_HEN = lh.MA_LICH_HEN);
        SELECT @Cnt3 = COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id4, @Date1, @Date2, N'Đã hủy');
        IF @Cnt = 0 AND @Cnt2 = 0 AND @Cnt3 > 0
        BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 3e2: loc Da huy khop oracle (', @Cnt3, N' dong)'); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3e2: sai=', ISNULL(@Cnt, -1), N' thieu=', ISNULL(@Cnt2, -1), N' TVF=', ISNULL(@Cnt3, -1)); END;
    END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3e2 (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 3f: TVF validate - khoang nguoc / bac si khong ton tai (dong) / NULL / trang thai sai -> bang rong
SET @Id5 = NULL; SET @Cnt = NULL;
BEGIN TRY
    SET @Id5 = (SELECT ISNULL(MAX(MA_TAI_KHOAN), 0) + 100000 FROM dbo.TAI_KHOAN);
    SELECT (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date2, @Date1, NULL)) AS SoDongNgayNguoc,
           (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id5, @Date1, @Date2, NULL)) AS SoDongBacSiAo,
           (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(NULL, @Date1, @Date2, NULL)) AS SoDongNull,
           (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, N'KhongHopLe')) AS SoDongTrangThaiSai;
    SELECT @Cnt = (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date2, @Date1, NULL))
                 + (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id5, @Date1, @Date2, NULL))
                 + (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(NULL, @Date1, @Date2, NULL))
                 + (SELECT COUNT(*) FROM dbo.fn_LichHenCuaBacSi(@Id3, @Date1, @Date2, N'KhongHopLe'));
    IF @Cnt = 0 AND @Id3 IS NOT NULL
    BEGIN SET @Pass += 1; PRINT N'PASS Muc 3f: TVF validate tra bang rong dung quy uoc'; END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3f: tong dong lech = ', ISNULL(@Cnt, -1)); END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 3f (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- ============================================================================
-- MUC 4: 2.2.2 TRIGGER LUU TRU - cot luu khop VIEW (NULL-safe) + delta INSERT/
--   UPDATE/DELETE dong thuoc + don rong thi tong hoa don = phi kham.
--   Thieu cot 2.2.2 o muc nay la FAIL (khong con SKIP). Toan bo muc nam trong
--   dynamic SQL de viec kiem tra COL_LENGTH quyet dinh chay hay khong ma
--   khong loi bien dich khi cot chua ton tai; counter di qua OUTPUT param.
-- ============================================================================
PRINT N'=== MUC 4: Trigger tinh thuoc tinh dan xuat luu tru (2.2.2) ===';
IF COL_LENGTH(N'dbo.DON_THUOC', N'TONG_TIEN_THUOC') IS NULL
   OR COL_LENGTH(N'dbo.HOA_DON', N'TONG_THANH_TOAN') IS NULL
BEGIN
    SET @Fail += 1;
    PRINT N'FAIL Muc 4: chua chay migration 2.2.2 (thieu cot luu tru) - SKIP duoc tinh la FAIL';
END
ELSE
BEGIN
    SET @Pass222 = 0; SET @Fail222 = 0;
    SET @Id1 = (SELECT TOP (1) dt.MA_DON_THUOC FROM dbo.DON_THUOC dt
                JOIN dbo.HOA_DON hd ON hd.MA_LICH_SU_Y_TE = dt.MA_LICH_SU_Y_TE
                JOIN dbo.CHI_TIET_DON_THUOC ct ON ct.MA_DON_THUOC = dt.MA_DON_THUOC
                ORDER BY dt.MA_DON_THUOC);
    SET @Id2 = (SELECT MA_LICH_SU_Y_TE FROM dbo.DON_THUOC WHERE MA_DON_THUOC = @Id1);
    SET @Id3 = (SELECT TOP (1) MA_THUOC FROM dbo.THUOC ORDER BY MA_THUOC);
    SET @Val1 = (SELECT DON_GIA FROM dbo.THUOC WHERE MA_THUOC = @Id3);
    SET @Sql = N'
        SELECT dt.MA_DON_THUOC, dt.TONG_TIEN_THUOC AS CotLuuTongTienThuoc,
               vd.TONG_TIEN_THUOC AS ViewTongTienThuoc,
               CASE WHEN dt.TONG_TIEN_THUOC = vd.TONG_TIEN_THUOC
                         OR (dt.TONG_TIEN_THUOC IS NULL AND vd.TONG_TIEN_THUOC IS NULL)
                    THEN N''PASS'' ELSE N''FAIL'' END AS KetQua
        FROM dbo.DON_THUOC dt JOIN dbo.v_DonThuoc vd ON vd.MA_DON_THUOC = dt.MA_DON_THUOC
        ORDER BY dt.MA_DON_THUOC;
        SELECT hd.MA_HOA_DON, hd.TONG_THANH_TOAN AS CotLuuTongThanhToan,
               vh.TONG_THANH_TOAN AS ViewTongThanhToan,
               CASE WHEN hd.TONG_THANH_TOAN = vh.TONG_THANH_TOAN
                         OR (hd.TONG_THANH_TOAN IS NULL AND vh.TONG_THANH_TOAN IS NULL)
                    THEN N''PASS'' ELSE N''FAIL'' END AS KetQua
        FROM dbo.HOA_DON hd JOIN dbo.v_HoaDon vh ON vh.MA_HOA_DON = hd.MA_HOA_DON
        ORDER BY hd.MA_HOA_DON;
        DECLARE @LechDon INT, @LechHoa INT, @DemDon INT, @DemHoa INT;
        SELECT @DemDon = COUNT(*) FROM dbo.DON_THUOC dt JOIN dbo.v_DonThuoc vd ON vd.MA_DON_THUOC = dt.MA_DON_THUOC;
        SELECT @LechDon = COUNT(*) FROM dbo.DON_THUOC dt JOIN dbo.v_DonThuoc vd ON vd.MA_DON_THUOC = dt.MA_DON_THUOC
        WHERE (dt.TONG_TIEN_THUOC <> vd.TONG_TIEN_THUOC)
           OR (dt.TONG_TIEN_THUOC IS NULL AND vd.TONG_TIEN_THUOC IS NOT NULL)
           OR (dt.TONG_TIEN_THUOC IS NOT NULL AND vd.TONG_TIEN_THUOC IS NULL);
        IF @DemDon > 0 AND @LechDon = 0 SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
        SELECT @DemHoa = COUNT(*) FROM dbo.HOA_DON hd JOIN dbo.v_HoaDon vh ON vh.MA_HOA_DON = hd.MA_HOA_DON;
        SELECT @LechHoa = COUNT(*) FROM dbo.HOA_DON hd JOIN dbo.v_HoaDon vh ON vh.MA_HOA_DON = hd.MA_HOA_DON
        WHERE (hd.TONG_THANH_TOAN <> vh.TONG_THANH_TOAN)
           OR (hd.TONG_THANH_TOAN IS NULL AND vh.TONG_THANH_TOAN IS NOT NULL)
           OR (hd.TONG_THANH_TOAN IS NOT NULL AND vh.TONG_THANH_TOAN IS NULL);
        IF @DemHoa > 0 AND @LechHoa = 0 SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
        BEGIN TRY
            BEGIN TRANSACTION;
                DECLARE @Phi DECIMAL(12, 2), @SauDon DECIMAL(12, 2), @SauHoa DECIMAL(12, 2);
                SELECT @Phi = PHI_KHAM_KHI_LAP FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = @HistId;
                DELETE FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @DonId;
                SELECT @SauDon = TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = @DonId;
                SELECT @SauHoa = TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = @HistId;
                IF @SauDon IS NOT NULL AND @SauDon = 0 AND @Phi IS NOT NULL AND @SauHoa IS NOT NULL AND @SauHoa = @Phi
                    SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
                INSERT INTO dbo.CHI_TIET_DON_THUOC
                    (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
                VALUES (@DonId, 99, @DrugId, 2, N''Demo trigger 2.2.2'', 5, @DrugPrice);
                SELECT @SauDon = TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = @DonId;
                SELECT @SauHoa = TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = @HistId;
                IF @SauDon IS NOT NULL AND @SauDon = 2 * @DrugPrice AND @SauHoa IS NOT NULL AND @SauHoa = @Phi + 2 * @DrugPrice
                    SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
                UPDATE dbo.CHI_TIET_DON_THUOC SET SO_LUONG = 5
                WHERE MA_DON_THUOC = @DonId AND SO_THU_TU = 99;
                SELECT @SauDon = TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = @DonId;
                SELECT @SauHoa = TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = @HistId;
                IF @SauDon IS NOT NULL AND @SauDon = 5 * @DrugPrice AND @SauHoa IS NOT NULL AND @SauHoa = @Phi + 5 * @DrugPrice
                    SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
                DELETE FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @DonId AND SO_THU_TU = 99;
                SELECT @SauDon = TONG_TIEN_THUOC FROM dbo.DON_THUOC WHERE MA_DON_THUOC = @DonId;
                SELECT @SauHoa = TONG_THANH_TOAN FROM dbo.HOA_DON WHERE MA_LICH_SU_Y_TE = @HistId;
                IF @SauDon IS NOT NULL AND @SauDon = 0 AND @SauHoa IS NOT NULL AND @SauHoa = @Phi
                    SET @Pass222 = @Pass222 + 1; ELSE SET @Fail222 = @Fail222 + 1;
            ROLLBACK TRANSACTION;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            SET @Fail222 = @Fail222 + 1;
        END CATCH;
        PRINT N''MUC 4: da ROLLBACK, du lieu mau khong doi.'';
    ';
    BEGIN TRY
        EXEC sp_executesql @Sql,
             N'@DonId INT, @HistId INT, @DrugId INT, @DrugPrice DECIMAL(12, 2), @Pass222 INT OUTPUT, @Fail222 INT OUTPUT',
             @DonId = @Id1, @HistId = @Id2, @DrugId = @Id3, @DrugPrice = @Val1,
             @Pass222 = @Pass222 OUTPUT, @Fail222 = @Fail222 OUTPUT;
        IF @Pass222 + @Fail222 = 0
        BEGIN SET @Fail += 1; PRINT N'FAIL Muc 4: dynamic SQL khong sinh sub-check nao'; END
        ELSE
        BEGIN
            PRINT CONCAT(N'MUC 4: ', @Pass222, N' sub-check PASS, ', @Fail222, N' FAIL (cot luu khop VIEW + don rong + delta INSERT/UPDATE/DELETE)');
            SET @Pass = @Pass + @Pass222;
            SET @Fail = @Fail + @Fail222;
        END;
    END TRY
    BEGIN CATCH
        SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 4 (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
    END CATCH;
    SET @Pass222 = 0; SET @Fail222 = 0;
END;

-- ============================================================================
-- MUC 5: DOI TUONG HIEN CO 2.1 - sp_LichHen_Them / Sua / Xoa DUONG tinh
--   (transaction + ROLLBACK): Them -> Sua trieu chung -> Sua doi khung gio ->
--   Sua xac nhan -> Xoa mem -> Xoa vinh vien. CAU CHUYEN HOAN THANH tren lich
--   tuong lai KHONG nam o day (bi chan boi 50067 sau fix - xem muc 5N).
-- ============================================================================
PRINT N'=== MUC 5: sp_LichHen_Them -> Sua (trieu chung/khung/xac nhan) -> Xoa mem -> Xoa vinh vien ===';
BEGIN TRANSACTION;
SET @Stage = 0;
DECLARE @NgayTuongLai DATE = DATEADD(DAY, 7, CAST(GETDATE() AS DATE));
DECLARE @ThuTu TINYINT = dbo.fn_ThuTrongTuan(@NgayTuongLai);
DECLARE @MaLichLamViecMoi INT = NULL, @MaKhungGioMoi INT = NULL, @MaKhungGioMoi2 INT = NULL,
        @MaLichHenMoi INT = NULL, @BacSiDemo INT = NULL, @BenhNhanDemo INT = NULL;
SET @BacSiDemo = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' ORDER BY MA_TAI_KHOAN);
SET @BenhNhanDemo = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (@ThuTu, '18:00:00', '19:00:00', @BacSiDemo, N'Bác sĩ');
    SET @MaLichLamViecMoi = SCOPE_IDENTITY();
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC)
    VALUES (@NgayTuongLai, '18:00:00', @MaLichLamViecMoi);
    SET @MaKhungGioMoi = SCOPE_IDENTITY();
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC)
    VALUES (@NgayTuongLai, '18:30:00', @MaLichLamViecMoi);
    SET @MaKhungGioMoi2 = SCOPE_IDENTITY();

    SET @Stage = 1;
    EXEC dbo.sp_LichHen_Them
         @MaBenhNhan = @BenhNhanDemo, @MaKhungGioHen = @MaKhungGioMoi,
         @TrieuChung = N'Demo goi thu tuc Them muc 2.1 trong transaction',
         @MaLichHenMoi = @MaLichHenMoi OUTPUT;
    IF @MaLichHenMoi IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi AND TRANG_THAI = N'Chờ xác nhận')
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS Muc 5-Them: tao duoc lich hen ', @MaLichHenMoi, N' trang thai Cho xac nhan'); END
    ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Them: khong tao duoc lich hen Cho xac nhan'; END;

    IF @MaLichHenMoi IS NOT NULL
    BEGIN
        SET @Stage = 2;
        EXEC dbo.sp_LichHen_Sua @MaLichHen = @MaLichHenMoi, @TrieuChung = N'Trieu chung moi sau khi sua';
        IF EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi AND TRIEU_CHUNG = N'Trieu chung moi sau khi sua')
        BEGIN SET @Pass += 1; PRINT N'PASS Muc 5-Sua-trieu-chung: sua trieu chung thanh cong'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Sua-trieu-chung: trieu chung khong doi'; END;

        SET @Stage = 3;
        EXEC dbo.sp_LichHen_Sua @MaLichHen = @MaLichHenMoi, @MaKhungGioHenMoi = @MaKhungGioMoi2;
        IF EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi AND MA_KHUNG_GIO_HEN = @MaKhungGioMoi2)
        BEGIN SET @Pass += 1; PRINT N'PASS Muc 5-Sua-khung-gio: doi khung gio thanh cong'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Sua-khung-gio: khung gio khong doi'; END;

        SET @Stage = 4;
        EXEC dbo.sp_LichHen_Sua @MaLichHen = @MaLichHenMoi, @TrangThaiMoi = N'Đã xác nhận';
        IF EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi AND TRANG_THAI = N'Đã xác nhận')
        BEGIN SET @Pass += 1; PRINT N'PASS Muc 5-Sua-xac-nhan: doi trang thai dung thu tu'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Sua-xac-nhan: trang thai khong phai Da xac nhan'; END;

        SET @Stage = 5;
        EXEC dbo.sp_LichHen_Xoa @MaLichHen = @MaLichHenMoi;
        IF EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi AND TRANG_THAI = N'Đã hủy')
        BEGIN SET @Pass += 1; PRINT N'PASS Muc 5-Xoa-mem: xoa mem thanh cong'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Xoa-mem: trang thai khong phai Da huy'; END;

        SET @Stage = 6;
        EXEC dbo.sp_LichHen_Xoa @MaLichHen = @MaLichHenMoi, @XoaVinhVien = 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @MaLichHenMoi)
        BEGIN SET @Pass += 1; PRINT N'PASS Muc 5-Xoa-vinh-vien: xoa vinh vien lich da huy thanh cong'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5-Xoa-vinh-vien: dong lich van con ton tai'; END;
        SET @Stage = 7;
    END
    ELSE
    BEGIN
        SET @Fail = @Fail + 5;
        PRINT N'FAIL Muc 5-Sua/Xoa: bo qua 5 check con lai vi Them khong tao duoc lich hen';
        SET @Stage = 7;
    END;
END TRY
BEGIN CATCH
    SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail = @Fail + CASE WHEN @Stage BETWEEN 1 AND 6 THEN 7 - @Stage WHEN @Stage = 0 THEN 6 ELSE 1 END;
    PRINT CONCAT(N'FAIL Muc 5 (stage ', @Stage, N'): ', ERROR_NUMBER(), N' - ', @ErrMsg);
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'MUC 5: da ROLLBACK (neu transaction con ton tai), du lieu mau khong doi.';

-- ============================================================================
-- MUC 5N: LOP THU TUC 2.1 - test AM tung EXEC (assert dung ma 500xx)
--   Ngoai transaction bao quanh (proc tu quan ly transaction noi bo). Fixture:
--   ca tuong lai (2 khung) + ca qua khu (1 khung, qua khu 7 ngay cung thu)
--   + lich hen fixture trang thai Cho xac nhan. Don sach cuoi muc (ke ca khi
--   setup loi: cac DELETE voi id NULL la no-op).
-- ============================================================================
PRINT N'=== MUC 5N: sp_LichHen_Them/Sua/Xoa - test am theo ma loi ===';
SELECT @Sl1 = NULL, @Sl2 = NULL, @Sl3 = NULL, @Id5 = NULL, @Id6 = NULL, @Tmp1 = NULL, @Tmp2 = NULL;
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' ORDER BY MA_TAI_KHOAN);
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Id4 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' AND MA_TAI_KHOAN > @Id3 ORDER BY MA_TAI_KHOAN);
SET @ApptDone = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Hoàn thành' ORDER BY MA_LICH_HEN);
SET @ValTxt = (SELECT TRIEU_CHUNG FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @ApptDone);
BEGIN TRY
    SET @Date1 = DATEADD(DAY, 7, CAST(GETDATE() AS DATE));
    SET @Id5 = NULL;
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (dbo.fn_ThuTrongTuan(@Date1), '18:00:00', '19:00:00', @Id1, N'Bác sĩ');
    SET @Id5 = SCOPE_IDENTITY();
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, '18:00:00', @Id5);
    SET @Sl1 = SCOPE_IDENTITY();
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, '18:30:00', @Id5);
    SET @Sl2 = SCOPE_IDENTITY();
    SET @Date2 = DATEADD(DAY, -7, CAST(GETDATE() AS DATE));
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (dbo.fn_ThuTrongTuan(@Date2), '20:00:00', '21:00:00', @Id1, N'Bác sĩ');
    SET @Id6 = SCOPE_IDENTITY();
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date2, '20:30:00', @Id6);
    SET @Sl3 = SCOPE_IDENTITY();
    EXEC dbo.sp_LichHen_Them @MaBenhNhan = @Id3, @MaKhungGioHen = @Sl1,
         @TrieuChung = N'Demo fixture muc 5N', @MaLichHenMoi = @Tmp1 OUTPUT;
    IF @Tmp1 IS NULL
    BEGIN SET @Fail += 1; PRINT N'FAIL Muc 5N-setup: fixture Them khong tra ve ma lich hen'; END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 5N-setup (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- N-50003: trieu chung toan khoang trang khi Them
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp2 = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Them @MaBenhNhan = @Id3, @MaKhungGioHen = @Sl2, @TrieuChung = N'   ', @MaLichHenMoi = @Tmp2 OUTPUT;
    SET @Fail += 1; PRINT N'FAIL N-50003: Them voi trieu chung trang van duoc';
    IF @Tmp2 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp2;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50003 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50003: Them trieu chung trang bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50003: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50001: Them khong truyen ma benh nhan
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Them @MaBenhNhan = NULL, @MaKhungGioHen = @Sl2, @TrieuChung = N'Demo null benh nhan';
    SET @Fail += 1; PRINT N'FAIL N-50001: Them khong ma benh nhan van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50001 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50001: Them thieu ma benh nhan bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50001: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50004: bac si dung lam benh nhan khi Them
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp2 = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Them @MaBenhNhan = @Id1, @MaKhungGioHen = @Sl2, @TrieuChung = N'Demo bac si lam benh nhan', @MaLichHenMoi = @Tmp2 OUTPUT;
    SET @Fail += 1; PRINT N'FAIL N-50004: Them voi ma bac si lam benh nhan van duoc';
    IF @Tmp2 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp2;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50004 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50004: bac si lam benh nhan bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50004: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50062: Them vao khung gio da co lich con hieu luc (fixture)
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp2 = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Them @MaBenhNhan = @Id4, @MaKhungGioHen = @Sl1, @TrieuChung = N'Demo dat lai khung da dat', @MaLichHenMoi = @Tmp2 OUTPUT;
    SET @Fail += 1; PRINT N'FAIL N-50062: Them vao khung da dat van duoc';
    IF @Tmp2 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp2;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50062 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50062: Them vao khung da dat bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50062: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50064: Them vao khung gio da qua (fixture qua khu - dam bao qua khu moi luc chay)
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp2 = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Them @MaBenhNhan = @Id3, @MaKhungGioHen = @Sl3, @TrieuChung = N'Demo dat vao khung qua khu', @MaLichHenMoi = @Tmp2 OUTPUT;
    SET @Fail += 1; PRINT N'FAIL N-50064: Them vao khung qua khu van duoc';
    IF @Tmp2 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp2;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50064 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50064: Them vao khung qua khu bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50064: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50027: Sua nhay trang thai Cho xac nhan -> Hoan thanh (bo qua buoc xac nhan)
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Tmp1, @TrangThaiMoi = N'Hoàn thành';
    SET @Fail += 1; PRINT N'FAIL N-50027: Sua nhay trang thai van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50027 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50027: Sua nhay trang thai bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50027: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50024: Sua trieu chung toan khoang trang
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Tmp1, @TrieuChung = N'   ';
    SET @Fail += 1; PRINT N'FAIL N-50024: Sua trieu chung trang van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50024 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50024: Sua trieu chung trang bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50024: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50026: Sua lich da Hoan thanh (seed)
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @ApptDone, @TrieuChung = N'Demo sua lich da hoan thanh';
    SET @Fail += 1; PRINT N'FAIL N-50026: Sua lich Hoan thanh van duoc';
    BEGIN TRY
        UPDATE dbo.LICH_HEN SET TRIEU_CHUNG = @ValTxt WHERE MA_LICH_HEN = @ApptDone;
    END TRY
    BEGIN CATCH
        PRINT CONCAT(N'  N-50026 cleanup: khong khoi phuc duoc trieu chung goc - ', ERROR_MESSAGE());
    END CATCH;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50026 AND @ApptDone IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50026: Sua lich Hoan thanh bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50026: ma loi ', @Err, N' (fixture=', ISNULL(@ApptDone, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50042: Xoa lich da Hoan thanh (seed)
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Xoa @MaLichHen = @ApptDone;
    SET @Fail += 1; PRINT N'FAIL N-50042: Xoa lich Hoan thanh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50042 AND @ApptDone IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50042: Xoa lich Hoan thanh bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50042: ma loi ', @Err, N' (fixture=', ISNULL(@ApptDone, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50025 / N-50041: Sua/Xoa lich khong ton tai (ma dong trich)
SET @Id7 = (SELECT ISNULL(MAX(MA_LICH_HEN), 0) + 100000 FROM dbo.LICH_HEN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Id7, @TrieuChung = N'Demo sua lich ao';
    SET @Fail += 1; PRINT N'FAIL N-50025: Sua lich khong ton tai van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50025 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50025: Sua lich khong ton tai bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50025: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_Xoa @MaLichHen = @Id7;
    SET @Fail += 1; PRINT N'FAIL N-50041: Xoa lich khong ton tai van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 50041 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50041: Xoa lich khong ton tai bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50041: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- N-50067 (DAC TA DA FIX - FAIL tren ban chua fix): xac nhan roi thu hoan thanh
--   lich tuong lai qua sp_LichHen_Sua phai bi chan 50067. Stage 1 = xac nhan
--   (setup), stage 2 = thu hoan thanh: chi PASS khi loi o stage 2 dung 50067.
SET @Stage = 0; SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    SET @Stage = 1;
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Tmp1, @TrangThaiMoi = N'Đã xác nhận';
    SET @Stage = 2;
    EXEC dbo.sp_LichHen_Sua @MaLichHen = @Tmp1, @TrangThaiMoi = N'Hoàn thành';
    SET @Fail += 1;
    PRINT N'FAIL N-50067 (ky vong truoc fix): hoan thanh lich tuong lai qua Sua van duoc';
    IF @Tmp1 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp1;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Stage = 2 AND @Err = 50067 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-50067: hoan thanh lich tuong lai bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-50067: stage=', @Stage, N' ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- Don sach fixture 5N (ke ca khi setup loi mot phan)
BEGIN TRY
    DELETE FROM dbo.LICH_HEN WHERE MA_KHUNG_GIO_HEN IN (@Sl1, @Sl2, @Sl3);
    DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN IN (@Sl1, @Sl2, @Sl3);
    DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC IN (@Id5, @Id6);
    PRINT N'Muc 5N: da don sach fixture ca/khung/lich thu tuc.';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 5N-cleanup: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- ============================================================================
-- MUC 6: TEST AM truc tiep (trigger/CHECK/UQ/proc validate) - assert MA LOI
--   CHINH XAC. Cac test nam NGOAI transaction bao quanh (trigger ban cu tu
--   ROLLBACK TRANSACTION truoc THROW; ban da fix chi THROW - ca hai deu dung
--   ngoai transaction). Ma loi doi so tu BTL_merged.sql + dac ta da fix.
-- ============================================================================
PRINT N'=== MUC 6: Test am theo tung duong chan ===';

-- ----------------------------------------------------------------------------
-- 6A: trg_LICH_HEN_KiemTraRangBuoc
--   51007/2601/51006 dung mot setup chung: 2 ca thu Hai moi (bac si khong co
--   ca thu Hai) + 6 khung gio tuong lai, dat xong se don sach.
-- ----------------------------------------------------------------------------
PRINT N'--- 6A: trg_LICH_HEN_KiemTraRangBuoc (51001-51007, 2601) ---';
SET @Date1 = CAST(GETDATE() AS DATE);
SET @Date2 = @Date1;
WHILE dbo.fn_ThuTrongTuan(@Date2) <> 1 OR DATEDIFF(DAY, @Date1, @Date2) < 7
    SET @Date2 = DATEADD(DAY, 1, @Date2);
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' AND NOT EXISTS (SELECT 1 FROM dbo.LICH_LAM_VIEC l WHERE l.MA_BAC_SI = MA_TAI_KHOAN AND l.THU_TRONG_TUAN = 1) ORDER BY MA_TAI_KHOAN);
SET @Id2 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' AND MA_TAI_KHOAN > @Id1 AND NOT EXISTS (SELECT 1 FROM dbo.LICH_LAM_VIEC l WHERE l.MA_BAC_SI = MA_TAI_KHOAN AND l.THU_TRONG_TUAN = 1) ORDER BY MA_TAI_KHOAN);
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Id4 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' AND MA_TAI_KHOAN > @Id3 ORDER BY MA_TAI_KHOAN);
SET @Id5 = NULL; SET @Id6 = NULL; SET @Sl1 = NULL; SET @Sl2 = NULL; SET @Sl3 = NULL;
SET @Sl4 = NULL; SET @Sl5 = NULL; SET @Sl6 = NULL; SET @Tmp1 = NULL;
BEGIN TRY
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
    IF @Id5 IS NULL OR @Id6 IS NULL OR @Sl1 IS NULL OR @Sl6 IS NULL OR @Tmp1 IS NULL
    BEGIN SET @Fail += 1; PRINT N'FAIL Muc 6A-setup: thieu id fixture'; END;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 6A-setup (exception): ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 51007: cung benh nhan, cung ngay, cung gio bat dau (khac khung gio)
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id3, N'Bệnh nhân', @Sl6, GETDATE(), GETDATE(), N'Demo trung gio cung ngay', N'Chờ xác nhận');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-51007: dat trung gio cung ngay van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51007 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51007: trung gio bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51007: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 2601 (DAC TA DA FIX): khung gio da co lich con hieu luc bi chan boi filtered
--   unique index UX_LH_KHUNG_GIO_HIEN_HUU (nhanh trigger 51002 da bo).
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id4, N'Bệnh nhân', @Sl1, GETDATE(), GETDATE(), N'Demo dat lai khung da dat', N'Chờ xác nhận');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-2601: dat lai khung gio da co lich van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 2601 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-2601: khung gio da dat bi chan boi filtered unique index - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-2601: ma loi ', @Err, N' khong dung (ky vong 2601) - ', @ErrMsg); END;
END CATCH;

-- D-51006-boundary: lich thu 3 trong ngay cua cung benh nhan PHAI dat duoc
INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
VALUES (@Id4, N'Bệnh nhân', @Sl2, GETDATE(), GETDATE(), N'Demo setup lich ngay thu nhat', N'Chờ xác nhận');
INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
VALUES (@Id4, N'Bệnh nhân', @Sl3, GETDATE(), GETDATE(), N'Demo setup lich ngay thu hai', N'Chờ xác nhận');
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id4, N'Bệnh nhân', @Sl4, GETDATE(), GETDATE(), N'Demo lich thu ba trong ngay', N'Chờ xác nhận');
    SET @Tmp5 = SCOPE_IDENTITY();
    IF @Tmp5 IS NOT NULL BEGIN SET @Pass += 1; PRINT N'PASS D-51006-boundary: lich thu 3 trong ngay dat duoc'; END
    ELSE BEGIN SET @Fail += 1; PRINT N'FAIL D-51006-boundary: lich thu 3 khong tao duoc ma khong loi'; END;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL D-51006-boundary: lich thu 3 bi chan loi ', @Err, N' - ', @ErrMsg);
END CATCH;

-- 51006: toi da 3 lich con hieu luc / benh nhan / ngay (dat thu 4 phai bi chan)
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id4, N'Bệnh nhân', @Sl5, GETDATE(), GETDATE(), N'Demo lich thu tu trong ngay', N'Chờ xác nhận');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-51006: lich thu 4 trong ngay van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51006 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51006: vuot 3 lich/ngay bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51006: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

BEGIN TRY
    DELETE FROM dbo.LICH_HEN WHERE MA_KHUNG_GIO_HEN IN (@Sl1, @Sl2, @Sl3, @Sl4, @Sl5, @Sl6);
    DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_LICH_LAM_VIEC IN (@Id5, @Id6);
    DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC IN (@Id5, @Id6);
    PRINT N'6A setup: da don sach ca/khung gio/lich hen thu Hai dung de test.';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 6A-cleanup: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 51003: chuyen trang thai nguoc thu tu (Da xac nhan -> Cho xac nhan)
SET @ApptConf = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Đã xác nhận' ORDER BY MA_LICH_HEN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_HEN SET TRANG_THAI = N'Chờ xác nhận' WHERE MA_LICH_HEN = @ApptConf;
    SET @Fail += 1; PRINT N'FAIL N-51003: chuyen trang thai nguoc thu tu van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51003 AND @ApptConf IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51003: chuyen trang thai sai thu tu bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51003: ma loi ', @Err, N' (fixture=', ISNULL(@ApptConf, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 51004 (nhanh benh nhan): doi benh nhan cua lich da chot (Hoan thanh)
SET @ApptDone = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Hoàn thành' ORDER BY MA_LICH_HEN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_HEN SET MA_BENH_NHAN = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' AND MA_TAI_KHOAN <> (SELECT MA_BENH_NHAN FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @ApptDone) ORDER BY MA_TAI_KHOAN)
    WHERE MA_LICH_HEN = @ApptDone;
    SET @Fail += 1; PRINT N'FAIL N-51004-patient: doi benh nhan lich Hoan thanh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51004 AND @ApptDone IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51004-patient: sua lich da chot bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51004-patient: ma loi ', @Err, N' (fixture=', ISNULL(@ApptDone, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 51005: thoi diem kham (khung gio) truoc thoi diem dat (NGAY_DAT sau khung gio)
SET @Sl1 = (SELECT TOP (1) MA_KHUNG_GIO_HEN FROM dbo.v_KhungGioHen WHERE TRANG_THAI_KHUNG_GIO = N'Trống' AND CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) >= GETDATE() ORDER BY NGAY, GIO);
SET @Dt3 = (SELECT CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl1);
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES ((SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN), N'Bệnh nhân', @Sl1, DATEADD(HOUR, 1, @Dt3), DATEADD(HOUR, 1, @Dt3), N'Demo dat sau thoi diem kham', N'Chờ xác nhận');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-51005: dat sau thoi diem kham van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51005 AND @Sl1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51005: dat sau thoi diem kham bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51005: ma loi ', @Err, N' (fixture=', ISNULL(@Sl1, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 51001: khung gio khong thuoc ca (sai thu). Trigger 51009 chan ngay khi tao
--   khung gio sai, nen de thay truc tiep 51001 ta tam tat 51009 khi tao khung
--   gio xau, bat lai ngay (ke ca o nhanh CATCH), roi dat lich tren khung do.
SET @Id1 = (SELECT TOP (1) MA_LICH_LAM_VIEC FROM dbo.LICH_LAM_VIEC ORDER BY MA_LICH_LAM_VIEC);
SET @Time1 = (SELECT GIO_BAT_DAU FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1);
SET @Date1 = (SELECT TOP (1) d FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7)) v(n)
              CROSS JOIN (SELECT CAST(GETDATE() AS DATE) AS homnay) h
              CROSS APPLY (SELECT DATEADD(DAY, v.n, h.homnay) AS d) x
              WHERE dbo.fn_ThuTrongTuan(x.d) <> (SELECT THU_TRONG_TUAN FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1)
              ORDER BY v.n);
SET @Err = NULL; SET @Sl2 = NULL; SET @ErrMsg = NULL;
ALTER TABLE dbo.KHUNG_GIO_HEN DISABLE TRIGGER trg_KHUNG_GIO_HEN_ThuocLichLamViec;
BEGIN TRY
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, @Time1, @Id1);
    SET @Sl2 = SCOPE_IDENTITY();
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
END CATCH;
ALTER TABLE dbo.KHUNG_GIO_HEN ENABLE TRIGGER trg_KHUNG_GIO_HEN_ThuocLichLamViec;
IF @Err IS NOT NULL OR @Sl2 IS NULL
BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51001 setup: tao khung gio xau loi ', ISNULL(@Err, -1), N' - ', @ErrMsg); END
ELSE
BEGIN
    SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
    BEGIN TRY
        INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
        VALUES ((SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN), N'Bệnh nhân', @Sl2, GETDATE(), GETDATE(), N'Demo dat vao khung ngoai ca', N'Chờ xác nhận');
        SET @Tmp5 = SCOPE_IDENTITY();
        SET @Fail += 1; PRINT N'FAIL N-51001: dat vao khung gio khong thuoc ca van duoc';
        IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp5;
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

-- 51008: doi GIO cua khung da co lich con hieu luc
SET @Sl1 = (SELECT TOP (1) k.MA_KHUNG_GIO_HEN FROM dbo.KHUNG_GIO_HEN k
            JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
            JOIN dbo.LICH_HEN h ON h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy'
            WHERE DATEADD(MINUTE, 15, CAST(k.GIO AS DATETIME)) < CAST(l.GIO_KET_THUC AS DATETIME)
              AND NOT EXISTS (SELECT 1 FROM dbo.KHUNG_GIO_HEN k2
                              WHERE k2.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC AND k2.NGAY = k.NGAY
                                AND k2.GIO = CAST(DATEADD(MINUTE, 15, CAST(k.GIO AS DATETIME)) AS TIME))
            ORDER BY k.MA_KHUNG_GIO_HEN);
SET @Time1 = (SELECT CAST(DATEADD(MINUTE, 15, CAST(GIO AS DATETIME)) AS TIME) FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl1);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.KHUNG_GIO_HEN SET GIO = @Time1 WHERE MA_KHUNG_GIO_HEN = @Sl1;
    SET @Fail += 1; PRINT N'FAIL N-51008: doi gio khung da dat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51008 AND @Sl1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51008: doi gio khung da dat bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51008: ma loi ', @Err, N' (fixture=', ISNULL(@Sl1, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 51009 (nhanh thu): tao khung gio sai thu trong tuan
SET @Id1 = (SELECT TOP (1) MA_LICH_LAM_VIEC FROM dbo.LICH_LAM_VIEC ORDER BY MA_LICH_LAM_VIEC);
SET @Time1 = (SELECT GIO_BAT_DAU FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1);
SET @Date1 = (SELECT TOP (1) d FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7)) v(n)
              CROSS JOIN (SELECT CAST(GETDATE() AS DATE) AS homnay) h
              CROSS APPLY (SELECT DATEADD(DAY, v.n, h.homnay) AS d) x
              WHERE dbo.fn_ThuTrongTuan(x.d) <> (SELECT THU_TRONG_TUAN FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1)
              ORDER BY v.n);
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, @Time1, @Id1);
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-51009-weekday: tao khung gio ngoai ca van duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51009 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51009-weekday: khung gio ngoai ca bi chan (slot-in-shift) - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51009-weekday: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51009 (nhanh gio): tao khung gio DUNG thu nhung GIO bang gio ket thuc ca (= ngoai khoang)
SET @Id1 = (SELECT TOP (1) MA_LICH_LAM_VIEC FROM dbo.LICH_LAM_VIEC ORDER BY MA_LICH_LAM_VIEC);
SET @Time1 = (SELECT GIO_KET_THUC FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1);
SET @Date1 = (SELECT TOP (1) d FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7)) v(n)
              CROSS JOIN (SELECT CAST(GETDATE() AS DATE) AS homnay) h
              CROSS APPLY (SELECT DATEADD(DAY, v.n, h.homnay) AS d) x
              WHERE dbo.fn_ThuTrongTuan(x.d) = (SELECT THU_TRONG_TUAN FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1)
              ORDER BY v.n);
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, @Time1, @Id1);
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-51009-hour: tao khung gio dung thu nhung ngoai gio ca van duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51009 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51009-hour: khung gio ngoai gio ca bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51009-hour: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51009 (duong UPDATE): doi NGAY cua khung gio TRONG thanh ngay sai thu
SET @Sl1 = (SELECT TOP (1) k.MA_KHUNG_GIO_HEN FROM dbo.KHUNG_GIO_HEN k
            WHERE CAST(k.NGAY AS DATETIME) + CAST(k.GIO AS DATETIME) >= GETDATE()
              AND NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN h WHERE h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy')
            ORDER BY k.NGAY, k.GIO);
SET @Id1 = (SELECT MA_LICH_LAM_VIEC FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl1);
SET @Date1 = (SELECT TOP (1) d FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7)) v(n)
              CROSS JOIN (SELECT CAST(GETDATE() AS DATE) AS homnay) h
              CROSS APPLY (SELECT DATEADD(DAY, v.n, h.homnay) AS d) x
              WHERE dbo.fn_ThuTrongTuan(x.d) <> (SELECT THU_TRONG_TUAN FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1)
              ORDER BY v.n);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.KHUNG_GIO_HEN SET NGAY = @Date1 WHERE MA_KHUNG_GIO_HEN = @Sl1;
    SET @Fail += 1; PRINT N'FAIL N-51009-update: doi ngay khung gio thanh sai thu van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51009 AND @Sl1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51009-update: doi ngay khung gio sai thu bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51009-update: ma loi ', @Err, N' (fixture=', ISNULL(@Sl1, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 51010: sua ca lam viec thanh lam khung gio da sinh khong con thuoc ca
SET @Id1 = (SELECT TOP (1) k.MA_LICH_LAM_VIEC FROM dbo.KHUNG_GIO_HEN k
            JOIN dbo.LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
            WHERE k.GIO = l.GIO_BAT_DAU ORDER BY k.MA_KHUNG_GIO_HEN);
SET @Time1 = (SELECT GIO_BAT_DAU FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id1);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_LAM_VIEC SET GIO_BAT_DAU = CAST(DATEADD(HOUR, 1, CAST(@Time1 AS DATETIME)) AS TIME) WHERE MA_LICH_LAM_VIEC = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-51010: sua ca lam hong khung gio da sinh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51010 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51010: sua ca lam hong khung gio bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51010: ma loi ', @Err, N' (fixture=', ISNULL(@Id1, -1), N') khong dung - ', @ErrMsg); END;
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
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_LAM_VIEC SET MA_BAC_SI = @Id2 WHERE MA_LICH_LAM_VIEC = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-51011: doi bac si cua ca da dat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51011 AND @Id1 IS NOT NULL AND @Id2 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51011: doi bac si ca da dat bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51011: ma loi ', @Err, N' (fixture ca=', ISNULL(@Id1, -1), N' bac-si-moi=', ISNULL(@Id2, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6C: Chi lich Hoan thanh moi sinh du lieu kham (52011-52013)
-- ----------------------------------------------------------------------------
PRINT N'--- 6C: Chi lich Hoan thanh moi sinh du lieu kham (52011-52013) ---';
SET @ApptConf = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN h WHERE TRANG_THAI = N'Đã xác nhận' AND NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_Y_TE ls WHERE ls.MA_LICH_HEN = h.MA_LICH_HEN) ORDER BY MA_LICH_HEN);

-- 52011: DANH_GIA cho lich chua Hoan thanh
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.DANH_GIA (MA_LICH_HEN, SO_SAO, NHAN_XET) VALUES (@ApptConf, 5, N'Demo danh gia lich chua hoan thanh');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-52011: danh gia lich chua Hoan thanh van duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.DANH_GIA WHERE MA_DANH_GIA = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52011 AND @ApptConf IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52011: danh gia lich chua Hoan thanh bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52011: ma loi ', @Err, N' (fixture=', ISNULL(@ApptConf, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 52012: LICH_SU_Y_TE cho lich chua Hoan thanh
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_SU_Y_TE (MA_LICH_HEN, DUONG_HUYET, CAN_NANG, THAN_NHIET, HUYET_AP, CHAN_DOAN)
    VALUES (@ApptConf, 5.0, 60.0, 36.80, '120/80', N'Demo lich su chua hoan thanh');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-52012: lich su y te lich chua Hoan thanh van duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_SU_Y_TE WHERE MA_LICH_SU_Y_TE = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52012 AND @ApptConf IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52012: lich su y te lich chua Hoan thanh bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52012: ma loi ', @Err, N' (fixture=', ISNULL(@ApptConf, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 52013: HOA_DON cho lich su cua lich chua Hoan thanh (tam tat 52012 khi tao
--   lich su setup, bat lai ngay ke ca o nhanh CATCH, roi lap hoa don).
SET @Err = NULL; SET @Tmp2 = NULL; SET @ErrMsg = NULL;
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
IF @Err IS NOT NULL OR @Tmp2 IS NULL OR @ApptConf IS NULL
BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52013 setup: tao lich su loi ', ISNULL(@Err, -1), N' - ', @ErrMsg); END
ELSE
BEGIN
    SET @Val1 = (SELECT bs.PHI_KHAM FROM dbo.LICH_SU_Y_TE ls
                 JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = ls.MA_LICH_HEN
                 JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                 JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                 JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI
                 WHERE ls.MA_LICH_SU_Y_TE = @Tmp2);
    SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
    BEGIN TRY
        INSERT INTO dbo.HOA_DON (MA_LICH_SU_Y_TE, PHUONG_THUC_TT, TRANG_THAI_TT, PHI_KHAM_KHI_LAP)
        VALUES (@Tmp2, N'Tiền mặt', N'Chưa thanh toán', @Val1);
        SET @Tmp5 = SCOPE_IDENTITY();
        SET @Fail += 1; PRINT N'FAIL N-52013: hoa don lich chua Hoan thanh van duoc';
        IF @Tmp5 IS NOT NULL DELETE FROM dbo.HOA_DON WHERE MA_HOA_DON = @Tmp5;
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52013 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52013: hoa don lich chua Hoan thanh bi chan - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52013: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
    END CATCH;
    DELETE FROM dbo.LICH_SU_Y_TE WHERE MA_LICH_SU_Y_TE = @Tmp2;
END;

-- ----------------------------------------------------------------------------
-- 6D: Ton kho thuoc (52020 ca duong INSERT/UPDATE/tong nhieu dong; 52021)
-- ----------------------------------------------------------------------------
PRINT N'--- 6D: Ton kho thuoc (52020-52021) ---';
SET @Id2 = (SELECT TOP (1) MA_DON_THUOC FROM dbo.DON_THUOC ORDER BY MA_DON_THUOC);
SET @Id1 = (SELECT TOP (1) MA_THUOC FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @Id2 ORDER BY SO_THU_TU);
SET @Id3 = (SELECT TOP (1) SO_THU_TU FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @Id2 ORDER BY SO_THU_TU);
SET @Val2 = (SELECT DON_GIA FROM dbo.THUOC WHERE MA_THUOC = @Id1);
SET @Cnt = (SELECT SO_LUONG_TON FROM dbo.THUOC WHERE MA_THUOC = @Id1);

-- 52020 (INSERT): tong cung thuoc trong mot don vuot ton
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.CHI_TIET_DON_THUOC (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
    VALUES (@Id2, 99, @Id1, @Cnt + 100, N'Demo ke vuot ton kho', 5, @Val2);
    SET @Fail += 1; PRINT N'FAIL N-52020-insert: ke vuot ton kho van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52020 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52020-insert: ke vuot ton kho bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52020-insert: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52020 (UPDATE): sua so luong dong san co vuot ton
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.CHI_TIET_DON_THUOC SET SO_LUONG = @Cnt + 100
    WHERE MA_DON_THUOC = @Id2 AND SO_THU_TU = @Id3;
    SET @Fail += 1; PRINT N'FAIL N-52020-update: sua so luong vuot ton kho van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52020 AND @Id3 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52020-update: sua so luong vuot ton kho bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52020-update: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52020 (tong nhieu dong cung thuoc): dong moi dung vua vuot phan ton con lai
SET @Cnt2 = (SELECT SUM(ct.SO_LUONG) FROM dbo.CHI_TIET_DON_THUOC ct WHERE ct.MA_DON_THUOC = @Id2 AND ct.MA_THUOC = @Id1);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.CHI_TIET_DON_THUOC (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
    VALUES (@Id2, 96, @Id1, @Cnt - @Cnt2 + 1, N'Demo tong nhieu dong cung thuoc vuot ton', 5, @Val2);
    SET @Fail += 1; PRINT N'FAIL N-52020-multiline: tong nhieu dong cung thuoc vuot ton van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52020 AND @Cnt2 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52020-multiline: tong nhieu dong bi chan dung - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52020-multiline: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52021: giam ton xuong duoi tong da ke trong mot don
SET @Cnt = (SELECT SUM(ct.SO_LUONG) FROM dbo.CHI_TIET_DON_THUOC ct WHERE ct.MA_DON_THUOC = @Id2 AND ct.MA_THUOC = @Id1);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.THUOC SET SO_LUONG_TON = @Cnt - 1 WHERE MA_THUOC = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-52021: giam ton duoi muc da ke van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52021 AND @Cnt IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52021: giam ton duoi muc da ke bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52021: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6E: Ca lam viec chong lan (52030: full/partial/UPDATE-into; lien ke duoc phep)
-- ----------------------------------------------------------------------------
PRINT N'--- 6E: Ca lam viec chong lan (52030) ---';
SET @Id1 = (SELECT TOP (1) MA_BAC_SI FROM dbo.LICH_LAM_VIEC ORDER BY MA_LICH_LAM_VIEC);
SET @Cnt = (SELECT TOP (1) THU_TRONG_TUAN FROM dbo.LICH_LAM_VIEC WHERE MA_BAC_SI = @Id1 ORDER BY MA_LICH_LAM_VIEC);
SET @Dt1 = (SELECT CAST(GIO_BAT_DAU AS DATETIME) FROM dbo.LICH_LAM_VIEC WHERE MA_BAC_SI = @Id1 AND THU_TRONG_TUAN = @Cnt);
SET @Dt2 = (SELECT CAST(GIO_KET_THUC AS DATETIME) FROM dbo.LICH_LAM_VIEC WHERE MA_BAC_SI = @Id1 AND THU_TRONG_TUAN = @Cnt);

-- 52030 (full): them ca trung het khoang voi ca da co
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (@Cnt, CAST(@Dt1 AS TIME), CAST(@Dt2 AS TIME), @Id1, N'Bác sĩ');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-52030-full: ca chong lan van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52030 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52030-full: ca chong lan bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52030-full: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52030 (partial): them ca chong lan mot phan (bat dau truoc gio ket thuc ca cu 1 gio)
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (@Cnt, CAST(DATEADD(HOUR, -1, @Dt2) AS TIME), CAST(DATEADD(HOUR, 1, @Dt2) AS TIME), @Id1, N'Bác sĩ');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-52030-partial: ca chong lan mot phan van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52030 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52030-partial: ca chong lan mot phan bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52030-partial: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52030 (UPDATE-into): sua gio bat dau cua ca thu hai vao khoang ca thu nhat (fixture thu Hai)
SET @Id6 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN t WHERE LOAI_TAI_KHOAN = N'Bác sĩ'
            AND NOT EXISTS (SELECT 1 FROM dbo.LICH_LAM_VIEC l WHERE l.MA_BAC_SI = t.MA_TAI_KHOAN AND l.THU_TRONG_TUAN = 1)
            ORDER BY MA_TAI_KHOAN);
SET @Tmp3 = NULL; SET @Tmp4 = NULL; SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (1, '08:00:00', '10:00:00', @Id6, N'Bác sĩ');
    SET @Tmp3 = SCOPE_IDENTITY();
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (1, '12:00:00', '14:00:00', @Id6, N'Bác sĩ');
    SET @Tmp4 = SCOPE_IDENTITY();
    IF @Tmp3 IS NULL OR @Tmp4 IS NULL BEGIN SET @Fail += 1; PRINT N'FAIL N-52030-update setup: thieu fixture ca thu Hai'; END;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL N-52030-update setup (exception): ', @Err, N' - ', @ErrMsg);
END CATCH;
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_LAM_VIEC SET GIO_BAT_DAU = '09:00:00' WHERE MA_LICH_LAM_VIEC = @Tmp4;
    SET @Fail += 1; PRINT N'FAIL N-52030-update: sua ca vao chong lan van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52030 AND @Tmp4 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52030-update: sua ca vao chong lan bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52030-update: ma loi ', @Err, N' (fixture=', ISNULL(@Tmp4, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;
BEGIN TRY
    DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC IN (@Tmp3, @Tmp4);
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL N-52030-update cleanup: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- P-52030-adjacent: ca bat dau dung luc ca truoc ket thuc (cham nhau) duoc phep
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (@Cnt, CAST(@Dt2 AS TIME), CAST(DATEADD(HOUR, 1, @Dt2) AS TIME), @Id1, N'Bác sĩ');
    SET @Tmp5 = SCOPE_IDENTITY();
    IF @Tmp5 IS NOT NULL BEGIN SET @Pass += 1; PRINT N'PASS P-52030-adjacent: ca lien ke cham nhau duoc phep'; END
    ELSE BEGIN SET @Fail += 1; PRINT N'FAIL P-52030-adjacent: ca lien ke khong tao duoc ma khong loi'; END;
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL P-52030-adjacent: ca lien ke bi chan loi ', @Err, N' - ', @ErrMsg);
END CATCH;

-- ----------------------------------------------------------------------------
-- 6F: Giam sat / kiem duyet / chu trinh (52040-52043, them 52014)
-- ----------------------------------------------------------------------------
PRINT N'--- 6F: Giam sat / kiem duyet / chu trinh (52040-52043) ---';
SET @Id1 = NULL; SET @Id2 = NULL;
SELECT TOP (1) @Id1 = a.MA_TAI_KHOAN, @Id2 = a.MA_BS_GIAM_SAT
FROM dbo.TAI_KHOAN a JOIN dbo.TAI_KHOAN b ON b.MA_TAI_KHOAN = a.MA_BS_GIAM_SAT
WHERE a.MA_BS_GIAM_SAT IS NOT NULL AND b.MA_BS_GIAM_SAT IS NULL ORDER BY a.MA_TAI_KHOAN;

-- 52040 (2 node): chu trinh giam sat (B giam sat A trong khi A da giam sat B)
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Id1 WHERE MA_TAI_KHOAN = @Id2;
    SET @Fail += 1; PRINT N'FAIL N-52040: chu trinh giam sat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52040 AND @Id1 IS NOT NULL AND @Id2 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52040: chu trinh giam sat bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52040: ma loi ', @Err, N' (fixture A=', ISNULL(@Id1, -1), N' B=', ISNULL(@Id2, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 52040 (3 node, chu trinh KHONG chua nut bat dau): dung fixture chu trinh
--   C1->C2->C3->C1 bang cach tam tat trigger, bat lai ke ca o nhanh CATCH;
--   sau do them C4 duoc C1 giam sat: duong dan lap lai C1 (khong chua C4).
SET @Id9 = (SELECT MIN(MA_CHUYEN_KHOA) FROM dbo.CHUYEN_KHOA);
SET @Tmp1 = NULL; SET @Tmp2 = NULL; SET @Tmp3 = NULL; SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = NULL WHERE TEN_DANG_NHAP LIKE N'demo_r2_cyc%';
    DELETE FROM dbo.TAI_KHOAN WHERE TEN_DANG_NHAP LIKE N'demo_r2_cyc%';
END TRY
BEGIN CATCH
    PRINT CONCAT(N'  Muc 6F-cyc preclean canh bao: ', ERROR_MESSAGE());
END CATCH;
ALTER TABLE dbo.TAI_KHOAN DISABLE TRIGGER trg_BAC_SI_GiamSatKhongChuTrinh;
BEGIN TRY
    INSERT INTO dbo.TAI_KHOAN (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA)
    VALUES (N'demo_r2_cyc1', N'x', N'Bác sĩ', N'Demo Cyc 1', N'Nam', N'x', N'Thạc sĩ', 100000, @Id9);
    SET @Tmp1 = SCOPE_IDENTITY();
    INSERT INTO dbo.TAI_KHOAN (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA)
    VALUES (N'demo_r2_cyc2', N'x', N'Bác sĩ', N'Demo Cyc 2', N'Nam', N'x', N'Thạc sĩ', 100000, @Id9);
    SET @Tmp2 = SCOPE_IDENTITY();
    INSERT INTO dbo.TAI_KHOAN (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA)
    VALUES (N'demo_r2_cyc3', N'x', N'Bác sĩ', N'Demo Cyc 3', N'Nam', N'x', N'Thạc sĩ', 100000, @Id9);
    SET @Tmp3 = SCOPE_IDENTITY();
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Tmp2 WHERE MA_TAI_KHOAN = @Tmp1;
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Tmp3 WHERE MA_TAI_KHOAN = @Tmp2;
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Tmp1 WHERE MA_TAI_KHOAN = @Tmp3;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
END CATCH;
ALTER TABLE dbo.TAI_KHOAN ENABLE TRIGGER trg_BAC_SI_GiamSatKhongChuTrinh;
IF @Err IS NOT NULL OR @Tmp1 IS NULL OR @Tmp2 IS NULL OR @Tmp3 IS NULL
BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52040-3node setup: loi ', ISNULL(@Err, -1), N' - ', @ErrMsg); END
ELSE
BEGIN
    SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
    BEGIN TRY
        INSERT INTO dbo.TAI_KHOAN (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA, MA_BS_GIAM_SAT)
        VALUES (N'demo_r2_cyc4', N'x', N'Bác sĩ', N'Demo Cyc 4', N'Nam', N'x', N'Thạc sĩ', 100000, @Id9, @Tmp1);
        SET @Tmp5 = SCOPE_IDENTITY();
        SET @Fail += 1; PRINT N'FAIL N-52040-3node: them nut tro vao chu trinh khong chua nut bat dau van duoc';
        IF @Tmp5 IS NOT NULL DELETE FROM dbo.TAI_KHOAN WHERE MA_TAI_KHOAN = @Tmp5;
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52040 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52040-3node: chu trinh khong chua nut bat dau bi chan - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52040-3node: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
    END CATCH;
END;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = NULL WHERE TEN_DANG_NHAP LIKE N'demo_r2_cyc%';
    DELETE FROM dbo.TAI_KHOAN WHERE TEN_DANG_NHAP LIKE N'demo_r2_cyc%';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 6F-cyc cleanup: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- 52041 (dich khong phai bac si - benh nhan): gan benh nhan lam giam sat
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Id3 WHERE MA_TAI_KHOAN = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-52041-patient: gan benh nhan lam giam sat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52041 AND @Id1 IS NOT NULL AND @Id3 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52041-patient: giam sat khong phai bac si bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52041-patient: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52041 (nhanh benh nhan la phia duoc giam sat): benh nhan khong duoc mang
--   MA_BS_GIAM_SAT - hanh vi quan sat duoc la 547 CK_TK_PHAN_LOAI (CHECK hang
--   chan truoc trigger). Check nay gate dung hanh vi do thay vi ky vong 52041
--   khong the xay ra duoi CHECK hang.
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Id1 WHERE MA_TAI_KHOAN = @Id3;
    SET @Fail += 1; PRINT N'FAIL N-52041-party: benh nhan mang con tro giam sat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_TK_PHAN_LOAI%' AND @Id3 IS NOT NULL
    BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52041-party: benh nhan mang con tro giam sat bi chan boi CK_TK_PHAN_LOAI - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52041-party: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52041 (dich la quan tri vien): nguoi giam sat la admin cung bi chan
SET @Id9 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Quản trị viên' ORDER BY MA_TAI_KHOAN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = @Id9 WHERE MA_TAI_KHOAN = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-52041-admin: gan quan tri vien lam giam sat van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52041 AND @Id1 IS NOT NULL AND @Id9 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52041-admin: giam sat la quan tri vien bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52041-admin: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52042: nguoi kiem duyet khong giu vai tro NGƯỜI_KIỂM_DUYỆT (quan tri vien chi-quan-ly)
SET @Id4 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Quản trị viên' AND LA_NGUOI_QUAN_LY = 1 AND LA_NGUOI_KIEM_DUYET = 0 ORDER BY MA_TAI_KHOAN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_NGUOI_KIEM_DUYET = @Id4, LOAI_NGUOI_KIEM_DUYET = N'Quản trị viên' WHERE MA_TAI_KHOAN = @Id3;
    SET @Fail += 1; PRINT N'FAIL N-52042: gan nguoi kiem duyet khong co vai tro van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52042 AND @Id4 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52042: kiem duyet khong co vai tro bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52042: ma loi ', @Err, N' (fixture=', ISNULL(@Id4, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 52043: go vai tro kiem duyet cua tai khoan dang duoc nguoi khac tro toi
SET @Id5 = (SELECT TOP (1) MA_NGUOI_KIEM_DUYET FROM dbo.TAI_KHOAN WHERE MA_NGUOI_KIEM_DUYET IS NOT NULL ORDER BY MA_TAI_KHOAN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET LA_NGUOI_KIEM_DUYET = 0 WHERE MA_TAI_KHOAN = @Id5;
    SET @Fail += 1; PRINT N'FAIL N-52043: go vai tro kiem duyet dang duoc dung van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52043 AND @Id5 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52043: go vai tro kiem duyet dang dung bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52043: ma loi ', @Err, N' (fixture=', ISNULL(@Id5, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 52014: tao quan tri vien khong co vai tro nao (validate cua sp_TaiKhoan_TaoQuanTriVien)
SET @Err = NULL; SET @ErrMsg = NULL;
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

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.DANH_GIA SET SO_SAO = 6 WHERE MA_DANH_GIA = (SELECT TOP (1) MA_DANH_GIA FROM dbo.DANH_GIA ORDER BY MA_DANH_GIA);
    SET @Fail += 1; PRINT N'FAIL N-CK stars: SO_SAO = 6 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_DG_SOSAO%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK stars: bi chan dung CK_DG_SOSAO - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK stars: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET NHOM_MAU = 'X+' WHERE MA_TAI_KHOAN = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
    SET @Fail += 1; PRINT N'FAIL N-CK blood: NHOM_MAU = X+ van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_TK_NHOMMAU%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK blood: bi chan dung CK_TK_NHOMMAU - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK blood: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_SU_Y_TE SET HUYET_AP = '80/120' WHERE MA_LICH_SU_Y_TE = (SELECT TOP (1) MA_LICH_SU_Y_TE FROM dbo.LICH_SU_Y_TE ORDER BY MA_LICH_SU_Y_TE);
    SET @Fail += 1; PRINT N'FAIL N-CK BP: HUYET_AP 80/120 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_LSYT_HUYETAP%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK BP: bi chan dung CK_LSYT_HUYETAP - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK BP: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_SU_Y_TE SET THAN_NHIET = 50 WHERE MA_LICH_SU_Y_TE = (SELECT TOP (1) MA_LICH_SU_Y_TE FROM dbo.LICH_SU_Y_TE ORDER BY MA_LICH_SU_Y_TE);
    SET @Fail += 1; PRINT N'FAIL N-CK temp: THAN_NHIET = 50 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_LSYT_THANNHIET%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK temp: bi chan dung CK_LSYT_THANNHIET - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK temp: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.NHAT_KY_DANG_NHAP (THOI_DIEM_DANG_NHAP, THOI_DIEM_DANG_XUAT, MA_TAI_KHOAN)
    VALUES ('2026-12-01 10:00:00', '2026-12-01 09:00:00',
            (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN));
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-CK logout: dang xuat truoc dang nhap van duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.NHAT_KY_DANG_NHAP WHERE MA_NHAT_KY = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_NK_KHOANG%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK logout: bi chan dung CK_NK_KHOANG - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK logout: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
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
-- 6H: Search validate 53101-53108 (sp_LichHen_TimKiemNangCao)
-- ----------------------------------------------------------------------------
PRINT N'--- 6H: Search validate (53101-53108) ---';
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @TrangThai = N'KhongHopLe';
    SET @Fail += 1; PRINT N'FAIL N-53101: trang thai sai van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53101 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53101: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53101: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @NgayKhamTu = '2026-12-31', @NgayKhamDen = '2026-12-01';
    SET @Fail += 1; PRINT N'FAIL N-53102: khoang ngay nguoc van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53102 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53102: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53102: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SoSaoTu = 9;
    SET @Fail += 1; PRINT N'FAIL N-53103: SoSaoTu = 9 van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53103 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53103: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53103: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SoSaoTu = 5, @SoSaoDen = 1;
    SET @Fail += 1; PRINT N'FAIL N-53104: khoang sao nguoc van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53104 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53104: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53104: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @SapXep = N'SapXepKhongTonTai';
    SET @Fail += 1; PRINT N'FAIL N-53105: SapXep sai van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53105 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53105: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53105: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @Trang = 0;
    SET @Fail += 1; PRINT N'FAIL N-53106: Trang = 0 van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53106 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53106: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53106: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @KichThuocTrang = 101;
    SET @Fail += 1; PRINT N'FAIL N-53107: KichThuocTrang = 101 van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53107 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53107: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53107: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 53108 (DAC TA DA FIX - FAIL truoc fix voi 8115): Trang qua lon gay tran
--   phep tinh OFFSET (@Trang-1)*@KichThuocTrang phai bi chan bang 53108.
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_LichHen_TimKiemNangCao @Trang = 2147483647, @KichThuocTrang = 100;
    SET @Fail += 1; PRINT N'FAIL N-53108 (ky vong truoc fix cung FAIL): phan trang qua lon van tim duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53108 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53108: phan trang qua lon bi chan dung ma - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53108: ma loi ', @Err, N' khong dung (ky vong 53108) - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6I: Dashboard validate 53201-53203 (sp_ThongKe_Dashboard)
-- ----------------------------------------------------------------------------
PRINT N'--- 6I: Dashboard validate (53201-53203) ---';
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @TuNgay = '2026-12-31', @DenNgay = '2026-01-01';
    SET @Fail += 1; PRINT N'FAIL N-53201: khoang ngay nguoc van thong ke duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53201 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53201: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53201: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @SoLichHenToiThieu = -1;
    SET @Fail += 1; PRINT N'FAIL N-53202: SoLichHenToiThieu am van thong ke duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53202 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53202: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53202: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    EXEC dbo.sp_ThongKe_Dashboard @DoanhThuToiThieu = -1;
    SET @Fail += 1; PRINT N'FAIL N-53203: DoanhThuToiThieu am van thong ke duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 53203 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-53203: ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-53203: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- ----------------------------------------------------------------------------
-- 6N: Ho rang buoc muc 1.3 con thieu (UQ/CK/52017-52019 + dac ta da fix moi)
-- ----------------------------------------------------------------------------
PRINT N'--- 6N: Ca ho rang buoc 1.3 con thieu ---';

-- UQ_KGH_LICH_NGAY_GIO: trung cap (ca, ngay, gio)
SET @Id1 = (SELECT TOP (1) MA_LICH_LAM_VIEC FROM dbo.KHUNG_GIO_HEN ORDER BY MA_KHUNG_GIO_HEN);
SET @Date1 = (SELECT TOP (1) NGAY FROM dbo.KHUNG_GIO_HEN ORDER BY MA_KHUNG_GIO_HEN);
SET @Time1 = (SELECT TOP (1) GIO FROM dbo.KHUNG_GIO_HEN ORDER BY MA_KHUNG_GIO_HEN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, @Time1, @Id1);
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-UQ_KGH: trung cap ca/ngay/gio van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 2627 AND @ErrMsg LIKE N'%UQ_KGH_LICH_NGAY_GIO%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-UQ_KGH: trung slot bi chan dung UQ_KGH_LICH_NGAY_GIO - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-UQ_KGH: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- CK_LLV_THOIGIAN: ca co gio ket thuc <= gio bat dau
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' ORDER BY MA_TAI_KHOAN);
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (2, '12:00:00', '08:00:00', @Id1, N'Bác sĩ');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-CK_LLV_THOIGIAN: ca dao thoi gian van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_LLV_THOIGIAN%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_LLV_THOIGIAN: ca dao thoi gian bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_LLV_THOIGIAN: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- UQ_TK_TEN_DANG_NHAP: trung ten dang nhap
SET @ValTxt = (SELECT TOP (1) TEN_DANG_NHAP FROM dbo.TAI_KHOAN ORDER BY MA_TAI_KHOAN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.TAI_KHOAN (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, NHOM_MAU)
    VALUES (@ValTxt, N'x', N'Bệnh nhân', N'Demo trung username', N'Nam', N'x', N'O+');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-UQ_TK: trung ten dang nhap van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.TAI_KHOAN WHERE MA_TAI_KHOAN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 2627 AND @ErrMsg LIKE N'%UQ_TK_TEN_DANG_NHAP%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-UQ_TK: trung username bi chan dung UQ_TK_TEN_DANG_NHAP - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-UQ_TK: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- UQ ten chuyen khoa: trung TEN_CHUYEN_KHOA
SET @ValTxt = (SELECT TOP (1) TEN_CHUYEN_KHOA FROM dbo.CHUYEN_KHOA ORDER BY MA_CHUYEN_KHOA);
SET @Id1 = (SELECT TOP (1) MA_NGUOI_QUAN_LY FROM dbo.CHUYEN_KHOA ORDER BY MA_CHUYEN_KHOA);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.CHUYEN_KHOA (TEN_CHUYEN_KHOA, GIA_THAM_CHIEU, MA_NGUOI_QUAN_LY, LA_NGUOI_QUAN_LY)
    VALUES (@ValTxt, 100000, @Id1, 1);
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-UQ_CK: trung ten chuyen khoa van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.CHUYEN_KHOA WHERE MA_CHUYEN_KHOA = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 2627 AND @ErrMsg LIKE N'%CHUYEN_KHOA%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-UQ_CK: trung ten chuyen khoa bi chan 2627 - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-UQ_CK: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- CK_TTT_KHAC_NHAU: thuoc tu thay the chinh no
SET @Id1 = (SELECT TOP (1) MA_THUOC FROM dbo.THUOC ORDER BY MA_THUOC);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.THUOC_THAY_THE (MA_THUOC, MA_THUOC_THAY_THE, GHI_CHU_THAY_THE)
    VALUES (@Id1, @Id1, N'Demo thuoc tu thay the');
    SET @Fail += 1; PRINT N'FAIL N-CK_TTT: thuoc tu thay the van tao duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_TTT_KHAC_NHAU%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_TTT: thuoc tu thay the bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_TTT: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- CK duong (positivity) tung muc: phi kham bac si / don gia thuoc / gia chuyen khoa
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' ORDER BY MA_TAI_KHOAN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET PHI_KHAM = 0 WHERE MA_TAI_KHOAN = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-CK_PHIKHAM: phi kham = 0 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_TK_PHIKHAM%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_PHIKHAM: phi kham = 0 bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_PHIKHAM: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Id1 = (SELECT TOP (1) MA_THUOC FROM dbo.THUOC ORDER BY MA_THUOC);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.THUOC SET DON_GIA = 0 WHERE MA_THUOC = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-CK_DONGIA: don gia = 0 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_THUOC_DONGIA%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_DONGIA: don gia = 0 bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_DONGIA: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Id1 = (SELECT MIN(MA_CHUYEN_KHOA) FROM dbo.CHUYEN_KHOA);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.CHUYEN_KHOA SET GIA_THAM_CHIEU = 0 WHERE MA_CHUYEN_KHOA = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-CK_CK_GIA: gia tham chieu = 0 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_CK_GIA%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_CK_GIA: gia tham chieu = 0 bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_CK_GIA: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- CK duong tren dong thuoc: so luong / so ngay uong
SET @Id2 = (SELECT TOP (1) MA_DON_THUOC FROM dbo.DON_THUOC ORDER BY MA_DON_THUOC);
SET @Id1 = (SELECT TOP (1) MA_THUOC FROM dbo.THUOC ORDER BY MA_THUOC);
SET @Val2 = (SELECT DON_GIA FROM dbo.THUOC WHERE MA_THUOC = @Id1);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.CHI_TIET_DON_THUOC (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
    VALUES (@Id2, 97, @Id1, 0, N'Demo so luong khong', 5, @Val2);
    SET @Fail += 1; PRINT N'FAIL N-CK_CTDT_SOLUONG: so luong = 0 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_CTDT_SOLUONG%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_CTDT_SOLUONG: so luong = 0 bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_CTDT_SOLUONG: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.CHI_TIET_DON_THUOC (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
    VALUES (@Id2, 97, @Id1, 1, N'Demo so ngay khong', 0, @Val2);
    SET @Fail += 1; PRINT N'FAIL N-CK_CTDT_SONGAY: so ngay uong = 0 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_CTDT_SONGAY%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_CTDT_SONGAY: so ngay uong = 0 bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_CTDT_SONGAY: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- CK duong chi so y te: duong huyet / can nang
SET @Id1 = (SELECT TOP (1) MA_LICH_SU_Y_TE FROM dbo.LICH_SU_Y_TE WHERE DUONG_HUYET IS NOT NULL ORDER BY MA_LICH_SU_Y_TE);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_SU_Y_TE SET DUONG_HUYET = 0 WHERE MA_LICH_SU_Y_TE = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-CK_DUONGHUYET: duong huyet = 0 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_LSYT_DUONGHUYET%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_DUONGHUYET: duong huyet = 0 bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_DUONGHUYET: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_SU_Y_TE SET CAN_NANG = 0 WHERE MA_LICH_SU_Y_TE = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-CK_CANNANG: can nang = 0 van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_LSYT_CANNANG%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_CANNANG: can nang = 0 bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_CANNANG: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- CK_LH_NGAYCAPNHAT: NGAY_CAP_NHAT >= NGAY_DAT (lich con hieu luc)
SET @Id1 = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Đã xác nhận' ORDER BY MA_LICH_HEN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_HEN SET NGAY_CAP_NHAT = DATEADD(DAY, -1, NGAY_DAT) WHERE MA_LICH_HEN = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-CK_LH_CAPNHAT: NGAY_CAP_NHAT truoc NGAY_DAT van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_LH_NGAYCAPNHAT%' AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_LH_CAPNHAT: NGAY_CAP_NHAT truoc NGAY_DAT bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_LH_CAPNHAT: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- CK_TK_CAPNHAT: NGAY_CAP_NHAT >= NGAY_TAO (tai khoan)
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET NGAY_CAP_NHAT = DATEADD(DAY, -1, NGAY_TAO) WHERE MA_TAI_KHOAN = @Id1;
    SET @Fail += 1; PRINT N'FAIL N-CK_TK_CAPNHAT: NGAY_CAP_NHAT truoc NGAY_TAO van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_TK_CAPNHAT%' AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-CK_TK_CAPNHAT: NGAY_CAP_NHAT truoc NGAY_TAO bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-CK_TK_CAPNHAT: loi ', @Err, N' - ', @ErrMsg); END;
END CATCH;

-- 52019 + 52017 + 52018 dung chung mot fixture lich su tren lich chua Hoan
--   thanh (khong co hoa don/don thuoc) - tam tat 52012 khi tao, bat lai ngay.
SET @ApptConf = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN h WHERE TRANG_THAI = N'Đã xác nhận' AND NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_Y_TE ls WHERE ls.MA_LICH_HEN = h.MA_LICH_HEN) ORDER BY MA_LICH_HEN);
SET @Err = NULL; SET @Tmp2 = NULL; SET @ErrMsg = NULL;
ALTER TABLE dbo.LICH_SU_Y_TE DISABLE TRIGGER trg_LICH_SU_Y_TE_HoanThanh;
BEGIN TRY
    INSERT INTO dbo.LICH_SU_Y_TE (MA_LICH_HEN, DUONG_HUYET, CAN_NANG, THAN_NHIET, HUYET_AP, CHAN_DOAN)
    VALUES (@ApptConf, 5.0, 60.0, 36.80, '120/80', N'Demo fixture repoint 52017-52019');
    SET @Tmp2 = SCOPE_IDENTITY();
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
END CATCH;
ALTER TABLE dbo.LICH_SU_Y_TE ENABLE TRIGGER trg_LICH_SU_Y_TE_HoanThanh;
IF @Err IS NOT NULL OR @Tmp2 IS NULL OR @ApptConf IS NULL
BEGIN
    SET @Fail += 3;
    PRINT CONCAT(N'FAIL Muc 6N-repoint setup (keo theo 52017/52018/52019): loi ', ISNULL(@Err, -1), N' - ', @ErrMsg);
END
ELSE
BEGIN
    -- 52019: phat sinh DON_THUOC cho lich chua Hoan thanh
    SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
    BEGIN TRY
        INSERT INTO dbo.DON_THUOC (MA_LICH_SU_Y_TE, GHI_CHU) VALUES (@Tmp2, N'Demo don chua hoan thanh');
        SET @Tmp5 = SCOPE_IDENTITY();
        SET @Fail += 1; PRINT N'FAIL N-52019: phat sinh don thuoc cho lich chua Hoan thanh van duoc';
        IF @Tmp5 IS NOT NULL DELETE FROM dbo.DON_THUOC WHERE MA_DON_THUOC = @Tmp5;
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52019 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52019: don thuoc lich chua Hoan thanh bi chan - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52019: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
    END CATCH;
    -- 52017: doi lien ket HOA_DON sang lich su khac
    SET @Id1 = (SELECT TOP (1) MA_HOA_DON FROM dbo.HOA_DON ORDER BY MA_HOA_DON);
    SET @Err = NULL; SET @ErrMsg = NULL;
    BEGIN TRY
        UPDATE dbo.HOA_DON SET MA_LICH_SU_Y_TE = @Tmp2 WHERE MA_HOA_DON = @Id1;
        SET @Fail += 1; PRINT N'FAIL N-52017: doi lien ket hoa don van duoc';
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52017 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52017: doi lien ket hoa don bi chan - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52017: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
    END CATCH;
    -- 52018: doi lien ket DON_THUOC sang lich su khac
    SET @Id1 = (SELECT TOP (1) MA_DON_THUOC FROM dbo.DON_THUOC ORDER BY MA_DON_THUOC);
    SET @Err = NULL; SET @ErrMsg = NULL;
    BEGIN TRY
        UPDATE dbo.DON_THUOC SET MA_LICH_SU_Y_TE = @Tmp2 WHERE MA_DON_THUOC = @Id1;
        SET @Fail += 1; PRINT N'FAIL N-52018: doi lien ket don thuoc van duoc';
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52018 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52018: doi lien ket don thuoc bi chan - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52018: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
    END CATCH;
    DELETE FROM dbo.LICH_SU_Y_TE WHERE MA_LICH_SU_Y_TE = @Tmp2;
END;

-- 51013 (DAC TA DA FIX - FAIL truoc fix): INSERT truc tiep vao khung gio da
--   qua voi NGAY_DAT dung truoc thoi diem kham phai bi chan 51013.
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bác sĩ' ORDER BY MA_TAI_KHOAN);
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Date2 = DATEADD(DAY, -7, CAST(GETDATE() AS DATE));
SET @Id5 = NULL; SET @Sl3 = NULL; SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (dbo.fn_ThuTrongTuan(@Date2), '20:00:00', '21:00:00', @Id1, N'Bác sĩ');
    SET @Id5 = SCOPE_IDENTITY();
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date2, '20:30:00', @Id5);
    SET @Sl3 = SCOPE_IDENTITY();
    IF @Sl3 IS NULL BEGIN SET @Fail += 1; PRINT N'FAIL N-51013 setup: thieu khung gio qua khu'; END;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL N-51013 setup (exception): ', @Err, N' - ', @ErrMsg);
END CATCH;
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id3, N'Bệnh nhân', @Sl3, CAST(@Date2 AS DATETIME), CAST(@Date2 AS DATETIME), N'Demo dat lui khung qua khu', N'Chờ xác nhận');
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-51013 (ky vong truoc fix cung FAIL): dat lui vao khung qua khu van duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51013 AND @Sl3 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51013: dat lui khung qua khu bi chan dung ma - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51013: ma loi ', @Err, N' (fixture=', ISNULL(@Sl3, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;
BEGIN TRY
    DELETE FROM dbo.LICH_HEN WHERE MA_KHUNG_GIO_HEN = @Sl3;
    DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl3;
    DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id5;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL N-51013 cleanup: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- HOC_VI bat buoc cho BAC_SI (DAC TA DA FIX - FAIL truoc fix): bac si khong
--   hoc vi phai bi chan boi CK_TK_PHAN_LOAI.
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    DELETE FROM dbo.TAI_KHOAN WHERE TEN_DANG_NHAP = N'demo_r2_nohocvi';
    INSERT INTO dbo.TAI_KHOAN (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, PHI_KHAM, MA_CHUYEN_KHOA)
    VALUES (N'demo_r2_nohocvi', N'x', N'Bác sĩ', N'Demo Khong Hoc Vi', N'Nam', N'x', 100000, (SELECT MIN(MA_CHUYEN_KHOA) FROM dbo.CHUYEN_KHOA));
    SET @Tmp5 = SCOPE_IDENTITY();
    SET @Fail += 1; PRINT N'FAIL N-HOCVI (ky vong truoc fix cung FAIL): bac si khong hoc vi van tao duoc';
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.TAI_KHOAN WHERE MA_TAI_KHOAN = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 547 AND @ErrMsg LIKE N'%CK_TK_PHAN_LOAI%' BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-HOCVI: bac si khong hoc vi bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-HOCVI: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- TEN_THUOC khong con UNIQUE (DAC TA DA FIX - FAIL truoc fix voi 2627):
--   them thuoc trung TEN_THUOC phai THANH CONG, roi xoa ngay.
SET @ValTxt = (SELECT TOP (1) TEN_THUOC FROM dbo.THUOC ORDER BY MA_THUOC);
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    INSERT INTO dbo.THUOC (TEN_THUOC, DON_VI_TINH, DON_GIA, SO_LUONG_TON)
    VALUES (@ValTxt, N'Viên', 1000, 1);
    SET @Tmp5 = SCOPE_IDENTITY();
    IF @Tmp5 IS NOT NULL BEGIN SET @Pass += 1; PRINT N'PASS P-TENTHUOC-dup: trung TEN_THUOC duoc phep (khong con UNIQUE)'; END
    ELSE BEGIN SET @Fail += 1; PRINT N'FAIL P-TENTHUOC-dup: trung TEN_THUOC khong tao duoc ma khong loi'; END;
    IF @Tmp5 IS NOT NULL DELETE FROM dbo.THUOC WHERE MA_THUOC = @Tmp5;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL P-TENTHUOC-dup (ky vong truoc fix cung FAIL): loi ', @Err, N' - ', @ErrMsg);
END CATCH;

-- 52044 (DAC TA DA FIX - FAIL truoc fix) + chuyen doi hop le sau khi xoa con tro:
--   doi LOAI_TAI_KHOAN cua bac si dang la nguoi giam sat bi chan 52044; xoa
--   con tro MA_BS_GIAM_SAT truoc thi chuyen doi thanh cong.
SET @Id9 = (SELECT MIN(MA_CHUYEN_KHOA) FROM dbo.CHUYEN_KHOA);
SET @Tmp1 = NULL; SET @Tmp2 = NULL; SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = NULL WHERE TEN_DANG_NHAP LIKE N'demo_r2_sup%';
    DELETE FROM dbo.TAI_KHOAN WHERE TEN_DANG_NHAP LIKE N'demo_r2_sup%';
    INSERT INTO dbo.TAI_KHOAN (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA)
    VALUES (N'demo_r2_supA', N'x', N'Bác sĩ', N'Demo Sup A', N'Nam', N'x', N'Thạc sĩ', 100000, @Id9);
    SET @Tmp1 = SCOPE_IDENTITY();
    INSERT INTO dbo.TAI_KHOAN (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA, MA_BS_GIAM_SAT)
    VALUES (N'demo_r2_supB', N'x', N'Bác sĩ', N'Demo Sup B', N'Nam', N'x', N'Thạc sĩ', 100000, @Id9, @Tmp1);
    SET @Tmp2 = SCOPE_IDENTITY();
    IF @Tmp1 IS NULL OR @Tmp2 IS NULL BEGIN SET @Fail += 2; PRINT N'FAIL Muc 6N-52044 setup: thieu fixture bac si giam sat'; END;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 2; PRINT CONCAT(N'FAIL Muc 6N-52044 setup (exception, keo theo 2 check): ', @Err, N' - ', @ErrMsg);
END CATCH;
IF @Tmp1 IS NOT NULL AND @Tmp2 IS NOT NULL
BEGIN
    SET @Err = NULL; SET @ErrMsg = NULL;
    BEGIN TRY
        UPDATE dbo.TAI_KHOAN
        SET LOAI_TAI_KHOAN = N'Bệnh nhân', NHOM_MAU = 'O+', HOC_VI = NULL, PHI_KHAM = NULL, MA_CHUYEN_KHOA = NULL, MA_BS_GIAM_SAT = NULL
        WHERE MA_TAI_KHOAN = @Tmp1;
        SET @Fail += 1; PRINT N'FAIL N-52044 (ky vong truoc fix cung FAIL): chuyen doi nguoi giam sat dang duoc tro toi van duoc';
        BEGIN TRY
            UPDATE dbo.TAI_KHOAN
            SET LOAI_TAI_KHOAN = N'Bác sĩ', NHOM_MAU = NULL, HOC_VI = N'Thạc sĩ', PHI_KHAM = 100000, MA_CHUYEN_KHOA = @Id9
            WHERE MA_TAI_KHOAN = @Tmp1;
        END TRY
        BEGIN CATCH
            PRINT CONCAT(N'  N-52044 cleanup: khong chuyen lai duoc ve bac si - ', ERROR_MESSAGE());
        END CATCH;
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52044 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52044: chuyen doi nguoi giam sat dang duoc tro toi bi chan dung ma - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52044: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
    END CATCH;
    -- P-52044-legit: xoa con tro giam sat truoc, chuyen doi phai thanh cong
    SET @Err = NULL; SET @ErrMsg = NULL;
    BEGIN TRY
        UPDATE dbo.TAI_KHOAN SET MA_BS_GIAM_SAT = NULL WHERE MA_TAI_KHOAN = @Tmp2;
        UPDATE dbo.TAI_KHOAN
        SET LOAI_TAI_KHOAN = N'Bệnh nhân', NHOM_MAU = 'O+', HOC_VI = NULL, PHI_KHAM = NULL, MA_CHUYEN_KHOA = NULL, MA_BS_GIAM_SAT = NULL
        WHERE MA_TAI_KHOAN = @Tmp1;
        IF EXISTS (SELECT 1 FROM dbo.TAI_KHOAN WHERE MA_TAI_KHOAN = @Tmp1 AND LOAI_TAI_KHOAN = N'Bệnh nhân')
        BEGIN SET @Pass += 1; PRINT N'PASS P-52044-legit: chuyen doi sau khi xoa con tro giam sat thanh cong'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL P-52044-legit: chuyen doi hop le khong thanh cong'; END;
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        SET @Fail += 1; PRINT CONCAT(N'FAIL P-52044-legit: loi ', @Err, N' - ', @ErrMsg);
    END CATCH;
END;
BEGIN TRY
    DELETE FROM dbo.TAI_KHOAN WHERE TEN_DANG_NHAP = N'demo_r2_supB';
    DELETE FROM dbo.TAI_KHOAN WHERE TEN_DANG_NHAP = N'demo_r2_supA';
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL Muc 6N-52044 cleanup: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- ----------------------------------------------------------------------------
-- 6S: Cac nhanh thu hai + positive control con lai
--   (51009 gio/UPDATE o 6B; 52030 partial/UPDATE-into/lien-ke o 6E; ton kho
--    UPDATE/nhieu-dong o 6D; chu trinh 3-node + 52041-admin o 6F.)
-- ----------------------------------------------------------------------------
PRINT N'--- 6S: Nhanh thu hai + kiem soat duong tinh ---';

-- 51004 (nhanh khung gio): doi MA_KHUNG_GIO_HEN cua lich Hoan thanh sang khung TRONG
--   (ch endpoint phai trong de filtered unique index khong chan truoc trigger)
SET @ApptDone = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Hoàn thành' ORDER BY MA_LICH_HEN);
SET @Sl7 = (SELECT TOP (1) k.MA_KHUNG_GIO_HEN FROM dbo.KHUNG_GIO_HEN k
            WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN h WHERE h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy')
            ORDER BY k.NGAY, k.GIO);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_HEN SET MA_KHUNG_GIO_HEN = @Sl7 WHERE MA_LICH_HEN = @ApptDone;
    SET @Fail += 1; PRINT N'FAIL N-51004-slot: doi khung gio lich Hoan thanh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51004 AND @ApptDone IS NOT NULL AND @Sl7 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51004-slot: doi khung gio lich da chot bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51004-slot: ma loi ', @Err, N' (fixture lich=', ISNULL(@ApptDone, -1), N' khung=', ISNULL(@Sl7, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- 51004 (nhanh trieu chung)
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_HEN SET TRIEU_CHUNG = N'Demo doi trieu chung lich hoan thanh' WHERE MA_LICH_HEN = @ApptDone;
    SET @Fail += 1; PRINT N'FAIL N-51004-symptom: doi trieu chung lich Hoan thanh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51004 AND @ApptDone IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51004-symptom: doi trieu chung lich da chot bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51004-symptom: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 51004 (nhanh ngay dat)
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.LICH_HEN SET NGAY_DAT = DATEADD(DAY, 1, NGAY_DAT), NGAY_CAP_NHAT = DATEADD(DAY, 2, NGAY_DAT) WHERE MA_LICH_HEN = @ApptDone;
    SET @Fail += 1; PRINT N'FAIL N-51004-date: doi NGAY_DAT lich Hoan thanh van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 51004 AND @ApptDone IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-51004-date: doi NGAY_DAT lich da chot bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-51004-date: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52051 (INSERT): chen dong thuoc voi DON_GIA_KHI_KE sai gia hien tai
SET @Id2 = (SELECT TOP (1) MA_DON_THUOC FROM dbo.DON_THUOC ORDER BY MA_DON_THUOC);
SET @Id1 = (SELECT TOP (1) MA_THUOC FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @Id2 ORDER BY SO_THU_TU);
SET @Val2 = (SELECT DON_GIA FROM dbo.THUOC WHERE MA_THUOC = @Id1);
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.CHI_TIET_DON_THUOC (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE)
    VALUES (@Id2, 95, @Id1, 1, N'Demo sai gia khi ke', 5, @Val2 + 1);
    SET @Fail += 1; PRINT N'FAIL N-52051-insert: chen dong thuoc sai don gia van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52051 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52051-insert: chen dong sai don gia bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52051-insert: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
END CATCH;

-- 52050 (INSERT): lap hoa don voi PHI_KHAM_KHI_LAP sai phi bac si tren lich su
--   cua lich Hoan thanh khong co hoa don (fixture tam tat trigger LICH_HEN,
--   bat lai ke ca o nhanh CATCH; don sach lich su + lich hen sau test).
SET @Sl7 = (SELECT TOP (1) k.MA_KHUNG_GIO_HEN FROM dbo.KHUNG_GIO_HEN k
            WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN h WHERE h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy')
            ORDER BY CASE WHEN CAST(k.NGAY AS DATETIME) + CAST(k.GIO AS DATETIME) < GETDATE() THEN 0 ELSE 1 END, k.NGAY DESC, k.GIO DESC);
SET @Dt1 = (SELECT CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl7);
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Tmp1 = NULL; SET @Tmp2 = NULL; SET @Err = NULL; SET @ErrMsg = NULL;
ALTER TABLE dbo.LICH_HEN DISABLE TRIGGER trg_LICH_HEN_KiemTraRangBuoc;
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id3, N'Bệnh nhân', @Sl7, DATEADD(DAY, -2, @Dt1), DATEADD(DAY, -2, @Dt1), N'Demo fixture hoa don insert', N'Hoàn thành');
    SET @Tmp1 = SCOPE_IDENTITY();
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
END CATCH;
ALTER TABLE dbo.LICH_HEN ENABLE TRIGGER trg_LICH_HEN_KiemTraRangBuoc;
IF @Err IS NOT NULL OR @Tmp1 IS NULL OR @Sl7 IS NULL
BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52050-insert setup: loi ', ISNULL(@Err, -1), N' - ', @ErrMsg); END
ELSE
BEGIN
    SET @Err = NULL; SET @ErrMsg = NULL;
    BEGIN TRY
        INSERT INTO dbo.LICH_SU_Y_TE (MA_LICH_HEN, DUONG_HUYET, CAN_NANG, THAN_NHIET, HUYET_AP, CHAN_DOAN)
        VALUES (@Tmp1, 5.0, 60.0, 36.80, '120/80', N'Demo lich su fixture hoa don');
        SET @Tmp2 = SCOPE_IDENTITY();
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        SET @Fail += 1; PRINT CONCAT(N'FAIL N-52050-insert setup-lichsu: ', @Err, N' - ', @ErrMsg);
    END CATCH;
    IF @Tmp2 IS NOT NULL
    BEGIN
        SET @Val1 = (SELECT bs.PHI_KHAM FROM dbo.LICH_HEN lh
                     JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
                     JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
                     JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI
                     WHERE lh.MA_LICH_HEN = @Tmp1);
        SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
        BEGIN TRY
            INSERT INTO dbo.HOA_DON (MA_LICH_SU_Y_TE, PHUONG_THUC_TT, TRANG_THAI_TT, PHI_KHAM_KHI_LAP)
            VALUES (@Tmp2, N'Tiền mặt', N'Chưa thanh toán', @Val1 + 1);
            SET @Tmp5 = SCOPE_IDENTITY();
            SET @Fail += 1; PRINT N'FAIL N-52050-insert: lap hoa don sai phi kham van duoc';
            IF @Tmp5 IS NOT NULL DELETE FROM dbo.HOA_DON WHERE MA_HOA_DON = @Tmp5;
        END TRY
        BEGIN CATCH
            SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
            IF @Err = 52050 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS N-52050-insert: lap hoa don sai phi kham bi chan - ', @ErrMsg); END
            ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL N-52050-insert: ma loi ', @Err, N' khong dung - ', @ErrMsg); END;
        END CATCH;
        DELETE FROM dbo.LICH_SU_Y_TE WHERE MA_LICH_SU_Y_TE = @Tmp2;
    END;
    DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp1;
END;

-- P-rebook: dat lai khung gio chi con lich DA HUY (tuong lai) phai THANH CONG
SET @Id6 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN t WHERE LOAI_TAI_KHOAN = N'Bác sĩ'
            AND NOT EXISTS (SELECT 1 FROM dbo.LICH_LAM_VIEC l WHERE l.MA_BAC_SI = t.MA_TAI_KHOAN AND l.THU_TRONG_TUAN = 1)
            ORDER BY MA_TAI_KHOAN);
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Id4 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' AND MA_TAI_KHOAN > @Id3 ORDER BY MA_TAI_KHOAN);
SET @Date1 = (SELECT TOP (1) d FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12), (13), (14)) v(n)
              CROSS JOIN (SELECT CAST(GETDATE() AS DATE) AS homnay) h
              CROSS APPLY (SELECT DATEADD(DAY, v.n, h.homnay) AS d) x
              WHERE dbo.fn_ThuTrongTuan(x.d) = 1 AND x.d >= DATEADD(DAY, 7, h.homnay) ORDER BY v.n);
SET @Id5 = NULL; SET @Sl7 = NULL; SET @Tmp1 = NULL; SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN)
    VALUES (1, '18:00:00', '21:00:00', @Id6, N'Bác sĩ');
    SET @Id5 = SCOPE_IDENTITY();
    INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES (@Date1, '18:00:00', @Id5);
    SET @Sl7 = SCOPE_IDENTITY();
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id3, N'Bệnh nhân', @Sl7, GETDATE(), GETDATE(), N'Demo rebook lan dau', N'Chờ xác nhận');
    SET @Tmp1 = SCOPE_IDENTITY();
    UPDATE dbo.LICH_HEN SET TRANG_THAI = N'Đã hủy' WHERE MA_LICH_HEN = @Tmp1;
    IF @Sl7 IS NULL OR @Tmp1 IS NULL BEGIN SET @Fail += 1; PRINT N'FAIL P-rebook setup: thieu fixture'; END;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL P-rebook setup (exception): ', @Err, N' - ', @ErrMsg);
END CATCH;
SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN WHERE MA_KHUNG_GIO_HEN = @Sl7 AND TRANG_THAI = N'Đã hủy')
    BEGIN SET @Fail += 1; PRINT N'FAIL P-rebook: khong co lich da huy tren khung fixture de dat lai'; END
    ELSE
    BEGIN
        INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
        VALUES (@Id4, N'Bệnh nhân', @Sl7, GETDATE(), GETDATE(), N'Demo dat lai khung da huy', N'Chờ xác nhận');
        SET @Tmp5 = SCOPE_IDENTITY();
        IF @Tmp5 IS NOT NULL BEGIN SET @Pass += 1; PRINT N'PASS P-rebook: dat lai khung chi con lich da huy thanh cong'; END
        ELSE BEGIN SET @Fail += 1; PRINT N'FAIL P-rebook: dat lai khong tao duoc ma khong loi'; END;
    END;
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    SET @Fail += 1; PRINT CONCAT(N'FAIL P-rebook: dat lai bi chan loi ', @Err, N' - ', @ErrMsg);
END CATCH;
BEGIN TRY
    DELETE FROM dbo.LICH_HEN WHERE MA_KHUNG_GIO_HEN = @Sl7;
    DELETE FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl7;
    DELETE FROM dbo.LICH_LAM_VIEC WHERE MA_LICH_LAM_VIEC = @Id5;
END TRY
BEGIN CATCH
    SET @Fail += 1; PRINT CONCAT(N'FAIL P-rebook cleanup: ', ERROR_NUMBER(), N' - ', ERROR_MESSAGE());
END CATCH;

-- ============================================================================
-- MUC 7: REGRESSION - assert MA LOI CHINH XAC; fixture NULL/thieu tinh FAIL
--   (khong bao gio PASS tren "bat ky loi nao"). 7d dung fixture lich Hoan
--   thanh khong co lich su/danh gia tao bang DISABLE trigger ngan (bat lai ke
--   ca o nhanh CATCH) thay vi Them/Sua tren khung tuong lai - cach cu do se
--   va cham guard 50067 cua dac ta da fix.
-- ============================================================================
PRINT N'=== MUC 7: Regression tests (ma loi chinh xac) ===';

-- 7a1: doi PHI_KHAM cua bac si, sau do chi sua TRANG_THAI_TT cua HOA_DON phai THANH CONG
SET @Id1 = (SELECT TOP (1) MA_HOA_DON FROM dbo.HOA_DON ORDER BY MA_HOA_DON);
SET @ValTxt = (SELECT TRANG_THAI_TT FROM dbo.HOA_DON WHERE MA_HOA_DON = @Id1);
SET @Id2 = (SELECT llv.MA_BAC_SI FROM dbo.HOA_DON hd
            JOIN dbo.LICH_SU_Y_TE ls ON ls.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
            JOIN dbo.LICH_HEN lh ON lh.MA_LICH_HEN = ls.MA_LICH_HEN
            JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
            JOIN dbo.LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
            WHERE hd.MA_HOA_DON = @Id1);
SET @Val1 = (SELECT PHI_KHAM FROM dbo.TAI_KHOAN WHERE MA_TAI_KHOAN = @Id2);
IF @Id1 IS NULL OR @Id2 IS NULL OR @Val1 IS NULL OR @ValTxt IS NULL
BEGIN SET @Fail += 1; PRINT N'FAIL R-7a1: thieu fixture hoa don/bac si/phi (tinh FAIL)'; END
ELSE
BEGIN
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
        SET @Fail += 1; PRINT CONCAT(N'FAIL R-7a1: loi ', @Err, N' - ', @ErrMsg);
    END CATCH;
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'R-7a1: da ROLLBACK (phi kham + trang thai duoc khoi phuc).';
END;

-- 7a2: doi DON_GIA cua thuoc, sau do chi sua SO_LUONG cua chi tiet don phai THANH CONG
SET @Id2 = (SELECT TOP (1) MA_DON_THUOC FROM dbo.DON_THUOC ORDER BY MA_DON_THUOC);
SELECT TOP (1) @Id1 = MA_THUOC, @Id3 = SO_THU_TU, @Cnt = SO_LUONG
FROM dbo.CHI_TIET_DON_THUOC WHERE MA_DON_THUOC = @Id2 ORDER BY SO_THU_TU;
SET @Val1 = (SELECT DON_GIA FROM dbo.THUOC WHERE MA_THUOC = @Id1);
IF @Id2 IS NULL OR @Id1 IS NULL OR @Id3 IS NULL OR @Cnt IS NULL OR @Val1 IS NULL
BEGIN SET @Fail += 1; PRINT N'FAIL R-7a2: thieu fixture don thuoc/dong thuoc (tinh FAIL)'; END
ELSE
BEGIN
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
        SET @Fail += 1; PRINT CONCAT(N'FAIL R-7a2: loi ', @Err, N' - ', @ErrMsg);
    END CATCH;
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'R-7a2: da ROLLBACK (don gia + so luong duoc khoi phuc).';
END;

-- 7b: INSERT truc tiep LICH_HEN voi TRANG_THAI = Hoan thanh phai BI CHAN dung 51012
SET @Sl1 = (SELECT TOP (1) MA_KHUNG_GIO_HEN FROM dbo.v_KhungGioHen WHERE TRANG_THAI_KHUNG_GIO = N'Trống' AND CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) >= GETDATE() ORDER BY NGAY, GIO);
SET @Id1 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
IF @Sl1 IS NULL OR @Id1 IS NULL
BEGIN SET @Fail += 1; PRINT N'FAIL R-7b: thieu fixture khung gio trong tuong lai/benh nhan (tinh FAIL)'; END
ELSE
BEGIN
    SET @Err = NULL; SET @ErrMsg = NULL; SET @Tmp5 = NULL;
    BEGIN TRY
        INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
        VALUES (@Id1, N'Bệnh nhân', @Sl1, GETDATE(), GETDATE(), N'Demo regression insert hoan thanh', N'Hoàn thành');
        SET @Tmp5 = SCOPE_IDENTITY();
        SET @Fail += 1; PRINT CONCAT(N'FAIL R-7b: INSERT Hoan thanh truc tiep van duoc, ma lich = ', ISNULL(@Tmp5, -1));
        IF @Tmp5 IS NOT NULL DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp5;
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 51012 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7b: INSERT Hoan thanh truc tiep bi chan dung 51012 - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7b: ma loi ', @Err, N' khong dung (ky vong 51012) - ', @ErrMsg); END;
    END CATCH;
END;

-- 7c: UPDATE LICH_HEN set NGAY_DAT sau thoi diem kham phai BI CHAN dung 51005
SET @Tmp1 = (SELECT TOP (1) MA_LICH_HEN FROM dbo.LICH_HEN WHERE TRANG_THAI = N'Đã xác nhận' ORDER BY MA_LICH_HEN);
SET @Dt1 = (SELECT NGAY_DAT FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp1);
SET @Dt2 = (SELECT NGAY_CAP_NHAT FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp1);
SET @Dt3 = (SELECT CAST(k.NGAY AS DATETIME) + CAST(k.GIO AS DATETIME) FROM dbo.LICH_HEN lh
            JOIN dbo.KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN WHERE lh.MA_LICH_HEN = @Tmp1);
IF @Tmp1 IS NULL OR @Dt1 IS NULL OR @Dt2 IS NULL OR @Dt3 IS NULL
BEGIN SET @Fail += 1; PRINT N'FAIL R-7c: thieu fixture lich Da xac nhan (tinh FAIL)'; END
ELSE
BEGIN
    SET @Err = NULL; SET @ErrMsg = NULL;
    BEGIN TRY
        UPDATE dbo.LICH_HEN SET NGAY_DAT = DATEADD(DAY, 1, @Dt3), NGAY_CAP_NHAT = DATEADD(DAY, 1, @Dt3) WHERE MA_LICH_HEN = @Tmp1;
        SET @Fail += 1; PRINT N'FAIL R-7c: doi NGAY_DAT sau thoi diem kham van duoc';
        UPDATE dbo.LICH_HEN SET NGAY_DAT = @Dt1, NGAY_CAP_NHAT = @Dt2 WHERE MA_LICH_HEN = @Tmp1;
        PRINT N'R-7c: da khoi phuc NGAY_DAT/NGAY_CAP_NHAT goc.';
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 51005 BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7c: doi NGAY_DAT sau thoi diem kham bi chan dung 51005 - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7c: ma loi ', @Err, N' khong dung (ky vong 51005) - ', @ErrMsg); END;
    END CATCH;
END;

-- 7d: fixture lich Hoan thanh CHUA co lich su/danh gia (DISABLE trigger ngan,
--   bat lai ke ca o nhanh CATCH) - dung cho ca 7d1 (52015) va 7d2 (52016).
SET @Sl7 = (SELECT TOP (1) k.MA_KHUNG_GIO_HEN FROM dbo.KHUNG_GIO_HEN k
            WHERE NOT EXISTS (SELECT 1 FROM dbo.LICH_HEN h WHERE h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy')
            ORDER BY CASE WHEN CAST(k.NGAY AS DATETIME) + CAST(k.GIO AS DATETIME) < GETDATE() THEN 0 ELSE 1 END, k.NGAY DESC, k.GIO DESC);
SET @Dt1 = (SELECT CAST(NGAY AS DATETIME) + CAST(GIO AS DATETIME) FROM dbo.KHUNG_GIO_HEN WHERE MA_KHUNG_GIO_HEN = @Sl7);
SET @Id3 = (SELECT TOP (1) MA_TAI_KHOAN FROM dbo.TAI_KHOAN WHERE LOAI_TAI_KHOAN = N'Bệnh nhân' ORDER BY MA_TAI_KHOAN);
SET @Tmp3 = NULL; SET @Err = NULL; SET @ErrMsg = NULL;
ALTER TABLE dbo.LICH_HEN DISABLE TRIGGER trg_LICH_HEN_KiemTraRangBuoc;
BEGIN TRY
    INSERT INTO dbo.LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, NGAY_CAP_NHAT, TRIEU_CHUNG, TRANG_THAI)
    VALUES (@Id3, N'Bệnh nhân', @Sl7, DATEADD(DAY, -1, @Dt1), DATEADD(DAY, -1, @Dt1), N'Demo fixture 7d completed', N'Hoàn thành');
    SET @Tmp3 = SCOPE_IDENTITY();
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
END CATCH;
ALTER TABLE dbo.LICH_HEN ENABLE TRIGGER trg_LICH_HEN_KiemTraRangBuoc;
IF @Err IS NOT NULL OR @Tmp3 IS NULL OR @Sl7 IS NULL
BEGIN
    SET @Fail += 2;
    PRINT CONCAT(N'FAIL Muc 7d setup (keo theo 7d1/7d2): loi ', ISNULL(@Err, -1), N' - ', @ErrMsg);
END
ELSE
BEGIN
    -- 7d1: re-point LICH_SU_Y_TE sang lich Hoan thanh khac phai bi chan dung 52015
    SET @Id1 = (SELECT TOP (1) MA_LICH_SU_Y_TE FROM dbo.LICH_SU_Y_TE ORDER BY MA_LICH_SU_Y_TE);
    SET @Err = NULL; SET @ErrMsg = NULL;
    BEGIN TRY
        UPDATE dbo.LICH_SU_Y_TE SET MA_LICH_HEN = @Tmp3 WHERE MA_LICH_SU_Y_TE = @Id1;
        SET @Fail += 1; PRINT N'FAIL R-7d1: re-point LICH_SU_Y_TE sang lich Hoan thanh khac van duoc';
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52015 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7d1: re-point LICH_SU_Y_TE bi chan dung 52015 - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7d1: ma loi ', @Err, N' khong dung (ky vong 52015) - ', @ErrMsg); END;
    END CATCH;
    -- 7d2: re-point DANH_GIA sang lich Hoan thanh khac phai bi chan dung 52016
    SET @Id1 = (SELECT TOP (1) MA_DANH_GIA FROM dbo.DANH_GIA ORDER BY MA_DANH_GIA);
    SET @Err = NULL; SET @ErrMsg = NULL;
    BEGIN TRY
        UPDATE dbo.DANH_GIA SET MA_LICH_HEN = @Tmp3 WHERE MA_DANH_GIA = @Id1;
        SET @Fail += 1; PRINT N'FAIL R-7d2: re-point DANH_GIA sang lich Hoan thanh khac van duoc';
    END TRY
    BEGIN CATCH
        SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
        IF @Err = 52016 AND @Id1 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7d2: re-point DANH_GIA bi chan dung 52016 - ', @ErrMsg); END
        ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7d2: ma loi ', @Err, N' khong dung (ky vong 52016) - ', @ErrMsg); END;
    END CATCH;
    DELETE FROM dbo.LICH_HEN WHERE MA_LICH_HEN = @Tmp3;
    PRINT N'R-7d: da xoa fixture lich Hoan thanh dung de test re-point.';
END;

-- 7e: chi sua chinh gia tri snapshot thanh gia sai phai VAN BI CHAN (52050/52051)
PRINT N'--- R-7e: Snapshot sai van bi chan (52050/52051) ---';
SET @Err = NULL; SET @ErrMsg = NULL;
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
SET @Err = NULL; SET @ErrMsg = NULL;
BEGIN TRY
    UPDATE dbo.CHI_TIET_DON_THUOC SET DON_GIA_KHI_KE = DON_GIA_KHI_KE + 1
    WHERE MA_DON_THUOC = @Id2 AND SO_THU_TU = @Id3;
    SET @Fail += 1; PRINT N'FAIL R-7e-52051: sua DON_GIA_KHI_KE sai van duoc';
END TRY
BEGIN CATCH
    SET @Err = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @Err = 52051 AND @Id3 IS NOT NULL BEGIN SET @Pass += 1; PRINT CONCAT(N'PASS R-7e-52051: snapshot don gia sai bi chan - ', @ErrMsg); END
    ELSE BEGIN SET @Fail += 1; PRINT CONCAT(N'FAIL R-7e-52051: ma loi ', @Err, N' (fixture=', ISNULL(@Id3, -1), N') khong dung - ', @ErrMsg); END;
END CATCH;

-- ============================================================================
-- KET THUC: machine gate (FAIL hoac SKIP deu lam THROW 59999)
--   Tren BTL_merged.sql TRUOC fix, dung 6 check sau FAIL co chu dich (da ghi
--   nhan FAIL o tung muc): N-50067, N-51013, N-52044, N-53108, N-HOCVI,
--   P-TENTHUOC-dup. Sau khi merge ban fix SQL, toan bo phai PASS.
-- ============================================================================
SET @ValTxt = CONCAT(N'DEMO RESULT: ', @Pass, N' PASS, ', @Fail, N' FAIL, ', @Skip, N' SKIP');
PRINT @ValTxt;
IF @Fail > 0 OR @Skip > 0 THROW 59999, @ValTxt, 1;
PRINT N'DEMO GATE: OK - tat ca check PASS.';
