-- BTL2 - MỤC 2.1 + 2.2 : BẢNG LICH_HEN (theo lược đồ faithful)
-- Chạy SAU khi đã chạy BTL.sql (tạo 20 bảng + dữ liệu mẫu).
--
-- NỘI DUNG
--   0. Thuộc tính dẫn xuất của KHUNG_GIO_HEN (trạng thái trống/đã đặt) -> VIEW
--      (lược đồ không có cột trạng thái khung giờ; không lưu trữ giá trị dẫn xuất)
--   1. Mục 2.1: sp_LichHen_Them / sp_LichHen_Sua / sp_LichHen_Xoa (+ 1 thủ tục).
--      Bác sĩ của lịch hẹn suy ra từ khung giờ (LICH_LAM_VIEC.MA_BAC_SI),
--      KHÔNG lưu cột MA_BAC_SI trong LICH_HEN.
--   2. Mục 2.2.1: trigger kiểm tra ràng buộc ngữ nghĩa     (trg_LICH_HEN_KiemTraRangBuoc)
--   3. Mục 2.2.2: tính thuộc tính dẫn xuất qua VIEW (mục 0); trigger KHUNG_GIO_HEN
--      chặn đổi ngày/giờ của khung giờ đã có lịch hẹn còn hiệu lực.
--   4. Ràng buộc toàn phần/disjoint (đặc tả 1.3): lớp con bao phủ TÀI_KHOẢN (disjoint
--      + total), QUẢN_TRỊ_VIÊN bao phủ NGƯỜI_QUẢN_LÝ/NGƯỜI_KIỂM_DUYỆT (overlapping
--      + total), loại tài khoản khớp lớp con; chỉ trạng thái 'Hoàn thành' mới sinh
--      ĐÁNH_GIÁ/LỊCH_SỬ_Y_TẾ/HÓA_ĐƠN/ĐƠN_THUỐC (INSERT và UPDATE, liên kết
--      con->cha bất biến sau khi tạo); tồn kho thuốc (gồm chặn
--      giảm tồn dưới mức đã kê); ca làm việc không chồng lấn và không bị sửa
--      thành hỏng các khung giờ đã sinh; khung giờ mới phải thuộc ca làm việc;
--      giám sát phải là bác sĩ, người kiểm duyệt phải giữ vai trò kiểm duyệt,
--      và giám sát không tự tham chiếu/không chu trình (đệ quy có điểm dừng);
--      giá snapshot PHI_KHAM_KHI_LAP/DON_GIA_KHI_KE khớp giá hiện tại khi lập/kê
--      (chỉ kiểm tra lại khi UPDATE đổi chính snapshot/liên kết giá, không
--      chặn sửa không liên quan giá như thanh toán/số lượng).
-- Lưu ý (theo đặc tả, KHÔNG có quy ước thời lượng khung giờ): KHUNG_GIO_HEN.GIO là
-- thời điểm bắt đầu; hai lịch hẹn cùng bệnh nhân trùng nhau khi cùng ngày + cùng giờ.

SET QUOTED_IDENTIFIER ON;   -- bắt buộc để DML trên bảng có filtered index
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

--| 0. THUỘC TÍNH DẪN XUẤT CỦA KHUNG GIỜ HẸN |

-- Trạng thái khung giờ là thuộc tính dẫn xuất từ LICH_HEN:
--   'Đã đặt' nếu tồn tại LICH_HEN còn hiệu lực (TRANG_THAI <> 'Đã hủy') chọn khung giờ đó,
--   'Trống'  nếu không. Lược đồ không có cột lưu trữ trạng thái này nên dùng VIEW,
--   luôn đúng ngay cả khi dữ liệu LICH_HEN thay đổi trực tiếp (không cần trigger đồng bộ).
CREATE OR ALTER VIEW v_KhungGioHen
AS
SELECT k.MA_KHUNG_GIO_HEN,
       k.NGAY,
       k.GIO,
       k.MA_LICH_LAM_VIEC,
       CASE WHEN EXISTS (SELECT 1 FROM LICH_HEN h
                         WHERE h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN
                           AND h.TRANG_THAI <> N'Đã hủy')
            THEN N'Đã đặt' ELSE N'Trống' END AS TRANG_THAI_KHUNG_GIO
FROM KHUNG_GIO_HEN k;
GO

--| 1. MỤC 2.1 - THỦ TỤC THÊM / SỬA / XÓA TRÊN BẢNG LICH_HEN |

-- Mã lỗi: 50001-50019 thêm | 50020-50039 sửa | 50040-50059 xóa | 50060+ dùng chung
-- Trigger: 51001+

-- 1.0 Thủ tục dùng chung (nội bộ): kiểm tra một khung giờ có đặt được cho bệnh
--     nhân không. Trả về mã bác sĩ phụ trách khung giờ đó (suy ra từ
--     KHUNG_GIO_HEN -> LICH_LAM_VIEC). Phải gọi BÊN TRONG transaction
--     (UPDLOCK + HOLDLOCK để 2 người không đặt cùng 1 khung giờ cùng lúc).
CREATE OR ALTER PROCEDURE sp_LichHen_KiemTraKhungGio
    @MaBenhNhan      INT,
    @MaKhungGioHen   INT,
    @BoQuaMaLichHen  INT = NULL,      -- khi đổi giờ: bỏ qua chính lịch hẹn đang sửa
    @MaBacSi         INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NgayKham DATE, @GioBD TIME, @ThuKham TINYINT, @ThuLich TINYINT,
            @GioLichBD TIME, @GioLichKT TIME, @ThoiDiemKham DATETIME,
            @SoLich INT, @MaLichTrung INT, @Msg NVARCHAR(400), @LockDummy INT;
    SET @MaBacSi = NULL;

    -- Khung giờ + lịch làm việc chứa nó (khóa dòng khung giờ).
    -- GIO là thời điểm bắt đầu của khung giờ (không có thời lượng quy ước).
    SELECT @MaBacSi   = l.MA_BAC_SI,
           @NgayKham  = k.NGAY,
           @GioBD     = k.GIO,
           @ThuKham   = dbo.fn_ThuTrongTuan(k.NGAY),
           @ThuLich   = l.THU_TRONG_TUAN,
           @GioLichBD = l.GIO_BAT_DAU,
           @GioLichKT = l.GIO_KET_THUC
    FROM KHUNG_GIO_HEN k WITH (UPDLOCK, HOLDLOCK)
    JOIN LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
    WHERE k.MA_KHUNG_GIO_HEN = @MaKhungGioHen;

    IF @MaBacSi IS NULL
    BEGIN
        SET @Msg = CONCAT(N'Không tồn tại khung giờ hẹn có mã ', @MaKhungGioHen, N'.');
        THROW 50060, @Msg, 1;
    END

    -- Nhất quán (đặc tả mục 1.3): ngày của khung giờ phải đúng thứ của lịch
    -- làm việc và giờ bắt đầu phải nằm trong khoảng giờ làm việc của bác sĩ.
    IF @ThuKham <> @ThuLich
       OR @GioBD < @GioLichBD
       OR @GioBD >= @GioLichKT
    BEGIN
        SET @Msg = CONCAT(N'Khung giờ mã ', @MaKhungGioHen, N' (', CONVERT(CHAR(10), @NgayKham, 103),
                          N' lúc ', CONVERT(CHAR(5), @GioBD, 108),
                          N') không thuộc lịch làm việc của bác sĩ trong ngày đó.');
        THROW 50061, @Msg, 1;
    END

    -- Khung giờ còn trống? (trạng thái dẫn xuất: không còn lịch hiệu lực nào chọn)
    IF EXISTS (SELECT 1 FROM LICH_HEN h
               WHERE h.MA_KHUNG_GIO_HEN = @MaKhungGioHen
                 AND h.TRANG_THAI <> N'Đã hủy'
                 AND (@BoQuaMaLichHen IS NULL OR h.MA_LICH_HEN <> @BoQuaMaLichHen))
        THROW 50062, N'Khung giờ hẹn này đã có người đặt. Vui lòng chọn khung giờ khác.', 1;

    -- Ràng buộc 1: thời điểm khám phải >= thời điểm đặt (= hiện tại)
    SET @ThoiDiemKham = CAST(@NgayKham AS DATETIME) + CAST(@GioBD AS DATETIME);
    IF @ThoiDiemKham < GETDATE()
    BEGIN
        SET @Msg = CONCAT(N'Khung giờ ', CONVERT(CHAR(5), @GioBD, 108), N' ngày ', CONVERT(CHAR(10), @NgayKham, 103),
                          N' đã qua, không thể đặt lịch trong quá khứ.');
        THROW 50064, @Msg, 1;
    END

    -- Khóa dòng bệnh nhân (UPDLOCK + HOLDLOCK) để tuần tự hóa các phiên đặt
    -- lịch cùng một bệnh nhân: phiên sau chờ phiên trước kết thúc transaction
    -- rồi mới đếm, nên kiểm tra 12a/12b dưới đây không bị race. Khóa được giữ
    -- tới cuối transaction của phiên gọi (Them/Sua đã mở transaction).
    SELECT @LockDummy = 1 FROM dbo.TAI_KHOAN WITH (UPDLOCK, HOLDLOCK)
    WHERE MA_TAI_KHOAN = @MaBenhNhan;

    -- Ràng buộc 12a: tối đa 3 lịch hẹn còn hiệu lực / bệnh nhân / ngày
    SELECT @SoLich = COUNT(*)
    FROM LICH_HEN h
    JOIN KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = h.MA_KHUNG_GIO_HEN
    WHERE h.MA_BENH_NHAN = @MaBenhNhan AND h.TRANG_THAI <> N'Đã hủy' AND k.NGAY = @NgayKham
                                                                      AND (@BoQuaMaLichHen IS NULL OR h.MA_LICH_HEN <> @BoQuaMaLichHen);
    IF @SoLich >= 3
    BEGIN
        SET @Msg = CONCAT(N'Bệnh nhân đã có ', @SoLich, N' lịch hẹn trong ngày ', CONVERT(CHAR(10), @NgayKham, 103),
                          N'. Mỗi bệnh nhân chỉ được đặt tối đa 3 lịch hẹn mỗi ngày.');
        THROW 50065, @Msg, 1;
    END

    -- Ràng buộc 12b: không đặt 2 lịch trùng cùng ngày và cùng giờ bắt đầu
    -- (đặc tả mục 1.3: 'trùng cùng một ngày và giờ'; không quy định thời lượng).
    SELECT TOP (1) @MaLichTrung = h.MA_LICH_HEN
    FROM LICH_HEN h
    JOIN KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = h.MA_KHUNG_GIO_HEN
    WHERE h.MA_BENH_NHAN = @MaBenhNhan AND h.TRANG_THAI <> N'Đã hủy' AND (@BoQuaMaLichHen IS NULL OR h.MA_LICH_HEN <> @BoQuaMaLichHen)
                                                                     AND k.NGAY = @NgayKham
                                                                     AND k.GIO = @GioBD;
    IF @MaLichTrung IS NOT NULL
    BEGIN
        SET @Msg = CONCAT(N'Bệnh nhân đã có lịch hẹn mã ', @MaLichTrung, N' trùng giờ với khung ',
                          CONVERT(CHAR(5), @GioBD, 108), N' ngày ', CONVERT(CHAR(10), @NgayKham, 103), N'.');
        THROW 50066, @Msg, 1;
    END
