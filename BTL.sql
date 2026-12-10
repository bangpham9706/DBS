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
