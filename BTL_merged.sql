-- ============================================================================
-- FILE GỘP: BTL.sql + btl2_lich_hen_2.1_2.2.sql (faithful theo lược đồ + đặc tả + Option 8C typed-key)
-- Chạy toàn bộ file này trên SQL Server.
-- ============================================================================

-- ============================================================================
-- HỆ THỐNG ĐẶT LỊCH KHÁM BỆNH & QUẢN LÝ HỒ SƠ Y TẾ (SQL SERVER)
-- Bản faithful theo lược đồ quan hệ (LuocDo_CSDL_QuanHe-v3.xml): 15 bảng vật lý + 5 VIEW lớp con/role,
-- khóa chính/khóa ngoại đúng như hình. Thuộc tính dẫn xuất (số sao trung bình,
-- tổng thanh toán, tổng tiền thuốc, thành tiền, trạng thái khung giờ) KHÔNG
-- lưu cột mà tính qua VIEW/FUNCTION (xem btl2_lich_hen_2.1_2.2.sql).
-- KHUNG_GIO_HEN.GIO là THỜI ĐIỂM BẮT ĐẦU của lượt khám (đặc tả không quy định
-- thời lượng khung giờ); hai lịch hẹn của cùng bệnh nhân trùng nhau khi cùng
-- ngày và cùng giờ bắt đầu.
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF DB_ID(N'QL_PHONG_KHAM') IS NULL
BEGIN
    CREATE DATABASE QL_PHONG_KHAM;
END
GO

USE QL_PHONG_KHAM;
GO

-- ============================================================================
-- 1. SCRIPT RESET: XÓA CÁC ĐỐI TƯỢNG THEO THỨ TỰ NGƯỢC (CON TRƯỚC, CHA SAU)
--    Xóa view/function của btl2 trước, xóa bảng con trước để không vướng FK.
-- ============================================================================
DROP VIEW IF EXISTS v_KhungGioHen;
DROP VIEW IF EXISTS v_HoaDon;
DROP VIEW IF EXISTS v_DonThuoc;
DROP VIEW IF EXISTS v_BacSi;
DROP VIEW IF EXISTS BENH_NHAN;
DROP VIEW IF EXISTS BAC_SI;
DROP VIEW IF EXISTS QUAN_TRI_VIEN;
DROP VIEW IF EXISTS NGUOI_QUAN_LY;
DROP VIEW IF EXISTS NGUOI_KIEM_DUYET;
DROP FUNCTION IF EXISTS dbo.fn_ThuTrongTuan;
DROP PROCEDURE IF EXISTS sp_LichHen_Them;
DROP PROCEDURE IF EXISTS sp_LichHen_Sua;
DROP PROCEDURE IF EXISTS sp_LichHen_Xoa;
DROP PROCEDURE IF EXISTS sp_LichHen_KiemTraKhungGio;
DROP PROCEDURE IF EXISTS sp_TaiKhoan_TaoBenhNhan;
DROP PROCEDURE IF EXISTS sp_TaiKhoan_TaoBacSi;
DROP PROCEDURE IF EXISTS sp_TaiKhoan_TaoQuanTriVien;
-- Vòng FK TAI_KHOAN <-> NGUOI_KIEM_DUYET phải cắt trước khi DROP bảng.
IF OBJECT_ID(N'dbo.FK_TK_NGUOI_KIEM_DUYET', N'F') IS NOT NULL
    ALTER TABLE dbo.TAI_KHOAN DROP CONSTRAINT FK_TK_NGUOI_KIEM_DUYET;
IF OBJECT_ID(N'dbo.FK_TK_NGUOI_KIEM_DUYET_LOAI', N'F') IS NOT NULL
    ALTER TABLE dbo.TAI_KHOAN DROP CONSTRAINT FK_TK_NGUOI_KIEM_DUYET_LOAI;
IF OBJECT_ID(N'dbo.CK_TK_KIEM_DUYET_CAP', N'C') IS NOT NULL
    ALTER TABLE dbo.TAI_KHOAN DROP CONSTRAINT CK_TK_KIEM_DUYET_CAP;
IF OBJECT_ID(N'dbo.FK_TK_CHUYEN_KHOA', N'F') IS NOT NULL
    ALTER TABLE dbo.TAI_KHOAN DROP CONSTRAINT FK_TK_CHUYEN_KHOA;
GO
DROP TABLE IF EXISTS NHAT_KY_DANG_NHAP;
DROP TABLE IF EXISTS SDT_TAI_KHOAN;
DROP TABLE IF EXISTS DI_UNG_BENH_NHAN;
DROP TABLE IF EXISTS CHI_TIET_DON_THUOC;
DROP TABLE IF EXISTS THUOC_THAY_THE;
DROP TABLE IF EXISTS DON_THUOC;
DROP TABLE IF EXISTS HOA_DON;
DROP TABLE IF EXISTS DANH_GIA;
DROP TABLE IF EXISTS LICH_SU_Y_TE;
DROP TABLE IF EXISTS LICH_HEN;
DROP TABLE IF EXISTS KHUNG_GIO_HEN;
DROP TABLE IF EXISTS LICH_LAM_VIEC;
-- (BAC_SI/BENH_NHAN/QUAN_TRI_VIEN/... là VIEW, đã DROP ở đầu mục 1)
DROP TABLE IF EXISTS CHUYEN_KHOA;
DROP TABLE IF EXISTS THUOC;
DROP TABLE IF EXISTS TAI_KHOAN;
GO

-- ============================================================================
-- 2. TẠO BẢNG (true Single Table Inheritance cho phân cấp tài khoản)
--    TAI_KHOAN là bảng duy nhất chứa mọi lớp con. Một cột loại duy nhất và
--    CHECK theo từng dòng thi hành total + disjoint: mỗi dòng chỉ có thể thuộc
--    đúng một loại, và dữ liệu riêng của loại đó phải có mặt trong cùng dòng.
--    BENH_NHAN/BAC_SI/QUAN_TRI_VIEN/NGUOI_QUAN_LY/NGUOI_KIEM_DUYET được tạo
--    thành VIEW lọc theo loại ở cuối mục 2; các FK typed-key trỏ vào chúng
--    không thể vì FK không tham chiếu VIEW, nên tham chiếu nghiệp vụ dùng
--    khóa hợp thành (id, LOAI/role='1') trên TAI_KHOAN.
--    NOTE ON '20 BẢNG': số bảng vật lý còn 15 (5 bảng lớp con/role gộp vào
--    TAI_KHOAN). VIEW giữ lại các tên BENH_NHAN, BAC_SI, QUAN_TRI_VIEN,
--    NGUOI_QUAN_LY, NGUOI_KIEM_DUYET cho mã ứng dụng cũ.
-- ============================================================================

