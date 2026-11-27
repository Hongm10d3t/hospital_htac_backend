-- HTAC HOSPITAL | DỮ LIỆU NỀN
-- Số bản ghi trên 5 bảng ban đầu: 1 + 12 + 24 + 150 + 12 = 199.
-- Tương thích schema MySQL 8.0.16+ của backend đã cung cấp (Flyway V1 đến V4).
--
-- CÁCH CHẠY
-- 1. Để Flyway hoàn tất migrations trước.
-- 2. Chọn đúng database HTAC trong MySQL Workbench, DBeaver hoặc HeidiSQL.
-- 3. Mở và chạy toàn bộ file; dừng ngay nếu công cụ báo lỗi.
-- Không cần đổi file này thành migration. Không chạy bằng tùy chọn bỏ qua lỗi.
--
-- CHẠY LẠI
-- Nhận diện theo code, riêng hospital_config theo id = 1.
-- Bản ghi đã có cùng khóa được giữ nguyên; chỉ bổ sung bản ghi còn thiếu.
-- Không xóa dữ liệu, không ghi đè thay đổi đã thực hiện qua ứng dụng.
-- Không giả định ID AUTO_INCREMENT bắt đầu từ 1 hoặc liên tiếp.
-- Nếu database đã có dữ liệu ngoài bộ này, tổng bản ghi có thể lớn hơn 199.
--
-- PHẠM VI VÀ NGUỒN GỐC
-- Thương hiệu, địa chỉ, số điện thoại HTAC và vị trí phòng là cấu hình đề xuất
-- của dự án, không phải hồ sơ hoạt động đã xác minh của bệnh viện có thật.
-- Tên chuyên khoa được giữ theo phương án chủ dự án đã chốt.
-- Tên thuốc dùng dạng generic, phân biệt hàm lượng và dạng bào chế.
-- Các tên/địa chỉ/điện thoại nhà cung cấp lấy từ kênh công bố của doanh nghiệp;
-- danh sách không khẳng định các doanh nghiệp đã ký hợp đồng với HTAC.
-- minimum_stock và lead_time_days là tham số vận hành đề xuất, theo đơn vị cơ sở;
-- không phải tồn thực tế, lượng mua thầu hoặc số liệu tiêu thụ của nguồn tham khảo.
-- Chỉ có dữ liệu danh mục: không tạo tài khoản, bác sĩ, bệnh nhân, lô hay tồn kho.
-- Email và logo bệnh viện chưa được chủ dự án cung cấp nên để NULL.
--
-- NGUỒN THAM KHẢO ĐÃ TRA CỨU NGÀY 12/11/2026
-- [CK] Danh mục chuyên khoa thực tế để đối chiếu cách gọi:
-- https://medlatec.vn/chuyen-khoa/
-- [D1] Bệnh viện Đa khoa An Giang - Danh mục nhà thuốc năm 2025:
-- https://bvag.com.vn/danh-muc-thuoc-tai-nha-thuoc-benh-vien-nam-2025/
-- [D2] Bệnh viện Tim mạch An Giang - Danh mục thuốc 2025:
-- https://benhvientimmachangiang.vn/Thuốc-DVYT-BYT/Danh-mục-Thuốc-VTYTTH/Danh-mục-thuốc-2025
-- [D3] Bệnh viện Đa khoa khu vực Củ Chi - Danh mục thuốc chia liều 2025:
-- https://bvdkkvcuchi.vn/wp-content/uploads/2025/02/DANH-MUC-THUOC-CHIA-LIEU-2025-FINAL.pdf
-- [D4] Bệnh viện Da Liễu TP.HCM - Danh mục thuốc năm 2025:
-- https://bvdl.org.vn/cong-dong/d-10988.2131.1995/khoa-duoc/thong-tin-duoc/danh-muc-thuoc-su-dung-tai-benh-vien-da-lieu-nam-2025.html
-- [D5] DHG Pharma - Oresol: thành phần và khối lượng mỗi gói:
-- https://dhgpharma.com.vn/vi/san-pham/tieu-hoa-gan-mat/oresol
-- [D6] DHG Pharma - Danh mục Hapacol:
-- https://dhgpharma.com.vn/vi/san-pham?category=All&page=0&query=hapacol&sort_bef_combine=title_ASC
-- [D7] Cục Quản lý Dược - đối chiếu dạng bào chế sắt fumarat/acid folic:
-- https://dav.gov.vn/upload_images/files/853_Q%C4%90_QLD%202022_signed.pdf
-- [D8] Cục Quản lý Dược - cholecalciferol 800 IU dạng viên nang mềm:
-- https://dav.gov.vn/upload_images/files/650_Q%C4%90_QLD.pdf
-- [N1] DHG: https://dhgpharma.com.vn/vi/lien-he
-- [N2] Imexpharm: https://www.imexpharm.com/lien-he
-- [N3] Traphaco: https://traphaco.com.vn/
-- [N4] DOMESCO: https://www.domesco.com/lien-he.html
-- [N5] OPC: https://opcpharma.com/lien-he/
-- [N6] SaVipharm: https://savipharm.com.vn/cong-ty
-- [N7] Stellapharm: https://stellapharm.com/vi/lien-he/
-- [N8] Pymepharco: https://stadapymepharco.com/pages/lien-he
-- [N9] Hà Tây: https://hataphar.com.vn/lien-he/
-- [N10] Pharmedic: https://pharmedic.com.vn/vn/lien-he.html
-- [N11] Danapha: https://danapha.com/vi/lien-he/thong-tin-lien-he.html
-- [N12] Mediplantex: https://www.mediplantex.com/liên-hệ
--
-- Giữ khóa ngoại và CHECK hoạt động. Các giá trị DATETIME ghi theo UTC.

SET NAMES utf8mb4;
SET @htac_seed_time = UTC_TIMESTAMP(6);

START TRANSACTION;

