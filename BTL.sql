-- ============================================================================
-- HỆ THỐNG ĐẶT LỊCH KHÁM BỆNH & QUẢN LÝ HỒ SƠ Y TẾ (SQL SERVER)
-- Bản faithful theo lược đồ quan hệ (LuocDo_CSDL_QuanHe-v3.xml): 15 bảng vật lý + 5 VIEW lớp con/role,
-- khóa chính/khóa ngoại đúng như hình. Phân cấp TAI_KHOAN áp dụng Step 8 theo từng
--   chuyên biệt hóa (lecture 3A): cấp 1 rời nhau + toàn phần dùng Option 8C (Single
--   relation with one type attribute LOAI_TAI_KHOAN); cấp 2 chồng lấn + toàn phần
--   dùng Option 8D (Single relation with multiple type attributes LA_NGUOI_QUAN_LY /
--   LA_NGUOI_KIEM_DUYET) vì 8C không biểu diễn được quản trị viên kiêm cả hai vai trò.
--   CHECK row-local CK_TK_PHAN_LOAI thi hành total/disjoint/overlap ngay trong CREATE TABLE.
--   Thuộc tính dẫn xuất (số sao trung bình,
-- tổng thanh toán, tổng tiền thuốc, thành tiền, trạng thái khung giờ) được tính
-- qua VIEW/FUNCTION (xem btl2_lich_hen_2.1_2.2.sql). Khi cài Phần 3
-- (btl2_222_stored_derived_triggers_optional.sql, bằng chứng mục 2.2.2), hai
-- bản lưu cột DON_THUOC.TONG_TIEN_THUOC và HOA_DON.TONG_THANH_TOAN được thêm
-- vào và duy trì bởi trigger; VIEW vẫn là nguồn đối chiếu độc lập với bản lưu.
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

IF DB_NAME() <> N'QL_PHONG_KHAM'
    THROW 50000, N'Co so du lieu hien tai khong phai QL_PHONG_KHAM; hay USE QL_PHONG_KHAM truoc khi chay script.', 1;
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
DROP PROCEDURE IF EXISTS sp_LichHen_Them;
DROP PROCEDURE IF EXISTS sp_LichHen_Sua;
DROP PROCEDURE IF EXISTS sp_LichHen_Xoa;
DROP PROCEDURE IF EXISTS sp_LichHen_KiemTraKhungGio;
DROP PROCEDURE IF EXISTS sp_LichHen_TimKiemNangCao;
DROP PROCEDURE IF EXISTS sp_ThongKe_Dashboard;
DROP PROCEDURE IF EXISTS sp_TaiKhoan_TaoBenhNhan;
DROP PROCEDURE IF EXISTS sp_TaiKhoan_TaoBacSi;
DROP PROCEDURE IF EXISTS sp_TaiKhoan_TaoQuanTriVien;
DROP FUNCTION IF EXISTS dbo.fn_TongTienThuocTheoLichSuYTe;
DROP FUNCTION IF EXISTS dbo.fn_LichHenCuaBacSi;
-- dbo.fn_ThuTrongTuan KHÔNG xóa ở đây: các trigger trên LICH_HEN/
-- KHUNG_GIO_HEN/LICH_LAM_VIEC và sp_LichHen_KiemTraKhungGio còn phụ thuộc
-- nó. Nó được xóa sau khi bảng (trigger xóa theo bảng) ở khối DROP TABLE.
-- Vòng FK TAI_KHOAN <-> NGUOI_KIEM_DUYET phải cắt trước khi DROP bảng.
IF OBJECT_ID(N'dbo.FK_TK_NGUOI_KIEM_DUYET', N'F') IS NOT NULL
    ALTER TABLE dbo.TAI_KHOAN DROP CONSTRAINT FK_TK_NGUOI_KIEM_DUYET;
IF OBJECT_ID(N'dbo.FK_TK_NGUOI_KIEM_DUYET_LOAI', N'F') IS NOT NULL
    ALTER TABLE dbo.TAI_KHOAN DROP CONSTRAINT FK_TK_NGUOI_KIEM_DUYET_LOAI;