END
GO

--| 1.1 THÊM lịch hẹn |
--     NGAY_DAT, TRANG_THAI, NGAY_CAP_NHAT do hệ thống gán (hiện tại, 'Chờ xác nhận').
CREATE OR ALTER PROCEDURE sp_LichHen_Them
    @MaBenhNhan     INT,
    @MaKhungGioHen  INT,
    @TrieuChung     NVARCHAR(500) = NULL,
    @MaLichHenMoi   INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @MaBacSi INT, @Now DATETIME = GETDATE(), @Msg NVARCHAR(400);

    BEGIN TRY
        -- Kiểm tra tham số
        IF @MaBenhNhan IS NULL    THROW 50001, N'Mã bệnh nhân không được để trống.', 1;
        IF @MaKhungGioHen IS NULL THROW 50002, N'Phải chọn một khung giờ hẹn.', 1;
        -- Đặc tả không quy định độ dài tối thiểu của triệu chứng: chấp nhận
        -- mọi giá trị không rỗng (kể cả ngắn), vẫn lưu bản đã cắt khoảng trắng.
        IF @TrieuChung IS NOT NULL AND NULLIF(LTRIM(RTRIM(@TrieuChung)), N'') IS NULL
            THROW 50003, N'Triệu chứng không được để trống toàn khoảng trắng (hoặc để trống/NULL).', 1;

        IF NOT EXISTS (SELECT 1 FROM BENH_NHAN WHERE MA_BENH_NHAN = @MaBenhNhan)
        BEGIN
            SET @Msg = CONCAT(N'Không tồn tại bệnh nhân có mã ', @MaBenhNhan, N'.');
            THROW 50004, @Msg, 1;
        END

        BEGIN TRANSACTION;
            EXEC sp_LichHen_KiemTraKhungGio @MaBenhNhan, @MaKhungGioHen, NULL, @MaBacSi OUTPUT;

            INSERT INTO LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, NGAY_CAP_NHAT)
            VALUES (@MaBenhNhan, N'Bệnh nhân', @MaKhungGioHen, @Now, LTRIM(RTRIM(@TrieuChung)), N'Chờ xác nhận', @Now);
            SET @MaLichHenMoi = SCOPE_IDENTITY();
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

--| 1.2 SỬA lịch hẹn  (tham số NULL = giữ nguyên) |
--     - Đổi khung giờ (dời lịch)  - Sửa triệu chứng  - Chuyển trạng thái:
--       Chờ xác nhận -> Đã xác nhận -> Hoàn thành   (hủy lịch dùng sp_LichHen_Xoa)
--     Lịch đã Hoàn thành / Đã hủy là dữ liệu chốt, không được sửa.
CREATE OR ALTER PROCEDURE sp_LichHen_Sua
    @MaLichHen          INT,
    @MaKhungGioHenMoi   INT = NULL,
    @TrieuChung         NVARCHAR(500) = NULL,
    @TrangThaiMoi       NVARCHAR(30)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @TTHienTai NVARCHAR(30), @MaBenhNhan INT, @MaKhungCu INT, @MaBacSiMoi INT,
            @Now DATETIME = GETDATE(), @Msg NVARCHAR(400);

    BEGIN TRY
        IF @MaLichHen IS NULL THROW 50020, N'Mã lịch hẹn không được để trống.', 1;
        IF @MaKhungGioHenMoi IS NULL AND @TrieuChung IS NULL AND @TrangThaiMoi IS NULL
            THROW 50021, N'Chưa có thông tin nào để cập nhật (khung giờ, triệu chứng hoặc trạng thái).', 1;
        IF @TrangThaiMoi IS NOT NULL AND @TrangThaiMoi NOT IN (N'Chờ xác nhận', N'Đã xác nhận', N'Hoàn thành', N'Đã hủy')
        BEGIN
            SET @Msg = CONCAT(N'Trạng thái "', @TrangThaiMoi, N'" không hợp lệ. Chỉ nhận: Chờ xác nhận, Đã xác nhận, Hoàn thành.');
            THROW 50022, @Msg, 1;
        END
        IF @TrangThaiMoi = N'Đã hủy'
            THROW 50023, N'Không hủy lịch hẹn bằng thủ tục sửa. Hãy dùng sp_LichHen_Xoa để hủy.', 1;
        -- Đặc tả không quy định độ dài tối thiểu của triệu chứng: chấp nhận
        -- mọi giá trị không rỗng (kể cả ngắn), vẫn lưu bản đã cắt khoảng trắng.
        IF @TrieuChung IS NOT NULL AND NULLIF(LTRIM(RTRIM(@TrieuChung)), N'') IS NULL
            THROW 50024, N'Triệu chứng không được để trống toàn khoảng trắng.', 1;

        BEGIN TRANSACTION;
            SELECT @TTHienTai = TRANG_THAI, @MaBenhNhan = MA_BENH_NHAN, @MaKhungCu = MA_KHUNG_GIO_HEN
            FROM LICH_HEN WITH (UPDLOCK, HOLDLOCK)
            WHERE MA_LICH_HEN = @MaLichHen;

            IF @TTHienTai IS NULL
            BEGIN
                SET @Msg = CONCAT(N'Không tồn tại lịch hẹn có mã ', @MaLichHen, N'.');
                THROW 50025, @Msg, 1;
            END
            IF @TTHienTai IN (N'Hoàn thành', N'Đã hủy')
            BEGIN
                SET @Msg = CONCAT(N'Lịch hẹn ', @MaLichHen, N' đã ở trạng thái "', @TTHienTai, N'", không thể chỉnh sửa.');
                THROW 50026, @Msg, 1;
            END
            IF @TrangThaiMoi IS NOT NULL AND @TrangThaiMoi <> @TTHienTai
               AND NOT ( (@TTHienTai = N'Chờ xác nhận' AND @TrangThaiMoi = N'Đã xác nhận')
                      OR (@TTHienTai = N'Đã xác nhận'  AND @TrangThaiMoi = N'Hoàn thành') )
            BEGIN
                SET @Msg = CONCAT(N'Không thể chuyển trạng thái từ "', @TTHienTai, N'" sang "', @TrangThaiMoi,
                                  N'". Thứ tự hợp lệ: Chờ xác nhận -> Đã xác nhận -> Hoàn thành.');
                THROW 50027, @Msg, 1;
            END

            IF @MaKhungGioHenMoi IS NOT NULL AND @MaKhungGioHenMoi <> @MaKhungCu
            BEGIN
                IF @TrangThaiMoi = N'Hoàn thành'
                    THROW 50028, N'Không được đổi khung giờ khi đánh dấu lịch hẹn Hoàn thành.', 1;
                EXEC sp_LichHen_KiemTraKhungGio @MaBenhNhan, @MaKhungGioHenMoi, @MaLichHen, @MaBacSiMoi OUTPUT;
            END

            UPDATE LICH_HEN
            SET MA_KHUNG_GIO_HEN = CASE WHEN @MaBacSiMoi IS NOT NULL THEN @MaKhungGioHenMoi ELSE MA_KHUNG_GIO_HEN END,
                TRIEU_CHUNG      = ISNULL(LTRIM(RTRIM(@TrieuChung)), TRIEU_CHUNG),
                TRANG_THAI       = ISNULL(@TrangThaiMoi, TRANG_THAI),
                NGAY_CAP_NHAT    = @Now
            WHERE MA_LICH_HEN = @MaLichHen;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