-- 1. CẤU HÌNH BỆNH VIỆN | 1 bản ghi
-- Thời hạn đặt trước 14 ngày là cấu hình đề xuất; giữ nguyên nếu đã có id = 1.
INSERT INTO hospital_config (id, name, address, phone, email, logo_url, description, advance_booking_days, created_at, updated_at, created_by, updated_by)
VALUES
    (1, 'Bệnh viện Đa khoa HTAC', 'Số 18 Nguyễn Văn Huyên, phường Nghĩa Đô, thành phố Hà Nội', '024 7308 6868', NULL, NULL, 'Khám và điều trị ngoại trú đa chuyên khoa; tiếp nhận người bệnh theo lịch hẹn và đăng ký trực tiếp. Cấp phát thuốc theo đơn tại nhà thuốc bệnh viện.', 14, @htac_seed_time, @htac_seed_time, NULL, NULL)
ON DUPLICATE KEY UPDATE id = id;

-- 2. CHUYÊN KHOA | 12 bản ghi
-- Phân bổ bác sĩ dự kiến: 9, 8, 7, 6, 6, 5, 4, 4, 3, 3, 3, 2; tổng 60.
-- Không tạo doctor_profile hoặc user_account trong file này.
INSERT INTO specialty (code, name, is_active, created_at, updated_at, created_by, updated_by)
VALUES
    ('NOI_TONG_QUAT', 'Nội tổng quát', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('NHI', 'Nhi khoa', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('SAN_PHU', 'Sản phụ khoa', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('NGOAI_TONG_QUAT', 'Ngoại tổng quát', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('NOI_TIM_MACH', 'Nội tim mạch', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TAI_MUI_HONG', 'Tai Mũi Họng', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MAT', 'Mắt', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('RANG_HAM_MAT', 'Răng Hàm Mặt', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('NOI_TIET', 'Nội tiết', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CO_XUONG_KHOP', 'Cơ xương khớp', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('THAN_KINH', 'Thần kinh', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DA_LIEU', 'Da liễu', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL)
ON DUPLICATE KEY UPDATE id = id;

-- 3. PHÒNG KHÁM | 24 bản ghi
-- Liên kết bằng mã chuyên khoa. Phòng được đánh số theo tầng, không dùng ID bác sĩ.
INSERT INTO clinic_room (specialty_id, code, name, location, is_active, created_at, updated_at, created_by, updated_by)
VALUES
    ((SELECT s.id FROM specialty s WHERE s.code = 'NOI_TONG_QUAT'), 'P101', 'Phòng khám Nội tổng quát 101', 'Tầng 1, khu A, phòng 101', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NOI_TONG_QUAT'), 'P102', 'Phòng khám Nội tổng quát 102', 'Tầng 1, khu A, phòng 102', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NOI_TONG_QUAT'), 'P103', 'Phòng khám Nội tổng quát 103', 'Tầng 1, khu A, phòng 103', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NOI_TONG_QUAT'), 'P104', 'Phòng khám Nội tổng quát 104', 'Tầng 1, khu A, phòng 104', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NGOAI_TONG_QUAT'), 'P105', 'Phòng khám Ngoại tổng quát 105', 'Tầng 1, khu A, phòng 105', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NGOAI_TONG_QUAT'), 'P106', 'Phòng khám Ngoại tổng quát 106', 'Tầng 1, khu A, phòng 106', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'CO_XUONG_KHOP'), 'P107', 'Phòng khám Cơ xương khớp 107', 'Tầng 1, khu A, phòng 107', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NHI'), 'P201', 'Phòng khám Nhi 201', 'Tầng 2, khu A, phòng 201', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NHI'), 'P202', 'Phòng khám Nhi 202', 'Tầng 2, khu A, phòng 202', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NHI'), 'P203', 'Phòng khám Nhi 203', 'Tầng 2, khu A, phòng 203', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'SAN_PHU'), 'P204', 'Phòng khám Sản phụ khoa 204', 'Tầng 2, khu A, phòng 204', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'SAN_PHU'), 'P205', 'Phòng khám Sản phụ khoa 205', 'Tầng 2, khu A, phòng 205', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'SAN_PHU'), 'P206', 'Phòng khám Sản phụ khoa 206', 'Tầng 2, khu A, phòng 206', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NOI_TIM_MACH'), 'P301', 'Phòng khám Nội tim mạch 301', 'Tầng 3, khu A, phòng 301', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NOI_TIM_MACH'), 'P302', 'Phòng khám Nội tim mạch 302', 'Tầng 3, khu A, phòng 302', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'NOI_TIET'), 'P303', 'Phòng khám Nội tiết 303', 'Tầng 3, khu A, phòng 303', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'THAN_KINH'), 'P304', 'Phòng khám Thần kinh 304', 'Tầng 3, khu A, phòng 304', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'TAI_MUI_HONG'), 'P401', 'Phòng khám Tai Mũi Họng 401', 'Tầng 4, khu A, phòng 401', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'TAI_MUI_HONG'), 'P402', 'Phòng khám Tai Mũi Họng 402', 'Tầng 4, khu A, phòng 402', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'MAT'), 'P403', 'Phòng khám Mắt 403', 'Tầng 4, khu A, phòng 403', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'MAT'), 'P404', 'Phòng khám Mắt 404', 'Tầng 4, khu A, phòng 404', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'RANG_HAM_MAT'), 'P405', 'Phòng khám Răng Hàm Mặt 405', 'Tầng 4, khu A, phòng 405', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'RANG_HAM_MAT'), 'P406', 'Phòng khám Răng Hàm Mặt 406', 'Tầng 4, khu A, phòng 406', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ((SELECT s.id FROM specialty s WHERE s.code = 'DA_LIEU'), 'P407', 'Phòng khám Da liễu 407', 'Tầng 4, khu A, phòng 407', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL)
ON DUPLICATE KEY UPDATE id = id;