IF OBJECT_ID(N'dbo.FK_TK_NGUOI_KIEM_DUYET_QTV', N'F') IS NOT NULL
    ALTER TABLE dbo.TAI_KHOAN DROP CONSTRAINT FK_TK_NGUOI_KIEM_DUYET_QTV;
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
-- Sau khi bảng/triggers phụ thuộc và các thủ tục trên đã bị xóa:
DROP FUNCTION IF EXISTS dbo.fn_ThuTrongTuan;
GO

-- ============================================================================
-- 2. TẠO BẢNG (Step 8 theo từng chuyên biệt hóa: 8C cho cấp 1, 8D cho cấp 2)
--    Lecture 3A, Step 8 cho phép chọn phương án riêng cho mỗi chuyên biệt hóa:
--      * Cấp 1 TAI_KHOAN (rời nhau d, toàn phần) -> Option 8C: MỘT quan hệ chứa
--        thuộc tính superclass + mọi subclass + MỘT thuộc tính loại LOAI_TAI_KHOAN
--        chỉ subclass của tuple. 8C chỉ dùng được cho chuyên biệt hóa rời nhau.
--      * Cấp 2 QUAN_TRI_VIEN (chồng lấn o, toàn phần) -> Option 8D: hai thuộc tính
--        loại Boolean LA_NGUOI_QUAN_LY / LA_NGUOI_KIEM_DUYET (mỗi cờ = 1 khi tuple
--        thuộc vai trò tương ứng). Một quản trị viên có thể có cả hai cờ = 1, điều
--        mà một thuộc tính loại duy nhất của 8C không biểu diễn được.
--    CHECK row-local CK_TK_PHAN_LOAI thi hành cả hai ràng buộc ngay khi INSERT/
--    UPDATE (total + disjoint cấp 1, total cấp 2, dữ liệu riêng bắt buộc theo loại)
--    nên không còn trạng thái "cha trần" trung gian như Option 8A (FK chỉ kiểm tra
--    chiều con->cha, SQL Server không có deferred constraint ở COMMIT - xem chú
--    thích mục 5 trong btl2_lich_hen_2.1_2.2.sql).
--    BENH_NHAN/BAC_SI/QUAN_TRI_VIEN/NGUOI_QUAN_LY/NGUOI_KIEM_DUYET là VIEW lọc theo
--    loại ở cuối mục 2; FK không tham chiếu VIEW được nên các tham chiếu nghiệp
--    vụ dùng khóa hợp thành trên TAI_KHOAN:
--      (MA_TAI_KHOAN, LOAI_TAI_KHOAN='Bệnh nhân')    -> đích bệnh nhân
--      (MA_TAI_KHOAN, LOAI_TAI_KHOAN='Bác sĩ')       -> đích bác sĩ
--      (MA_TAI_KHOAN, LOAI_TAI_KHOAN='Quản trị viên') -> đích quản trị viên (con trỏ kiểm duyệt)
--      (MA_TAI_KHOAN, LA_NGUOI_QUAN_LY=1)            -> đích người quản lý
--    NOTE ON '20 BẢNG' (sơ đồ 8A cũ): 5 quan hệ lớp con/role gộp vào TAI_KHOAN nên
--    còn 15 bảng vật lý; 5 VIEW giữ lại các tên BENH_NHAN, BAC_SI, QUAN_TRI_VIEN,
--    NGUOI_QUAN_LY, NGUOI_KIEM_DUYET cho mã ứng dụng.
-- ============================================================================

