-- ============================================================================
-- BTL2 - MUC 2.4: MOT SCALAR FUNCTION + MOT TABLE-VALUED FUNCTION
--   Yeu cau: scalar + table-valued; co IF va/hoac LOOP de tinh; co con tro
--   (cursor); co truy van lay du lieu de kiem tra/tinh; co tham so dau vao va
--   kiem tra tham so dau vao; co lenh minh hoa goi ham (file demo).
--
--   1) dbo.fn_TongTienThuocTheoLichSuYTe (@MaLichSuYTe INT)
--        -> DECIMAL(12,2): tong tien thuoc cua 1 lich su y te, tinh bang
--           cursor duyet tung dong CHI_TIET_DON_THUOC (SO_LUONG x
--           DON_GIA_KHI_KE) voi IF/WHILE. Day la cach lam theo dung yeu cau
--           "cursor + loop" cua muc 2.4; ban set-based tuong duong la
--           SUM trong VIEW v_DonThuoc (demo doi chieu hai gia tri).
--   2) dbo.fn_LichHenCuaBacSi (@MaBacSi, @TuNgay, @DenNgay, @TrangThai = NULL)
--        -> bang (multi-statement TVF): lich hen cua 1 bac si trong khoang
--           ngay kham, dung cursor duyet tung lich hen va IF/WHILE de xep
--           hang danh gia (SO_SAO >= 4: 'Tot', >= 3: 'Kha', con lai:
--           'Trung binh', chua danh gia: NULL) roi INSERT vao bang ket qua.
--
--   ~~~~~~~~~~~~~~~~~~~~~~~~ LUU Y KY THUAT (validate trong UDF) ~~~~~~~~~
--   SQL Server KHONG cho phep THROW trong user-defined function
--   ("Invalid use of a side-effecting operator 'THROW' within a function",
--   da kiem chung). Vi vay validate tham so trong UDF dung quy uoc phu hop:
--     * Scalar: tham so NULL / <= 0 / khong ton tai -> RETURN NULL
--       (NULL o day co nghia "tham so khong hop le", KHAC voi 0 = "hop le
--        nhung khong co dong thuoc nao").
--     * TVF: tham so khong hop le / bac si khong ton tai / khoang ngay
--       nguoc -> tra bang rong (RETURN khong INSERT dong nao), khong loi.
--   Nguoi goi phai kiem tra IS NULL / khong co dong de bao loi cu the
--   (demo o file demo lam mau). Neu can THROW cu the thi validate o lop
--   thu tuc (2.3.1/2.3.2 da lam nhu vay), khong validate bang THROW trong UDF.
--   Multi-statement TVF cham hon inline TVF nhieu (khong duoc toi uu hoa
--   nhu 1 SELECT); day la cai gia bat buoc de co cursor/IF/LOOP trong TVF.
--   Voi du lieu lon nen dung sp_LichHen_TimKiemNangCao (muc 2.3.1).
--   ======================================================================
--
-- DEPENDENCIES / THU TU CHAY:
--   1) BTL.sql  2) btl2_lich_hen_2.1_2.2.sql  3) file nay (doc lap, khong
--   phu thuoc 2.2.2/2.3.1/2.3.2). Ham khong sua du lieu.
--
-- *** GIA DINH TEN SCHEMA (QUAN TRONG KHI MERGE Voi nhanh sua schema):
--   Khoa vao dung ten hien tai tren nhanh main:
--     TAI_KHOAN(MA_TAI_KHOAN, LOAI_TAI_KHOAN, HO_TEN)      -- bac si (8C)
--     LICH_SU_Y_TE(MA_LICH_SU_Y_TE, MA_LICH_HEN)
--     DON_THUOC(MA_DON_THUOC, MA_LICH_SU_Y_TE)              -- 1:1
--     CHI_TIET_DON_THUOC(MA_DON_THUOC, SO_THU_TU, SO_LUONG, DON_GIA_KHI_KE)
--     LICH_HEN(MA_LICH_HEN, MA_BENH_NHAN, MA_KHUNG_GIO_HEN, TRANG_THAI)
--     KHUNG_GIO_HEN(MA_KHUNG_GIO_HEN, NGAY, GIO, MA_LICH_LAM_VIEC)
--     LICH_LAM_VIEC(MA_LICH_LAM_VIEC, MA_BAC_SI)
--     DANH_GIA(MA_LICH_HEN, SO_SAO)                          -- 1:1, LEFT JOIN
--   Trang thai hop le (TVF @TrangThai):
--     'Cho xac nhan','Da xac nhan','Hoan thanh','Da huy' (viet co dau trong code).
--   Neu nhanh schema doi ten bang/cot hoac doi mo hinh TAI_KHOAN thi phai
--   sua lai cac truy van cursor duoi day truoc khi merge.
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

