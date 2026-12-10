-- ============================================================================
-- BTL2 - MUC 2.3.1: THU TUC TIM KIEM / LOC NANG CAO TREN BANG LICH_HEN
--   (bang LICH_HEN la bang duoc chon cho muc 2.1 - sp_LichHen_Them/Sua/Xoa)
--
-- Thu tuc: dbo.sp_LichHen_TimKiemNangCao
--   * Nhieu tieu chi loc tu LICH_HEN (ma lich hen, ma benh nhan, trang thai,
--     khoang ngay kham, tu khoa trieu chung) VA tu cac bang lien quan:
--       - benh nhan:  TAI_KHOAN (HO_TEN, NHOM_MAU)        [bang khac]
--       - bac si:     KHUNG_GIO_HEN -> LICH_LAM_VIEC -> TAI_KHOAN (HO_TEN)
--       - chuyen khoa: bac si -> CHUYEN_KHOA (MA/TEN)     [bang khac]
--       - danh gia:   DANH_GIA (SO_SAO trong khoang)      [bang khac]
--   * Tham so sap xep (@SapXep) theo whitelist, khong dung dynamic SQL
--     (tranh SQL injection qua ten cot sap xep).
--   * Phan trang (@Trang, @KichThuocTrang) kem TongBanGhi (tong so dong
--     khop tieu chi, tinh bang COUNT(*) OVER() truoc khi OFFSET/FETCH).
--   * Tham so NULL = bo qua tieu chi do. Thieu validate -> THROW ma loi rieng
--     531xx (khong trung voi 500xx cua muc 2.1 / 510xx,520xx cua trigger cu).
--
-- DEPENDENCIES / THU TU CHAY:
--   1) BTL.sql  2) btl2_lich_hen_2.1_2.2.sql  3) file nay.
--   Thu tuc chi doc (SELECT), khong sua du lieu, khong phu thuoc cac file
--   2.2.2 / 2.3.2 / 2.4.
--
-- *** GIA DINH TEN SCHEMA (QUAN TRONG KHI MERGE Voi nhanh sua schema):
--   Khoa vao dung ten hien tai tren nhanh main:
--     LICH_HEN(MA_LICH_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, MA_BENH_NHAN,
--              MA_KHUNG_GIO_HEN)
--     KHUNG_GIO_HEN(MA_KHUNG_GIO_HEN, NGAY, GIO, MA_LICH_LAM_VIEC)
--     LICH_LAM_VIEC(MA_LICH_LAM_VIEC, MA_BAC_SI)
--     TAI_KHOAN la bang vat ly duy nhat cho ca benh nhan lan bac si
--       (Single Table Inheritance, LOAI_TAI_KHOAN = N'Benh nhan'/'Bac si'),
--       bac si co MA_CHUYEN_KHOA ngay tren TAI_KHOAN; VIEW BENH_NHAN/BAC_SI
--       chi la view loc theo loai (khong dung trong thu tuc nay).
--     CHUYEN_KHOA(MA_CHUYEN_KHOA, TEN_CHUYEN_KHOA)
--     DANH_GIA(MA_LICH_HEN, SO_SAO)  -- 1:1 voi LICH_HEN (UQ_DG_LICH_HEN)
--   Trang thai hop le: N'Cho xac nhan', N'Da xac nhan', N'Hoan thanh', N'Da huy'
--     (viet co dau trong code: 'Chờ xác nhận'... - xem CK_LH_TRANGTHAI).
--   Neu nhanh schema doi ten bang/cot, doi mo hinh TAI_KHOAN, hoac doi gia tri
--     trang thai thi phai sua lai cac JOIN/whitelist duoi day truoc khi merge.
--
-- GHI CHU: @TuKhoaTrieuChung/@HoTen* dung LIKE '%tu khoa%' (tim chua chuoi);
--   ky tu % va _ do nguoi dung nhap vao duoc coi la wildcard (khong escape) -
--   chap nhan duoc cho demo 2.3.1, khong dung cho input khong tin cay.
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