-- Bảng 1: TÀI_KHOẢN (superclass + mọi subclass trong cùng một bảng vật lý)
-- Cấu trúc typed-key vẫn được dùng cho các tham chiếu ngoài:
--   (MA_TAI_KHOAN, LOAI_TAI_KHOAN)         -> patient/doctor/admin target
--   (MA_TAI_KHOAN, LA_NGUOI_QUAN_LY='1')  -> manager target
--   (MA_TAI_KHOAN, LA_NGUOI_KIEM_DUYET='1')-> reviewer target
-- CHECK dưới đây là row-local và được SQL Server thi hành ngay khi INSERT/UPDATE,
-- kể cả với sa: không còn trạng thái "cha trần" trung gian.
CREATE TABLE dbo.TAI_KHOAN (
    MA_TAI_KHOAN       INT IDENTITY(1,1) NOT NULL,
    TEN_DANG_NHAP      VARCHAR(50)   NOT NULL,
    MAT_KHAU           VARCHAR(255)  NOT NULL,
    LOAI_TAI_KHOAN     NVARCHAR(30)  NOT NULL
        CONSTRAINT CK_TK_LOAI CHECK (LOAI_TAI_KHOAN IN (N'Bệnh nhân', N'Bác sĩ', N'Quản trị viên')),
    HO_TEN             NVARCHAR(100) NOT NULL,
    GIOI_TINH          NVARCHAR(10)  NOT NULL
        CONSTRAINT CK_TK_GIOITINH CHECK (GIOI_TINH IN (N'Nam', N'Nữ', N'Khác')),
    DIA_CHI_LIEN_HE    NVARCHAR(255) NOT NULL,
    NGAY_TAO           DATETIME      NOT NULL DEFAULT GETDATE(),
    NGAY_CAP_NHAT      DATETIME      NOT NULL DEFAULT GETDATE(),
    MA_NGUOI_KIEM_DUYET INT          NULL,
    LA_NGUOI_KIEM_DUYET BIT          NULL
        CONSTRAINT CK_TK_LA_KIEM_DUYET CHECK (LA_NGUOI_KIEM_DUYET IS NULL OR LA_NGUOI_KIEM_DUYET = 1),
    LOAI_NGUOI_KIEM_DUYET NVARCHAR(30) NULL
        CONSTRAINT CK_TK_LOAI_KIEM_DUYET CHECK (LOAI_NGUOI_KIEM_DUYET IS NULL OR LOAI_NGUOI_KIEM_DUYET = N'Quản trị viên'),
    -- Thuộc tính riêng của BENH_NHAN
    NHOM_MAU           VARCHAR(5)    NULL
        CONSTRAINT CK_TK_NHOMMAU CHECK (NHOM_MAU IS NULL OR NHOM_MAU IN ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-')),
    -- Thuộc tính riêng của BAC_SI
    HOC_VI             NVARCHAR(50)  NULL,
    PHI_KHAM           DECIMAL(12,2) NULL
        CONSTRAINT CK_TK_PHIKHAM CHECK (PHI_KHAM IS NULL OR PHI_KHAM > 0),
    MA_CHUYEN_KHOA     INT           NULL,
    MA_BS_GIAM_SAT     INT           NULL,
    -- Thuộc tính riêng của QUAN_TRI_VIEN (hai cờ vai trò, chồng lấn)
    LA_NGUOI_QUAN_LY   BIT           NULL
        CONSTRAINT CK_TK_LA_QUAN_LY CHECK (LA_NGUOI_QUAN_LY IS NULL OR LA_NGUOI_QUAN_LY IN (0,1)),
    CONSTRAINT PK_TAI_KHOAN PRIMARY KEY (MA_TAI_KHOAN),
    CONSTRAINT UQ_TK_TEN_DANG_NHAP UNIQUE (TEN_DANG_NHAP),
    CONSTRAINT UQ_TK_ID_LOAI UNIQUE (MA_TAI_KHOAN, LOAI_TAI_KHOAN),
    CONSTRAINT UQ_TK_ID_QL UNIQUE (MA_TAI_KHOAN, LA_NGUOI_QUAN_LY),
    CONSTRAINT UQ_TK_ID_KD UNIQUE (MA_TAI_KHOAN, LA_NGUOI_KIEM_DUYET),
    CONSTRAINT UQ_TK_ID_KD_LOAI UNIQUE (MA_TAI_KHOAN, LOAI_NGUOI_KIEM_DUYET),
    CONSTRAINT CK_TK_CAPNHAT CHECK (NGAY_CAP_NHAT >= NGAY_TAO),
    CONSTRAINT CK_TK_GIAM_SAT_KHAC_BAN_THAN CHECK (MA_BS_GIAM_SAT IS NULL OR MA_BS_GIAM_SAT <> MA_TAI_KHOAN),
    CONSTRAINT CK_TK_KIEM_DUYET_CAP CHECK (
        (MA_NGUOI_KIEM_DUYET IS NULL AND LOAI_NGUOI_KIEM_DUYET IS NULL AND (LA_NGUOI_KIEM_DUYET IS NULL OR LOAI_TAI_KHOAN = N'Quản trị viên'))
     OR (MA_NGUOI_KIEM_DUYET IS NOT NULL AND LA_NGUOI_KIEM_DUYET = 1 AND LOAI_NGUOI_KIEM_DUYET = N'Quản trị viên')),
    CONSTRAINT CK_TK_PHAN_LOAI CHECK (
        (LOAI_TAI_KHOAN = N'Bệnh nhân'
            AND NHOM_MAU IS NOT NULL
            AND HOC_VI IS NULL AND PHI_KHAM IS NULL AND MA_CHUYEN_KHOA IS NULL AND MA_BS_GIAM_SAT IS NULL
            AND LA_NGUOI_QUAN_LY IS NULL AND (LA_NGUOI_KIEM_DUYET IS NULL OR LA_NGUOI_KIEM_DUYET = 1))
     OR (LOAI_TAI_KHOAN = N'Bác sĩ'
            AND PHI_KHAM IS NOT NULL AND MA_CHUYEN_KHOA IS NOT NULL
            AND NHOM_MAU IS NULL
            AND LA_NGUOI_QUAN_LY IS NULL AND (LA_NGUOI_KIEM_DUYET IS NULL OR LA_NGUOI_KIEM_DUYET = 1))
     OR (LOAI_TAI_KHOAN = N'Quản trị viên'
            AND (LA_NGUOI_QUAN_LY = 1 OR LA_NGUOI_KIEM_DUYET = 1)
            AND NHOM_MAU IS NULL
            AND HOC_VI IS NULL AND PHI_KHAM IS NULL AND MA_CHUYEN_KHOA IS NULL AND MA_BS_GIAM_SAT IS NULL)
    )
);

-- Bảng 2: SĐT_TÀI_KHOẢN (thuộc tính đa trị -> bảng con, PK kết hợp)
CREATE TABLE dbo.SDT_TAI_KHOAN (
    MA_TAI_KHOAN    INT          NOT NULL,
    SO_DIEN_THOAI   VARCHAR(15)  NOT NULL,
    CONSTRAINT PK_SDT_TAI_KHOAN PRIMARY KEY (MA_TAI_KHOAN, SO_DIEN_THOAI),
    CONSTRAINT FK_SDT_TAI_KHOAN FOREIGN KEY (MA_TAI_KHOAN) REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN)
);

-- Bảng 4 (số cũ): DỊ ỨNG BỆNH NHÂN (FK hợp thành tới bệnh nhân)
CREATE TABLE dbo.DI_UNG_BENH_NHAN (
    MA_BENH_NHAN    INT           NOT NULL,
    LOAI_TAI_KHOAN  NVARCHAR(30)  NOT NULL
        CONSTRAINT CK_DIUNG_LOAI CHECK (LOAI_TAI_KHOAN = N'Bệnh nhân'),
    DI_UNG          NVARCHAR(100) NOT NULL,
    CONSTRAINT PK_DI_UNG_BENH_NHAN PRIMARY KEY (MA_BENH_NHAN, DI_UNG),
    CONSTRAINT FK_DIUNG_BENH_NHAN FOREIGN KEY (MA_BENH_NHAN, LOAI_TAI_KHOAN)
        REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN, LOAI_TAI_KHOAN)
);