-- | 1. SCALAR FUNCTION: tong tien thuoc theo lich su y te (cursor + IF/WHILE) |
CREATE OR ALTER FUNCTION dbo.fn_TongTienThuocTheoLichSuYTe
(
    @MaLichSuYTe INT
)
RETURNS DECIMAL(12, 2)
AS
BEGIN
    DECLARE @TongTien DECIMAL(12, 2) = 0,
            @SoLuong INT,
            @DonGia DECIMAL(12, 2),
            @SoDongDaCong INT = 0;

    -- Validate tham so dau vao (khong THROW duoc trong UDF -> RETURN NULL)
    IF @MaLichSuYTe IS NULL OR @MaLichSuYTe <= 0 RETURN NULL;
    IF NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_Y_TE WHERE MA_LICH_SU_Y_TE = @MaLichSuYTe) RETURN NULL;

    -- Truy van lay tung dong thuoc de tinh (cursor duyet dong theo SO_THU_TU)
    DECLARE curDongThuoc CURSOR LOCAL FAST_FORWARD FOR
        SELECT ct.SO_LUONG, ct.DON_GIA_KHI_KE
        FROM dbo.DON_THUOC dt
        JOIN dbo.CHI_TIET_DON_THUOC ct ON ct.MA_DON_THUOC = dt.MA_DON_THUOC
        WHERE dt.MA_LICH_SU_Y_TE = @MaLichSuYTe
        ORDER BY ct.SO_THU_TU;

    OPEN curDongThuoc;
    FETCH NEXT FROM curDongThuoc INTO @SoLuong, @DonGia;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        -- IF kiem tra tung dong truoc khi cong (du lieu hop le thi luon qua)
        IF @SoLuong IS NOT NULL AND @SoLuong > 0 AND @DonGia IS NOT NULL AND @DonGia > 0
        BEGIN
            SET @TongTien = @TongTien + @SoLuong * @DonGia;
            SET @SoDongDaCong = @SoDongDaCong + 1;
        END
        FETCH NEXT FROM curDongThuoc INTO @SoLuong, @DonGia;
    END
    CLOSE curDongThuoc;
    DEALLOCATE curDongThuoc;

    -- Lich su ton tai nhung khong co don/dong thuoc -> 0 (khac NULL = tham so sai)
    RETURN @TongTien;
END
GO

-- | 2. TABLE-VALUED FUNCTION (multi-statement): lich hen cua bac si theo khoang ngay |
CREATE OR ALTER FUNCTION dbo.fn_LichHenCuaBacSi
(
    @MaBacSi   INT,
    @TuNgay    DATE,
    @DenNgay   DATE,
    @TrangThai NVARCHAR(30) = NULL
)
RETURNS @KetQua TABLE
(
    MA_LICH_HEN    INT            NOT NULL,
    MA_BENH_NHAN   INT            NOT NULL,
    HoTenBenhNhan  NVARCHAR(100)  NOT NULL,
    NgayKham       DATE           NOT NULL,
    GioKham        TIME           NOT NULL,
    NgayGioKham    DATETIME       NOT NULL,
    TrangThai      NVARCHAR(30)   NOT NULL,
    SoSao          INT            NULL,
    XepHangDanhGia NVARCHAR(30)   NULL
)
AS
BEGIN
    -- Validate tham so dau vao (khong THROW duoc trong UDF -> tra bang rong)
    IF @MaBacSi IS NULL OR @MaBacSi <= 0
        OR @TuNgay IS NULL OR @DenNgay IS NULL OR @TuNgay > @DenNgay
        RETURN;
    IF @TrangThai IS NOT NULL AND @TrangThai NOT IN (N'Chờ xác nhận', N'Đã xác nhận', N'Hoàn thành', N'Đã hủy')
        RETURN;
    IF NOT EXISTS (
        SELECT 1 FROM dbo.TAI_KHOAN
        WHERE MA_TAI_KHOAN = @MaBacSi AND LOAI_TAI_KHOAN = N'Bác sĩ')
        RETURN;

    DECLARE @MaLichHen INT, @MaBenhNhan INT, @HoTen NVARCHAR(100),
            @NgayKham DATE, @GioKham TIME, @TrangThaiDong NVARCHAR(30),
            @SoSao INT, @XepHang NVARCHAR(30);

    -- Truy van lay tung lich hen cua bac si trong khoang ngay (cursor)
    DECLARE curLichHen CURSOR LOCAL FAST_FORWARD FOR
        SELECT lh.MA_LICH_HEN, lh.MA_BENH_NHAN, bn.HO_TEN,
               kgh.NGAY, kgh.GIO, lh.TRANG_THAI, dg.SO_SAO
        FROM dbo.LICH_HEN lh
        JOIN dbo.TAI_KHOAN bn
            ON bn.MA_TAI_KHOAN = lh.MA_BENH_NHAN
           AND bn.LOAI_TAI_KHOAN = N'Bệnh nhân'
        JOIN dbo.KHUNG_GIO_HEN kgh
            ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
        JOIN dbo.LICH_LAM_VIEC llv
            ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC
        LEFT JOIN dbo.DANH_GIA dg
            ON dg.MA_LICH_HEN = lh.MA_LICH_HEN
        WHERE llv.MA_BAC_SI = @MaBacSi
          AND kgh.NGAY BETWEEN @TuNgay AND @DenNgay
          AND (@TrangThai IS NULL OR lh.TRANG_THAI = @TrangThai)
        ORDER BY kgh.NGAY, kgh.GIO, lh.MA_LICH_HEN;

    OPEN curLichHen;
    FETCH NEXT FROM curLichHen
        INTO @MaLichHen, @MaBenhNhan, @HoTen, @NgayKham, @GioKham, @TrangThaiDong, @SoSao;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        -- IF/ELSE xep hang tu SO_SAO lay tu truy van o tren
        IF @SoSao IS NULL
            SET @XepHang = NULL;
        ELSE IF @SoSao >= 4
            SET @XepHang = N'Tốt';
        ELSE IF @SoSao >= 3
            SET @XepHang = N'Khá';
        ELSE
            SET @XepHang = N'Trung bình';

        INSERT INTO @KetQua
        VALUES (@MaLichHen, @MaBenhNhan, @HoTen, @NgayKham, @GioKham,
                CAST(@NgayKham AS DATETIME) + CAST(@GioKham AS DATETIME),
                @TrangThaiDong, @SoSao, @XepHang);

        FETCH NEXT FROM curLichHen
            INTO @MaLichHen, @MaBenhNhan, @HoTen, @NgayKham, @GioKham, @TrangThaiDong, @SoSao;
    END
    CLOSE curLichHen;
    DEALLOCATE curLichHen;

    RETURN;
END
GO
