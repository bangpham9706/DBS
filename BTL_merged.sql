-- ============================================================================
-- FILE GỘP: BTL.sql + btl2_lich_hen_2.1_2.2.sql + cac file BTL2 (2.2.2, 2.3.1, 2.3.2, 2.4)
-- Thu tu hop nhat (moi phan la nguyen van cua file nguon, chi them tieu de phan):
--   PHAN 1: BTL.sql - tao co so du lieu QL_PHONG_KHAM, bang, du lieu mau
--   PHAN 2: btl2_lich_hen_2.1_2.2.sql - muc 2.1 (Them/Sua/Xoa lich hen),
--           muc 2.2.1 (trigger kiem tra rang buoc), VIEW dan xuat
--   PHAN 3: btl2_222_stored_derived_triggers_optional.sql - muc 2.2.2
--           ( cot luu TONG_TIEN_THUOC/TONG_THANH_TOAN + trigger duy tri)
--   PHAN 4: btl2_231_lichhen_advanced_search.sql - muc 2.3.1 (tim kiem nang cao)
--   PHAN 5: btl2_232_dashboard_statistics.sql - muc 2.3.2 (thong ke dashboard)
--   PHAN 6: btl2_24_functions.sql - muc 2.4 (scalar + table-valued function)
-- File demo btl2_demo_test_all.sql KHONG nam trong file gop nay
-- (chay rieng sau khi cai dat xong de bieu dien/kiem tra).
-- Chay toan bo file nay tren SQL Server thay cho viec chay cac file
-- rieng le theo dung thu tu tren.

-- ============================================================================
-- PHAN 1/6: BTL.sql (nguyen van)
-- Schema + du lieu mau (tao DB neu chua co, reset doi tuong cu, tao bang/VIEW lop con, nap mau)
-- ============================================================================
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

-- ============================================================================
-- PHAN 2/6: btl2_lich_hen_2.1_2.2.sql (nguyen van)
-- Muc 2.1 + 2.2.1 + VIEW dan xuat (v_KhungGioHen, v_HoaDon, v_DonThuoc, v_BacSi)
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