-- Bảng 9 (theo số cũ): CHUYÊN_KHOA (tham chiếu manager qua khóa hợp thành)
CREATE TABLE dbo.CHUYEN_KHOA (
    MA_CHUYEN_KHOA    INT IDENTITY(1,1) PRIMARY KEY,
    TEN_CHUYEN_KHOA   NVARCHAR(100) NOT NULL UNIQUE,
    GIA_THAM_CHIEU    DECIMAL(12, 2) NOT NULL
        CONSTRAINT CK_CK_GIA CHECK (GIA_THAM_CHIEU > 0),
    NGAY_TAO          DATETIME      NOT NULL DEFAULT GETDATE(),
    NGAY_CAP_NHAT     DATETIME      NOT NULL DEFAULT GETDATE(),
    MA_NGUOI_QUAN_LY  INT           NOT NULL,
    LA_NGUOI_QUAN_LY  BIT           NOT NULL
        CONSTRAINT CK_CK_LA_QUAN_LY CHECK (LA_NGUOI_QUAN_LY = 1),
    CONSTRAINT CK_CK_CAPNHAT CHECK (NGAY_CAP_NHAT >= NGAY_TAO),
    CONSTRAINT FK_CK_NGUOI_QUAN_LY FOREIGN KEY (MA_NGUOI_QUAN_LY, LA_NGUOI_QUAN_LY)
        REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN, LA_NGUOI_QUAN_LY)
);

-- Tham chiếu giám sát tự thân và phân loại bác sĩ: thêm sau khi CHUYEN_KHOA tồn tại.
ALTER TABLE dbo.TAI_KHOAN
    ADD CONSTRAINT FK_TK_CHUYEN_KHOA FOREIGN KEY (MA_CHUYEN_KHOA) REFERENCES dbo.CHUYEN_KHOA(MA_CHUYEN_KHOA);
GO
ALTER TABLE dbo.TAI_KHOAN
    ADD CONSTRAINT FK_TK_GIAM_SAT FOREIGN KEY (MA_BS_GIAM_SAT) REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN);
GO
ALTER TABLE dbo.TAI_KHOAN
    ADD CONSTRAINT FK_TK_NGUOI_KIEM_DUYET FOREIGN KEY (MA_NGUOI_KIEM_DUYET, LA_NGUOI_KIEM_DUYET)
        REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN, LA_NGUOI_KIEM_DUYET);
GO
ALTER TABLE dbo.TAI_KHOAN
    ADD CONSTRAINT FK_TK_NGUOI_KIEM_DUYET_LOAI FOREIGN KEY (MA_NGUOI_KIEM_DUYET, LOAI_NGUOI_KIEM_DUYET)
        REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN, LOAI_TAI_KHOAN);
GO

-- VIEW tương thích tên lớp con/role (không phải bảng; không có FK nào trỏ vào đây)
CREATE OR ALTER VIEW dbo.BENH_NHAN AS
SELECT MA_TAI_KHOAN AS MA_BENH_NHAN, LOAI_TAI_KHOAN, NHOM_MAU
FROM dbo.TAI_KHOAN
WHERE LOAI_TAI_KHOAN = N'Bệnh nhân';
GO
CREATE OR ALTER VIEW dbo.BAC_SI AS
SELECT MA_TAI_KHOAN AS MA_BAC_SI, LOAI_TAI_KHOAN, HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA, MA_BS_GIAM_SAT
FROM dbo.TAI_KHOAN
WHERE LOAI_TAI_KHOAN = N'Bác sĩ';
GO
CREATE OR ALTER VIEW dbo.QUAN_TRI_VIEN AS
SELECT MA_TAI_KHOAN AS MA_QUAN_TRI_VIEN, LOAI_TAI_KHOAN, ISNULL(LA_NGUOI_QUAN_LY,0) AS LA_NGUOI_QUAN_LY, ISNULL(LA_NGUOI_KIEM_DUYET,0) AS LA_NGUOI_KIEM_DUYET
FROM dbo.TAI_KHOAN
WHERE LOAI_TAI_KHOAN = N'Quản trị viên';
GO
CREATE OR ALTER VIEW dbo.NGUOI_QUAN_LY AS
SELECT MA_TAI_KHOAN AS MA_NGUOI_QUAN_LY, LA_NGUOI_QUAN_LY
FROM dbo.TAI_KHOAN
WHERE LOAI_TAI_KHOAN = N'Quản trị viên' AND LA_NGUOI_QUAN_LY = 1;
GO
CREATE OR ALTER VIEW dbo.NGUOI_KIEM_DUYET AS
SELECT MA_TAI_KHOAN AS MA_NGUOI_KIEM_DUYET, LA_NGUOI_KIEM_DUYET
FROM dbo.TAI_KHOAN
WHERE LOAI_TAI_KHOAN = N'Quản trị viên' AND LA_NGUOI_KIEM_DUYET = 1;
GO