--| 1.3 XÓA lịch hẹn |
--   Mặc định là XÓA MỀM (soft delete): chỉ đổi TRANG_THAI = 'Đã hủy'.
--   Xóa VĨNH VIỄN (@XoaVinhVien = 1) chỉ cho lịch ĐÃ HỦY và không còn dữ liệu phụ thuộc.
--   KHÔNG được xóa/hủy: lịch 'Hoàn thành' hoặc đã có LICH_SU_Y_TE / DANH_GIA.
CREATE OR ALTER PROCEDURE sp_LichHen_Xoa
    @MaLichHen    INT,
    @XoaVinhVien  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @TTHienTai NVARCHAR(30), @Now DATETIME = GETDATE(), @Msg NVARCHAR(400);

    BEGIN TRY
        IF @MaLichHen IS NULL THROW 50040, N'Mã lịch hẹn không được để trống.', 1;

        BEGIN TRANSACTION;
            SELECT @TTHienTai = TRANG_THAI FROM LICH_HEN WITH (UPDLOCK, HOLDLOCK) WHERE MA_LICH_HEN = @MaLichHen;

            IF @TTHienTai IS NULL
            BEGIN
                SET @Msg = CONCAT(N'Không tồn tại lịch hẹn có mã ', @MaLichHen, N'.');
                THROW 50041, @Msg, 1;
            END
            IF @TTHienTai = N'Hoàn thành'
                THROW 50042, N'Không thể xóa/hủy lịch hẹn đã Hoàn thành vì đã phát sinh hồ sơ khám bệnh.', 1;
            IF EXISTS (SELECT 1 FROM LICH_SU_Y_TE WHERE MA_LICH_HEN = @MaLichHen)
                THROW 50043, N'Lịch hẹn đã có lịch sử y tế, không thể xóa/hủy.', 1;
            IF EXISTS (SELECT 1 FROM DANH_GIA WHERE MA_LICH_HEN = @MaLichHen)
                THROW 50044, N'Lịch hẹn đã có đánh giá của bệnh nhân, không thể xóa/hủy.', 1;

            IF ISNULL(@XoaVinhVien, 0) = 0
            BEGIN   -- XÓA MỀM
                IF @TTHienTai = N'Đã hủy'
                    THROW 50045, N'Lịch hẹn này đã được hủy trước đó.', 1;
                UPDATE LICH_HEN SET TRANG_THAI = N'Đã hủy', NGAY_CAP_NHAT = @Now WHERE MA_LICH_HEN = @MaLichHen;
            END
            ELSE
            BEGIN   -- XÓA VĨNH VIỄN
                IF @TTHienTai <> N'Đã hủy'
                    THROW 50046, N'Chỉ được xóa vĩnh viễn lịch hẹn đã hủy. Hãy hủy lịch hẹn (xóa mềm) trước.', 1;
                DELETE FROM LICH_HEN WHERE MA_LICH_HEN = @MaLichHen;
            END
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

