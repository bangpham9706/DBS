-- ============================================================================
-- BTL2 - MUC 2.3.2: THU TUC THONG KE PHUC VU DASHBOARD
--   Yeu cau: co tham so tieu chi thong ke; dung aggregate, GROUP BY, HAVING;
--   truy van tu 2 bang tro len. Thu tuc tra 2 tap ket qua (2 result sets):
--     RS1 - Theo CHUYEN KHOA: so bac si, so lich hen, so lich hoan thanh,
--           ti le hoan thanh, so benh nhan, hoa don da thanh toan,
--           tong thanh toan, tong thanh toan da thu, tong tien thuoc, diem sao TB.
--           GROUP BY chuyen khoa + HAVING theo @SoLichHenToiThieu /
--           @DoanhThuToiThieu (tham so cung la tieu chi HAVING).
--     RS2 - Theo THANG cua ngay kham (KHUNG_GIO_HEN.NGAY): so lich, hoan thanh,
--           ti le hoan thanh, doanh thu da thu, diem sao TB. GROUP BY nam/thang
--           + HAVING theo @SoLichHenToiThieu.
--   Tham so: @TuNgay/@DenNgay (ngay kham), @MaChuyenKhoa,
--            @SoLichHenToiThieu (HAVING, mac dinh 0), @DoanhThuToiThieu (HAVING).
--
-- DEPENDENCIES / THU TU CHAY:
--   1) BTL.sql  2) btl2_lich_hen_2.1_2.2.sql  3) file nay.
--   RS1/RS2 dung VIEW v_HoaDon, v_DonThuoc (tu file muc 2.1/2.2) de lay
--   TONG_THANH_TOAN / TONG_TIEN_THUOC da tinh san; khong phu thuoc file
--   2.2.2 (migration cot luu) - neu da chay 2.2.2 thi gia tri cot luu khop
--   VIEW nhung thu tuc nay van doc VIEW de doi chieu doc lap.
--   Thu tuc chi doc (SELECT), khong sua du lieu.
--
-- *** GIA DINH TEN SCHEMA (QUAN TRONG KHI MERGE Voi nhanh sua schema):
--   Khoa vao dung ten hien tai tren nhanh main:
--     CHUYEN_KHOA(MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA)
--     TAI_KHOAN(MA_TAI_KHOAN, LOAI_TAI_KHOAN, MA_CHUYEN_KHOA) -- bac si (8C)
--     LICH_LAM_VIEC(MA_LICH_LAM_VIEC, MA_BAC_SI)
--     KHUNG_GIO_HEN(MA_KHUNG_GIO_HEN, NGAY, GIO, MA_LICH_LAM_VIEC)
--     LICH_HEN(MA_LICH_HEN, MA_BENH_NHAN, MA_KHUNG_GIO_HEN, TRANG_THAI)
--     LICH_SU_Y_TE(MA_LICH_SU_Y_TE, MA_LICH_HEN)            -- 1:1
--     DANH_GIA(MA_LICH_HEN, SO_SAO)                          -- 1:1
--     VIEW v_HoaDon(MA_LICH_SU_Y_TE, TRANG_THAI_TT, TONG_THANH_TOAN)
--     VIEW v_DonThuoc(MA_LICH_SU_Y_TE, TONG_TIEN_THUOC)
--   Trang thai lich hen: 'Hoan thanh' (co dau: 'Hoàn thành');
--   trang thai thanh toan: 'Da thanh toan' (co dau: 'Đã thanh toán').
--   Chuoi JOIN la 1:1 tu LICH_HEN xuong LICH_SU_Y_TE/HOA_DON/DON_THUOC/DANH_GIA
--   (unique constraints) nen COUNT/SUM khong bi phinh do fan-out cua
--   CHI_TIET_DON_THUOC - chi tiet thuoc chi vao qua VIEW da SUM san.
--   Neu nhanh schema doi ten bang/cot/view hoac bo mo hinh STI (8C+8D) thi phai sua lai JOIN.
--
-- GHI CHU: RS1 LEFT JOIN tu CHUYEN_KHOA nen chuyen khoa chua co lich hen van
--   hien (so = 0) khi khong co loc ngay; khi co @TuNgay/@DenNgay, chuyen khoa
--   khong co lich trong khoang se bi loc boi dieu kien ngay (dung y nghia
--   thong ke theo ky).
-- NGU NGHIA CAC CHI SO (quan trong khi doc bao cao):
--   * TiLeHoanThanhPhanTram: mau so la TONG SO lich hen trong nhom, BAO GOM
--     ca lich 'Da huy' (COUNT(lh.MA_LICH_HEN)); tu so chi dem 'Hoan thanh'.
--     Vi vay ti le nay giam khi co lich huy, khong phai ti le tren lich con
--     hieu luc.
--   * HAVING doanh thu (@DoanhThuToiThieu) dung TONG THANH TOAN DA LAP
--     (billed): SUM(v_HoaDon.TONG_THANH_TOAN) tren moi hoa don trong nhom,
--     ke ca chua thanh toan/hoan tien; khong phai TongThanhToanDaThu (chi
--     hoa don 'Da thanh toan').
--   * SoBacSi khi co loc ngay (@TuNgay/@DenNgay): la so bac si HOAT DONG
--     trong ky (co khung gio/ca trong khoang loc sau khi ap dieu kien ngay),
--     khong phai tong so bac si cua chuyen khoa; khi khong loc ngay no la
--     tong so bac si cua chuyen khoa.
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ThongKe_Dashboard
    @TuNgay             DATE           = NULL,
    @DenNgay            DATE           = NULL,
    @MaChuyenKhoa       INT            = NULL,
    @SoLichHenToiThieu  INT            = 0,
    @DoanhThuToiThieu   DECIMAL(12, 2) = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    IF @TuNgay IS NOT NULL AND @DenNgay IS NOT NULL AND @TuNgay > @DenNgay
        THROW 53201, N'Ngay tu phai nho hon hoac bang ngay den.', 1;
    IF @SoLichHenToiThieu IS NULL SET @SoLichHenToiThieu = 0;
    IF @DoanhThuToiThieu IS NULL SET @DoanhThuToiThieu = 0;
    IF @SoLichHenToiThieu < 0
    BEGIN
        SET @Msg = CONCAT(N'So lich hen toi thieu khong duoc am (nhan duoc ', @SoLichHenToiThieu, N').');
        THROW 53202, @Msg, 1;
    END
    IF @DoanhThuToiThieu < 0
    BEGIN
        SET @Msg = CONCAT(N'Doanh thu toi thieu khong duoc am (nhan duoc ', @DoanhThuToiThieu, N').');
        THROW 53203, @Msg, 1;
    END

    -- | RS1: Thong ke theo chuyen khoa |
    SELECT
        ck.MA_CHUYEN_KHOA,
        ck.TEN_CHUYEN_KHOA,
        COUNT(DISTINCT bs.MA_TAI_KHOAN) AS SoBacSi,
        COUNT(lh.MA_LICH_HEN) AS SoLichHen,
        SUM(CASE WHEN lh.TRANG_THAI = N'Hoàn thành' THEN 1 ELSE 0 END) AS SoLichHoanThanh,
        CASE WHEN COUNT(lh.MA_LICH_HEN) = 0 THEN CAST(0 AS DECIMAL(5, 2))
             ELSE CAST(100.0 * SUM(CASE WHEN lh.TRANG_THAI = N'Hoàn thành' THEN 1 ELSE 0 END)
                       / COUNT(lh.MA_LICH_HEN) AS DECIMAL(5, 2)) END AS TiLeHoanThanhPhanTram,
        COUNT(DISTINCT lh.MA_BENH_NHAN) AS SoBenhNhan,
        SUM(CASE WHEN vh.TRANG_THAI_TT = N'Đã thanh toán' THEN 1 ELSE 0 END) AS SoHoaDonDaThanhToan,
        ISNULL(SUM(isnull(vh.TONG_THANH_TOAN, 0)), 0) AS TongThanhToan,
        ISNULL(SUM(CASE WHEN vh.TRANG_THAI_TT = N'Đã thanh toán' THEN vh.TONG_THANH_TOAN ELSE 0 END), 0) AS TongThanhToanDaThu,
        ISNULL(SUM(isnull(vd.TONG_TIEN_THUOC, 0)), 0) AS TongTienThuoc,
        CAST(AVG(CAST(dg.SO_SAO AS DECIMAL(5, 2))) AS DECIMAL(5, 2)) AS DiemSaoTrungBinh
    FROM dbo.CHUYEN_KHOA ck
    LEFT JOIN dbo.TAI_KHOAN bs
        ON bs.MA_CHUYEN_KHOA = ck.MA_CHUYEN_KHOA
       AND bs.LOAI_TAI_KHOAN = N'Bác sĩ'
    LEFT JOIN dbo.LICH_LAM_VIEC llv
        ON llv.MA_BAC_SI = bs.MA_TAI_KHOAN
    LEFT JOIN dbo.KHUNG_GIO_HEN kgh
        ON kgh.MA_LICH_LAM_VIEC = llv.MA_LICH_LAM_VIEC
    LEFT JOIN dbo.LICH_HEN lh
        ON lh.MA_KHUNG_GIO_HEN = kgh.MA_KHUNG_GIO_HEN
    LEFT JOIN dbo.LICH_SU_Y_TE lsyt
        ON lsyt.MA_LICH_HEN = lh.MA_LICH_HEN
    LEFT JOIN dbo.v_HoaDon vh
        ON vh.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.v_DonThuoc vd
        ON vd.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.DANH_GIA dg
        ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
    WHERE (@MaChuyenKhoa IS NULL OR ck.MA_CHUYEN_KHOA = @MaChuyenKhoa)
      AND (@TuNgay IS NULL OR kgh.NGAY >= @TuNgay)
      AND (@DenNgay IS NULL OR kgh.NGAY <= @DenNgay)
    GROUP BY ck.MA_CHUYEN_KHOA, ck.TEN_CHUYEN_KHOA
    HAVING COUNT(lh.MA_LICH_HEN) >= @SoLichHenToiThieu
       AND ISNULL(SUM(isnull(vh.TONG_THANH_TOAN, 0)), 0) >= @DoanhThuToiThieu
    ORDER BY TongThanhToanDaThu DESC, ck.TEN_CHUYEN_KHOA ASC;

    -- | RS2: Xu huong theo thang (ngay kham) |
    SELECT
        YEAR(kgh.NGAY) AS Nam,
        MONTH(kgh.NGAY) AS Thang,
        COUNT(lh.MA_LICH_HEN) AS SoLichHen,
        SUM(CASE WHEN lh.TRANG_THAI = N'Hoàn thành' THEN 1 ELSE 0 END) AS SoLichHoanThanh,
        CASE WHEN COUNT(lh.MA_LICH_HEN) = 0 THEN CAST(0 AS DECIMAL(5, 2))
             ELSE CAST(100.0 * SUM(CASE WHEN lh.TRANG_THAI = N'Hoàn thành' THEN 1 ELSE 0 END)
                       / COUNT(lh.MA_LICH_HEN) AS DECIMAL(5, 2)) END AS TiLeHoanThanhPhanTram,
        ISNULL(SUM(CASE WHEN vh.TRANG_THAI_TT = N'Đã thanh toán' THEN vh.TONG_THANH_TOAN ELSE 0 END), 0) AS TongThanhToanDaThu,
        ISNULL(SUM(isnull(vh.TONG_THANH_TOAN, 0)), 0) AS TongThanhToan,
        CAST(AVG(CAST(dg.SO_SAO AS DECIMAL(5, 2))) AS DECIMAL(5, 2)) AS DiemSaoTrungBinh
    FROM dbo.LICH_HEN lh
    JOIN dbo.KHUNG_GIO_HEN kgh
        ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC llv
        ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC
    JOIN dbo.TAI_KHOAN bs
        ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI
       AND bs.LOAI_TAI_KHOAN = N'Bác sĩ'
    LEFT JOIN dbo.LICH_SU_Y_TE lsyt
        ON lsyt.MA_LICH_HEN = lh.MA_LICH_HEN
    LEFT JOIN dbo.v_HoaDon vh
        ON vh.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.v_DonThuoc vd
        ON vd.MA_LICH_SU_Y_TE = lsyt.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.DANH_GIA dg
        ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
    WHERE (@MaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @MaChuyenKhoa)
      AND (@TuNgay IS NULL OR kgh.NGAY >= @TuNgay)
      AND (@DenNgay IS NULL OR kgh.NGAY <= @DenNgay)
    GROUP BY YEAR(kgh.NGAY), MONTH(kgh.NGAY)
    HAVING COUNT(lh.MA_LICH_HEN) >= @SoLichHenToiThieu
    ORDER BY Nam ASC, Thang ASC;
END
GO