-- Bảng 10: NHẬT_KÝ_ĐĂNG_NHẬP (FK #12)
CREATE TABLE NHAT_KY_DANG_NHAP (
    MA_NHAT_KY         INT IDENTITY(1,1) PRIMARY KEY,
    THOI_DIEM_DANG_NHAP DATETIME NOT NULL,
    THOI_DIEM_DANG_XUAT DATETIME NULL,
    MA_TAI_KHOAN       INT NOT NULL,
    CONSTRAINT CK_NK_KHOANG CHECK (THOI_DIEM_DANG_XUAT IS NULL OR THOI_DIEM_DANG_XUAT >= THOI_DIEM_DANG_NHAP),
    CONSTRAINT FK_NK_TAI_KHOAN FOREIGN KEY (MA_TAI_KHOAN) REFERENCES TAI_KHOAN(MA_TAI_KHOAN)
);

-- Bảng 11: THUỐC
CREATE TABLE THUOC (
    MA_THUOC          INT IDENTITY(1,1) PRIMARY KEY,
    TEN_THUOC         NVARCHAR(150)   NOT NULL UNIQUE,
    DON_VI_TINH       NVARCHAR(30)    NOT NULL,
    DON_GIA           DECIMAL(12, 2)  NOT NULL
        CONSTRAINT CK_THUOC_DONGIA CHECK (DON_GIA > 0),
    SO_LUONG_TON      INT             NOT NULL DEFAULT 0
        CONSTRAINT CK_THUOC_TON CHECK (SO_LUONG_TON >= 0),
    HUONG_DAN_SU_DUNG NVARCHAR(500)   NULL
);

-- Bảng 12: THUỐC_THAY_THẾ (quan hệ N:M tự quy chiếu, PK kết hợp - FK #13, #14)
CREATE TABLE THUOC_THAY_THE (
    MA_THUOC           INT           NOT NULL,
    MA_THUOC_THAY_THE  INT           NOT NULL,
    GHI_CHU_THAY_THE   NVARCHAR(255) NULL,
    CONSTRAINT PK_THUOC_THAY_THE PRIMARY KEY (MA_THUOC, MA_THUOC_THAY_THE),
    CONSTRAINT CK_TTT_KHAC_NHAU CHECK (MA_THUOC <> MA_THUOC_THAY_THE),
    CONSTRAINT FK_TTT_THUOC_GOC      FOREIGN KEY (MA_THUOC)          REFERENCES THUOC(MA_THUOC),
    CONSTRAINT FK_TTT_THUOC_THAY_THE FOREIGN KEY (MA_THUOC_THAY_THE) REFERENCES THUOC(MA_THUOC)
);

-- Bảng 13: LỊCH_LÀM_VIỆC (lịch theo thứ trong tuần; FK #15)
CREATE TABLE LICH_LAM_VIEC (
    MA_LICH_LAM_VIEC INT IDENTITY(1,1) PRIMARY KEY,
    THU_TRONG_TUAN   TINYINT        NOT NULL
        CONSTRAINT CK_LLV_THU CHECK (THU_TRONG_TUAN BETWEEN 1 AND 7),  -- 1=Thứ 2 ... 7=Chủ nhật
    GIO_BAT_DAU      TIME           NOT NULL,
    GIO_KET_THUC     TIME           NOT NULL,
    MA_BAC_SI        INT            NOT NULL,
    LOAI_TAI_KHOAN   NVARCHAR(30)   NOT NULL
        CONSTRAINT CK_LLV_LOAI CHECK (LOAI_TAI_KHOAN = N'Bác sĩ'),
    CONSTRAINT CK_LLV_THOIGIAN CHECK (GIO_KET_THUC > GIO_BAT_DAU),
    CONSTRAINT UQ_LLV_ID_LOAI UNIQUE (MA_LICH_LAM_VIEC, LOAI_TAI_KHOAN),
    CONSTRAINT FK_LLV_BAC_SI FOREIGN KEY (MA_BAC_SI, LOAI_TAI_KHOAN) REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN, LOAI_TAI_KHOAN)
);

-- Bảng 14: KHUNG_GIỜ_HẸN (ngày + giờ; trạng thái là thuộc tính dẫn xuất - FK #16)
CREATE TABLE KHUNG_GIO_HEN (
    MA_KHUNG_GIO_HEN INT IDENTITY(1,1) PRIMARY KEY,
    NGAY             DATE          NOT NULL,
    GIO              TIME          NOT NULL,
    MA_LICH_LAM_VIEC INT           NOT NULL,
    CONSTRAINT UQ_KGH_LICH_NGAY_GIO UNIQUE (MA_LICH_LAM_VIEC, NGAY, GIO),
    CONSTRAINT FK_KGH_LLV FOREIGN KEY (MA_LICH_LAM_VIEC) REFERENCES LICH_LAM_VIEC(MA_LICH_LAM_VIEC)
);

-- Bảng 15: LỊCH_HẸN (FK #17 đặt lịch, #18 chọn khung giờ - UNIQUE 1:1; bác sĩ suy ra từ khung giờ)
CREATE TABLE LICH_HEN (
    MA_LICH_HEN      INT IDENTITY(1,1) PRIMARY KEY,
    NGAY_DAT         DATETIME      NOT NULL DEFAULT GETDATE(),
    TRIEU_CHUNG      NVARCHAR(500) NULL,
    TRANG_THAI       NVARCHAR(30)  NOT NULL DEFAULT N'Chờ xác nhận'
        CONSTRAINT CK_LH_TRANGTHAI CHECK (TRANG_THAI IN (N'Chờ xác nhận', N'Đã xác nhận', N'Hoàn thành', N'Đã hủy')),
    NGAY_CAP_NHAT    DATETIME      NOT NULL DEFAULT GETDATE(),
    MA_BENH_NHAN     INT           NOT NULL,
    MA_KHUNG_GIO_HEN INT           NOT NULL,
    CONSTRAINT CK_LH_NGAYCAPNHAT CHECK (NGAY_CAP_NHAT >= NGAY_DAT),
    CONSTRAINT UQ_LH_KHUNG_GIO UNIQUE (MA_KHUNG_GIO_HEN),
    LOAI_BENH_NHAN   NVARCHAR(30)   NOT NULL
        CONSTRAINT CK_LH_LOAI_BN CHECK (LOAI_BENH_NHAN = N'Bệnh nhân'),
    CONSTRAINT FK_LH_BENH_NHAN     FOREIGN KEY (MA_BENH_NHAN, LOAI_BENH_NHAN) REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN, LOAI_TAI_KHOAN),
    CONSTRAINT FK_LH_KHUNG_GIO_HEN FOREIGN KEY (MA_KHUNG_GIO_HEN) REFERENCES KHUNG_GIO_HEN(MA_KHUNG_GIO_HEN)
);

-- Bảng 16: ĐÁNH_GIÁ (FK #19 - UNIQUE 1:1 với LỊCH_HẸN; người đánh giá/bác sĩ suy ra qua LỊCH_HẸN)
CREATE TABLE DANH_GIA (
    MA_DANH_GIA  INT IDENTITY(1,1) PRIMARY KEY,
    SO_SAO       INT            NOT NULL
        CONSTRAINT CK_DG_SOSAO CHECK (SO_SAO BETWEEN 1 AND 5),
    NHAN_XET     NVARCHAR(500)  NULL,
    MA_LICH_HEN  INT            NOT NULL,
    CONSTRAINT UQ_DG_LICH_HEN UNIQUE (MA_LICH_HEN),
    CONSTRAINT FK_DG_LICH_HEN FOREIGN KEY (MA_LICH_HEN) REFERENCES LICH_HEN(MA_LICH_HEN)
);

-- Bảng 17: LỊCH_SỬ_Y_TẾ (FK #20 - UNIQUE 1:1 với LỊCH_HẸN)
CREATE TABLE LICH_SU_Y_TE (
    MA_LICH_SU_Y_TE INT IDENTITY(1,1) PRIMARY KEY,
    DUONG_HUYET     DECIMAL(6, 2)  NULL
        CONSTRAINT CK_LSYT_DUONGHUYET CHECK (DUONG_HUYET > 0),
    CAN_NANG        DECIMAL(6, 2)  NULL
        CONSTRAINT CK_LSYT_CANNANG CHECK (CAN_NANG > 0),
    THAN_NHIET      DECIMAL(5, 2)  NULL
        CONSTRAINT CK_LSYT_THANNHIET CHECK (THAN_NHIET BETWEEN 30 AND 45),
    HUYET_AP        VARCHAR(10)    NULL
        CONSTRAINT CK_LSYT_HUYETAP CHECK (HUYET_AP IS NULL OR (
            LEN(HUYET_AP) - LEN(REPLACE(HUYET_AP, '/', '')) = 1
            AND PATINDEX('%[^0-9/]%', HUYET_AP) = 0
            AND TRY_CAST(LEFT(HUYET_AP, CHARINDEX('/', HUYET_AP) - 1) AS INT) IS NOT NULL
            AND TRY_CAST(SUBSTRING(HUYET_AP, CHARINDEX('/', HUYET_AP) + 1, 10) AS INT) IS NOT NULL
            AND TRY_CAST(LEFT(HUYET_AP, CHARINDEX('/', HUYET_AP) - 1) AS INT)
              > TRY_CAST(SUBSTRING(HUYET_AP, CHARINDEX('/', HUYET_AP) + 1, 10) AS INT)
            AND TRY_CAST(SUBSTRING(HUYET_AP, CHARINDEX('/', HUYET_AP) + 1, 10) AS INT) > 0)),
    CHAN_DOAN       NVARCHAR(500)  NOT NULL,
    MA_LICH_HEN     INT            NOT NULL,
    CONSTRAINT UQ_LSYT_LICH_HEN UNIQUE (MA_LICH_HEN),
    CONSTRAINT FK_LSYT_LICH_HEN FOREIGN KEY (MA_LICH_HEN) REFERENCES LICH_HEN(MA_LICH_HEN)
);

-- Bảng 18: HÓA_ĐƠN (FK #21 - UNIQUE 1:1 với LỊCH_SỬ_Y_TẾ; tổng thanh toán là dẫn xuất -> view)
CREATE TABLE HOA_DON (
    MA_HOA_DON       INT IDENTITY(1,1) PRIMARY KEY,
    PHUONG_THUC_TT   NVARCHAR(50)   NOT NULL DEFAULT N'Tiền mặt'
        CONSTRAINT CK_HD_PT CHECK (PHUONG_THUC_TT IN (N'Tiền mặt', N'Chuyển khoản', N'Thẻ', N'Ví điện tử')),
    TRANG_THAI_TT    NVARCHAR(30)   NOT NULL DEFAULT N'Chưa thanh toán'
        CONSTRAINT CK_HD_TRANGTHAI CHECK (TRANG_THAI_TT IN (N'Chưa thanh toán', N'Đã thanh toán', N'Hoàn tiền')),
    PHI_KHAM_KHI_LAP DECIMAL(12, 2) NOT NULL
        CONSTRAINT CK_HD_PHIKHAM CHECK (PHI_KHAM_KHI_LAP > 0),
    MA_LICH_SU_Y_TE  INT            NOT NULL,
    CONSTRAINT UQ_HD_LICH_SU UNIQUE (MA_LICH_SU_Y_TE),
    CONSTRAINT FK_HD_LSYT FOREIGN KEY (MA_LICH_SU_Y_TE) REFERENCES LICH_SU_Y_TE(MA_LICH_SU_Y_TE)
);

-- Bảng 19: ĐƠN_THUỐC (FK #22 - UNIQUE 1:1 với LỊCH_SỬ_Y_TẾ; tổng tiền thuốc là dẫn xuất -> view)
CREATE TABLE DON_THUOC (
    MA_DON_THUOC    INT IDENTITY(1,1) PRIMARY KEY,
    GHI_CHU         NVARCHAR(500) NULL,
    MA_LICH_SU_Y_TE INT           NOT NULL,
    CONSTRAINT UQ_DT_LICH_SU UNIQUE (MA_LICH_SU_Y_TE),
    CONSTRAINT FK_DT_LSYT FOREIGN KEY (MA_LICH_SU_Y_TE) REFERENCES LICH_SU_Y_TE(MA_LICH_SU_Y_TE)
);

-- Bảng 20: CHI_TIẾT_ĐƠN_THUỐC (thực thể yếu: PK = PK chủ + khóa bộ phận SỐ_THỨ_TỰ - FK #23, #24)
CREATE TABLE CHI_TIET_DON_THUOC (
    MA_DON_THUOC       INT            NOT NULL,
    SO_THU_TU          INT            NOT NULL
        CONSTRAINT CK_CTDT_SOTHUTU CHECK (SO_THU_TU > 0),
    SO_LUONG           INT            NOT NULL
        CONSTRAINT CK_CTDT_SOLUONG CHECK (SO_LUONG > 0),
    LIEU_DUNG_HANG_NGAY NVARCHAR(200) NOT NULL,
    SO_NGAY_UONG       INT            NOT NULL
        CONSTRAINT CK_CTDT_SONGAY CHECK (SO_NGAY_UONG > 0),
    DON_GIA_KHI_KE     DECIMAL(12, 2) NOT NULL
        CONSTRAINT CK_CTDT_DONGIA CHECK (DON_GIA_KHI_KE > 0),
    MA_THUOC           INT            NOT NULL,
    CONSTRAINT PK_CHI_TIET_DON_THUOC PRIMARY KEY (MA_DON_THUOC, SO_THU_TU),
    CONSTRAINT FK_CTDT_DON_THUOC FOREIGN KEY (MA_DON_THUOC) REFERENCES DON_THUOC(MA_DON_THUOC),
    CONSTRAINT FK_CTDT_THUOC     FOREIGN KEY (MA_THUOC)     REFERENCES THUOC(MA_THUOC)
);
GO

-- ============================================================================
-- 3. HÀM XÁC ĐỊNH THỨ TRONG TUẦN (1 = Thứ 2 ... 7 = Chủ nhật), không phụ thuộc
--    DATEFIRST: 01/01/1900 là Thứ 2. Dùng cho kiểm tra lịch làm việc/khung giờ.
-- ============================================================================
CREATE OR ALTER FUNCTION dbo.fn_ThuTrongTuan (@Ngay DATE)
RETURNS TINYINT
AS
BEGIN
    RETURN (DATEDIFF(DAY, '19000101', @Ngay) % 7) + 1;
END
GO

-- ============================================================================
-- 4. NẠP DỮ LIỆU MẪU (khớp khóa ngoại từ trên xuống dưới)
-- ============================================================================

-- 4.1. TAI_KHOAN (STI) — nạp theo thứ tự giải quyết vòng FK:
--      bệnh nhân (1..5) -> quản trị viên (ép id 11 bằng IDENTITY_INSERT)
--      -> CHUYEN_KHOA (manager=11) -> bác sĩ (6..10, cần chuyên khoa).
--      IDENTITY_INSERT chỉ dùng tạm trong script nạp này rồi tắt ngay.
INSERT INTO dbo.TAI_KHOAN
  (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE, NHOM_MAU)
VALUES
  (N'bn_annguyen', N'hash_pw_01', N'Bệnh nhân', N'Nguyễn Văn An', N'Nam', N'12 Lê Lợi, Quận 1, TP.HCM', N'O+'),
  (N'bn_binhtran', N'hash_pw_02', N'Bệnh nhân', N'Trần Thị Bình', N'Nữ', N'45 Nguyễn Huệ, Quận 1, TP.HCM', N'A+'),
  (N'bn_chaule', N'hash_pw_03', N'Bệnh nhân', N'Lê Minh Châu', N'Nữ', N'88 Cách Mạng Tháng 8, Quận 3', N'B+'),
  (N'bn_dungpham', N'hash_pw_04', N'Bệnh nhân', N'Phạm Quốc Dũng', N'Nam', N'210 Phan Xích Long, Phú Nhuận', N'AB+'),
  (N'bn_emhoang', N'hash_pw_05', N'Bệnh nhân', N'Hoàng Gia Em', N'Nam', N'15 Võ Văn Ngân, Thủ Đức, TP.HCM', N'O-');
GO
SET IDENTITY_INSERT dbo.TAI_KHOAN ON;
INSERT INTO dbo.TAI_KHOAN
  (MA_TAI_KHOAN, TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE,
   LA_NGUOI_QUAN_LY, LA_NGUOI_KIEM_DUYET)
VALUES
  (11, N'admin_hethong', N'hash_pw_11', N'Quản trị viên', N'Quản trị viên hệ thống', N'Khác', N'100 Nguyễn Thị Minh Khai, Quận 1, TP.HCM', 1, 1);
SET IDENTITY_INSERT dbo.TAI_KHOAN OFF;
GO

-- 4.2. CHUYEN_KHOA (manager = 11, đã có cờ quản lý) rồi mới nạp bác sĩ.
INSERT INTO dbo.CHUYEN_KHOA (TEN_CHUYEN_KHOA, GIA_THAM_CHIEU, MA_NGUOI_QUAN_LY, LA_NGUOI_QUAN_LY) VALUES
(N'Nội tổng quát', 200000, 11, 1),
(N'Tim mạch',      350000, 11, 1),
(N'Nhi khoa',      250000, 11, 1),
(N'Da liễu',       250000, 11, 1),
(N'Tai Mũi Họng',  300000, 11, 1);

-- Bác sĩ (ids 6..10; identity tiếp tục sau 11 nên id sẽ là 12..16 trừ khi reseed.
-- Để giữ đúng id mẫu 6..10 như các bảng tham chiếu, reseed tường minh:)
DBCC CHECKIDENT ('dbo.TAI_KHOAN', RESEED, 5);
INSERT INTO dbo.TAI_KHOAN
  (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE,
   HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA, MA_BS_GIAM_SAT)
VALUES
  (N'bs_minhvo', N'hash_pw_06', N'Bác sĩ', N'Võ Hoàng Minh', N'Nam', N'22 Hai Bà Trưng, Quận 1, TP.HCM', N'Thạc sĩ, Bác sĩ', 200000, 3, NULL),
  (N'bs_lanhuynh', N'hash_pw_07', N'Bác sĩ', N'Huỳnh Ngọc Lan', N'Nữ', N'9 Pasteur, Quận 3, TP.HCM', N'Tiến sĩ, Bác sĩ', 350000, 2, NULL),
  (N'bs_hungdo', N'hash_pw_08', N'Bác sĩ', N'Đỗ Mạnh Hùng', N'Nam', N'180 Trần Hưng Đạo, Quận 5, TP.HCM', N'Bác sĩ CKI', 250000, 3, NULL),
  (N'bs_thaochu', N'hash_pw_09', N'Bác sĩ', N'Chu Thị Thảo', N'Nữ', N'72 Hoàng Diệu 2, Thủ Đức, TP.HCM', N'Bác sĩ', 250000, 4, NULL),
  (N'bs_khoabui', N'hash_pw_10', N'Bác sĩ', N'Bùi Anh Khoa', N'Nam', N'250 Cộng Hòa, Tân Bình, TP.HCM', N'Bác sĩ CKII', 300000, 5, 6);
GO

-- Người kiểm duyệt của mọi tài khoản (trừ chính admin) = 11.
UPDATE dbo.TAI_KHOAN
SET MA_NGUOI_KIEM_DUYET = 11, LA_NGUOI_KIEM_DUYET = 1, LOAI_NGUOI_KIEM_DUYET = N'Quản trị viên'
WHERE MA_TAI_KHOAN IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10);
GO

-- 4.3. SDT_TAI_KHOAN + NHAT_KY_DANG_NHAP
INSERT INTO dbo.SDT_TAI_KHOAN (MA_TAI_KHOAN, SO_DIEN_THOAI) VALUES
(1, '0901111001'), (1, '0981111001'),
(2, '0902222002'),
(3, '0903333003'),
(6, '0916666006'),
(7, '0917777007'),
(11, '0999999999');

INSERT INTO dbo.NHAT_KY_DANG_NHAP (THOI_DIEM_DANG_NHAP, THOI_DIEM_DANG_XUAT, MA_TAI_KHOAN) VALUES
('2026-12-01 08:00:00', '2026-12-01 08:20:00', 1),
('2026-12-01 09:05:00', '2026-12-01 09:15:00', 2),
('2026-12-09 07:50:00', NULL,                  10);

-- 4.4. DỊ ỨNG BỆNH NHÂN (FK hợp thành tới (id, 'Bệnh nhân'))
INSERT INTO dbo.DI_UNG_BENH_NHAN (MA_BENH_NHAN, LOAI_TAI_KHOAN, DI_UNG) VALUES
(1, N'Bệnh nhân', N'Penicillin'),
(1, N'Bệnh nhân', N'Hải sản có vỏ'),
(2, N'Bệnh nhân', N'Aspirin'),
(4, N'Bệnh nhân', N'Phấn hoa'),
(5, N'Bệnh nhân', N'Sữa bò');

-- 4.5. CHUYEN_KHOA đã được tạo ở mục 2 (bảng), nạp ở đây.
-- 4.6. LỊCH_LAM_VIEC theo tuần (1=T2..7=CN) + KHUNG_GIO_HEN (ngày/giờ cụ thể).
--      Ngày mẫu: 01/12/2026=T3(2), 02/12=T4(3), 03/12=T5(4), 04/12=T6(5), 09/12=T4(3).
INSERT INTO dbo.LICH_LAM_VIEC (THU_TRONG_TUAN, GIO_BAT_DAU, GIO_KET_THUC, MA_BAC_SI, LOAI_TAI_KHOAN) VALUES
(2, '08:00:00', '12:00:00', 6, N'Bác sĩ'),   -- ID 1: BS Minh, thứ 3
(3, '08:00:00', '12:00:00', 7, N'Bác sĩ'),   -- ID 2: BS Lan, thứ 4
(4, '13:30:00', '17:30:00', 8, N'Bác sĩ'),   -- ID 3: BS Hùng, thứ 5
(5, '08:00:00', '11:30:00', 9, N'Bác sĩ'),   -- ID 4: BS Thảo, thứ 6
(3, '08:00:00', '12:00:00', 10, N'Bác sĩ');  -- ID 5: BS Khoa, thứ 4

INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC) VALUES
('2026-12-01', '08:00:00', 1),  -- ID 1 (đã đặt)
('2026-12-01', '08:30:00', 1),  -- ID 2 (đã đặt)
('2026-12-02', '09:00:00', 2),  -- ID 3 (đã đặt)
('2026-12-03', '14:00:00', 3),  -- ID 4 (đã đặt)
('2026-12-04', '09:30:00', 4),  -- ID 5 (đã đặt)
('2026-12-09', '08:00:00', 5),  -- ID 6 (đã đặt)
('2026-12-09', '08:30:00', 5);  -- ID 7 (còn trống)

-- 4.7. LỊCH_HẸN (IDs: 1..6)
INSERT INTO LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, NGAY_CAP_NHAT) VALUES
(1, N'Bệnh nhân', 1, '2026-11-28 09:15:00', N'Đau thượng vị, ợ chua kéo dài 1 tuần',   N'Hoàn thành',    '2026-12-01 08:25:00'),
(2, N'Bệnh nhân', 2, '2026-11-29 10:00:00', N'Sốt nhẹ, mệt mỏi, đau đầu',             N'Hoàn thành',    '2026-12-01 08:55:00'),
(4, N'Bệnh nhân', 3, '2026-11-30 14:20:00', N'Đo huyết áp định kỳ, tức ngực nhẹ',     N'Hoàn thành',    '2026-12-02 09:25:00'),
(5, N'Bệnh nhân', 4, '2026-12-01 08:45:00', N'Trẻ ho có đờm, sổ mũi 3 ngày',          N'Hoàn thành',    '2026-12-03 14:25:00'),
(3, N'Bệnh nhân', 5, '2026-12-02 16:10:00', N'Nổi mẩn đỏ ngứa ở hai cánh tay',        N'Hoàn thành',    '2026-12-04 09:50:00'),
(1, N'Bệnh nhân', 6, '2026-12-06 11:00:00', N'Đau rát họng, nghẹt mũi khi trời lạnh', N'Đã xác nhận',   '2026-12-06 11:00:00');

-- 4.8. ĐÁNH_GIÁ (IDs: 1..5) + LỊCH_SỬ_Y_TẾ (IDs: 1..5)
INSERT INTO DANH_GIA (MA_LICH_HEN, SO_SAO, NHAN_XET) VALUES
(1, 5, N'Bác sĩ khám rất kỹ, tư vấn chế độ ăn uống rõ ràng.'),
(2, 5, N'Phòng khám sạch sẽ, không phải chờ lâu.'),
(3, 4, N'Bác sĩ chuyên môn cao, giải thích kết quả điện tim dễ hiểu.'),
(4, 5, N'Trẻ được dỗ khéo, thuốc uống 2 ngày đã đỡ ho.'),
(5, 4, N'Tư vấn nhiệt tình, kem bôi dịu ngứa nhanh.');

INSERT INTO LICH_SU_Y_TE (MA_LICH_HEN, DUONG_HUYET, CAN_NANG, THAN_NHIET, HUYET_AP, CHAN_DOAN) VALUES
(1, 5.40, 62.0, 36.80, '120/80', N'Viêm dạ dày cấp'),
(2, 5.10, 55.0, 38.20, '110/70', N'Cảm cúm siêu vi'),
(3, 5.60, 70.0, 36.90, '145/90', N'Tăng huyết áp độ 1'),
(4, null, 18.5, 37.10, '95/60',  N'Viêm mũi họng cấp ở trẻ em'),
(5, 5.20, 54.0, 36.70, '115/75', N'Viêm da tiếp xúc dị ứng');

-- 4.9. THUỐC (IDs: 1..7) + THUỐC_THAY_THẾ
INSERT INTO THUOC (TEN_THUOC, DON_VI_TINH, DON_GIA, SO_LUONG_TON, HUONG_DAN_SU_DUNG) VALUES
(N'Omeprazole 20mg',     N'Viên', 5000,  500, N'Giảm tiết acid dạ dày, điều trị viêm loét dạ dày'),
(N'Esomeprazole 40mg',   N'Viên', 12000, 300, N'Ức chế bơm proton điều trị trào ngược, viêm dạ dày'),
(N'Paracetamol 500mg',   N'Viên', 1500,  1000, N'Giảm đau, hạ sốt'),
(N'Ibuprofen 400mg',     N'Viên', 3000,  400, N'Giảm đau, kháng viêm, hạ sốt'),
(N'Amlodipine 5mg',      N'Viên', 4000,  600, N'Điều trị tăng huyết áp'),
(N'Acetylcysteine 200mg',N'Gói',  3000,  450, N'Tiêu chất nhầy, giảm ho có đờm'),
(N'Cetirizine 10mg',     N'Viên', 2500,  500, N'Kháng histamin điều trị dị ứng, nổi mề đay');

INSERT INTO THUOC_THAY_THE (MA_THUOC, MA_THUOC_THAY_THE, GHI_CHU_THAY_THE) VALUES
(1, 2, N'Thay thế khi cần tác dụng ức chế acid mạnh hơn'),
(2, 1, N'Thuốc cùng nhóm PPI, chi phí thấp hơn'),
(3, 4, N'Thay thế giảm đau hạ sốt (lưu ý không dùng nếu bệnh nhân loét dạ dày)'),
(4, 3, N'Ưu tiên thay thế cho bệnh nhân có tiền sử đau dạ dày');

-- 4.10. HÓA_ĐƠN (IDs: 1..5; PHI_KHAM_KHI_LAP = phí khám của bác sĩ tại thời điểm lập)
INSERT INTO HOA_DON (MA_LICH_SU_Y_TE, PHUONG_THUC_TT, TRANG_THAI_TT, PHI_KHAM_KHI_LAP) VALUES
(1, N'Chuyển khoản', N'Đã thanh toán', 200000),
(2, N'Tiền mặt',     N'Đã thanh toán', 200000),
(3, N'Thẻ',          N'Đã thanh toán', 350000),
(4, N'Ví điện tử',   N'Đã thanh toán', 250000),
(5, N'Chuyển khoản', N'Đã thanh toán', 250000);

-- 4.11. ĐƠN_THUỐC (IDs: 1..5) + CHI_TIẾT_ĐƠN_THUỐC (PK: mã đơn + số thứ tự; thành tiền = dẫn xuất)
INSERT INTO DON_THUOC (MA_LICH_SU_Y_TE, GHI_CHU) VALUES
(1, N'Uống trước bữa ăn sáng 30 phút, kiêng cà phê và đồ cay.'),
(2, N'Uống nhiều nước, chỉ uống hạ sốt khi sốt trên 38.5 độ.'),
(3, N'Uống đều đặn vào buổi sáng, hạn chế ăn mặn.'),
(4, N'Pha gói thuốc với 30ml nước ấm, uống sau ăn.'),
(5, N'Uống vào buổi tối trước khi ngủ vì thuốc có thể gây buồn ngủ nhẹ.');

INSERT INTO CHI_TIET_DON_THUOC (MA_DON_THUOC, SO_THU_TU, MA_THUOC, SO_LUONG, LIEU_DUNG_HANG_NGAY, SO_NGAY_UONG, DON_GIA_KHI_KE) VALUES
(1, 1, 1, 14, N'Ngày uống 1 viên trước ăn sáng 30 phút', 7,  5000),
(2, 1, 3, 10, N'Uống 1 viên/lần khi sốt >= 38.5 độ, cách nhau tối thiểu 4-6 giờ', 5, 1500),
(3, 1, 5, 20, N'Ngày uống 1 viên vào buổi sáng', 20, 4000),
(4, 1, 6, 10, N'Ngày uống 2 lần, mỗi lần 1 gói sau ăn', 5, 3000),
(4, 2, 3, 6,  N'Uống 1/2 viên khi bé sốt trên 38.5 độ', 3, 1500),
(5, 1, 7, 10, N'Ngày uống 1 viên vào buổi tối', 10, 2500);
GO


-- ============================================================================
-- PHẦN 2 (từ btl2_lich_hen_2.1_2.2.sql): thủ tục + trigger + view dẫn xuất
-- ============================================================================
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
--      ĐÁNH_GIÁ/LỊCH_SỬ_Y_TẾ/HÓA_ĐƠN; tồn kho thuốc; ca làm việc không chồng lấn;
--      giám sát không tự tham chiếu/không chu trình.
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
            @SoLich INT, @MaLichTrung INT, @Msg NVARCHAR(400);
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
        IF @TrieuChung IS NOT NULL AND LEN(LTRIM(RTRIM(@TrieuChung))) < 5
            THROW 50003, N'Triệu chứng phải mô tả ít nhất 5 ký tự, hoặc để trống.', 1;

        IF NOT EXISTS (SELECT 1 FROM BENH_NHAN WHERE MA_BENH_NHAN = @MaBenhNhan)
        BEGIN
            SET @Msg = CONCAT(N'Không tồn tại bệnh nhân có mã ', @MaBenhNhan, N'.');
            THROW 50004, @Msg, 1;
        END

        BEGIN TRANSACTION;
            EXEC sp_LichHen_KiemTraKhungGio @MaBenhNhan, @MaKhungGioHen, NULL, @MaBacSi OUTPUT;

            INSERT INTO LICH_HEN (MA_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, NGAY_CAP_NHAT)
            VALUES (@MaBenhNhan, @MaKhungGioHen, @Now, LTRIM(RTRIM(@TrieuChung)), N'Chờ xác nhận', @Now);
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
        IF @TrieuChung IS NOT NULL AND LEN(LTRIM(RTRIM(@TrieuChung))) < 5
            THROW 50024, N'Triệu chứng phải mô tả ít nhất 5 ký tự.', 1;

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
--   (d) Trạng thái: Chờ xác nhận -> Đã xác nhận -> Hoàn thành; được hủy từ 2 trạng thái đầu;
--                  Hoàn thành/Đã hủy là trạng thái cuối, không đổi bệnh nhân/khung giờ nữa.
-- Vì sao không dùng CHECK: các điều kiện cần dữ liệu của bảng KHÁC (KHUNG_GIO_HEN,
-- LICH_LAM_VIEC) hoặc ĐẾM nhiều dòng của chính bảng.
CREATE OR ALTER TRIGGER trg_LICH_HEN_KiemTraRangBuoc
ON LICH_HEN
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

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
                                 N'", không được đổi bệnh nhân hoặc khung giờ.')
    FROM inserted i JOIN deleted d ON d.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE d.TRANG_THAI IN (N'Hoàn thành', N'Đã hủy')
      AND (i.MA_BENH_NHAN <> d.MA_BENH_NHAN OR i.MA_KHUNG_GIO_HEN <> d.MA_KHUNG_GIO_HEN);
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51004, @Msg, 1; END

    -- Tập các dòng "mới đặt / đổi khung giờ / đổi bệnh nhân" còn hiệu lực => kiểm tra (a)(b)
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
         OR d.TRANG_THAI = N'Đã hủy' );                        -- kích hoạt lại

    -- (b) Thời điểm khám >= ngày đặt
    SELECT TOP (1) @Msg = CONCAT(N'Lịch hẹn ', MA_LICH_HEN, N': thời điểm khám (',
                                 CONVERT(CHAR(10), Ngay, 103), N' ', CONVERT(CHAR(5), Gio, 108),
                                 N') phải lớn hơn hoặc bằng thời điểm đặt lịch.')
    FROM @Moi
    WHERE CAST(Ngay AS DATETIME) + CAST(Gio AS DATETIME) < NgayDat;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 51005, @Msg, 1; END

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

--| 4. THUỘC TÍNH DẪN XUẤT TIỀN/STARS (không lưu cột, tính qua VIEW) |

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
CREATE OR ALTER VIEW v_BacSi
AS
SELECT bs.MA_TAI_KHOAN AS MA_BAC_SI,
       bs.HOC_VI,
       bs.PHI_KHAM,
       bs.MA_CHUYEN_KHOA,
       bs.MA_BS_GIAM_SAT,
       ISNULL((SELECT AVG(CAST(dg.SO_SAO AS DECIMAL(5, 2)))
               FROM DANH_GIA dg
               JOIN LICH_HEN lh ON lh.MA_LICH_HEN = dg.MA_LICH_HEN
               JOIN KHUNG_GIO_HEN kgh ON kgh.MA_KHUNG_GIO_HEN = lh.MA_KHUNG_GIO_HEN
               JOIN LICH_LAM_VIEC llv ON llv.MA_LICH_LAM_VIEC = kgh.MA_LICH_LAM_VIEC
               WHERE llv.MA_BAC_SI = bs.MA_TAI_KHOAN), 0) AS SO_SAO_TRUNG_BINH
FROM dbo.TAI_KHOAN bs WHERE bs.LOAI_TAI_KHOAN = N'Bác sĩ';
GO

--| 5. PHÂN CẤP TÀI KHOẢN — SINGLE TABLE INHERITANCE (đặc tả mục 1.2 + 1.3) |
-- Thiết kế cũ (Option 8A/typed-key với 5 bảng con riêng) KHÔNG thi hành được
-- total participation bằng FK/CHECK: FK CHILD->PARENT chỉ kiểm tra chiều con->cha;
-- không có chiều ngược lại, nên cha trần (parent không có con) và xóa con cuối
-- vẫn hợp lệ. SQL Server không có deferred FK/assertion ở commit.
-- Thiết kế hiện tại (BTL.sql mục 2): mọi subclass nằm trong TAI_KHOAN, cột
-- LOAI_TAI_KHOAN là discriminator, CHECK row-local CK_TK_PHAN_LOAI thi hành
-- đúng một loại + dữ liệu bắt buộc của loại đó ngay trong cùng dòng.
-- BENH_NHAN/BAC_SI/QUAN_TRI_VIEN/NGUOI_QUAN_LY/NGUOI_KIEM_DUYET là VIEW lọc.
-- Tham chiếu ngoài dùng khóa hợp thành (id, LOAI) hoặc (id, cờ=1) trên TAI_KHOAN.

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
-- ĐÁNH_GIÁ, LỊCH_SỬ_Y_TẾ và HÓA_ĐƠN (qua LỊCH_SỬ_Y_TẾ) chỉ được tạo khi
-- LỊCH_HẸN tương ứng đã ở trạng thái 'Hoàn thành'.

CREATE OR ALTER TRIGGER trg_DANH_GIA_HoanThanh
ON DANH_GIA
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Chỉ lịch hẹn đã Hoàn thành mới được tạo đánh giá (lịch hẹn mã ', i.MA_LICH_HEN, N').')
    FROM inserted i JOIN LICH_HEN lh ON lh.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE lh.TRANG_THAI <> N'Hoàn thành';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52011, @Msg, 1; END
END
GO

CREATE OR ALTER TRIGGER trg_LICH_SU_Y_TE_HoanThanh
ON LICH_SU_Y_TE
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Chỉ lịch hẹn đã Hoàn thành mới được tạo lịch sử y tế (lịch hẹn mã ', i.MA_LICH_HEN, N').')
    FROM inserted i JOIN LICH_HEN lh ON lh.MA_LICH_HEN = i.MA_LICH_HEN
    WHERE lh.TRANG_THAI <> N'Hoàn thành';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52012, @Msg, 1; END
END
GO

CREATE OR ALTER TRIGGER trg_HOA_DON_HoanThanh
ON HOA_DON
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);
    SELECT TOP (1) @Msg = CONCAT(N'Chỉ lịch hẹn đã Hoàn thành mới được phát sinh hóa đơn (lịch sử y tế mã ', i.MA_LICH_SU_Y_TE, N').')
    FROM inserted i
    JOIN LICH_SU_Y_TE ls ON ls.MA_LICH_SU_Y_TE = i.MA_LICH_SU_Y_TE
    JOIN LICH_HEN lh ON lh.MA_LICH_HEN = ls.MA_LICH_HEN
    WHERE lh.TRANG_THAI <> N'Hoàn thành';
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52013, @Msg, 1; END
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
    DECLARE @Msg NVARCHAR(400);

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

--| 8. CA LÀM VIỆC KHÔNG CHỒNG LẤN (đặc tả mục 1.3) |
-- Các ca của cùng một bác sĩ trong cùng một thứ trong tuần không được giao thời gian.
CREATE OR ALTER TRIGGER trg_LICH_LAM_VIEC_KhongChongLan
ON LICH_LAM_VIEC
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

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

--| 9. GIÁM SÁT KHÔNG TẠO CHU TRÌNH (đặc tả mục 1.3) |
-- Tự giám sát đã bị chặn bởi CK_BS_GIAM_SAT; trigger này chặn chu trình dài hơn
-- (A giám sát B, B giám sát A...) bằng CTE đệ quy đi ngược chuỗi giám sát.
CREATE OR ALTER TRIGGER trg_BAC_SI_GiamSatKhongChuTrinh
ON dbo.TAI_KHOAN
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Msg NVARCHAR(400);

    ;WITH ChuTrinh AS (
        SELECT i.MA_TAI_KHOAN AS BatDau, i.MA_BS_GIAM_SAT AS HienTai
        FROM inserted i
        WHERE i.LOAI_TAI_KHOAN = N'Bác sĩ' AND i.MA_BS_GIAM_SAT IS NOT NULL
        UNION ALL
        SELECT c.BatDau, b.MA_BS_GIAM_SAT
        FROM ChuTrinh c
        JOIN dbo.TAI_KHOAN b ON b.MA_TAI_KHOAN = c.HienTai
        WHERE b.MA_BS_GIAM_SAT IS NOT NULL
    )
    SELECT TOP (1) @Msg = CONCAT(N'Quan hệ giám sát tạo chu trình: bác sĩ mã ', BatDau, N'.')
    FROM ChuTrinh
    WHERE HienTai = BatDau;
    IF @Msg IS NOT NULL BEGIN ROLLBACK TRANSACTION; THROW 52040, @Msg, 1; END
END
GO