--| 2. MỤC 2.2.1 - TRIGGER KIỂM TRA RÀNG BUỘC NGỮ NGHĨA |
-- Ràng buộc nghiệp vụ:
--   (a) Số 12  : một bệnh nhân tối đa 3 lịch hẹn còn hiệu lực/ngày và không đặt 2 lịch trùng giờ.
--   (b) Số 1   : thời điểm khám (NGAY + GIO của KHUNG_GIO_HEN) >= NGAY_DAT.
--   (c) Nhất quán: khung giờ phải đúng thứ/giờ trong LICH_LAM_VIEC chứa nó.
--   (d) Trạng thái: INSERT chỉ được sinh ở 'Chờ xác nhận' rồi đi tiếp
--                  Chờ xác nhận -> Đã xác nhận -> Hoàn thành; được hủy từ 2 trạng thái đầu;
--                  Hoàn thành/Đã hủy là trạng thái cuối, không đổi bệnh nhân/khung giờ/
--                  triệu chứng/ngày đặt nữa.
-- Vì sao không dùng CHECK: các điều kiện cần dữ liệu của bảng KHÁC (KHUNG_GIO_HEN,
-- LICH_LAM_VIEC) hoặc ĐẾM nhiều dòng của chính bảng.
CREATE OR ALTER TRIGGER trg_LICH_HEN_KiemTraRangBuoc
ON LICH_HEN
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400), @LockDummy INT;

    -- (d0) INSERT chỉ được sinh ở trạng thái khởi đầu 'Chờ xác nhận': không
    --      được sinh thẳng ở Đã xác nhận/Hoàn thành/Đã hủy (dòng không có
    --      trong deleted là dòng INSERT).
    SELECT TOP (1) @Msg = CONCAT(N'Lịch hẹn mới mã ', i.MA_LICH_HEN,
                                 N' chỉ được tạo ở trạng thái khởi đầu "Chờ xác nhận", không phải "', i.TRANG_THAI, N'".')
    FROM inserted i
    LEFT JOIN deleted d ON d.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE d.MA_LICH_HEN IS NULL AND i.TRANG_THAI <> N'Chờ xác nhận';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51012, @Msg, 1; END

    -- (c) Khung giờ phải thuộc lịch làm việc: đúng thứ trong tuần và trong giờ làm việc
    SELECT TOP (1) @Msg = CONCAT(N'Lịch hẹn ', i.MA_LICH_HEN,
                                 N': khung giờ hẹn không thuộc lịch làm việc của bác sĩ trong ngày đó.')
    FROM inserted i
    JOIN KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = i.MA_KHUNG_GIO_HEN
    JOIN LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
    WHERE dbo.fn_ThuTrongTuan(k.NGAY) <> l.THU_TRONG_TUAN
       OR k.GIO < l.GIO_BAT_DAU
       OR k.GIO >= l.GIO_KET_THUC;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51001, @Msg, 1; END

    -- Một khung giờ chỉ có tối đa 1 lịch hẹn còn hiệu lực (thay thế UNIQUE cứng,
    -- vì dòng đã hủy vẫn nằm trong bảng khi xóa mềm). Kiểm tra set-based:
    SELECT TOP (1) @Msg = CONCAT(N'Khung giờ hẹn ', i.MA_KHUNG_GIO_HEN,
                                 N': đã có lịch hẹn còn hiệu lực khác đang giữ khung giờ này.')
    FROM inserted i
    JOIN LICH_HEN h ON h.MA_KHUNG_GIO_HEN = i.MA_KHUNG_GIO_HEN
                   AND h.MA_LICH_HEN <> i.MA_LICH_HEN
                   AND h.TRANG_THAI <> N'Đã hủy'
    WHERE i.TRANG_THAI <> N'Đã hủy';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51002, @Msg, 1; END

    -- (d) Chuyển trạng thái + bất biến của lịch đã chốt (chỉ có khi UPDATE)
    SELECT TOP (1) @Msg = CONCAT(N'Không thể chuyển trạng thái lịch hẹn ', i.MA_LICH_HEN, N' từ "', d.TRANG_THAI,
                                 N'" sang "', i.TRANG_THAI, N'".')
    FROM inserted i JOIN deleted d ON d.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE i.TRANG_THAI <> d.TRANG_THAI
      AND NOT ( (d.TRANG_THAI = N'Chờ xác nhận' AND i.TRANG_THAI IN (N'Đã xác nhận', N'Đã hủy'))
             OR (d.TRANG_THAI = N'Đã xác nhận'  AND i.TRANG_THAI IN (N'Hoàn thành', N'Đã hủy')) );
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51003, @Msg, 1; END

    SELECT TOP (1) @Msg = CONCAT(N'Lịch hẹn ', i.MA_LICH_HEN, N' đã ở trạng thái "', d.TRANG_THAI,
                                 N'", không được đổi bệnh nhân, khung giờ, triệu chứng hoặc ngày đặt.')
    FROM inserted i JOIN deleted d ON d.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE d.TRANG_THAI IN (N'Hoàn thành', N'Đã hủy')
      AND (i.MA_BENH_NHAN <> d.MA_BENH_NHAN
           OR i.MA_KHUNG_GIO_HEN <> d.MA_KHUNG_GIO_HEN
           OR (i.TRIEU_CHUNG IS NULL AND d.TRIEU_CHUNG IS NOT NULL)
           OR (i.TRIEU_CHUNG IS NOT NULL AND d.TRIEU_CHUNG IS NULL)
           OR i.TRIEU_CHUNG <> d.TRIEU_CHUNG
           OR i.NGAY_DAT <> d.NGAY_DAT);
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51004, @Msg, 1; END

    -- Tập các dòng "mới đặt / đổi khung giờ / đổi bệnh nhân / chỉ đổi ngày đặt"
    -- còn hiệu lực => kiểm tra (a)(b). Chỉ đổi NGAY_DAT cũng phải vào tập này,
    -- nếu không có thể lách kiểm tra (b) thời điểm khám >= ngày đặt.
    DECLARE @Moi TABLE (MA_LICH_HEN INT, MA_BENH_NHAN INT, Ngay DATE, Gio TIME, NgayDat DATETIME);
    INSERT INTO @Moi
    SELECT i.MA_LICH_HEN, i.MA_BENH_NHAN, k.NGAY, k.GIO, i.NGAY_DAT
    FROM inserted i
    JOIN KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = i.MA_KHUNG_GIO_HEN
    LEFT JOIN deleted d  ON d.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE i.TRANG_THAI <> N'Đã hủy'
      AND ( d.MA_LICH_HEN IS NULL                              -- INSERT
         OR d.MA_KHUNG_GIO_HEN <> i.MA_KHUNG_GIO_HEN           -- dời lịch
         OR d.MA_BENH_NHAN     <> i.MA_BENH_NHAN               -- đổi bệnh nhân
         OR d.NGAY_DAT         <> i.NGAY_DAT                   -- chỉ đổi ngày đặt
         OR d.TRANG_THAI = N'Đã hủy' );                        -- kích hoạt lại

    -- (b) Thời điểm khám >= ngày đặt
    SELECT TOP (1) @Msg = CONCAT(N'Lịch hẹn ', MA_LICH_HEN, N': thời điểm khám (',
                                 CONVERT(CHAR(10), Ngay, 103), N' ', CONVERT(CHAR(5), Gio, 108),
                                 N') phải lớn hơn hoặc bằng thời điểm đặt lịch.')
    FROM @Moi
    WHERE CAST(Ngay AS DATETIME) + CAST(Gio AS DATETIME) < NgayDat;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51005, @Msg, 1; END

    -- Khóa dòng bệnh nhân của các lịch trong @Moi (UPDLOCK + HOLDLOCK) trước
    -- kiểm tra (a): hai phiên đặt lịch cùng bệnh nhân được tuần tự hóa theo
    -- dòng TAI_KHOAN, phiên sau chờ phiên trước kết thúc rồi mới đếm (a1/a2)
    -- nên không bị race qua giới hạn 3/ngày hay trùng giờ. (Cùng một khung
    -- giờ đã race-proof bằng filtered unique index UX_LH_KHUNG_GIO_HIEN_HUU.)
    SELECT @LockDummy = 1 FROM dbo.TAI_KHOAN tk WITH (UPDLOCK, HOLDLOCK)
    JOIN (SELECT DISTINCT MA_BENH_NHAN FROM @Moi) m ON m.MA_BENH_NHAN = tk.MA_TAI_KHOAN;

    -- (a1) Tối đa 3 lịch hẹn còn hiệu lực / bệnh nhân / ngày
    SELECT TOP (1) @Msg = CONCAT(N'Bệnh nhân mã ', m.MA_BENH_NHAN, N' đã có ', c.SoLich, N' lịch hẹn trong ngày ',
                                 CONVERT(CHAR(10), m.Ngay, 103), N'. Tối đa 3 lịch hẹn mỗi ngày.')
    FROM (SELECT DISTINCT MA_BENH_NHAN, Ngay FROM @Moi) m
    CROSS APPLY (SELECT COUNT(*) AS SoLich
                 FROM LICH_HEN h
                 JOIN KHUNG_GIO_HEN k2 ON k2.MA_KHUNG_GIO_HEN = h.MA_KHUNG_GIO_HEN
                 WHERE h.MA_BENH_NHAN = m.MA_BENH_NHAN AND h.TRANG_THAI <> N'Đã hủy'
                   AND k2.NGAY = m.Ngay) c
    WHERE c.SoLich > 3;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51006, @Msg, 1; END

    -- (a2) Không có hai lịch trùng cùng ngày và cùng giờ bắt đầu (khung giờ
--          chỉ có giờ bắt đầu theo đặc tả; không có thời lượng quy ước)
    SELECT TOP (1) @Msg = CONCAT(N'Bệnh nhân mã ', m.MA_BENH_NHAN, N' đã có lịch hẹn mã ', h.MA_LICH_HEN,
                                 N' trùng giờ ngày ', CONVERT(CHAR(10), m.Ngay, 103), N'.')
    FROM @Moi m
    JOIN LICH_HEN h ON h.MA_BENH_NHAN = m.MA_BENH_NHAN AND h.MA_LICH_HEN <> m.MA_LICH_HEN AND h.TRANG_THAI <> N'Đã hủy'
    JOIN KHUNG_GIO_HEN k2 ON k2.MA_KHUNG_GIO_HEN = h.MA_KHUNG_GIO_HEN
    WHERE k2.NGAY = m.Ngay AND k2.GIO = m.Gio;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51007, @Msg, 1; END
END
GO

--| 3. MỤC 2.2.2 - BẢO VỆ THUỘC TÍNH DẪN XUẤT Ở PHÍA KHUNG GIỜ |
-- Trạng thái khung giờ được tính bằng VIEW v_KhungGioHen (mục 0) nên luôn đúng.
-- Trigger này chặn việc đổi NGAY/GIO/MA_LICH_LAM_VIEC của một khung giờ đã có
-- lịch hẹn còn hiệu lực - nếu không, lịch hẹn sẽ trỏ tới thời điểm sai lệch.
CREATE OR ALTER TRIGGER trg_KHUNG_GIO_HEN_BaoVeLichHen
ON KHUNG_GIO_HEN
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    SELECT TOP (1) @Msg = CONCAT(N'Không thể thay đổi khung giờ hẹn mã ', i.MA_KHUNG_GIO_HEN,
                                 N' vì đã có lịch hẹn còn hiệu lực đang sử dụng.')
    FROM inserted i
    JOIN deleted d ON d.MA_KHUNG_GIO_HEN = i.MA_KHUNG_GIO_HEN
    JOIN LICH_HEN h ON h.MA_KHUNG_GIO_HEN = i.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy'
    WHERE i.NGAY <> d.NGAY OR i.GIO <> d.GIO OR i.MA_LICH_LAM_VIEC <> d.MA_LICH_LAM_VIEC;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51008, @Msg, 1; END
END
GO

--| 3.1 KHUNG GIỜ PHẢI THUỘC LỊCH LÀM VIỆC CHỨA NÓ (khi TẠO và khi SỬA) |
-- Trigger ở mục 3 chỉ bảo vệ khung giờ đã có lịch còn hiệu lực khỏi bị đổi;
-- nó không kiểm tra một khung giờ MỚI (hoặc khung giờ trống) có khớp ca làm
-- việc không. Trigger này kiểm tra mọi INSERT/UPDATE: ngày của khung giờ
-- phải đúng thứ của LICH_LAM_VIEC và giờ bắt đầu phải nằm trong
-- [GIO_BAT_DAU, GIO_KET_THUC) của ca — cùng quy tắc sp_LichHen_KiemTraKhungGio
-- và trg_LICH_HEN_KiemTraRangBuoc áp dụng khi đặt lịch, nhưng chặn ngay từ
-- khi tạo/sửa dữ liệu khung giờ (kể cả truy cập trực tiếp bằng sa).
CREATE OR ALTER TRIGGER trg_KHUNG_GIO_HEN_ThuocLichLamViec
ON KHUNG_GIO_HEN
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    SELECT TOP (1) @Msg = CONCAT(N'Khung giờ hẹn mã ', i.MA_KHUNG_GIO_HEN, N' (', CONVERT(CHAR(10), i.NGAY, 103),
                                 N' lúc ', CONVERT(CHAR(5), i.GIO, 108),
                                 N') không thuộc lịch làm việc mã ', i.MA_LICH_LAM_VIEC,
                                 N': ngày phải đúng thứ của ca và giờ phải nằm trong giờ làm việc của ca.')
    FROM inserted i
    JOIN LICH_LAM_VIEC l ON l.MA_LICH_LAM_VIEC = i.MA_LICH_LAM_VIEC
    WHERE dbo.fn_ThuTrongTuan(i.NGAY) <> l.THU_TRONG_TUAN
       OR i.GIO < l.GIO_BAT_DAU
       OR i.GIO >= l.GIO_KET_THUC;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51009, @Msg, 1; END