-- Bảng 1: TÀI_KHOẢN (superclass + mọi subclass trong cùng một bảng vật lý; 8C cấp 1 + 8D cấp 2)
-- Thuộc tính loại cấp 1 là LOAI_TAI_KHOAN (8C, NOT NULL, đúng một giá trị trên mỗi dòng).
-- Hai cờ vai trò cấp 2 LA_NGUOI_QUAN_LY / LA_NGUOI_KIEM_DUYET là NOT NULL DEFAULT 0 trên
-- mọi dòng: bằng 0 ở bệnh nhân/bác sĩ, và quản trị viên phải có ít nhất một cờ vai trò
-- bằng 1 (CK_TK_PHAN_LOAI). Cờ vai trò LA_NGUOI_KIEM_DUYET là thuộc tính loại của cấp 2,
-- KHÔNG kiêm nhiệm vai trò khóa phân loại của con trỏ MA_NGUOI_KIEM_DUYET: con trỏ dùng
-- cột đồng hành riêng LOAI_NGUOI_KIEM_DUYET (='Quản trị viên') để FK hợp thành buộc đích
-- thuộc lớp quản trị viên; việc đích phải đang giữ vai trò NGƯỜI_KIỂM_DUYỆT
-- (LA_NGUOI_KIEM_DUYET=1 trên dòng đích) do trigger ở btl2 kiểm tra. Nhờ vậy quản trị
-- viên chỉ-là-người-quản-lý (vai trò kiểm duyệt = 0) tạo được bình thường và không bị
-- tính nhầm thành người kiểm duyệt chỉ vì có người kiểm duyệt mình.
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
    -- Con trỏ người kiểm duyệt + cột đồng hành phân loại của đích (FK_TK_NGUOI_KIEM_DUYET_LOAI):
    MA_NGUOI_KIEM_DUYET INT          NULL,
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
    -- Thuộc tính loại Boolean cấp 2 của Option 8D (QUAN_TRI_VIEN chồng lấn):
    LA_NGUOI_QUAN_LY   BIT           NOT NULL DEFAULT 0,
    LA_NGUOI_KIEM_DUYET BIT          NOT NULL DEFAULT 0,
    CONSTRAINT PK_TAI_KHOAN PRIMARY KEY (MA_TAI_KHOAN),
    CONSTRAINT UQ_TK_TEN_DANG_NHAP UNIQUE (TEN_DANG_NHAP),
    CONSTRAINT UQ_TK_ID_LOAI UNIQUE (MA_TAI_KHOAN, LOAI_TAI_KHOAN),
    CONSTRAINT UQ_TK_ID_QL  UNIQUE (MA_TAI_KHOAN, LA_NGUOI_QUAN_LY),
    CONSTRAINT UQ_TK_ID_KD  UNIQUE (MA_TAI_KHOAN, LA_NGUOI_KIEM_DUYET),
    CONSTRAINT UQ_TK_ID_KD_LOAI UNIQUE (MA_TAI_KHOAN, LOAI_NGUOI_KIEM_DUYET),
    CONSTRAINT CK_TK_CAPNHAT CHECK (NGAY_CAP_NHAT >= NGAY_TAO),
    CONSTRAINT CK_TK_GIAM_SAT_KHAC_BAN_THAN CHECK (MA_BS_GIAM_SAT IS NULL OR MA_BS_GIAM_SAT <> MA_TAI_KHOAN),
    CONSTRAINT CK_TK_KIEM_DUYET_CAP CHECK (
        (MA_NGUOI_KIEM_DUYET IS NULL AND LOAI_NGUOI_KIEM_DUYET IS NULL)
     OR (MA_NGUOI_KIEM_DUYET IS NOT NULL AND LOAI_NGUOI_KIEM_DUYET = N'Quản trị viên'
         AND MA_NGUOI_KIEM_DUYET <> MA_TAI_KHOAN)),
    CONSTRAINT CK_TK_PHAN_LOAI CHECK (
        (LOAI_TAI_KHOAN = N'Bệnh nhân'
            AND NHOM_MAU IS NOT NULL
            AND HOC_VI IS NULL AND PHI_KHAM IS NULL AND MA_CHUYEN_KHOA IS NULL AND MA_BS_GIAM_SAT IS NULL
            AND LA_NGUOI_QUAN_LY = 0 AND LA_NGUOI_KIEM_DUYET = 0)
     OR (LOAI_TAI_KHOAN = N'Bác sĩ'
            AND PHI_KHAM IS NOT NULL AND MA_CHUYEN_KHOA IS NOT NULL
            AND NHOM_MAU IS NULL
            AND LA_NGUOI_QUAN_LY = 0 AND LA_NGUOI_KIEM_DUYET = 0)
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
-- Con trỏ người kiểm duyệt: FK hợp thành qua LOAI_NGUOI_KIEM_DUYET đảm bảo
-- đích là quản trị viên; cờ vai trò LA_NGUOI_KIEM_DUYET=1 trên dòng đích do
-- trigger trg_TAI_KHOAN_NguoiKiemDuyetHopLe (btl2) kiểm tra, vì cột vai trò
-- không còn đồng thời là cột phân loại của con trỏ.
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
SELECT MA_TAI_KHOAN AS MA_QUAN_TRI_VIEN, LOAI_TAI_KHOAN, LA_NGUOI_QUAN_LY, LA_NGUOI_KIEM_DUYET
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

-- Bảng 15: LỊCH_HẸN (FK #17 đặt lịch, #18 chọn khung giờ; bác sĩ suy ra từ khung giờ)
-- 1 khung giờ tối đa 1 lịch hẹn CÒN HIỆU LỰC: thi hành bằng filtered unique
-- index bên dưới, KHÔNG phải UNIQUE cứng trên MA_KHUNG_GIO_HEN — UNIQUE cứng
-- sẽ giữ cả dòng đã hủy (xóa mềm) nên khung giờ đã hủy không bao giờ đặt lại
-- được, trái với VIEW tính trạng thái khung giờ (Trống khi chỉ còn lịch đã hủy).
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
    LOAI_BENH_NHAN   NVARCHAR(30)   NOT NULL
        CONSTRAINT CK_LH_LOAI_BN CHECK (LOAI_BENH_NHAN = N'Bệnh nhân'),
    CONSTRAINT FK_LH_BENH_NHAN     FOREIGN KEY (MA_BENH_NHAN, LOAI_BENH_NHAN) REFERENCES dbo.TAI_KHOAN(MA_TAI_KHOAN, LOAI_TAI_KHOAN),
    CONSTRAINT FK_LH_KHUNG_GIO_HEN FOREIGN KEY (MA_KHUNG_GIO_HEN) REFERENCES KHUNG_GIO_HEN(MA_KHUNG_GIO_HEN)
);
GO
-- Tối đa một lịch hẹn còn hiệu lực (TRANG_THAI <> 'Đã hủy') trên mỗi khung giờ;
-- dòng đã hủy không bị khóa và khung giờ được đặt lại. Cần QUOTED_IDENTIFIER/
-- ANSI_NULLS ON (đã SET ở đầu file) và là index race-proof kể cả khi hai
-- phiên đặt cùng lúc (trigger ở btl2 kiểm tra cùng quy tắc ở tầng nghiệp vụ).
CREATE UNIQUE INDEX UX_LH_KHUNG_GIO_HIEN_HUU
    ON dbo.LICH_HEN (MA_KHUNG_GIO_HEN)
    WHERE TRANG_THAI <> N'Đã hủy';
GO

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

-- Bảng 18: HÓA_ĐƠN (FK #21 - UNIQUE 1:1 với LỊCH_SỬ_Y_TẾ; tổng thanh toán là dẫn xuất -> VIEW,
-- thêm bản lưu cột TONG_THANH_TOAN do trigger duy trì khi cài Phần 3, mục 2.2.2)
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

-- Bảng 19: ĐƠN_THUỐC (FK #22 - UNIQUE 1:1 với LỊCH_SỬ_Y_TẾ; tổng tiền thuốc là dẫn xuất -> VIEW,
-- thêm bản lưu cột TONG_TIEN_THUOC do trigger duy trì khi cài Phần 3, mục 2.2.2)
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

-- Index phụ trên các cột khóa ngoại chưa có index với cột này dẫn đầu
-- (SQL Server không tự tạo index cho FK; PK/UNIQUE hiện có dẫn đầu bằng cột
-- khác nên không phục vụ các truy vấn/join theo các cột dưới đây).
CREATE INDEX IX_LICH_HEN_MA_BENH_NHAN
    ON dbo.LICH_HEN (MA_BENH_NHAN);
CREATE INDEX IX_NHAT_KY_DANG_NHAP_MA_TAI_KHOAN
    ON dbo.NHAT_KY_DANG_NHAP (MA_TAI_KHOAN);
CREATE INDEX IX_CHI_TIET_DON_THUOC_MA_THUOC
    ON dbo.CHI_TIET_DON_THUOC (MA_THUOC);
CREATE INDEX IX_TAI_KHOAN_MA_CHUYEN_KHOA
    ON dbo.TAI_KHOAN (MA_CHUYEN_KHOA);
CREATE INDEX IX_TAI_KHOAN_MA_BS_GIAM_SAT
    ON dbo.TAI_KHOAN (MA_BS_GIAM_SAT);
CREATE INDEX IX_TAI_KHOAN_MA_NGUOI_KIEM_DUYET
    ON dbo.TAI_KHOAN (MA_NGUOI_KIEM_DUYET);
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

-- 4.1. TAI_KHOAN (8C+8D) — nạp theo thứ tự giải quyết vòng FK:
--      bệnh nhân (1..5) -> quản trị viên kiêm nhiệm (ép id 11 bằng IDENTITY_INSERT)
--      -> CHUYEN_KHOA (manager=11) -> bác sĩ (ép id 6..10 bằng IDENTITY_INSERT)
--      -> RESEED,11 -> hai quản trị viên đơn vai trò (id tự sinh 12, 13)
--      -> RESEED,13 (tài khoản mới đầu tiên sau seed phải là 14, không va chạm).
--      KHÔNG reseed xuống 5 như cách cũ: sau khi ép id 11 rồi reseed 5, identity
--      dừng ở 10 và lần tạo tài khoản đầu tiên sau seed sẽ va chạm PK với 11.
--      IDENTITY_INSERT tường minh cho 6..10/11 giữ đúng các id mẫu mà mọi bảng
--      tham chiếu bên dưới dùng, và thứ tự seed của identity luôn = MAX(id).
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

-- Bác sĩ: ép id 6..10 bằng IDENTITY_INSERT (xem ghi chú 4.1). Bác sĩ 6 thuộc
-- chuyên khoa 1 (Nội tổng quát, giá tham chiếu 200000 = PHI_KHAM của bác sĩ) —
-- trước đây bác sĩ 6 ghi chuyên khoa 3 trong khi phí vẫn 200000, khiến chuyên
-- khoa 1 không có bác sĩ nào và phí lệch giá tham chiếu. Mỗi chuyên khoa nay
-- có đúng một bác sĩ với PHI_KHAM khớp GIA_THAM_CHIEU.
SET IDENTITY_INSERT dbo.TAI_KHOAN ON;
INSERT INTO dbo.TAI_KHOAN
  (MA_TAI_KHOAN, TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE,
   HOC_VI, PHI_KHAM, MA_CHUYEN_KHOA, MA_BS_GIAM_SAT)
VALUES
  (6,  N'bs_minhvo',   N'hash_pw_06', N'Bác sĩ', N'Võ Hoàng Minh',  N'Nam', N'22 Hai Bà Trưng, Quận 1, TP.HCM',       N'Thạc sĩ, Bác sĩ', 200000, 1, NULL),
  (7,  N'bs_lanhuynh', N'hash_pw_07', N'Bác sĩ', N'Huỳnh Ngọc Lan', N'Nữ',  N'9 Pasteur, Quận 3, TP.HCM',              N'Tiến sĩ, Bác sĩ', 350000, 2, NULL),
  (8,  N'bs_hungdo',   N'hash_pw_08', N'Bác sĩ', N'Đỗ Mạnh Hùng',   N'Nam', N'180 Trần Hưng Đạo, Quận 5, TP.HCM',     N'Bác sĩ CKI',      250000, 3, NULL),
  (9,  N'bs_thaochu',  N'hash_pw_09', N'Bác sĩ', N'Chu Thị Thảo',   N'Nữ',  N'72 Hoàng Diệu 2, Thủ Đức, TP.HCM',       N'Bác sĩ',          250000, 4, NULL),
  (10, N'bs_khoabui',  N'hash_pw_10', N'Bác sĩ', N'Bùi Anh Khoa',   N'Nam', N'250 Cộng Hòa, Tân Bình, TP.HCM',        N'Bác sĩ CKII',     300000, 5, 6);
SET IDENTITY_INSERT dbo.TAI_KHOAN OFF;
GO

-- Hai quản trị viên đơn vai trò: chỉ-quản-lý (LA_NGUOI_QUAN_LY=1,
-- LA_NGUOI_KIEM_DUYET=0) và chỉ-kiểm-duyệt (0, 1). Trước đây hệ thống chỉ có
-- một quản trị viên kiêm cả hai vai trò (11) nên không có dòng mẫu nào cho
-- hai trường hợp đơn vai trò. Reseed về 11 (MAX hiện tại) trước khi nạp để
-- hai id tự sinh tiếp theo đúng là 12, 13.
DBCC CHECKIDENT ('dbo.TAI_KHOAN', RESEED, 11);
INSERT INTO dbo.TAI_KHOAN
  (TEN_DANG_NHAP, MAT_KHAU, LOAI_TAI_KHOAN, HO_TEN, GIOI_TINH, DIA_CHI_LIEN_HE,
   LA_NGUOI_QUAN_LY, LA_NGUOI_KIEM_DUYET)
VALUES
  (N'admin_quanly',     N'hash_pw_12', N'Quản trị viên', N'Quản trị viên quản lý',     N'Khác', N'102 Nguyễn Thị Minh Khai, Quận 1, TP.HCM', 1, 0),
  (N'admin_kiemduyet',  N'hash_pw_13', N'Quản trị viên', N'Quản trị viên kiểm duyệt',  N'Khác', N'104 Nguyễn Thị Minh Khai, Quận 1, TP.HCM', 0, 1);
-- Đồng bộ identity với MAX(id)=13: tài khoản mới đầu tiên sau seed nhận 14.
DBCC CHECKIDENT ('dbo.TAI_KHOAN', RESEED, 13);
GO

-- Người kiểm duyệt của mọi tài khoản thường (trừ các quản trị viên) = 11.
-- Chỉ đặt con trỏ + cột phân loại của con trỏ; cờ vai trò LA_NGUOI_KIEM_DUYET
-- của dòng được kiểm duyệt giữ nguyên (0 với bệnh nhân/bác sĩ) — xem ghi
-- chú ở bảng TAI_KHOAN.
UPDATE dbo.TAI_KHOAN
SET MA_NGUOI_KIEM_DUYET = 11, LOAI_NGUOI_KIEM_DUYET = N'Quản trị viên'
WHERE MA_TAI_KHOAN IN (1, 2, 3, 4, 5, 6, 7, 8, 9, 10);
GO

-- 4.3. SDT_TAI_KHOAN + NHAT_KY_DANG_NHAP
INSERT INTO dbo.SDT_TAI_KHOAN (MA_TAI_KHOAN, SO_DIEN_THOAI) VALUES
(1, '0901111001'), (1, '0981111001'),
(2, '0902222002'),
(3, '0903333003'),
(4, '0904444004'),
(5, '0905555005'),
(6, '0916666006'),
(7, '0917777007'),
(8, '0918888008'),
(9, '0919999009'),
(10, '0910101010'),
(11, '0999999999'),
(12, '0991212121'),
(13, '0991313131');

INSERT INTO dbo.NHAT_KY_DANG_NHAP (THOI_DIEM_DANG_NHAP, THOI_DIEM_DANG_XUAT, MA_TAI_KHOAN) VALUES
('2026-12-01 08:00:00', '2026-12-01 08:20:00', 1),
('2026-12-01 09:05:00', '2026-12-01 09:15:00', 2),
('2026-12-09 07:50:00', NULL,                  10),
('2026-12-09 08:05:00', '2026-12-09 08:30:00', 12),
('2026-12-09 08:40:00', '2026-12-09 09:00:00', 13);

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
('2026-12-09', '08:30:00', 5);  -- ID 7 (có lịch đã hủy ID 7 ở mục 4.7b)

-- 4.6b. KHUNG_GIỜ TƯƠNG LAI ĐẶT ĐƯỢC (sinh động theo ngày chạy script).
--      Các khung giờ cố định ở trên nằm trong quá khứ so với ngày chạy bất kỳ
--      sau 09/12/2026 nên không đặt lịch mới được nữa (sp_LichHen_KiemTraKhungGio
--      chặn khung giờ đã qua). Sinh cho mỗi LICH_LAM_VIEC: ngày khớp thứ của ca
--      trong 2 tuần tới (lần xuất hiện kế tiếp + tuần sau), mỗi ngày 2 mốc
--      (giờ bắt đầu ca và +30 phút). Mọi mốc đều nằm trong [GIO_BAT_DAU,
--      GIO_KET_THUC) của ca chứa nó; NOT EXISTS chống trùng với khung cố định
--      nếu ngày chạy trùng các ngày mẫu. Lần chạy lại (reset ở mục 1) tái tạo
--      đúng tập này theo ngày chạy mới.
DECLARE @HomNay DATE = CAST(GETDATE() AS DATE);
DECLARE @ThuHomNay INT = dbo.fn_ThuTrongTuan(CAST(GETDATE() AS DATE));
INSERT INTO dbo.KHUNG_GIO_HEN (NGAY, GIO, MA_LICH_LAM_VIEC)
SELECT f.NGAY, f.GIO, f.MA_LICH_LAM_VIEC
FROM (
    SELECT l.MA_LICH_LAM_VIEC,
           DATEADD(DAY,
               CASE WHEN (CAST(l.THU_TRONG_TUAN AS INT) - @ThuHomNay + 7) % 7 = 0
                    THEN 7 ELSE (CAST(l.THU_TRONG_TUAN AS INT) - @ThuHomNay + 7) % 7 END
               + w.TuanLech, @HomNay) AS NGAY,
           CAST(DATEADD(MINUTE, m.Phut, CAST(l.GIO_BAT_DAU AS DATETIME)) AS TIME) AS GIO,
           l.GIO_KET_THUC
    FROM dbo.LICH_LAM_VIEC l
    CROSS JOIN (VALUES (0), (7)) AS w (TuanLech)
    CROSS JOIN (VALUES (0), (30)) AS m (Phut)
) f
WHERE f.GIO < f.GIO_KET_THUC
  AND NOT EXISTS (SELECT 1 FROM dbo.KHUNG_GIO_HEN k
                  WHERE k.MA_LICH_LAM_VIEC = f.MA_LICH_LAM_VIEC
                    AND k.NGAY = f.NGAY AND k.GIO = f.GIO)
ORDER BY f.MA_LICH_LAM_VIEC, f.NGAY, f.GIO;
GO

-- 4.7. LỊCH_HẸN (IDs: 1..6)
INSERT INTO LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, NGAY_CAP_NHAT) VALUES
(1, N'Bệnh nhân', 1, '2026-11-28 09:15:00', N'Đau thượng vị, ợ chua kéo dài 1 tuần',   N'Hoàn thành',    '2026-12-01 08:25:00'),
(2, N'Bệnh nhân', 2, '2026-11-29 10:00:00', N'Sốt nhẹ, mệt mỏi, đau đầu',             N'Hoàn thành',    '2026-12-01 08:55:00'),
(4, N'Bệnh nhân', 3, '2026-11-30 14:20:00', N'Đo huyết áp định kỳ, tức ngực nhẹ',     N'Hoàn thành',    '2026-12-02 09:25:00'),
(5, N'Bệnh nhân', 4, '2026-12-01 08:45:00', N'Trẻ ho có đờm, sổ mũi 3 ngày',          N'Hoàn thành',    '2026-12-03 14:25:00'),
(3, N'Bệnh nhân', 5, '2026-12-02 16:10:00', N'Nổi mẩn đỏ ngứa ở hai cánh tay',        N'Hoàn thành',    '2026-12-04 09:50:00'),
(1, N'Bệnh nhân', 6, '2026-12-06 11:00:00', N'Đau rát họng, nghẹt mũi khi trời lạnh', N'Đã xác nhận',   '2026-12-06 11:00:00');