-- ============================================================================
-- PHAN 3/6: btl2_222_stored_derived_triggers_optional.sql (nguyen van)
-- Muc 2.2.2 (migration tuy chon: cot luu + trigger duy tri tong tien)
-- ============================================================================
-- ============================================================================
-- BTL2 - MUC 2.2.2: TRIGGER TINH THUOC TINH DAN XUAT DUOC LUU TRU (STORED)
--   Phat bieu bai: "Dung trigger de tinh toan, cap nhe thuoc tinh dan xuat"
--   Chuoi dan xuat duoc chon (theo mo ta 1.3, tinh B truoc A):
--     THANH_TIEN(dong) = SO_LUONG x DON_GIA_KHI_KE              (chi tiet don)
--     B: DON_THUOC.TONG_TIEN_THUOC   = SUM(THANH_TIEN cac dong)  (cot luu moi)
--     A: HOA_DON.TONG_THANH_TOAN     = PHI_KHAM_KHI_LAP + B      (cot luu moi)
--   Neu mot luot kham khong co don thuoc: B = 0, A = PHI_KHAM_KHI_LAP.
--
-- *** TRANG THAI: OPTIONAL ADDITIVE MIGRATION - KHONG PHAI DIEU KIEN DE HE THONG
--     VAN HANH. Ban goc (BTL.sql + btl2_lich_hen_2.1_2.2.sql) da tinh dung cac
--     gia tri nay qua VIEW v_DonThuoc / v_HoaDon ma khong luu cot. File nay chi
--     them duong luu tru (stored) de dam bao yeu cau "trigger tinh thuoc tinh
--     dan xuat" o muc 2.2.2 khi bao cao/demo. Khong chay file nay thi he thong
--     van dung; chay file nay thi VIEW van la nguon doi chieu doc lap.
--
-- NO DUOC LAM (additive, khong doi semantics hien co):
--   * Khong sua/xoa cot, rang buoc (PK/FK/CK/UQ) hay du lieu hien co nao.
--   * Chi ADD 2 cot NULLABLE moi (DON_THUOC.TONG_TIEN_THUOC,
--     HOA_DON.TONG_THANH_TOAN) + CHECK rang buoc gia tri khong am/duong tuong ung,
--     backfill tu du lieu hien co, va 3 AFTER trigger duy tri gia tri.
--   * INSERT cu khong truyen 2 cot nay van hop le (cot NULL tam thoi trong
--     cau lenh, trigger AFTER cua chinh cau lenh do dien ngay truoc khi ket thuc).
--   * Co the hoan tac bang block ROLLBACK o cuoi file (chi la chu thich).
--
-- DEPENDENCIES / THU TU CHAY:
--   1) BTL.sql                         (tao bang + du lieu mau)
--   2) btl2_lich_hen_2.1_2.2.sql       (VIEW v_DonThuoc/v_HoaDon doi chieu,
--                                       trigger ton kho CHI_TIET... doi chieu)
--   3) FILE NAY (tuy chon, cho muc 2.2.2)
--   4) Cac file 2.3.1 / 2.3.2 / 2.4 / demo (doc file rieng)
--
-- *** GIA DINH TEN SCHEMA (QUAN TRONG KHI MERGE Voi nhanh sua schema):
--   Script nay khoa vao dung cac ten hien tai tren nhanh main:
--     DON_THUOC(MA_DON_THUOC, MA_LICH_SU_Y_TE, GHI_CHU)
--     CHI_TIET_DON_THUOC(MA_DON_THUOC, SO_THU_TU, SO_LUONG, DON_GIA_KHI_KE, MA_THUOC)
--     HOA_DON(MA_HOA_DON, MA_LICH_SU_Y_TE, PHI_KHAM_KHI_LAP, ...)
--     LICH_SU_Y_TE(MA_LICH_SU_Y_TE, MA_LICH_HEN)
--     Unique 1:1 DON_THUOC<->LICH_SU_Y_TE va HOA_DON<->LICH_SU_Y_TE
--     (UQ_DT_LICH_SU / UQ_HD_LICH_SU) - neu nhanh schema doi ten bang/cot hay
--     bo cac unique nay thi phai sua lai cac trigger duoi day truoc khi merge.
--   Ten trigger co hau to _222 de tranh trung ten voi cac trigger hien co
--   (trg_CHI_TIET_DON_THUOC_TonKho, trg_HOA_DON_HoanThanh da co o file 2.1/2.2).
--   Thu tu chay giua cac AFTER trigger cung bang la khong xac dinh: trigger
--   ton kho co the chay truoc/sau trigger nay; ca hai deu dung (neu vuot ton,
--   TonKho THROW + rollback toan cau lenh nen ca cap nhat tong tien cung bi huy).
--
-- CAC THAO TAC DML NAO LAM THAY GIA TRI DAN XUAT (bao phu het):
--   * INSERT/UPDATE/DELETE tren CHI_TIET_DON_THUOC (them/sua/xoa dong thuoc,
--     ke ca chuyen dong sang don khac) -> tinh lai B, lan truyen sang A.
--   * INSERT/UPDATE/DELETE tren DON_THUOC (tao don rong, doi MA_LICH_SU_Y_TE,
--     xoa don) -> khoi tao/cap nhat B truoc, roi tinh lai A cua hoa don lien quan.
--   * INSERT/UPDATE tren HOA_DON (lap hoa don, doi PHI_KHAM_KHI_LAP hoac doi
--     MA_LICH_SU_Y_TE) -> tinh lai A tu B hien co.
--   Trigger viet set-based (xu ly nhieu dong trong 1 cau lenh), co guard
--   "chi UPDATE khi gia tri khac" de khong lap vo han khi trigger tu cap nhat
--   bang cua chinh no (ke ca neu bat recursive triggers o muc server).
--   Luu y: lien ket DON_THUOC.MA_LICH_SU_Y_TE / HOA_DON.MA_LICH_SU_Y_TE bat
--   bien sau khi tao (trigger core 52017/52018), nen doi lien ket bi chan o
--   muc core; cac trigger duoi day van tinh lai ca hai phia lien quan de
--   phong thu neu duoc goi trong cac duong khac.
-- ============================================================================

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE QL_PHONG_KHAM;
GO