END
GO

--| 4. THUỘC TÍNH DẪN XUẤT TIỀN/STARS (tính qua VIEW) |
-- Khi cài Phần 3 (mục 2.2.2), DON_THUOC.TONG_TIEN_THUOC/HOA_DON.TONG_THANH_TOAN
-- là bản lưu cột do trigger duy trì; các VIEW dưới đây vẫn là đối chiếu độc lập.

-- Tổng thanh toán của hóa đơn = phí khám khi lập + tổng tiền thuốc của đơn thuốc
-- thuộc cùng lịch sử y tế (thành tiền từng dòng = số lượng x đơn giá khi kê).
CREATE OR ALTER VIEW v_HoaDon
AS
SELECT hd.MA_HOA_DON,
       hd.PHUONG_THUC_TT,
       hd.TRANG_THAI_TT,
       hd.PHI_KHAM_KHI_LAP,
       hd.MA_LICH_SU_Y_TE,
       hd.PHI_KHAM_KHI_LAP + ISNULL((
           SELECT SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE)
           FROM DON_THUOC dt
           JOIN CHI_TIET_DON_THUOC ct ON ct.MA_DON_THUOC = dt.MA_DON_THUOC
           WHERE dt.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE), 0) AS TONG_THANH_TOAN
FROM HOA_DON hd;
GO

-- Tổng tiền thuốc của đơn thuốc = SUM(so luong x don gia khi ke) (thành tiền dẫn xuất).
CREATE OR ALTER VIEW v_DonThuoc
AS
SELECT dt.MA_DON_THUOC,
       dt.GHI_CHU,
       dt.MA_LICH_SU_Y_TE,
       ISNULL((SELECT SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE)
               FROM CHI_TIET_DON_THUOC ct
               WHERE ct.MA_DON_THUOC = dt.MA_DON_THUOC), 0) AS TONG_TIEN_THUOC
FROM DON_THUOC dt;
GO

-- Số sao trung bình của bác sĩ (thuộc tính dẫn xuất trên BÁC_SĨ):
-- trung bình SO_SAO qua chuỗi LỊCH_HẸN -> KHUNG_GIO_HEN -> LICH_LAM_VIEC -> BÁC_SĨ.
-- Bác sĩ chưa có đánh giá nào trả NULL (không phải 0), khớp AVG ở dashboard.
CREATE OR ALTER VIEW v_BacSi
AS
SELECT bs.MA_TAI_KHOAN AS MA_BAC_SI,
       bs.HOC_VI,
       bs.PHI_KHAM,
       bs.MA_CHUYEN_KHOA,
       bs.MA_BS_GIAM_SAT,
       (SELECT AVG(CAST(dg.SO_SAO AS DECIMAL(5, 2)))
        FROM DANH_GIA dg
        JOIN LICH_HEN lh ON lh.MA_LICH_HEN = dg.MA_LICH_HEN
        JOIN KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
        JOIN LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC
        WHERE llv.MA_BAC_SI = bs.MA_TAI_KHOAN) AS SO_SAO_TRUNG_BINH
FROM dbo.TAI_KHOAN bs WHERE bs.LOAI_TAI_KHOAN = N'Bác sĩ';
GO

--| 5. PHÂN CẤP TÀI KHOẢN — STEP 8: 8C CẤP 1 + 8D CẤP 2, MỘT QUAN HỆ (đặc tả mục 1.2 + 1.3) |
-- Thiết kế cũ (Option 8A với 5 bảng con riêng) KHÔNG thi hành được
-- total participation bằng FK/CHECK: FK CHILD->PARENT chỉ kiểm tra chiều con->cha;
-- không có chiều ngược lại, nên cha trần (parent không có con) và xóa con cuối
-- vẫn hợp lệ. SQL Server không có deferred FK/assertion ở commit.
-- Thiết kế hiện tại (BTL.sql mục 2): Step 8 theo từng chuyên biệt hóa trong MỘT
-- quan hệ TAI_KHOAN — cấp 1 (rời nhau) dùng Option 8C với thuộc tính loại duy nhất
-- LOAI_TAI_KHOAN; cấp 2 (chồng lấn) dùng Option 8D với hai thuộc tính loại Boolean
-- LA_NGUOI_QUAN_LY/LA_NGUOI_KIEM_DUYET (NOT NULL DEFAULT 0). CHECK row-local
-- CK_TK_PHAN_LOAI thi hành đúng-một-loại cấp 1, ít-nhất-một-vai-trò cấp 2 và dữ liệu
-- bắt buộc của loại đó ngay trong cùng dòng.
-- BENH_NHAN/BAC_SI/QUAN_TRI_VIEN/NGUOI_QUAN_LY/NGUOI_KIEM_DUYET là VIEW lọc.
-- Tham chiếu ngoài dùng khóa hợp thành trên TAI_KHOAN: (id, LOAI) cho bệnh nhân/
-- bác sĩ/quản trị viên và cho con trỏ người kiểm duyệt (qua cột đồng hành
-- LOAI_NGUOI_KIEM_DUYET), (id, LA_NGUOI_QUAN_LY=1) cho người quản lý. Cờ
-- LA_NGUOI_KIEM_DUYET chỉ là thuộc tính loại cấp 2 trên dòng quản trị viên, không
-- làm khóa phân loại của con trỏ kiểm duyệt (xem ghi chú ở BTL.sql mục 2 và mục 9).

-- 5.2 Thủ tục tạo tài khoản (một INSERT duy nhất vào TAI_KHOAN; vẫn giữ chữ ký
--     cũ để mã gọi không đổi). Nếu dữ liệu con không hợp lệ (vd PHI_KHAM NULL
--     cho bác sĩ) thì CHECK của TAI_KHOAN chặn toàn bộ INSERT — không còn
--     trạng thái trung gian cha-trần/con-thiếu để phải rollback hai bước.

CREATE OR ALTER PROCEDURE sp_TaiKhoan_TaoBenhNhan
    @TenDangNhap       VARCHAR(50),
    @MatKhau           VARCHAR(255),
    @HoTen             NVARCHAR(100),
    @GioiTinh          NVARCHAR(10),
    @DiaChiLienHe      NVARCHAR(255),
    @NhomMau           VARCHAR(5) = NULL,
    @MaTaiKhoanMoi     INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    INSERT INTO dbo.TAI_KHOAN
        (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, NHOM_MAU)
    VALUES
        (@TenDangNhap, @MatKhau, N'Bệnh nhân', @HoTen, @GioiTinh, @DiaChiLienHe, @NhomMau);
    SET @MaTaiKhoanMoi = CAST(SCOPE_IDENTITY() AS INT);
END
GO

CREATE OR ALTER PROCEDURE sp_TaiKhoan_TaoBacSi
    @TenDangNhap       VARCHAR(50),
    @MatKhau           VARCHAR(255),
    @HoTen             NVARCHAR(100),
    @GioiTinh          NVARCHAR(10),
    @DiaChiLienHe      NVARCHAR(255),
    @HocVi             NVARCHAR(50) = NULL,
    @PhiKham           DECIMAL(12, 2) = NULL,
    @MaChuyenKhoa      INT = NULL,
    @MaBsGiamSat       INT = NULL,
    @MaTaiKhoanMoi     INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    INSERT INTO dbo.TAI_KHOAN
        (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE,
         HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA, MA_BS_GIAM_SAT)
    VALUES
        (@TenDangNhap, @MatKhau, N'Bác sĩ', @HoTen, @GioiTinh, @DiaChiLienHe,
         @HocVi, @PhiKham, @MaChuyenKhoa, @MaBsGiamSat);
    SET @MaTaiKhoanMoi = CAST(SCOPE_IDENTITY() AS INT);
END
GO

-- Quản trị viên đơn vai trò dùng cờ 0 tường minh cho vai trò còn lại
-- (chỉ-quản-lý: 1/0; chỉ-kiểm-duyệt: 0/1) — hợp lệ vì CK_TK_LA_KIEM_DUYET nay
-- cho phép 0 và CK_TK_PHAN_LOAI chỉ đòi ít nhất một vai trò bằng 1. Trước đây
-- thủ tục này ném lỗi CHECK cho trường hợp chỉ-quản-lý (1/0).
CREATE OR ALTER PROCEDURE sp_TaiKhoan_TaoQuanTriVien
    @TenDangNhap       VARCHAR(50),
    @MatKhau           VARCHAR(255),
    @HoTen             NVARCHAR(100),
    @GioiTinh          NVARCHAR(10),
    @DiaChiLienHe      NVARCHAR(255),
    @LaNguoiQuanLy     BIT = 0,
    @LaNguoiKiemDuyet BIT = 0,
    @MaTaiKhoanMoi     INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF ISNULL(@LaNguoiQuanLy, 0) = 0 AND ISNULL(@LaNguoiKiemDuyet, 0) = 0
        THROW 52014, N'Quản trị viên phải thuộc ít nhất một vai trò: NGƯỜI_QUẢN_LÝ và/hoặc NGƯỜI_KIỂM_DUYỆT.', 1;
    INSERT INTO dbo.TAI_KHOAN
        (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE,
         LA_NGUOI_QUAN_LY, LA_NGUOI_KIEM_DUYET)
    VALUES
        (@TenDangNhap, @MatKhau, N'Quản trị viên', @HoTen, @GioiTinh, @DiaChiLienHe,
         CAST(ISNULL(@LaNguoiQuanLy, 0) AS BIT),
         CAST(ISNULL(@LaNguoiKiemDuyet, 0) AS BIT));
    SET @MaTaiKhoanMoi = CAST(SCOPE_IDENTITY() AS INT);