CREATE OR ALTER PROCEDURE dbo.sp_LichHen_TimKiemNangCao
    @MaLichHen        INT            = NULL,
    @MaBenhNhan       INT            = NULL,
    @HoTenBenhNhan    NVARCHAR(100)  = NULL,
    @MaBacSi          INT            = NULL,
    @HoTenBacSi       NVARCHAR(100)  = NULL,
    @MaChuyenKhoa     INT            = NULL,
    @TrangThai        NVARCHAR(30)   = NULL,
    @NgayKhamTu       DATE           = NULL,
    @NgayKhamDen      DATE           = NULL,
    @TuKhoaTrieuChung NVARCHAR(500)  = NULL,
    @SoSaoTu          INT            = NULL,
    @SoSaoDen         INT            = NULL,
    @SapXep           NVARCHAR(30)   = N'NgayKhamDesc',
    @Trang            INT            = 1,
    @KichThuocTrang   INT            = 20
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    -- | Xoa khoang trang thua; chuoi rong coi nhu khong loc |
    SET @HoTenBenhNhan    = NULLIF(LTRIM(RTRIM(@HoTenBenhNhan)), N'');
    SET @HoTenBacSi       = NULLIF(LTRIM(RTRIM(@HoTenBacSi)), N'');
    SET @TuKhoaTrieuChung = NULLIF(LTRIM(RTRIM(@TuKhoaTrieuChung)), N'');
    SET @SapXep           = NULLIF(LTRIM(RTRIM(@SapXep)), N'');
    IF @SapXep IS NULL SET @SapXep = N'NgayKhamDesc';

    -- | Validate tham so (loi cu the, khong ghi chung chung) |
    IF @TrangThai IS NOT NULL AND @TrangThai NOT IN (N'Chờ xác nhận', N'Đã xác nhận', N'Hoàn thành', N'Đã hủy')
    BEGIN
        SET @Msg = CONCAT(N'Trang thai "', @TrangThai, N'" khong hop le. Chi nhan: Cho xac nhan, Da xac nhan, Hoan thanh, Da huy.');
        THROW 53101, @Msg, 1;
    END
    IF @NgayKhamTu IS NOT NULL AND @NgayKhamDen IS NOT NULL AND @NgayKhamTu > @NgayKhamDen
        THROW 53102, N'Ngay kham tu phai nho hon hoac bang ngay kham den.', 1;
    IF (@SoSaoTu IS NOT NULL AND @SoSaoTu NOT BETWEEN 1 AND 5)
        OR (@SoSaoDen IS NOT NULL AND @SoSaoDen NOT BETWEEN 1 AND 5)
    BEGIN
        SET @Msg = CONCAT(N'So sao phai nam trong khoang 1..5 (SoSaoTu=', ISNULL(CAST(@SoSaoTu AS NVARCHAR(10)), N'NULL'),
                           N', SoSaoDen=', ISNULL(CAST(@SoSaoDen AS NVARCHAR(10)), N'NULL'), N').');
        THROW 53103, @Msg, 1;
    END
    IF @SoSaoTu IS NOT NULL AND @SoSaoDen IS NOT NULL AND @SoSaoTu > @SoSaoDen
        THROW 53104, N'So sao tu phai nho hon hoac bang so sao den.', 1;
    IF @SapXep NOT IN (N'NgayKhamAsc', N'NgayKhamDesc', N'NgayDatAsc', N'NgayDatDesc',
                      N'HoTenBenhNhanAsc', N'HoTenBenhNhanDesc', N'TrangThaiAsc', N'MaLichHenAsc', N'MaLichHenDesc')
    BEGIN
        SET @Msg = CONCAT(N'Tham so sap xep "', @SapXep, N'" khong hop le. Chi nhan cac gia tri da liet ke trong mo ta thu tuc.');
        THROW 53105, @Msg, 1;
    END
    IF @Trang IS NULL OR @Trang < 1
        THROW 53106, N'So trang phai la so nguyen >= 1.', 1;
    IF @KichThuocTrang IS NULL OR @KichThuocTrang NOT BETWEEN 1 AND 100
        THROW 53107, N'Kich thuoc trang phai nam trong khoang 1..100.', 1;

    SELECT
        lh.MA_LICH_HEN,
        lh.NGAY_DAT,
        lh.TRIEU_CHUNG,
        lh.TRANG_THAI,
        lh.MA_BENH_NHAN,
        bn.HO_TEN          AS HoTenBenhNhan,
        bn.NHOM_MAU,
        lh.MA_KHUNG_GIO_HEN,
        kgh.NGAY           AS NgayKham,
        kgh.GIO            AS GioKham,
        CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) AS NgayGioKham,
        llv.MA_BAC_SI,
        bs.HO_TEN          AS HoTenBacSi,
        ck.MA_CHUYEN_KHOA,
        ck.TEN_CHUYEN_KHOA,
        dg.SO_SAO,
        COUNT(*) OVER ()   AS TongBanGhi
    FROM dbo.LICH_HEN lh
    JOIN dbo.TAI_KHOAN bn
        ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN
       AND bn.LOAI_TAI_KHOAN = N'Bệnh nhân'
    JOIN dbo.KHUNG_GIO_HEN kgh
        ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN dbo.LICH_LAM_VIEC llv
        ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC
    JOIN dbo.TAI_KHOAN bs
        ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI
       AND bs.LOAI_TAI_KHOAN = N'Bác sĩ'
    JOIN dbo.CHUYEN_KHOA ck
        ON ck.MA_CHUYEN_KHOA = bs.MA_CHUYEN_KHOA
    LEFT JOIN dbo.DANH_GIA dg
        ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
    WHERE (@MaLichHen IS NULL OR lh.MA_LICH_HEN = @MaLichHen)
      AND (@MaBenhNhan IS NULL OR lh.MA_BENH_NHAN = @MaBenhNhan)
      AND (@HoTenBenhNhan IS NULL OR bn.HO_TEN LIKE N'%' + @HoTenBenhNhan + N'%')
      AND (@MaBacSi IS NULL OR llv.MA_BAC_SI = @MaBacSi)
      AND (@HoTenBacSi IS NULL OR bs.HO_TEN LIKE N'%' + @HoTenBacSi + N'%')
      AND (@MaChuyenKhoa IS NULL OR bs.MA_CHUYEN_KHOA = @MaChuyenKhoa)
      AND (@TrangThai IS NULL OR lh.TRANG_THAI = @TrangThai)
      AND (@NgayKhamTu IS NULL OR kgh.NGAY >= @NgayKhamTu)
      AND (@NgayKhamDen IS NULL OR kgh.NGAY <= @NgayKhamDen)
      AND (@TuKhoaTrieuChung IS NULL OR lh.TRIEU_CHUNG LIKE N'%' + @TuKhoaTrieuChung + N'%')
      AND (@SoSaoTu IS NULL OR dg.SO_SAO >= @SoSaoTu)
      AND (@SoSaoDen IS NULL OR dg.SO_SAO <= @SoSaoDen)
    ORDER BY
        CASE WHEN @SapXep = N'NgayKhamAsc'
             THEN CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) END ASC,
        CASE WHEN @SapXep = N'NgayKhamDesc'
             THEN CAST(kgh.NGAY AS DATETIME) + CAST(kgh.GIO AS DATETIME) END DESC,
        CASE WHEN @SapXep = N'NgayDatAsc' THEN lh.NGAY_DAT END ASC,
        CASE WHEN @SapXep = N'NgayDatDesc' THEN lh.NGAY_DAT END DESC,
        CASE WHEN @SapXep = N'HoTenBenhNhanAsc' THEN bn.HO_TEN END ASC,
        CASE WHEN @SapXep = N'HoTenBenhNhanDesc' THEN bn.HO_TEN END DESC,
        CASE WHEN @SapXep = N'TrangThaiAsc' THEN lh.TRANG_THAI END ASC,
        CASE WHEN @SapXep = N'MaLichHenAsc' THEN lh.MA_LICH_HEN END ASC,
        CASE WHEN @SapXep = N'MaLichHenDesc' THEN lh.MA_LICH_HEN END DESC,
        lh.MA_LICH_HEN ASC
    OFFSET (@Trang - 1) * @KichThuocTrang ROWS
    FETCH NEXT @KichThuocTrang ROWS ONLY;
END
GO