-- | 0. THEM COT LUU TRU (chi khi chua co; NULLABLE nen khong pha du lieu cu) |
IF COL_LENGTH(N'dbo.DON_THUOC', N'TONG_TIEN_THUOC') IS NULL
BEGIN
    ALTER TABLE dbo.DON_THUOC
    ADD TONG_TIEN_THUOC DECIMAL(12, 2) NULL
        CONSTRAINT CK_DT_TONGTHUOC_STORED CHECK (TONG_TIEN_THUOC IS NULL OR TONG_TIEN_THUOC >= 0);
END
GO
IF COL_LENGTH(N'dbo.HOA_DON', N'TONG_THANH_TOAN') IS NULL
BEGIN
    ALTER TABLE dbo.HOA_DON
    ADD TONG_THANH_TOAN DECIMAL(12, 2) NULL
        CONSTRAINT CK_HD_TONGTT_STORED CHECK (TONG_THANH_TOAN IS NULL OR TONG_THANH_TOAN > 0);
END
GO

-- | 1. TRIGGER CUA CHI TIET: tinh lai B (TONG_TIEN_THUOC) cho don bi anh huong |
--    Cong viec nay UPDATE sang DON_THUOC nen se kich hoat trigger muc 2 (lan
--    truyen B -> A). Thanh tien tung dong duoc tinh trong SUM o day (SO_LUONG x
--    DON_GIA_KHI_KE) - day la buoc "tinh B truoc" theo luu y muc 2.2.2.
CREATE OR ALTER TRIGGER dbo.trg_CTDT_222_TongTienThuoc
ON dbo.CHI_TIET_DON_THUOC
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @DonBiAnhHuong TABLE (MA_DON_THUOC INT PRIMARY KEY);

    INSERT INTO @DonBiAnhHuong (MA_DON_THUOC)
    SELECT MA_DON_THUOC FROM inserted
    UNION
    SELECT MA_DON_THUOC FROM deleted;
    IF NOT EXISTS (SELECT 1 FROM @DonBiAnhHuong) RETURN;

    UPDATE dt
    SET dt.TONG_TIEN_THUOC = s.TongTienThuoc
    FROM dbo.DON_THUOC dt
    JOIN @DonBiAnhHuong a ON a.MA_DON_THUOC = dt.MA_DON_THUOC
    CROSS APPLY (
        SELECT ISNULL(SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE), 0) AS TongTienThuoc
        FROM dbo.CHI_TIET_DON_THUOC ct
        WHERE ct.MA_DON_THUOC = dt.MA_DON_THUOC) s
    WHERE dt.TONG_TIEN_THUOC IS NULL OR dt.TONG_TIEN_THUOC <> s.TongTienThuoc;
END
GO

-- | 2. TRIGGER CUA DON_THUOC: tinh B truoc, roi lan truyen sang A (HOA_DON) |
CREATE OR ALTER TRIGGER dbo.trg_DT_222_TongThanhToan
ON dbo.DON_THUOC
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @LichSuBiAnhHuong TABLE (MA_LICH_SU_Y_TE INT PRIMARY KEY);

    INSERT INTO @LichSuBiAnhHuong (MA_LICH_SU_Y_TE)
    SELECT MA_LICH_SU_Y_TE FROM inserted
    UNION
    SELECT MA_LICH_SU_Y_TE FROM deleted;
    IF NOT EXISTS (SELECT 1 FROM @LichSuBiAnhHuong) RETURN;

    -- B truoc: don vua tao (chua co dong) -> 0; don da co dong -> SUM thanh tien.
    -- (Luu y: UPDATE chinh bang nay trong trigger cua no; guard <> o duoi day
    --  chan vog lap khi nested trigger chay lai.)
    UPDATE dt
    SET dt.TONG_TIEN_THUOC = s.TongTienThuoc
    FROM dbo.DON_THUOC dt
    JOIN @LichSuBiAnhHuong a ON a.MA_LICH_SU_Y_TE = dt.MA_LICH_SU_Y_TE
    CROSS APPLY (
        SELECT ISNULL(SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE), 0) AS TongTienThuoc
        FROM dbo.CHI_TIET_DON_THUOC ct
        WHERE ct.MA_DON_THUOC = dt.MA_DON_THUOC) s
    WHERE dt.TONG_TIEN_THUOC IS NULL OR dt.TONG_TIEN_THUOC <> s.TongTienThuoc;

    -- A sau: dung B vua cap nhat; khong co don -> A = PHI_KHAM_KHI_LAP.
    UPDATE hd
    SET hd.TONG_THANH_TOAN = hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0)
    FROM dbo.HOA_DON hd
    JOIN @LichSuBiAnhHuong a ON a.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
    LEFT JOIN dbo.DON_THUOC dt ON dt.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
    WHERE hd.TONG_THANH_TOAN IS NULL
       OR hd.TONG_THANH_TOAN <> hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0);