END
GO

-- Tài khoản ứng dụng không INSERT trực tiếp; gọi các thủ tục trên.
-- (sa/sysadmin luôn bypass quyền — tính toàn vẹn ở đây dựa vào CHECK/FK của
-- TAI_KHOAN chứ không dựa vào REVOKE.)
IF OBJECT_ID(N'dbo.TAI_KHOAN', N'U') IS NOT NULL
    REVOKE INSERT ON dbo.TAI_KHOAN FROM PUBLIC;
GO


--| 6. CHỈ LỊCH HOÀN THÀNH MỚI SINH DỮ LIỆU KHÁM (đặc tả mục 1.3) |
-- ĐÁNH_GIÁ, LỊCH_SỬ_Y_TẾ, HÓA_ĐƠN và ĐƠN_THUỐC (hai bảng sau qua LỊCH_SỬ_Y_TẾ)
-- chỉ được tạo khi LỊCH_HẸN tương ứng đã ở trạng thái 'Hoàn thành'.
-- Liên kết con->cha bất biến sau khi tạo trong các trigger mục này:
-- LICH_SU_Y_TE.MA_LICH_HEN (52015), DANH_GIA.MA_LICH_HEN (52016),
-- HOA_DON.MA_LICH_SU_Y_TE (52017), DON_THUOC.MA_LICH_SU_Y_TE (52018).
-- Kiểm tra trên cả INSERT lẫn UPDATE của các bảng con: bản INSERT-only cũ bị
-- bypass bằng cách INSERT hợp lệ rồi UPDATE MA_LICH_HEN/MA_LICH_SU_Y_TE sang
-- một lịch hẹn chưa hoàn thành. Trạng thái 'Hoàn thành' là trạng thái cuối
-- (trigger LICH_HEN chặn rời khỏi nó) nên dữ liệu đã gắn đúng không bị mất
-- hiệu lực theo thời gian.

CREATE OR ALTER TRIGGER trg_DANH_GIA_HoanThanh
ON DANH_GIA
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Không được đổi liên kết của đánh giá mã ', i.MA_DANH_GIA,
                                 N' từ lịch hẹn mã ', d.MA_LICH_HEN, N' sang lịch hẹn mã ', i.MA_LICH_HEN, N' sau khi đã tạo.')
    FROM inserted i JOIN deleted d ON d.MA_DANH_GIA = i.MA_DANH_GIA
    WHERE i.MA_LICH_HEN <> d.MA_LICH_HEN;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52016, @Msg, 1; END
    SELECT TOP (1) @Msg = CONCAT(N'Chỉ lịch hẹn đã Hoàn thành mới được tạo đánh giá (lịch hẹn mã ', i.MA_LICH_HEN, N').')
    FROM inserted i JOIN LICH_HEN lh ON lh.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE lh.TRANG_THAI <> N'Hoàn thành';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52011, @Msg, 1; END
END
GO

CREATE OR ALTER TRIGGER trg_LICH_SU_Y_TE_HoanThanh
ON LICH_SU_Y_TE
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Không được đổi liên kết của lịch sử y tế mã ', i.MA_LICH_SU_Y_TE,
                                 N' từ lịch hẹn mã ', d.MA_LICH_HEN, N' sang lịch hẹn mã ', i.MA_LICH_HEN, N' sau khi đã tạo.')
    FROM inserted i JOIN deleted d ON d.MA_LICH_SU_Y_TE = i.MA_LICH_SU_Y_TE
    WHERE i.MA_LICH_HEN <> d.MA_LICH_HEN;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52015, @Msg, 1; END
    SELECT TOP (1) @Msg = CONCAT(N'Chỉ lịch hẹn đã Hoàn thành mới được tạo lịch sử y tế (lịch hẹn mã ', i.MA_LICH_HEN, N').')
    FROM inserted i JOIN LICH_HEN lh ON lh.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE lh.TRANG_THAI <> N'Hoàn thành';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52012, @Msg, 1; END
END
GO

CREATE OR ALTER TRIGGER trg_HOA_DON_HoanThanh
ON HOA_DON
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Không được đổi liên kết của hóa đơn mã ', i.MA_HOA_DON,
                                 N' từ lịch sử y tế mã ', d.MA_LICH_SU_Y_TE, N' sang lịch sử y tế mã ', i.MA_LICH_SU_Y_TE, N' sau khi đã tạo.')
    FROM inserted i JOIN deleted d ON d.MA_HOA_DON = i.MA_HOA_DON
    WHERE i.MA_LICH_SU_Y_TE <> d.MA_LICH_SU_Y_TE;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52017, @Msg, 1; END
    SELECT TOP (1) @Msg = CONCAT(N'Chỉ lịch hẹn đã Hoàn thành mới được phát sinh hóa đơn (lịch sử y tế mã ', i.MA_LICH_SU_Y_TE, N').')
    FROM inserted i
    JOIN LICH_SU_Y_TE ls ON ls.MA_LICH_SU_Y_TE = i.MA_LICH_SU_Y_TE
    JOIN LICH_HEN lh ON lh.MA_LICH_HEN = ls.MA_LICH_HEN
    WHERE lh.TRANG_THAI <> N'Hoàn thành';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52013, @Msg, 1; END
END
GO

CREATE OR ALTER TRIGGER trg_DON_THUOC_HoanThanh
ON DON_THUOC
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Không được đổi liên kết của đơn thuốc mã ', i.MA_DON_THUOC,
                                 N' từ lịch sử y tế mã ', d.MA_LICH_SU_Y_TE, N' sang lịch sử y tế mã ', i.MA_LICH_SU_Y_TE, N' sau khi đã tạo.')
    FROM inserted i JOIN deleted d ON d.MA_DON_THUOC = i.MA_DON_THUOC
    WHERE i.MA_LICH_SU_Y_TE <> d.MA_LICH_SU_Y_TE;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52018, @Msg, 1; END
    SELECT TOP (1) @Msg = CONCAT(N'Chỉ lịch hẹn đã Hoàn thành mới được phát sinh đơn thuốc (lịch sử y tế mã ', i.MA_LICH_SU_Y_TE, N').')
    FROM inserted i
    JOIN LICH_SU_Y_TE ls ON ls.MA_LICH_SU_Y_TE = i.MA_LICH_SU_Y_TE
    JOIN LICH_HEN lh ON lh.MA_LICH_HEN = ls.MA_LICH_HEN
    WHERE lh.TRANG_THAI <> N'Hoàn thành';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52019, @Msg, 1; END
END
GO

--| 6.1 ĐỒNG BỘ GIÁ TẠI THỜI ĐIỂM LẬP (đặc tả mục 1.3) |
-- PHI_KHAM_KHI_LAP phải bằng đúng PHI_KHAM hiện tại của bác sĩ phụ trách lượt
-- khám (chuỗi HOA_DON -> LICH_SU_Y_TE -> LICH_HEN -> KHUNG_GIO_HEN ->
-- LICH_LAM_VIEC -> TAI_KHOAN bác sĩ) tại thời điểm lập hóa đơn;
-- DON_GIA_KHI_KE phải bằng đúng DON_GIA hiện tại của THUOC tại thời điểm kê.
-- Chỉ kiểm tra khi lập/kê (INSERT) và khi UPDATE thực sự đổi cột snapshot
-- hoặc cột liên kết xác định giá hiện tại: các cột này được so với deleted
-- để lọc đúng dòng cần kiểm tra (trigger DML của SQL Server không có cú
-- pháp UPDATE OF danh sách cột). Đổi giá về sau (PHI_KHAM/DON_GIA) không
-- làm mất hiệu lực các chứng từ đã lập, và không chặn các cập nhật không
-- liên quan tới giá như đánh dấu đã thanh toán hay sửa số lượng — đó là
-- bản chất của giá trị "snapshot" khi lập/kê.
CREATE OR ALTER TRIGGER trg_HOA_DON_PhiKhamSnapshot
ON HOA_DON
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Phí khám khi lập (', CONVERT(VARCHAR(30), i.PHI_KHAM_KHI_LAP),
                                 N') phải bằng đúng phí khám hiện tại của bác sĩ phụ trách lượt khám (',
                                 CONVERT(VARCHAR(30), bs.PHI_KHAM), N').')
    FROM inserted i
    LEFT JOIN deleted d ON d.MA_HOA_DON = i.MA_HOA_DON
    JOIN LICH_SU_Y_TE ls ON ls.MA_LICH_SU_Y_TE = i.MA_LICH_SU_Y_TE
    JOIN LICH_HEN lh ON lh.MA_LICH_HEN = ls.MA_LICH_HEN
    JOIN KHUNG_GIO_HEN k ON k.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
    JOIN LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = k.MA_LICH_LAM_VIEC
    JOIN dbo.TAI_KHOAN bs ON bs.MA_TAI_KHOAN = llv.MA_BAC_SI
    WHERE (d.MA_HOA_DON IS NULL
           OR i.PHI_KHAM_KHI_LAP <> d.PHI_KHAM_KHI_LAP
           OR i.MA_LICH_SU_Y_TE <> d.MA_LICH_SU_Y_TE)
      AND (bs.PHI_KHAM IS NULL OR i.PHI_KHAM_KHI_LAP <> bs.PHI_KHAM);
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52050, @Msg, 1; END
END
GO