-- 4.7b. Một lịch hẹn ĐÃ HỦY (ID 7) trên khung giờ 7: dòng vẫn nằm trong bảng
--      (xóa mềm) nhưng khung giờ ở trạng thái Trống và đặt lại được — đây là
--      trường hợp filtered unique index ở mục 2 cho phép, còn UNIQUE cứng cũ
--      sẽ chặn vĩnh viễn việc đặt lại khung giờ này.
INSERT INTO LICH_HEN (MA_BENH_NHAN, LOAI_BENH_NHAN, MA_KHUNG_GIO_HEN, NGAY_DAT, TRIEU_CHUNG, TRANG_THAI, NGAY_CAP_NHAT) VALUES
(2, N'Bệnh nhân', 7, '2026-12-07 10:15:00', N'Đau bụng dưới âm ỉ, cần khám lại', N'Đã hủy', '2026-12-08 09:00:00');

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

-- 4.9. THUỐC (IDs: 1..8) + THUỐC_THAY_THẾ
INSERT INTO THUOC (TEN_THUOC, DON_VI_TINH, DON_GIA, SO_LUONG_TON, HUONG_DAN_SU_DUNG) VALUES
(N'Omeprazole 20mg',     N'Viên', 5000,  500, N'Giảm tiết acid dạ dày, điều trị viêm loét dạ dày'),
(N'Esomeprazole 40mg',   N'Viên', 12000, 300, N'Ức chế bơm proton điều trị trào ngược, viêm dạ dày'),
(N'Paracetamol 500mg',   N'Viên', 1500,  1000, N'Giảm đau, hạ sốt'),
(N'Ibuprofen 400mg',     N'Viên', 3000,  400, N'Giảm đau, kháng viêm, hạ sốt'),
(N'Amlodipine 5mg',      N'Viên', 4000,  600, N'Điều trị tăng huyết áp'),
(N'Acetylcysteine 200mg',N'Gói',  3000,  450, N'Tiêu chất nhầy, giảm ho có đờm'),
(N'Cetirizine 10mg',     N'Viên', 2500,  500, N'Kháng histamin điều trị dị ứng, nổi mề đay'),
(N'Loratadine 10mg',     N'Viên', 2500,  500, N'Kháng histamin điều trị dị ứng, nổi mề đay');

INSERT INTO THUOC_THAY_THE (MA_THUOC, MA_THUOC_THAY_THE, GHI_CHU_THAY_THE) VALUES
(1, 2, N'Thay thế khi cần tác dụng ức chế acid mạnh hơn'),
(2, 1, N'Thuốc cùng nhóm PPI, chi phí thấp hơn'),
(3, 4, N'Thay thế giảm đau hạ sốt (lưu ý không dùng nếu bệnh nhân loét dạ dày)'),
(4, 3, N'Ưu tiên thay thế cho bệnh nhân có tiền sử đau dạ dày'),
(7, 8, N'Thay thế kháng histamin khi dị ứng với cetirizine'),
(8, 7, N'Thay thế kháng histamin, chi phí tương đương');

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