-- 4. DANH MỤC THUỐC | 150 bản ghi
-- Viên/gói/chai/lọ/tuýp/bình/ống là đơn vị cấp phát và quản lý số lượng.
-- Thuốc dùng ngoài hoặc dạng lỏng được nhận diện thêm dung tích/khối lượng trong tên.
-- Mỗi dòng là một mặt hàng; không gộp khác hàm lượng hoặc khác dạng bào chế.
INSERT INTO medicine (code, name, active_ingredient, strength, dosage_form, base_unit, minimum_stock, lead_time_days, is_active, created_at, updated_at, created_by, updated_by)
VALUES
    -- Giảm đau, hạ sốt và cơ xương khớp: 18 mặt hàng
    ('PARA500V', 'Paracetamol 500 mg', 'Paracetamol', '500 mg', 'Viên nén', 'Viên', 1800, 3, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PARA650V', 'Paracetamol 650 mg', 'Paracetamol', '650 mg', 'Viên nén', 'Viên', 850, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PARA150G', 'Paracetamol 150 mg', 'Paracetamol', '150 mg/gói', 'Thuốc bột pha dung dịch uống', 'Gói', 350, 3, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PARA250G', 'Paracetamol 250 mg', 'Paracetamol', '250 mg/gói', 'Thuốc bột pha dung dịch uống', 'Gói', 450, 3, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PARA80D', 'Paracetamol 80 mg', 'Paracetamol', '80 mg', 'Viên đặt trực tràng', 'Viên', 90, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('IBU200V', 'Ibuprofen 200 mg', 'Ibuprofen', '200 mg', 'Viên nén bao phim', 'Viên', 300, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('IBU400V', 'Ibuprofen 400 mg', 'Ibuprofen', '400 mg', 'Viên nén bao phim', 'Viên', 420, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('IBU100H100', 'Ibuprofen 100 mg/5 ml - chai 100 ml', 'Ibuprofen', '100 mg/5 ml', 'Hỗn dịch uống', 'Chai', 36, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DICLO50V', 'Diclofenac natri 50 mg', 'Diclofenac natri', '50 mg', 'Viên nén bao tan trong ruột', 'Viên', 280, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DICLO1G20', 'Diclofenac natri 1% - tuýp 20 g', 'Diclofenac natri', '1%', 'Gel bôi da', 'Tuýp', 32, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MELO75V', 'Meloxicam 7,5 mg', 'Meloxicam', '7,5 mg', 'Viên nén', 'Viên', 320, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MELO15V', 'Meloxicam 15 mg', 'Meloxicam', '15 mg', 'Viên nén', 'Viên', 180, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CELE200N', 'Celecoxib 200 mg', 'Celecoxib', '200 mg', 'Viên nang cứng', 'Viên', 260, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ETORI60V', 'Etoricoxib 60 mg', 'Etoricoxib', '60 mg', 'Viên nén bao phim', 'Viên', 180, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ETORI90V', 'Etoricoxib 90 mg', 'Etoricoxib', '90 mg', 'Viên nén bao phim', 'Viên', 140, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ALLO100V', 'Allopurinol 100 mg', 'Allopurinol', '100 mg', 'Viên nén', 'Viên', 480, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('COLCHI1V', 'Colchicin 1 mg', 'Colchicin', '1 mg', 'Viên nén', 'Viên', 160, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('EPER50V', 'Eperison hydroclorid 50 mg', 'Eperison hydroclorid', '50 mg', 'Viên nén bao phim', 'Viên', 360, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    -- Kháng khuẩn, kháng nấm, kháng virus và ký sinh trùng: 26 mặt hàng
    ('AMOX500N', 'Amoxicilin 500 mg', 'Amoxicilin', '500 mg', 'Viên nang cứng', 'Viên', 900, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AMOX250G', 'Amoxicilin 250 mg', 'Amoxicilin', '250 mg/gói', 'Thuốc bột pha hỗn dịch uống', 'Gói', 280, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AMCL500125V', 'Amoxicilin/Acid clavulanic 500 mg/125 mg', 'Amoxicilin + Acid clavulanic', '500 mg + 125 mg', 'Viên nén bao phim', 'Viên', 750, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AMCL875125V', 'Amoxicilin/Acid clavulanic 875 mg/125 mg', 'Amoxicilin + Acid clavulanic', '875 mg + 125 mg', 'Viên nén bao phim', 'Viên', 560, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AMCL2503125G', 'Amoxicilin/Acid clavulanic 250 mg/31,25 mg', 'Amoxicilin + Acid clavulanic', '250 mg + 31,25 mg/gói', 'Thuốc bột pha hỗn dịch uống', 'Gói', 240, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CEFU250V', 'Cefuroxim 250 mg', 'Cefuroxim (dưới dạng cefuroxim axetil)', '250 mg', 'Viên nén bao phim', 'Viên', 360, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CEFU500V', 'Cefuroxim 500 mg', 'Cefuroxim (dưới dạng cefuroxim axetil)', '500 mg', 'Viên nén bao phim', 'Viên', 480, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CEFI200V', 'Cefixim 200 mg', 'Cefixim', '200 mg', 'Viên nén bao phim', 'Viên', 280, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CEFI50G', 'Cefixim 50 mg', 'Cefixim', '50 mg/gói', 'Thuốc bột pha hỗn dịch uống', 'Gói', 210, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CEFA500N', 'Cefalexin 500 mg', 'Cefalexin', '500 mg', 'Viên nang cứng', 'Viên', 450, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CEFD300N', 'Cefdinir 300 mg', 'Cefdinir', '300 mg', 'Viên nang cứng', 'Viên', 180, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AZI250V', 'Azithromycin 250 mg', 'Azithromycin', '250 mg', 'Viên nén bao phim', 'Viên', 180, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AZI500V', 'Azithromycin 500 mg', 'Azithromycin', '500 mg', 'Viên nén bao phim', 'Viên', 150, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AZI100G', 'Azithromycin 100 mg', 'Azithromycin', '100 mg/gói', 'Thuốc bột pha hỗn dịch uống', 'Gói', 120, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CLARI500V', 'Clarithromycin 500 mg', 'Clarithromycin', '500 mg', 'Viên nén bao phim', 'Viên', 160, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DOXY100N', 'Doxycyclin 100 mg', 'Doxycyclin', '100 mg', 'Viên nang cứng', 'Viên', 200, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('METRO250V', 'Metronidazol 250 mg', 'Metronidazol', '250 mg', 'Viên nén', 'Viên', 300, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('METRO500V', 'Metronidazol 500 mg', 'Metronidazol', '500 mg', 'Viên nén bao phim', 'Viên', 220, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CIPRO500V', 'Ciprofloxacin 500 mg', 'Ciprofloxacin', '500 mg', 'Viên nén bao phim', 'Viên', 180, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LEVO500V', 'Levofloxacin 500 mg', 'Levofloxacin', '500 mg', 'Viên nén bao phim', 'Viên', 140, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CLINDA300N', 'Clindamycin 300 mg', 'Clindamycin', '300 mg', 'Viên nang cứng', 'Viên', 150, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ACYC200V', 'Aciclovir 200 mg', 'Aciclovir', '200 mg', 'Viên nén', 'Viên', 200, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ACYC400V', 'Aciclovir 400 mg', 'Aciclovir', '400 mg', 'Viên nén', 'Viên', 160, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('FLUCO150N', 'Fluconazol 150 mg', 'Fluconazol', '150 mg', 'Viên nang cứng', 'Viên', 70, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ITRA100N', 'Itraconazol 100 mg', 'Itraconazol', '100 mg', 'Viên nang cứng', 'Viên', 110, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ALBEN400V', 'Albendazol 400 mg', 'Albendazol', '400 mg', 'Viên nén nhai', 'Viên', 160, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    -- Tiêu hóa: 18 mặt hàng
    ('OME20N', 'Omeprazol 20 mg', 'Omeprazol', '20 mg', 'Viên nang cứng chứa vi hạt bao tan trong ruột', 'Viên', 700, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ESO20V', 'Esomeprazol 20 mg', 'Esomeprazol', '20 mg', 'Viên nén bao tan trong ruột', 'Viên', 560, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ESO40V', 'Esomeprazol 40 mg', 'Esomeprazol', '40 mg', 'Viên nén bao tan trong ruột', 'Viên', 360, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PANTO40V', 'Pantoprazol 40 mg', 'Pantoprazol', '40 mg', 'Viên nén bao tan trong ruột', 'Viên', 400, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LANSO30N', 'Lansoprazol 30 mg', 'Lansoprazol', '30 mg', 'Viên nang cứng chứa vi hạt bao tan trong ruột', 'Viên', 180, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('FAMO20V', 'Famotidin 20 mg', 'Famotidin', '20 mg', 'Viên nén bao phim', 'Viên', 160, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DOM10V', 'Domperidon 10 mg', 'Domperidon', '10 mg', 'Viên nén bao phim', 'Viên', 260, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MOSAP5V', 'Mosaprid citrat 5 mg', 'Mosaprid citrat', '5 mg', 'Viên nén bao phim', 'Viên', 180, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TRIME100V', 'Trimebutin maleat 100 mg', 'Trimebutin maleat', '100 mg', 'Viên nén', 'Viên', 260, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PHLORO80V', 'Phloroglucinol 80 mg', 'Phloroglucinol', '80 mg', 'Viên nén phân tán trong miệng', 'Viên', 160, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DROT40V', 'Drotaverin hydroclorid 40 mg', 'Drotaverin hydroclorid', '40 mg', 'Viên nén', 'Viên', 220, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DIOS3G', 'Diosmectit 3 g', 'Diosmectit', '3 g/gói', 'Thuốc bột pha hỗn dịch uống', 'Gói', 320, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LOPER2N', 'Loperamid hydroclorid 2 mg', 'Loperamid hydroclorid', '2 mg', 'Viên nang cứng', 'Viên', 130, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LACTU10G15', 'Lactulose 10 g/15 ml', 'Lactulose', '10 g/15 ml', 'Dung dịch uống', 'Gói', 180, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MACRO4000G10', 'Macrogol 4000 10 g', 'Macrogol 4000', '10 g/gói', 'Thuốc bột pha dung dịch uống', 'Gói', 120, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('SIMETH80V', 'Simethicon 80 mg', 'Simethicon', '80 mg', 'Viên nén nhai', 'Viên', 180, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ORESOL41G', 'Oresol 4,1 g', 'Natri clorid + Kali clorid + Natri citrat dihydrat + Glucose khan', '0,52 g + 0,30 g + 0,58 g + 2,70 g/gói', 'Thuốc bột pha dung dịch uống', 'Gói', 300, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('SACCHA250N', 'Saccharomyces boulardii 250 mg', 'Saccharomyces boulardii', '250 mg', 'Viên nang cứng', 'Viên', 180, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    -- Tim mạch: 26 mặt hàng
    ('AMLO5V', 'Amlodipin 5 mg', 'Amlodipin', '5 mg', 'Viên nén', 'Viên', 1200, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AMLO10V', 'Amlodipin 10 mg', 'Amlodipin', '10 mg', 'Viên nén', 'Viên', 450, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LOS50V', 'Losartan kali 50 mg', 'Losartan kali', '50 mg', 'Viên nén bao phim', 'Viên', 900, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('VAL80V', 'Valsartan 80 mg', 'Valsartan', '80 mg', 'Viên nén bao phim', 'Viên', 540, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('VAL160V', 'Valsartan 160 mg', 'Valsartan', '160 mg', 'Viên nén bao phim', 'Viên', 300, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TELMI40V', 'Telmisartan 40 mg', 'Telmisartan', '40 mg', 'Viên nén', 'Viên', 650, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TELMI80V', 'Telmisartan 80 mg', 'Telmisartan', '80 mg', 'Viên nén', 'Viên', 280, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PERIN5V', 'Perindopril arginin 5 mg', 'Perindopril arginin', '5 mg', 'Viên nén bao phim', 'Viên', 500, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ENAL5V', 'Enalapril maleat 5 mg', 'Enalapril maleat', '5 mg', 'Viên nén', 'Viên', 420, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ENAL10V', 'Enalapril maleat 10 mg', 'Enalapril maleat', '10 mg', 'Viên nén', 'Viên', 240, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('BISO25V', 'Bisoprolol fumarat 2,5 mg', 'Bisoprolol fumarat', '2,5 mg', 'Viên nén bao phim', 'Viên', 650, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('BISO5V', 'Bisoprolol fumarat 5 mg', 'Bisoprolol fumarat', '5 mg', 'Viên nén bao phim', 'Viên', 420, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('METO50V', 'Metoprolol tartrat 50 mg', 'Metoprolol tartrat', '50 mg', 'Viên nén', 'Viên', 360, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('NEBI5V', 'Nebivolol 5 mg', 'Nebivolol', '5 mg', 'Viên nén', 'Viên', 300, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('INDA15MR', 'Indapamid 1,5 mg giải phóng kéo dài', 'Indapamid', '1,5 mg', 'Viên nén bao phim giải phóng kéo dài', 'Viên', 450, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('FURO40V', 'Furosemid 40 mg', 'Furosemid', '40 mg', 'Viên nén', 'Viên', 240, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('SPIRO25V', 'Spironolacton 25 mg', 'Spironolacton', '25 mg', 'Viên nén', 'Viên', 360, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ASP81V', 'Acid acetylsalicylic 81 mg', 'Acid acetylsalicylic', '81 mg', 'Viên nén bao tan trong ruột', 'Viên', 900, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CLOPI75V', 'Clopidogrel 75 mg', 'Clopidogrel', '75 mg', 'Viên nén bao phim', 'Viên', 650, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ATOR10V', 'Atorvastatin 10 mg', 'Atorvastatin', '10 mg', 'Viên nén bao phim', 'Viên', 800, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ATOR20V', 'Atorvastatin 20 mg', 'Atorvastatin', '20 mg', 'Viên nén bao phim', 'Viên', 550, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ROSU10V', 'Rosuvastatin 10 mg', 'Rosuvastatin', '10 mg', 'Viên nén bao phim', 'Viên', 520, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ROSU20V', 'Rosuvastatin 20 mg', 'Rosuvastatin', '20 mg', 'Viên nén bao phim', 'Viên', 260, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('FENO160V', 'Fenofibrat 160 mg', 'Fenofibrat', '160 mg', 'Viên nén bao phim', 'Viên', 180, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TRIMETA35MR', 'Trimetazidin dihydroclorid 35 mg', 'Trimetazidin dihydroclorid', '35 mg', 'Viên nén bao phim giải phóng biến đổi', 'Viên', 360, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ISOMONO20V', 'Isosorbid mononitrat 20 mg', 'Isosorbid mononitrat', '20 mg', 'Viên nén', 'Viên', 240, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    -- Nội tiết: 12 mặt hàng
    ('MET500V', 'Metformin hydroclorid 500 mg', 'Metformin hydroclorid', '500 mg', 'Viên nén bao phim', 'Viên', 1400, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MET850V', 'Metformin hydroclorid 850 mg', 'Metformin hydroclorid', '850 mg', 'Viên nén bao phim', 'Viên', 650, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MET1000XR', 'Metformin hydroclorid 1000 mg giải phóng kéo dài', 'Metformin hydroclorid', '1000 mg', 'Viên nén giải phóng kéo dài', 'Viên', 480, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('GLIC30MR', 'Gliclazid 30 mg giải phóng biến đổi', 'Gliclazid', '30 mg', 'Viên nén giải phóng biến đổi', 'Viên', 650, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('GLIC60MR', 'Gliclazid 60 mg giải phóng biến đổi', 'Gliclazid', '60 mg', 'Viên nén giải phóng biến đổi', 'Viên', 420, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('GLIME2V', 'Glimepirid 2 mg', 'Glimepirid', '2 mg', 'Viên nén', 'Viên', 300, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('SITA100V', 'Sitagliptin 100 mg', 'Sitagliptin', '100 mg', 'Viên nén bao phim', 'Viên', 240, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('VILDA50V', 'Vildagliptin 50 mg', 'Vildagliptin', '50 mg', 'Viên nén', 'Viên', 300, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DAPA10V', 'Dapagliflozin 10 mg', 'Dapagliflozin', '10 mg', 'Viên nén bao phim', 'Viên', 240, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('EMPA10V', 'Empagliflozin 10 mg', 'Empagliflozin', '10 mg', 'Viên nén bao phim', 'Viên', 210, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LEVOTH25V', 'Levothyroxin natri 25 microgam', 'Levothyroxin natri', '25 microgam', 'Viên nén', 'Viên', 300, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LEVOTH50V', 'Levothyroxin natri 50 microgam', 'Levothyroxin natri', '50 microgam', 'Viên nén', 'Viên', 360, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    -- Hô hấp, dị ứng và tai mũi họng: 16 mặt hàng
    ('CET10V', 'Cetirizin dihydroclorid 10 mg', 'Cetirizin dihydroclorid', '10 mg', 'Viên nén bao phim', 'Viên', 600, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LORA10V', 'Loratadin 10 mg', 'Loratadin', '10 mg', 'Viên nén', 'Viên', 450, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DESLO5V', 'Desloratadin 5 mg', 'Desloratadin', '5 mg', 'Viên nén bao phim', 'Viên', 350, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('FEXO180V', 'Fexofenadin hydroclorid 180 mg', 'Fexofenadin hydroclorid', '180 mg', 'Viên nén bao phim', 'Viên', 280, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CET1S60', 'Cetirizin dihydroclorid 1 mg/ml - chai 60 ml', 'Cetirizin dihydroclorid', '1 mg/ml', 'Dung dịch uống', 'Chai', 28, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DESLO05S60', 'Desloratadin 0,5 mg/ml - chai 60 ml', 'Desloratadin', '0,5 mg/ml', 'Dung dịch uống', 'Chai', 32, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MONT4V', 'Montelukast 4 mg', 'Montelukast', '4 mg', 'Viên nén nhai', 'Viên', 180, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MONT5V', 'Montelukast 5 mg', 'Montelukast', '5 mg', 'Viên nén nhai', 'Viên', 150, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MONT10V', 'Montelukast 10 mg', 'Montelukast', '10 mg', 'Viên nén bao phim', 'Viên', 240, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ACETY200G', 'Acetylcystein 200 mg', 'Acetylcystein', '200 mg/gói', 'Thuốc bột pha dung dịch uống', 'Gói', 500, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ACETY600S', 'Acetylcystein 600 mg', 'Acetylcystein', '600 mg', 'Viên nén sủi bọt', 'Viên', 220, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AMBRO30V', 'Ambroxol hydroclorid 30 mg', 'Ambroxol hydroclorid', '30 mg', 'Viên nén', 'Viên', 350, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CARBO250N', 'Carbocistein 250 mg', 'Carbocistein', '250 mg', 'Viên nang cứng', 'Viên', 180, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('SALBU100H200', 'Salbutamol 100 microgam/liều - bình 200 liều', 'Salbutamol', '100 microgam/liều', 'Hỗn dịch khí dung áp suất', 'Bình', 24, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('BUDE05K2', 'Budesonid 0,5 mg/2 ml', 'Budesonid', '0,5 mg/2 ml', 'Hỗn dịch khí dung', 'Ống', 90, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MOME50X140', 'Mometason furoat 50 microgam/liều - chai 140 liều', 'Mometason furoat', '50 microgam/liều', 'Hỗn dịch xịt mũi', 'Chai', 24, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    -- Thần kinh: 8 mặt hàng
    ('BETA16V', 'Betahistin dihydroclorid 16 mg', 'Betahistin dihydroclorid', '16 mg', 'Viên nén', 'Viên', 360, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CINNA25V', 'Cinnarizin 25 mg', 'Cinnarizin', '25 mg', 'Viên nén', 'Viên', 240, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PIRA800V', 'Piracetam 800 mg', 'Piracetam', '800 mg', 'Viên nén bao phim', 'Viên', 280, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('GABA300N', 'Gabapentin 300 mg', 'Gabapentin', '300 mg', 'Viên nang cứng', 'Viên', 180, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PREGA75N', 'Pregabalin 75 mg', 'Pregabalin', '75 mg', 'Viên nang cứng', 'Viên', 160, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CARBA200V', 'Carbamazepin 200 mg', 'Carbamazepin', '200 mg', 'Viên nén', 'Viên', 210, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('LEVET500V', 'Levetiracetam 500 mg', 'Levetiracetam', '500 mg', 'Viên nén bao phim', 'Viên', 150, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('AMIT25V', 'Amitriptylin hydroclorid 25 mg', 'Amitriptylin hydroclorid', '25 mg', 'Viên nén bao phim', 'Viên', 120, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    -- Sản phụ khoa, vitamin và khoáng chất: 12 mặt hàng
    ('FOLIC5V', 'Acid folic 5 mg', 'Acid folic', '5 mg', 'Viên nén', 'Viên', 300, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('FERFOL310035V', 'Sắt fumarat/Acid folic 310 mg/0,35 mg', 'Sắt fumarat + Acid folic', '310 mg + 0,35 mg', 'Viên nén bao phim', 'Viên', 420, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CALCI1250D3200V', 'Calci carbonat/Cholecalciferol 1250 mg/200 IU', 'Calci carbonat + Cholecalciferol', '1250 mg + 200 IU', 'Viên nén nhai', 'Viên', 450, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CHOLE800N', 'Cholecalciferol 800 IU', 'Cholecalciferol', '800 IU', 'Viên nang mềm', 'Viên', 180, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('VITC500V', 'Acid ascorbic 500 mg', 'Acid ascorbic', '500 mg', 'Viên nén', 'Viên', 350, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ZINC10V', 'Kẽm 10 mg', 'Kẽm (dưới dạng kẽm sulfat)', '10 mg kẽm nguyên tố', 'Viên nén phân tán', 'Viên', 240, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ZINC20V', 'Kẽm 20 mg', 'Kẽm (dưới dạng kẽm sulfat)', '20 mg kẽm nguyên tố', 'Viên nén phân tán', 'Viên', 200, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MECO500V', 'Mecobalamin 500 microgam', 'Mecobalamin', '500 microgam', 'Viên nén bao phim', 'Viên', 280, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PROGE200N', 'Progesteron 200 mg', 'Progesteron', '200 mg', 'Viên nang mềm', 'Viên', 180, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DYDRO10V', 'Dydrogesteron 10 mg', 'Dydrogesteron', '10 mg', 'Viên nén bao phim', 'Viên', 180, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CLOTRI100D', 'Clotrimazol 100 mg', 'Clotrimazol', '100 mg', 'Viên nén đặt âm đạo', 'Viên', 120, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CLOTRI500D', 'Clotrimazol 500 mg', 'Clotrimazol', '500 mg', 'Viên nén đặt âm đạo', 'Viên', 60, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    -- Da liễu, mắt và răng hàm mặt: 14 mặt hàng
    ('CLOTRI1K15', 'Clotrimazol 1% - tuýp 15 g', 'Clotrimazol', '1%', 'Kem bôi da', 'Tuýp', 45, 5, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('KETO2K15', 'Ketoconazol 2% - tuýp 15 g', 'Ketoconazol', '2%', 'Kem bôi da', 'Tuýp', 40, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TERBI1K10', 'Terbinafin hydroclorid 1% - tuýp 10 g', 'Terbinafin hydroclorid', '1%', 'Kem bôi da', 'Tuýp', 30, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ACYC5K5', 'Aciclovir 5% - tuýp 5 g', 'Aciclovir', '5%', 'Kem bôi da', 'Tuýp', 28, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MUPI2M5', 'Mupirocin 2% - tuýp 5 g', 'Mupirocin', '2%', 'Thuốc mỡ bôi da', 'Tuýp', 24, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('HYDRO1K15', 'Hydrocortison acetat 1% - tuýp 15 g', 'Hydrocortison acetat', '1%', 'Kem bôi da', 'Tuýp', 30, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('ADAPA01G15', 'Adapalen 0,1% - tuýp 15 g', 'Adapalen', '0,1%', 'Gel bôi da', 'Tuýp', 25, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TRET0025K30', 'Tretinoin 0,025% - tuýp 30 g', 'Tretinoin', '0,025%', 'Kem bôi da', 'Tuýp', 20, 10, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TOBRA03M5', 'Tobramycin 0,3% - lọ 5 ml', 'Tobramycin', '0,3%', 'Dung dịch nhỏ mắt', 'Lọ', 40, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('OFLO03M5', 'Ofloxacin 0,3% - lọ 5 ml', 'Ofloxacin', '0,3%', 'Dung dịch nhỏ mắt', 'Lọ', 30, 6, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MOXI05M5', 'Moxifloxacin 0,5% - lọ 5 ml', 'Moxifloxacin', '0,5%', 'Dung dịch nhỏ mắt', 'Lọ', 24, 8, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('NACL09M10', 'Natri clorid 0,9% - lọ 10 ml', 'Natri clorid', '0,9%', 'Dung dịch nhỏ mắt, nhỏ mũi', 'Lọ', 80, 4, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CMC05M15', 'Natri carboxymethylcellulose 0,5% - lọ 15 ml', 'Natri carboxymethylcellulose', '0,5%', 'Dung dịch nhỏ mắt', 'Lọ', 30, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('CHLOR02S250', 'Chlorhexidin digluconat 0,2% - chai 250 ml', 'Chlorhexidin digluconat', '0,2%', 'Dung dịch súc miệng', 'Chai', 24, 7, TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL)
ON DUPLICATE KEY UPDATE id = id;

-- 5. NHÀ CUNG CẤP | 12 bản ghi
-- Dùng địa chỉ liên hệ công bố; PYMEPHARCO dùng văn phòng thương mại.
-- Địa chỉ doanh nghiệp giữ theo nguồn đã đối chiếu, không tự sửa tên đơn vị hành chính.
INSERT INTO supplier (code, name, phone, address, is_active, created_at, updated_at, created_by, updated_by)
VALUES
    ('DHG', 'Công ty Cổ phần Dược Hậu Giang', '0292 3891 433', '288 Bis Nguyễn Văn Cừ, phường Cái Khế, thành phố Cần Thơ', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('IMEXPHARM', 'Công ty Cổ phần Dược phẩm Imexpharm', '0277 3851 941', 'Số 4 đường 30/4, phường Cao Lãnh, tỉnh Đồng Tháp', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('TRAPHACO', 'Công ty Cổ phần Traphaco', '1800 6612', '75 Yên Ninh, phường Ba Đình, thành phố Hà Nội', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DOMESCO', 'Công ty Cổ phần Xuất nhập khẩu Y tế DOMESCO', '0277 3852 278', '346 Nguyễn Huệ, phường Mỹ Trà, tỉnh Đồng Tháp', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('OPC', 'Công ty Cổ phần Dược phẩm OPC', '028 3751 7111', '1017 Hồng Bàng, phường Phú Lâm, Thành phố Hồ Chí Minh', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('SAVIPHARM', 'Công ty Cổ phần Dược phẩm SaVi', '028 3770 0142', 'Lô Z.01-02-03a, khu công nghiệp trong khu chế xuất Tân Thuận, phường Tân Thuận, Thành phố Hồ Chí Minh', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('STELLAPHARM', 'Công ty TNHH Liên doanh Stellapharm', '0274 3767 470', '40 Đại lộ Tự Do, Khu công nghiệp Việt Nam - Singapore, phường An Phú, Thành phố Hồ Chí Minh', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PYMEPHARCO', 'Công ty Cổ phần Pymepharco', '028 7101 3505', 'Văn phòng đại diện thương mại: Tầng 5, tòa nhà Pearl 5, số 5 Lê Quý Đôn, phường Xuân Hòa, Thành phố Hồ Chí Minh', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('HATAPHAR', 'Công ty Cổ phần Dược phẩm Hà Tây', '024 3352 2525', '10A phố Quang Trung, Hà Đông, thành phố Hà Nội', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('PHARMEDIC', 'Công ty Cổ phần Dược phẩm Dược liệu Pharmedic', '028 3920 0300', '367 Nguyễn Trãi, phường Cầu Ông Lãnh, Thành phố Hồ Chí Minh', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('DANAPHA', 'Công ty Cổ phần Dược Danapha', '0236 3757 676', '253 Dũng Sĩ Thanh Khê, thành phố Đà Nẵng', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL),
    ('MEDIPLANTEX', 'Công ty Cổ phần Dược Trung ương Mediplantex', '024 3864 3360', '358 đường Giải Phóng, phường Phương Liệt, thành phố Hà Nội', TRUE, @htac_seed_time, @htac_seed_time, NULL, NULL)
ON DUPLICATE KEY UPDATE id = id;

COMMIT;

-- 6. ĐỐI CHIẾU KẾT QUẢ | số thuộc bộ seed và tổng hiện có trong bảng
-- Cột so_ban_ghi_seed phải là 1, 12, 24, 150, 12; tổng là 199.
SELECT 'hospital_config' AS bang, 1 AS so_du_kien,
       SUM(CASE WHEN id = 1 THEN 1 ELSE 0 END) AS so_ban_ghi_seed,
       COUNT(*) AS tong_ban_ghi_trong_bang
FROM hospital_config
UNION ALL
SELECT 'specialty' AS bang, 12 AS so_du_kien,
       SUM(CASE WHEN code IN ('NOI_TONG_QUAT', 'NHI', 'SAN_PHU', 'NGOAI_TONG_QUAT', 'NOI_TIM_MACH', 'TAI_MUI_HONG', 'MAT', 'RANG_HAM_MAT', 'NOI_TIET', 'CO_XUONG_KHOP', 'THAN_KINH', 'DA_LIEU') THEN 1 ELSE 0 END) AS so_ban_ghi_seed,
       COUNT(*) AS tong_ban_ghi_trong_bang
FROM specialty
UNION ALL
SELECT 'clinic_room' AS bang, 24 AS so_du_kien,
       SUM(CASE WHEN code IN ('P101', 'P102', 'P103', 'P104', 'P105', 'P106', 'P107', 'P201', 'P202', 'P203', 'P204', 'P205', 'P206', 'P301', 'P302', 'P303', 'P304', 'P401', 'P402', 'P403', 'P404', 'P405', 'P406', 'P407') THEN 1 ELSE 0 END) AS so_ban_ghi_seed,
       COUNT(*) AS tong_ban_ghi_trong_bang
FROM clinic_room
UNION ALL
SELECT 'medicine' AS bang, 150 AS so_du_kien,
       SUM(CASE WHEN code IN ('PARA500V', 'PARA650V', 'PARA150G', 'PARA250G', 'PARA80D', 'IBU200V', 'IBU400V', 'IBU100H100', 'DICLO50V', 'DICLO1G20', 'MELO75V', 'MELO15V', 'CELE200N', 'ETORI60V', 'ETORI90V', 'ALLO100V', 'COLCHI1V', 'EPER50V', 'AMOX500N', 'AMOX250G', 'AMCL500125V', 'AMCL875125V', 'AMCL2503125G', 'CEFU250V', 'CEFU500V', 'CEFI200V', 'CEFI50G', 'CEFA500N', 'CEFD300N', 'AZI250V', 'AZI500V', 'AZI100G', 'CLARI500V', 'DOXY100N', 'METRO250V', 'METRO500V', 'CIPRO500V', 'LEVO500V', 'CLINDA300N', 'ACYC200V', 'ACYC400V', 'FLUCO150N', 'ITRA100N', 'ALBEN400V', 'OME20N', 'ESO20V', 'ESO40V', 'PANTO40V', 'LANSO30N', 'FAMO20V', 'DOM10V', 'MOSAP5V', 'TRIME100V', 'PHLORO80V', 'DROT40V', 'DIOS3G', 'LOPER2N', 'LACTU10G15', 'MACRO4000G10', 'SIMETH80V', 'ORESOL41G', 'SACCHA250N', 'AMLO5V', 'AMLO10V', 'LOS50V', 'VAL80V', 'VAL160V', 'TELMI40V', 'TELMI80V', 'PERIN5V', 'ENAL5V', 'ENAL10V', 'BISO25V', 'BISO5V', 'METO50V', 'NEBI5V', 'INDA15MR', 'FURO40V', 'SPIRO25V', 'ASP81V', 'CLOPI75V', 'ATOR10V', 'ATOR20V', 'ROSU10V', 'ROSU20V', 'FENO160V', 'TRIMETA35MR', 'ISOMONO20V', 'MET500V', 'MET850V', 'MET1000XR', 'GLIC30MR', 'GLIC60MR', 'GLIME2V', 'SITA100V', 'VILDA50V', 'DAPA10V', 'EMPA10V', 'LEVOTH25V', 'LEVOTH50V', 'CET10V', 'LORA10V', 'DESLO5V', 'FEXO180V', 'CET1S60', 'DESLO05S60', 'MONT4V', 'MONT5V', 'MONT10V', 'ACETY200G', 'ACETY600S', 'AMBRO30V', 'CARBO250N', 'SALBU100H200', 'BUDE05K2', 'MOME50X140', 'BETA16V', 'CINNA25V', 'PIRA800V', 'GABA300N', 'PREGA75N', 'CARBA200V', 'LEVET500V', 'AMIT25V', 'FOLIC5V', 'FERFOL310035V', 'CALCI1250D3200V', 'CHOLE800N', 'VITC500V', 'ZINC10V', 'ZINC20V', 'MECO500V', 'PROGE200N', 'DYDRO10V', 'CLOTRI100D', 'CLOTRI500D', 'CLOTRI1K15', 'KETO2K15', 'TERBI1K10', 'ACYC5K5', 'MUPI2M5', 'HYDRO1K15', 'ADAPA01G15', 'TRET0025K30', 'TOBRA03M5', 'OFLO03M5', 'MOXI05M5', 'NACL09M10', 'CMC05M15', 'CHLOR02S250') THEN 1 ELSE 0 END) AS so_ban_ghi_seed,
       COUNT(*) AS tong_ban_ghi_trong_bang
FROM medicine
UNION ALL
SELECT 'supplier' AS bang, 12 AS so_du_kien,
       SUM(CASE WHEN code IN ('DHG', 'IMEXPHARM', 'TRAPHACO', 'DOMESCO', 'OPC', 'SAVIPHARM', 'STELLAPHARM', 'PYMEPHARCO', 'HATAPHAR', 'PHARMEDIC', 'DANAPHA', 'MEDIPLANTEX') THEN 1 ELSE 0 END) AS so_ban_ghi_seed,
       COUNT(*) AS tong_ban_ghi_trong_bang
FROM supplier;

-- Đối chiếu số phòng theo 12 chuyên khoa; tổng cột so_phong_seed là 24.
SELECT s.code AS ma_chuyen_khoa, s.name AS chuyen_khoa,
       CASE s.code
           WHEN 'NOI_TONG_QUAT' THEN 9
           WHEN 'NHI' THEN 8
           WHEN 'SAN_PHU' THEN 7
           WHEN 'NGOAI_TONG_QUAT' THEN 6
           WHEN 'NOI_TIM_MACH' THEN 6
           WHEN 'TAI_MUI_HONG' THEN 5
           WHEN 'MAT' THEN 4
           WHEN 'RANG_HAM_MAT' THEN 4
           WHEN 'NOI_TIET' THEN 3
           WHEN 'CO_XUONG_KHOP' THEN 3
           WHEN 'THAN_KINH' THEN 3
           WHEN 'DA_LIEU' THEN 2
       END AS bac_si_du_kien,
       CASE s.code
           WHEN 'NOI_TONG_QUAT' THEN 4
           WHEN 'NHI' THEN 3
           WHEN 'SAN_PHU' THEN 3
           WHEN 'NGOAI_TONG_QUAT' THEN 2
           WHEN 'NOI_TIM_MACH' THEN 2
           WHEN 'TAI_MUI_HONG' THEN 2
           WHEN 'MAT' THEN 2
           WHEN 'RANG_HAM_MAT' THEN 2
           WHEN 'NOI_TIET' THEN 1
           WHEN 'CO_XUONG_KHOP' THEN 1
           WHEN 'THAN_KINH' THEN 1
           WHEN 'DA_LIEU' THEN 1
       END AS so_phong_du_kien,
       SUM(CASE WHEN r.code IN ('P101', 'P102', 'P103', 'P104', 'P105', 'P106', 'P107', 'P201', 'P202', 'P203', 'P204', 'P205', 'P206', 'P301', 'P302', 'P303', 'P304', 'P401', 'P402', 'P403', 'P404', 'P405', 'P406', 'P407') THEN 1 ELSE 0 END) AS so_phong_seed
FROM specialty s
LEFT JOIN clinic_room r ON r.specialty_id = s.id
WHERE s.code IN ('NOI_TONG_QUAT', 'NHI', 'SAN_PHU', 'NGOAI_TONG_QUAT', 'NOI_TIM_MACH', 'TAI_MUI_HONG', 'MAT', 'RANG_HAM_MAT', 'NOI_TIET', 'CO_XUONG_KHOP', 'THAN_KINH', 'DA_LIEU')
GROUP BY s.id, s.code, s.name
ORDER BY FIELD(s.code, 'NOI_TONG_QUAT', 'NHI', 'SAN_PHU', 'NGOAI_TONG_QUAT', 'NOI_TIM_MACH', 'TAI_MUI_HONG', 'MAT', 'RANG_HAM_MAT', 'NOI_TIET', 'CO_XUONG_KHOP', 'THAN_KINH', 'DA_LIEU');