CREATE OR ALTER TRIGGER trg_CHI_TIET_DON_THUOC_DonGiaSnapshot
ON CHI_TIET_DON_THUOC
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Đơn giá khi kê (', CONVERT(VARCHAR(30), i.DON_GIA_KHI_KE),
                                 N') phải bằng đúng đơn giá hiện tại của thuốc mã ', i.MA_THUOC,
                                 N' (', CONVERT(VARCHAR(30), t.DON_GIA), N').')
    FROM inserted i
    LEFT JOIN deleted d ON d.MA_DON_THUOC = i.MA_DON_THUOC AND d.SO_THU_TU = i.SO_THU_TU
    JOIN THUOC t ON t.MA_THUOC = i.MA_THUOC
    WHERE (d.MA_DON_THUOC IS NULL
           OR i.DON_GIA_KHI_KE <> d.DON_GIA_KHI_KE
           OR i.MA_THUOC <> d.MA_THUOC
           OR i.MA_DON_THUOC <> d.MA_DON_THUOC)
      AND i.DON_GIA_KHI_KE <> t.DON_GIA;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52051, @Msg, 1; END
END
GO

--| 7. TỒN KHO THUỐC (đặc tả mục 1.3) |
-- Tổng số lượng của cùng một loại thuốc trong một ĐƠN THUỐC không vượt quá
-- số lượng tồn hiện có. Kiểm tra sau INSERT/UPDATE của từng dòng thuốc.
CREATE OR ALTER TRIGGER trg_CHI_TIET_DON_THUOC_TonKho
ON CHI_TIET_DON_THUOC
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400), @LockDummy INT;

    -- Khóa dòng THUOC (UPDLOCK + HOLDLOCK) trước khi đọc tồn: các phiên kê
    -- cùng một thuốc được tuần tự hóa theo dòng THUOC, phiên sau chờ phiên
    -- trước kết thúc rồi mới tổng kiểm tra tồn, tránh race vượt tồn.
    SELECT @LockDummy = 1 FROM dbo.THUOC t WITH (UPDLOCK, HOLDLOCK)
    JOIN (SELECT DISTINCT MA_THUOC FROM inserted) m ON m.MA_THUOC = t.MA_THUOC;

    SELECT TOP (1) @Msg = CONCAT(N'Thuốc mã ', m.MA_THUOC,
                                 N': tổng số lượng trong đơn (', s.TongSoLuong,
                                 N') vượt quá số lượng tồn (', t.SO_LUONG_TON, N').')
    FROM (SELECT DISTINCT MA_DON_THUOC, MA_THUOC FROM inserted) m
    JOIN THUOC t ON t.MA_THUOC = m.MA_THUOC
    CROSS APPLY (SELECT SUM(ct.SO_LUONG) AS TongSoLuong
                 FROM CHI_TIET_DON_THUOC ct
                 WHERE ct.MA_DON_THUOC = m.MA_DON_THUOC AND ct.MA_THUOC = m.MA_THUOC) s
    WHERE s.TongSoLuong > t.SO_LUONG_TON;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52020, @Msg, 1; END
END
GO

--| 7.1 TỒN KHO KHÔNG BỊ LÁCH BẰNG CÁCH GIẢM TỒN (đặc tả mục 1.3) |
-- Trigger ở mục 7 chặn kê vượt tồn, nhưng UPDATE THUOC.SO_LUONG_TON xuống
-- thấp hơn tổng đã kê trong một đơn thuốc vẫn qua được. Trigger này chặn
-- giảm tồn (chỉ khi SO_LUONG_TON thực sự thay đổi) xuống dưới tổng số lượng
-- của từng (đơn thuốc, thuốc) hiện có. Các cột khác của THUOC (giá, hướng
-- dẫn...) sửa bình thường — giá mới chỉ áp cho lượt kê sau (snapshot 6.1).
CREATE OR ALTER TRIGGER trg_THUOC_TonKhongThieuChoDonThuoc
ON THUOC
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    SELECT TOP (1) @Msg = CONCAT(N'Thuốc mã ', i.MA_THUOC,
                                 N': số lượng tồn mới (', i.SO_LUONG_TON,
                                 N') thấp hơn tổng đã kê trong đơn thuốc mã ', ct.MA_DON_THUOC,
                                 N' (', s.TongSoLuong, N').')
    FROM inserted i
    JOIN deleted d ON d.MA_THUOC = i.MA_THUOC
    CROSS APPLY (SELECT ct2.MA_DON_THUOC, SUM(ct2.SO_LUONG) AS TongSoLuong
                 FROM CHI_TIET_DON_THUOC ct2
                 WHERE ct2.MA_THUOC = i.MA_THUOC
                 GROUP BY ct2.MA_DON_THUOC) s
    JOIN CHI_TIET_DON_THUOC ct ON ct.MA_DON_THUOC = s.MA_DON_THUOC AND ct.MA_THUOC = i.MA_THUOC
    WHERE i.SO_LUONG_TON <> d.SO_LUONG_TON
      AND s.TongSoLuong > i.SO_LUONG_TON;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52021, @Msg, 1; END
END
GO

--| 8. CA LÀM VIỆC KHÔNG CHỒNG LẤN (đặc tả mục 1.3) |
-- Các ca của cùng một bác sĩ trong cùng một thứ trong tuần không được giao thời gian.
CREATE OR ALTER TRIGGER trg_LICH_LAM_VIEC_KhongChongLan
ON LICH_LAM_VIEC
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400), @LockDummy INT;

    -- Khóa dòng bác sĩ (UPDLOCK + HOLDLOCK) trước khi kiểm tra chồng lấn:
    -- các phiên nhập ca cho cùng một bác sĩ được tuần tự hóa theo dòng
    -- TAI_KHOAN của bác sĩ, phiên sau chờ phiên trước kết thúc rồi mới
    -- kiểm tra giao thời gian, tránh race tạo hai ca chồng lấn.
    SELECT @LockDummy = 1 FROM dbo.TAI_KHOAN bs WITH (UPDLOCK, HOLDLOCK)
    JOIN (SELECT DISTINCT MA_BAC_SI FROM inserted) m ON m.MA_BAC_SI = bs.MA_TAI_KHOAN;

    SELECT TOP (1) @Msg = CONCAT(N'Ca làm việc của bác sĩ mã ', i.MA_BAC_SI,
                                 N' thứ ', i.THU_TRONG_TUAN,
                                 N' chồng lấn thời gian với ca mã ', o.MA_LICH_LAM_VIEC, N'.')
    FROM inserted i
    JOIN LICH_LAM_VIEC o ON o.MA_BAC_SI = i.MA_BAC_SI
                        AND o.THU_TRONG_TUAN = i.THU_TRONG_TUAN
                        AND o.MA_LICH_LAM_VIEC <> i.MA_LICH_LAM_VIEC
                        AND i.GIO_BAT_DAU < o.GIO_KET_THUC
                        AND i.GIO_KET_THUC > o.GIO_BAT_DAU;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52030, @Msg, 1; END
END
GO