END
GO

-- | 3. TRIGGER CUA HOA_DON: lap hoa don / doi phi / doi lich su y te -> tinh A |
CREATE OR ALTER TRIGGER dbo.trg_HD_222_TongThanhToan
ON dbo.HOA_DON
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE hd
    SET hd.TONG_THANH_TOAN = hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0)
    FROM dbo.HOA_DON hd
    JOIN inserted i ON i.MA_HOA_DON = hd.MA_HOA_DON
    LEFT JOIN dbo.DON_THUOC dt ON dt.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
    WHERE hd.TONG_THANH_TOAN IS NULL
       OR hd.TONG_THANH_TOAN <> hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0);
END
GO

-- | 4. BACKFILL: dien gia tri cho du lieu da co (B truoc, A sau) |
--    Backfill DON_THUOC se kich hoat trigger muc 2 (lan truyen sang HOA_DON);
--    lenh HOA_DON phia sau chi con viec lo cac hoa don chua co don thuoc.
UPDATE dt
SET dt.TONG_TIEN_THUOC = s.TongTienThuoc
FROM dbo.DON_THUOC dt
CROSS APPLY (
    SELECT ISNULL(SUM(ct.SO_LUONG * ct.DON_GIA_KHI_KE), 0) AS TongTienThuoc
    FROM dbo.CHI_TIET_DON_THUOC ct
    WHERE ct.MA_DON_THUOC = dt.MA_DON_THUOC) s
WHERE dt.TONG_TIEN_THUOC IS NULL OR dt.TONG_TIEN_THUOC <> s.TongTienThuoc;
GO
UPDATE hd
SET hd.TONG_THANH_TOAN = hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0)
FROM dbo.HOA_DON hd
LEFT JOIN dbo.DON_THUOC dt ON dt.MA_LICH_SU_Y_TE = hd.MA_LICH_SU_Y_TE
WHERE hd.TONG_THANH_TOAN IS NULL
   OR hd.TONG_THANH_TOAN <> hd.PHI_KHAM_KHI_LAP + ISNULL(dt.TONG_TIEN_THUOC, 0);
GO

-- ============================================================================
-- HOAN TAC (ROLLBACK) - chi la chu thich, chay thu cong neu muon go migration:
--   DROP TRIGGER IF EXISTS dbo.trg_CTDT_222_TongTienThuoc;
--   DROP TRIGGER IF EXISTS dbo.trg_DT_222_TongThanhToan;
--   DROP TRIGGER IF EXISTS dbo.trg_HD_222_TongThanhToan;
--   ALTER TABLE dbo.DON_THUOC DROP CONSTRAINT CK_DT_TONGTHUOC_STORED;
--   ALTER TABLE dbo.DON_THUOC DROP COLUMN TONG_TIEN_THUOC;
--   ALTER TABLE dbo.HOA_DON   DROP CONSTRAINT CK_HD_TONGTT_STORED;
--   ALTER TABLE dbo.HOA_DON   DROP COLUMN TONG_THANH_TOAN;
-- Sau khi hoan tac, VIEW v_DonThuoc / v_HoaDon van tinh dung nhu ban goc.
-- ============================================================================

-- ============================================================================
-- PHAN 4/6: btl2_231_lichhen_advanced_search.sql (nguyen van)
-- Muc 2.3.1: sp_LichHen_TimKiemNangCao
-- ============================================================================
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
--       (8C cap 1, LOAI_TAI_KHOAN = N'Benh nhan'/'Bac si'),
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

-- ============================================================================
-- PHAN 5/6: btl2_232_dashboard_statistics.sql (nguyen van)
-- Muc 2.3.2: sp_ThongKe_Dashboard
-- ============================================================================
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

-- ============================================================================
-- PHAN 6/6: btl2_24_functions.sql (nguyen van)
-- Muc 2.4: fn_TongTienThuocTheoLichSuYTe + fn_LichHenCuaBacSi
-- ============================================================================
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