--| 8.1 SỬA CA LÀM VIỆC KHÔNG ĐƯỢC LÀM HỎNG KHUNG GIỜ ĐÃ SINH |
-- Đổi thứ/giờ của LICH_LAM_VIEC có thể khiến các KHUNG_GIO_HEN đã sinh không
-- còn thuộc ca (sai thứ, ra ngoài giờ làm việc); đổi bác sĩ của ca có lịch
-- còn hiệu lực sẽ âm thầm chuyển các lịch hẹn đó sang bác sĩ khác. Chặn cả
-- hai đường bypass này: (a) định nghĩa ca mới phải vẫn chứa mọi khung giờ đã
-- sinh từ ca; (b) bác sĩ của ca chỉ đổi được khi không còn lịch hẹn hiệu lực
-- nào trên các khung giờ của ca. Cập nhật không liên quan (không đổi các
-- cột này) không bị ảnh hưởng.
CREATE OR ALTER TRIGGER trg_LICH_LAM_VIEC_BaoVeKhungGio
ON LICH_LAM_VIEC
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    SELECT TOP (1) @Msg = CONCAT(N'Không thể sửa lịch làm việc mã ', i.MA_LICH_LAM_VIEC,
                                 N': khung giờ hẹn mã ', k.MA_KHUNG_GIO_HEN,
                                 N' sẽ không còn thuộc ca làm việc sau khi sửa.')
    FROM inserted i
    JOIN deleted d ON d.MA_LICH_LAM_VIEC = i.MA_LICH_LAM_VIEC
    JOIN KHUNG_GIO_HEN k ON k.MA_LICH_LAM_VIEC = i.MA_LICH_LAM_VIEC
    WHERE (i.THU_TRONG_TUAN <> d.THU_TRONG_TUAN OR i.GIO_BAT_DAU <> d.GIO_BAT_DAU OR i.GIO_KET_THUC <> d.GIO_KET_THUC)
      AND (dbo.fn_ThuTrongTuan(k.NGAY) <> i.THU_TRONG_TUAN
        OR k.GIO < i.GIO_BAT_DAU
        OR k.GIO >= i.GIO_KET_THUC);
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51010, @Msg, 1; END

    SELECT TOP (1) @Msg = CONCAT(N'Không thể đổi bác sĩ của lịch làm việc mã ', i.MA_LICH_LAM_VIEC,
                                 N' vì ca đã có lịch hẹn còn hiệu lực đang sử dụng.')
    FROM inserted i
    JOIN deleted d ON d.MA_LICH_LAM_VIEC = i.MA_LICH_LAM_VIEC
    JOIN KHUNG_GIO_HEN k ON k.MA_LICH_LAM_VIEC = i.MA_LICH_LAM_VIEC
    JOIN LICH_HEN h ON h.MA_KHUNG_GIO_HEN = k.MA_KHUNG_GIO_HEN AND h.TRANG_THAI <> N'Đã hủy'
    WHERE i.MA_BAC_SI <> d.MA_BAC_SI;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51011, @Msg, 1; END
END
GO

--| 9. KIỂU CỦA NGƯỜI GIÁM SÁT / NGƯỜI KIỂM DUYỆT + GIÁM SÁT KHÔNG TẠO CHU TRÌNH |
-- (đặc tả mục 1.3)
-- FK_TK_GIAM_SAT chỉ kiểm tra MA_BS_GIAM_SAT tồn tại trong TAI_KHOAN — nó có
-- thể trỏ tới bệnh nhân/quản trị viên. Tương tự FK con trỏ kiểm duyệt chỉ
-- kiểm tra đích là quản trị viên, chưa đảm bảo đích đang giữ vai trò kiểm
-- duyệt. Hai trigger đầu mục này kiểm tra kiểu/vai trò của đích ngay trên
-- TAI_KHOAN (kể cả truy cập trực tiếp bằng sa), đồng thời chặn hạ vai trò
-- kiểm duyệt của một tài khoản đang được tài khoản khác trỏ tới.
CREATE OR ALTER TRIGGER trg_TAI_KHOAN_GiamSatLaBacSi
ON dbo.TAI_KHOAN
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    SELECT TOP (1) @Msg = CONCAT(N'Người giám sát mã ', i.MA_BS_GIAM_SAT,
                                 N' của bác sĩ mã ', i.MA_TAI_KHOAN,
                                 N' phải là một bác sĩ.')
    FROM inserted i
    JOIN dbo.TAI_KHOAN s ON s.MA_TAI_KHOAN = i.MA_BS_GIAM_SAT
    WHERE i.MA_BS_GIAM_SAT IS NOT NULL
      AND (i.LOAI_TAI_KHOAN <> N'Bác sĩ' OR s.LOAI_TAI_KHOAN <> N'Bác sĩ');
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52041, @Msg, 1; END
END
GO

CREATE OR ALTER TRIGGER trg_TAI_KHOAN_NguoiKiemDuyetHopLe
ON dbo.TAI_KHOAN
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    -- Đích của con trỏ kiểm duyệt phải đang giữ vai trò người kiểm duyệt.
    SELECT TOP (1) @Msg = CONCAT(N'Người kiểm duyệt mã ', i.MA_NGUOI_KIEM_DUYET,
                                 N' của tài khoản mã ', i.MA_TAI_KHOAN,
                                 N' phải là quản trị viên đang giữ vai trò NGƯỜI_KIỂM_DUYỆT.')
    FROM inserted i
    JOIN dbo.TAI_KHOAN r ON r.MA_TAI_KHOAN = i.MA_NGUOI_KIEM_DUYET
    WHERE i.MA_NGUOI_KIEM_DUYET IS NOT NULL
      AND (r.LOAI_TAI_KHOAN <> N'Quản trị viên' OR r.LA_NGUOI_KIEM_DUYET <> 1);
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52042, @Msg, 1; END

    -- Không hạ vai trò kiểm duyệt (1 -> 0/NULL) của một tài khoản đang được
    -- tài khoản khác trỏ tới làm người kiểm duyệt.
    SELECT TOP (1) @Msg = CONCAT(N'Không thể gỡ vai trò NGƯỜI_KIỂM_DUYỆT của tài khoản mã ',
                                 i.MA_TAI_KHOAN, N' vì tài khoản mã ', r.MA_TAI_KHOAN,
                                 N' đang được người này kiểm duyệt.')
    FROM inserted i
    JOIN deleted d ON d.MA_TAI_KHOAN = i.MA_TAI_KHOAN
    JOIN dbo.TAI_KHOAN r ON r.MA_NGUOI_KIEM_DUYET = i.MA_TAI_KHOAN
    WHERE d.LA_NGUOI_KIEM_DUYET = 1 AND i.LA_NGUOI_KIEM_DUYET <> 1;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52043, @Msg, 1; END
END
GO

-- 9.1 GIÁM SÁT KHÔNG TẠO CHU TRÌNH — CTE đệ quy có điểm dừng tường minh.
-- Tự giám sát đã bị chặn bởi CK_TK_GIAM_SAT_KHAC_BAN_THAN; trigger này chặn
-- chu trình dài hơn (A giám sát B, B giám sát A...). Bản UNION ALL cũ chỉ
-- dừng khi quay lại điểm bắt đầu: nếu chuỗi đi vào một chu trình sẵn có
-- KHÔNG chứa điểm bắt đầu (A -> B -> C -> B), đệ quy không bao giờ dừng và
-- chạm giới hạn 100 (lỗi 530) thay vì báo chu trình. Bản này mang theo đường
-- đi đã thăm (DuongDan) và không đi tiếp vào một đỉnh đã thăm, kèm chặn độ
-- sâu; chu trình được phát hiện ở bước cuối (đỉnh hiện tại trỏ tới một đỉnh
-- đã có trong đường đi) và luôn kết thúc.
CREATE OR ALTER TRIGGER trg_BAC_SI_GiamSatKhongChuTrinh
ON dbo.TAI_KHOAN
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    ;WITH ChuTrinh AS (
        SELECT i.MA_TAI_KHOAN AS BatDau,
               i.MA_BS_GIAM_SAT AS HienTai,
               CAST(N'/' + CAST(i.MA_TAI_KHOAN AS NVARCHAR(20)) + N'/'
                    + CAST(i.MA_BS_GIAM_SAT AS NVARCHAR(20)) + N'/' AS NVARCHAR(4000)) AS DuongDan,
               1 AS Bac
        FROM inserted i
        WHERE i.LOAI_TAI_KHOAN = N'Bác sĩ' AND i.MA_BS_GIAM_SAT IS NOT NULL
        UNION ALL
        SELECT c.BatDau,
               b.MA_BS_GIAM_SAT,
               CAST(c.DuongDan + CAST(b.MA_BS_GIAM_SAT AS NVARCHAR(20)) + N'/' AS NVARCHAR(4000)),
               c.Bac + 1
        FROM ChuTrinh c
        JOIN dbo.TAI_KHOAN b ON b.MA_TAI_KHOAN = c.HienTai
        WHERE b.MA_BS_GIAM_SAT IS NOT NULL
          AND c.Bac < 300
          AND CHARINDEX(N'/' + CAST(b.MA_BS_GIAM_SAT AS NVARCHAR(20)) + N'/', c.DuongDan) = 0
    )
    SELECT TOP (1) @Msg = CONCAT(N'Quan hệ giám sát tạo chu trình: bác sĩ mã ', c.BatDau, N'.')
    FROM ChuTrinh c
    JOIN dbo.TAI_KHOAN cur ON cur.MA_TAI_KHOAN = c.HienTai
    WHERE cur.MA_BS_GIAM_SAT IS NOT NULL
      AND CHARINDEX(N'/' + CAST(cur.MA_BS_GIAM_SAT AS NVARCHAR(20)) + N'/', c.DuongDan) > 0
    OPTION (MAXRECURSION 1000);
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52040, @Msg, 1; END
END
GO
