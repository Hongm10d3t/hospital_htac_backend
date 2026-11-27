-- HTAC HOSPITAL | TÀI KHOẢN VÀ HỒ SƠ 62 BÁC SĨ
-- Schema: MySQL 8.0.16+, các migration V1 đến V4 của backend đã cung cấp.
-- Ghi dữ liệu vào user_account và doctor_profile: 62 + 62 = 124 bản ghi trên DB mới.
--
-- ĐIỀU KIỆN CHẠY
-- 1. Chạy Flyway và seed 5 bảng nền trước (htac_reference_data.sql).
-- 2. Chạy TOÀN BỘ file này như một SQL script trên cùng kết nối/database.
--    Cần quyền SELECT, INSERT, CREATE TEMPORARY TABLES và quyền giao dịch thông thường.
-- 3. Đọc bảng kết quả đầu tiên: trang_thai = THANH_CONG mới là hoàn tất.
--    Nếu công cụ dừng do lỗi SQL trước khi kết thúc, chạy ROLLBACK trên kết nối đó.
--
-- ẢNH
-- Đã kiểm tra 62 file: 56 JPG, 6 PNG; giữ nguyên tên, đuôi và chữ hoa/thường.
-- Thư mục người dùng: D:/HIS/frontend_his/public/image_doctors
-- URL mặc định: https://localhost:5173/image_doctors/<tên file>
-- Đây là URL FRONTEND; không đưa đường dẫn ổ D hoặc /public vào avatar_url.
-- Frontend local phải phục vụ HTTPS như phương án đã trao đổi.
-- Đổi @htac_doctor_avatar_base bên dưới nếu địa chỉ frontend khác.
-- Thay biến URL chỉ tác động hồ sơ mới; script không ghi đè avatar đã có.
--
-- TÀI KHOẢN
-- Mật khẩu đăng nhập các tài khoản MỚI do file này tạo: Htac@2026
-- Mật khẩu được lưu dạng {bcrypt}$2a$10$..., salt riêng cho từng tài khoản,
-- tương thích DelegatingPasswordEncoder hiện có. credential_version ban đầu = 0.
-- Tên đăng nhập và tên bác sĩ được liệt kê ở kết quả cuối và từng dòng dữ liệu.
-- Chạy lại không đặt lại mật khẩu, không đổi vai trò và không xóa dữ liệu cũ.
--
-- NGUỒN GỐC HỒ SƠ
-- Các ảnh do người dùng cung cấp; ảnh chỉ dùng làm avatar.
-- Tên trung tính, thông tin liên hệ, chức danh, quá trình hành nghề và nội dung
-- chuyên môn được tạo mới cho HTAC, không phải tiểu sử xác minh của người trong ảnh.
-- Không suy đoán giới tính, tuổi, chuyên khoa hay bằng cấp từ hình ảnh.
-- Nội dung hồ sơ là văn bản thuần; không có mã HTML hay mã chứng chỉ hành nghề tự đặt.
--
-- PHÂN BỔ 62 HỒ SƠ
-- Nội tổng quát 10; Nhi khoa 9; Sản phụ khoa 7; Ngoại tổng quát 6;
-- Nội tim mạch 6; Tai Mũi Họng 5; Mắt 4; Răng Hàm Mặt 4;
-- Nội tiết 3; Cơ xương khớp 3; Thần kinh 3; Da liễu 2.
-- So với kế hoạch 60 trước đó, bổ sung một bác sĩ Nội tổng quát và một bác sĩ Nhi.
-- Chuyên khoa được tra bằng code; user_id lấy từ username, không cố định ID.
-- Các chuyên khoa phải đang hoạt động; hồ sơ mới có is_public = TRUE.
--
-- TÍNH ĐÚNG ĐẮN VÀ CHẠY LẠI
-- Dùng bảng tạm riêng của phiên; không tạo thêm bảng lâu dài hoặc stored procedure.
-- Kiểm tra trước khi ghi: 62 dòng, chuyên khoa hoạt động, URL, số điện thoại,
-- năm hành nghề, xung đột tài khoản và xung đột liên kết hồ sơ đã có.
-- Nếu username đã tồn tại nhưng khác vai trò/tên/số điện thoại hoặc ngừng hoạt động,
-- hoặc hồ sơ đã có khác chuyên khoa/ảnh/đang ẩn, script KHÔNG ghi dữ liệu.
-- Bản ghi trùng hợp lệ được giữ nguyên, kể cả mật khẩu và nội dung đã chỉnh sửa.
-- Chỉ COMMIT khi đối chiếu đủ 62 cặp tài khoản-hồ sơ hợp lệ; trường hợp khác ROLLBACK.
-- Các giá trị DATETIME ghi theo UTC; các audit created_by/updated_by = NULL cho seed.
-- Chạy trên database local/phát triển; giữ nguyên dữ liệu quản trị đã có.

SET NAMES utf8mb4;
SET @htac_doctor_avatar_base = 'https://localhost:5173/image_doctors/';
SET @htac_doctor_seed_time = UTC_TIMESTAMP(6);

DROP TEMPORARY TABLE IF EXISTS _htac_seed_doctor_input;
CREATE TEMPORARY TABLE _htac_seed_doctor_input (
    seq SMALLINT NOT NULL PRIMARY KEY,
    username VARCHAR(50) NOT NULL UNIQUE,
    full_name VARCHAR(150) NOT NULL,
    phone VARCHAR(20) NOT NULL,
    specialty_code VARCHAR(20) NOT NULL,
    image_file VARCHAR(100) NOT NULL UNIQUE,
    professional_title VARCHAR(100) NOT NULL,
    position VARCHAR(150) NOT NULL,
    practice_start_year SMALLINT NOT NULL,
    introduction TEXT NOT NULL,
    clinical_expertise TEXT NOT NULL,
    certifications TEXT NOT NULL,
    password_hash VARCHAR(255) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- DỮ LIỆU HỒ SƠ | Mỗi dòng ứng với đúng một file ảnh.
INSERT INTO _htac_seed_doctor_input (seq, username, full_name, phone, specialty_code, image_file, professional_title, position, practice_start_year, introduction, clinical_expertise, certifications, password_hash)
VALUES
    -- 01 | Nguyễn Thanh An | Nội tổng quát | doctor-001.jpg
    (1, 'bs.nguyen.thanh.an', 'Nguyễn Thanh An', '0818168386', 'NOI_TONG_QUAT', 'doctor-001.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Nội tổng quát', 1999, 'Bác sĩ Nguyễn Thanh An hành nghề từ năm 1999, tập trung vào khám nội khoa tổng quát và đánh giá đa bệnh lý. Khi thăm khám, bác sĩ chú trọng khai thác diễn tiến triệu chứng, bệnh nền và các thuốc đang sử dụng để lập kế hoạch theo dõi phù hợp.', 'Khám nội khoa tổng quát và đánh giá đa bệnh lý; Theo dõi tăng huyết áp và rối loạn chuyển hóa; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành nội tổng quát; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$T3OaCEw5Nhbp4.YMygWjbugSwRcUHoR5vutbElyuNgFKNB4eZj1gm'),
    -- 02 | Trần Minh Anh | Nội tổng quát | doctor-002.png
    (2, 'bs.tran.minh.anh', 'Trần Minh Anh', '0831660605', 'NOI_TONG_QUAT', 'doctor-002.png', 'Thạc sĩ, Bác sĩ', 'Phó trưởng chuyên khoa Nội tổng quát', 2004, 'Trong hoạt động khám nội tổng quát, bác sĩ Trần Minh Anh thường tiếp nhận người bệnh cần theo dõi tăng huyết áp và rối loạn chuyển hóa. Bác sĩ trao đổi rõ mục tiêu điều trị, các nội dung cần theo dõi và thời điểm tái khám.', 'Theo dõi tăng huyết áp và rối loạn chuyển hóa; Khám sức khỏe định kỳ và quản lý yếu tố nguy cơ; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành nội tổng quát; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$OkNQM0xLpDB4u1NFsaOSt.jUx1EC5HvdyZgbhbRxvPvshpdbfseOi'),
    -- 03 | Lê Hoài An | Nội tổng quát | doctor-003.jpg
    (3, 'bs.le.hoai.an', 'Lê Hoài An', '0895734158', 'NOI_TONG_QUAT', 'doctor-003.jpg', 'Bác sĩ chuyên khoa II', 'Bác sĩ chuyên khoa Nội tổng quát', 2005, 'Bác sĩ Lê Hoài An có kinh nghiệm khám sức khỏe định kỳ và quản lý yếu tố nguy cơ và đánh giá mệt mỏi kéo dài và triệu chứng toàn thân. Hoạt động chuyên môn được duy trì từ năm 2005, với cách tiếp cận dựa trên đánh giá lâm sàng và theo dõi đáp ứng qua từng lần khám.', 'Khám sức khỏe định kỳ và quản lý yếu tố nguy cơ; Theo dõi bệnh mạn tính ở người cao tuổi; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành nội tổng quát; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$/0BKLBtEbK9a0kvg8q7GzulJ7yFSroIro6uupIdbNhdgNNT8846kS'),
    -- 04 | Phạm Khánh An | Nội tổng quát | doctor-004.jpg
    (4, 'bs.pham.khanh.an', 'Phạm Khánh An', '0909978925', 'NOI_TONG_QUAT', 'doctor-004.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nội tổng quát', 2009, 'Bác sĩ Phạm Khánh An phụ trách khám, tư vấn và tái khám trong lĩnh vực nội tổng quát. Trọng tâm thực hành là theo dõi bệnh mạn tính ở người cao tuổi; kế hoạch chăm sóc được điều chỉnh theo tình trạng và khả năng theo dõi của từng người bệnh.', 'Theo dõi bệnh mạn tính ở người cao tuổi; Đánh giá mệt mỏi kéo dài và triệu chứng toàn thân; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nội tổng quát; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$tj7f5ysZxWPe8qgZ1NqH5.0tBiA6CDfjINQMixI0Wb9ifCEhOT0xO'),
    -- 05 | Hoàng Bảo Anh | Nội tổng quát | doctor-005.jpg
    (5, 'bs.hoang.bao.anh', 'Hoàng Bảo Anh', '0965386835', 'NOI_TONG_QUAT', 'doctor-005.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nội tổng quát', 2012, 'Bắt đầu hành nghề từ năm 2012, bác sĩ Hoàng Bảo Anh dành nhiều thời gian cho đánh giá mệt mỏi kéo dài và triệu chứng toàn thân. Trong mỗi lần khám, bác sĩ kết hợp đánh giá triệu chứng hiện tại với lịch sử điều trị và nhu cầu chăm sóc tiếp theo.', 'Đánh giá mệt mỏi kéo dài và triệu chứng toàn thân; Tái khám sau điều trị nội khoa; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nội tổng quát; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$N9COpjMfOKRzNhVktuFtXupV181ntuLNQxZrYc2PYDSQzCGEvhje6'),
    -- 06 | Vũ Gia An | Nội tổng quát | doctor-006.jpg
    (6, 'bs.vu.gia.an', 'Vũ Gia An', '0909071509', 'NOI_TONG_QUAT', 'doctor-006.jpg', 'Thạc sĩ, Bác sĩ', 'Bác sĩ chuyên khoa Nội tổng quát', 2011, 'Bác sĩ Vũ Gia An thực hành chuyên môn trong lĩnh vực nội tổng quát, đặc biệt quan tâm đến tái khám sau điều trị nội khoa. Người bệnh được hướng dẫn về sử dụng thuốc, các dấu hiệu cần tái khám và việc duy trì lịch theo dõi.', 'Tái khám sau điều trị nội khoa; Rà soát sử dụng thuốc ở người có nhiều bệnh nền; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành nội tổng quát; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$yiEzRILIvlJWfWBMCCBCNewc8pCHPA6oW5uou4DZu2plcS85ROFSW'),
    -- 07 | Đặng Hải Anh | Nội tổng quát | doctor-007.jpg
    (7, 'bs.dang.hai.anh', 'Đặng Hải Anh', '0856713002', 'NOI_TONG_QUAT', 'doctor-007.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Nội tổng quát', 2018, 'Bác sĩ Đặng Hải Anh tham gia khám ngoại trú từ năm 2018. Các nội dung thường tiếp nhận gồm rà soát sử dụng thuốc ở người có nhiều bệnh nền và đánh giá đáp ứng điều trị ngoại trú; việc tái khám được tổ chức theo diễn tiến thực tế của người bệnh.', 'Rà soát sử dụng thuốc ở người có nhiều bệnh nền; Quản lý sức khỏe người trưởng thành; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$hwrS8ia6CqiMGFLch6FwmORD9qi19Sd2K7qMOmTtPvoB32EnTTIGu'),
    -- 08 | Bùi Thanh Bình | Nội tổng quát | doctor-008.jpg
    (8, 'bs.bui.thanh.binh', 'Bùi Thanh Bình', '0896309510', 'NOI_TONG_QUAT', 'doctor-008.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nội tổng quát', 2015, 'Trong khám và điều trị ngoại trú, bác sĩ Bùi Thanh Bình tập trung vào quản lý sức khỏe người trưởng thành. Bác sĩ chú trọng trao đổi thông tin với người bệnh, rà soát quá trình điều trị và xây dựng kế hoạch theo dõi có thể thực hiện được.', 'Quản lý sức khỏe người trưởng thành; Đánh giá đáp ứng điều trị ngoại trú; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nội tổng quát; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$2BBO8ojRSwcYuUUW1SyDYuKLquWrdo5IkkHYqIjeWCgHFHUbrsmFW'),
    -- 09 | Đỗ Minh Châu | Nội tổng quát | doctor-009.jpg
    (9, 'bs.do.minh.chau', 'Đỗ Minh Châu', '0852423319', 'NOI_TONG_QUAT', 'doctor-009.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Nội tổng quát', 2020, 'Bác sĩ Đỗ Minh Châu hành nghề từ năm 2020, tập trung vào đánh giá đáp ứng điều trị ngoại trú. Khi thăm khám, bác sĩ chú trọng khai thác diễn tiến triệu chứng, bệnh nền và các thuốc đang sử dụng để lập kế hoạch theo dõi phù hợp.', 'Đánh giá đáp ứng điều trị ngoại trú; Tư vấn dinh dưỡng và thay đổi lối sống; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$WG6GFQUbSg3uADJA5LSUnenRgGKNeSa/s2YCBCqAFP.15v3TInndy'),
    -- 10 | Ngô Nhật Minh | Nội tổng quát | doctor-010.jpg
    (10, 'bs.ngo.nhat.minh', 'Ngô Nhật Minh', '0889251194', 'NOI_TONG_QUAT', 'doctor-010.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Nội tổng quát', 2021, 'Trong hoạt động khám nội tổng quát, bác sĩ Ngô Nhật Minh thường tiếp nhận người bệnh cần tư vấn dinh dưỡng và thay đổi lối sống. Bác sĩ trao đổi rõ mục tiêu điều trị, các nội dung cần theo dõi và thời điểm tái khám.', 'Tư vấn dinh dưỡng và thay đổi lối sống; Khám nội khoa tổng quát và đánh giá đa bệnh lý; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về quản lý bệnh nội khoa ngoại trú; Cập nhật an toàn sử dụng thuốc ở người có nhiều bệnh nền', '{bcrypt}$2a$10$HmBUQNE98n5pmSLKvioDFuAQSFH8axN/PAxDmFqBgddpU3dNMf/DW'),
    -- 11 | Dương Hà Anh | Nhi khoa | doctor-011.jpg
    (11, 'bs.duong.ha.anh', 'Dương Hà Anh', '0896890425', 'NHI', 'doctor-011.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Nhi khoa', 2001, 'Bác sĩ Dương Hà Anh có kinh nghiệm khám và theo dõi bệnh hô hấp ở trẻ em và khám bệnh tiêu hóa thường gặp ở trẻ em. Hoạt động chuyên môn được duy trì từ năm 2001, với cách tiếp cận dựa trên đánh giá lâm sàng và theo dõi đáp ứng qua từng lần khám.', 'Khám và theo dõi bệnh hô hấp ở trẻ em; Đánh giá tăng trưởng và dinh dưỡng trẻ nhỏ; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành nhi khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$C3Vh8JT.UgNfq9n.HEJcC.hjP53RFb8l5BOaiM6xYFVMMlRFFAr7.'),
    -- 12 | Đinh Minh An | Nhi khoa | doctor-012.jpg
    (12, 'bs.dinh.minh.an', 'Đinh Minh An', '0981993239', 'NHI', 'doctor-012.jpg', 'Thạc sĩ, Bác sĩ', 'Phó trưởng chuyên khoa Nhi khoa', 2006, 'Bác sĩ Đinh Minh An phụ trách khám, tư vấn và tái khám trong lĩnh vực nhi khoa. Trọng tâm thực hành là đánh giá tăng trưởng và dinh dưỡng trẻ nhỏ; kế hoạch chăm sóc được điều chỉnh theo tình trạng và khả năng theo dõi của từng người bệnh.', 'Đánh giá tăng trưởng và dinh dưỡng trẻ nhỏ; Khám bệnh tiêu hóa thường gặp ở trẻ em; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành nhi khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$ojESjZubFTW96HAG8nIp0eN8enKc7W/xI5sCiZPUDAJ3MyecEyJoO'),
    -- 13 | Hồ Ngọc Anh | Nhi khoa | doctor-013.jpg
    (13, 'bs.ho.ngoc.anh', 'Hồ Ngọc Anh', '0832961389', 'NHI', 'doctor-013.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nhi khoa', 2009, 'Bắt đầu hành nghề từ năm 2009, bác sĩ Hồ Ngọc Anh dành nhiều thời gian cho khám bệnh tiêu hóa thường gặp ở trẻ em. Trong mỗi lần khám, bác sĩ kết hợp đánh giá triệu chứng hiện tại với lịch sử điều trị và nhu cầu chăm sóc tiếp theo.', 'Khám bệnh tiêu hóa thường gặp ở trẻ em; Theo dõi trẻ sau đợt bệnh cấp; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nhi khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$M3YxtdQiSB66UdXIFPRUYe4KMkCAHepkqNZUANfdThO72fb5ZjpKy'),
    -- 14 | Phan Khánh Bình | Nhi khoa | doctor-014.jpg
    (14, 'bs.phan.khanh.binh', 'Phan Khánh Bình', '0975075746', 'NHI', 'doctor-014.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nhi khoa', 2012, 'Bác sĩ Phan Khánh Bình thực hành chuyên môn trong lĩnh vực nhi khoa, đặc biệt quan tâm đến theo dõi trẻ sau đợt bệnh cấp. Người bệnh được hướng dẫn về sử dụng thuốc, các dấu hiệu cần tái khám và việc duy trì lịch theo dõi.', 'Theo dõi trẻ sau đợt bệnh cấp; Tư vấn chăm sóc trẻ trong những năm đầu đời; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nhi khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$b1gPd9Pbeb8Q4z/hHAPA6eA21uBI.cMJMWfo6r/CVafvs5jxrbkGC'),
    -- 15 | Võ Thanh Hà | Nhi khoa | doctor-015.jpg
    (15, 'bs.vo.thanh.ha', 'Võ Thanh Hà', '0975080168', 'NHI', 'doctor-015.jpg', 'Thạc sĩ, Bác sĩ', 'Bác sĩ chuyên khoa Nhi khoa', 2013, 'Bác sĩ Võ Thanh Hà tham gia khám ngoại trú từ năm 2013. Các nội dung thường tiếp nhận gồm tư vấn chăm sóc trẻ trong những năm đầu đời và khám sức khỏe trẻ ở độ tuổi đi học; việc tái khám được tổ chức theo diễn tiến thực tế của người bệnh.', 'Tư vấn chăm sóc trẻ trong những năm đầu đời; Theo dõi trẻ có cơ địa dị ứng; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành nhi khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$.5CUBgz5z7gm9Z/3PSkk7e2viMJAmZLvUp8/JoKU2GufLDYitzqQm'),
    -- 16 | Lý Bảo Khánh | Nhi khoa | doctor-016.png
    (16, 'bs.ly.bao.khanh', 'Lý Bảo Khánh', '0812811763', 'NHI', 'doctor-016.png', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nhi khoa', 2015, 'Trong khám và điều trị ngoại trú, bác sĩ Lý Bảo Khánh tập trung vào theo dõi trẻ có cơ địa dị ứng. Bác sĩ chú trọng trao đổi thông tin với người bệnh, rà soát quá trình điều trị và xây dựng kế hoạch theo dõi có thể thực hiện được.', 'Theo dõi trẻ có cơ địa dị ứng; Khám sức khỏe trẻ ở độ tuổi đi học; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nhi khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$cuJlrYzZI43UUHG/rfOWzeNclSelAQjiXByZhSFprzhCpbZLwrZo.'),
    -- 17 | Mai Hải An | Nhi khoa | doctor-017.jpg
    (17, 'bs.mai.hai.an', 'Mai Hải An', '0838623138', 'NHI', 'doctor-017.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Nhi khoa', 2018, 'Bác sĩ Mai Hải An hành nghề từ năm 2018, tập trung vào khám sức khỏe trẻ ở độ tuổi đi học. Khi thăm khám, bác sĩ chú trọng khai thác diễn tiến triệu chứng, bệnh nền và các thuốc đang sử dụng để lập kế hoạch theo dõi phù hợp.', 'Khám sức khỏe trẻ ở độ tuổi đi học; Hướng dẫn phụ huynh theo dõi triệu chứng tại nhà; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$4qdzSPgxok4molx5PkFRE.VbosboURdRBaRfNVLHWY7kmaxFiXEli'),
    -- 18 | Trịnh Tuệ Minh | Nhi khoa | doctor-018.jpg
    (18, 'bs.trinh.tue.minh', 'Trịnh Tuệ Minh', '0837692727', 'NHI', 'doctor-018.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Nhi khoa', 2020, 'Trong hoạt động khám nhi khoa, bác sĩ Trịnh Tuệ Minh thường tiếp nhận người bệnh cần hướng dẫn phụ huynh theo dõi triệu chứng tại nhà. Bác sĩ trao đổi rõ mục tiêu điều trị, các nội dung cần theo dõi và thời điểm tái khám.', 'Hướng dẫn phụ huynh theo dõi triệu chứng tại nhà; Đánh giá tình trạng ăn uống và giấc ngủ của trẻ; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$KokAI5vTq2MzCsStWp0xqOe50FEeSz4iaNeOT9ALpYBbsDsrwPaam'),
    -- 19 | Cao Hoài Thanh | Nhi khoa | doctor-019.jpg
    (19, 'bs.cao.hoai.thanh', 'Cao Hoài Thanh', '0881238384', 'NHI', 'doctor-019.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Nhi khoa', 2021, 'Bác sĩ Cao Hoài Thanh có kinh nghiệm đánh giá tình trạng ăn uống và giấc ngủ của trẻ và đánh giá tăng trưởng và dinh dưỡng trẻ nhỏ. Hoạt động chuyên môn được duy trì từ năm 2021, với cách tiếp cận dựa trên đánh giá lâm sàng và theo dõi đáp ứng qua từng lần khám.', 'Đánh giá tình trạng ăn uống và giấc ngủ của trẻ; Khám và theo dõi bệnh hô hấp ở trẻ em; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về chăm sóc sức khỏe trẻ em ngoại trú; Cập nhật đánh giá tăng trưởng và tư vấn dinh dưỡng nhi khoa', '{bcrypt}$2a$10$tXldGFDqi1iNdlN6VHN8CuyjiM6XKnaPqGnEAPwzbuxSlQUID0CCm'),
    -- 20 | Nguyễn Minh Khánh | Sản phụ khoa | doctor-020.jpg
    (20, 'bs.nguyen.minh.khanh', 'Nguyễn Minh Khánh', '0961410588', 'SAN_PHU', 'doctor-020.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Sản phụ khoa', 2000, 'Bác sĩ Nguyễn Minh Khánh phụ trách khám, tư vấn và tái khám trong lĩnh vực sản phụ khoa. Trọng tâm thực hành là khám phụ khoa định kỳ và tư vấn sức khỏe sinh sản; kế hoạch chăm sóc được điều chỉnh theo tình trạng và khả năng theo dõi của từng người bệnh.', 'Khám phụ khoa định kỳ và tư vấn sức khỏe sinh sản; Theo dõi thai kỳ trong khám ngoại trú; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành sản phụ khoa; Đào tạo liên tục về chăm sóc sức khỏe phụ nữ; Cập nhật tư vấn và theo dõi thai kỳ ngoại trú', '{bcrypt}$2a$10$ZFSOxyySQ2cr5qmKiUAD5euzpPYMuZRFTzj3vR6N0JMI0/zp5AhGC'),
    -- 21 | Trần Hoài Phương | Sản phụ khoa | doctor-021.jpg
    (21, 'bs.tran.hoai.phuong', 'Trần Hoài Phương', '0962948927', 'SAN_PHU', 'doctor-021.jpg', 'Thạc sĩ, Bác sĩ', 'Phó trưởng chuyên khoa Sản phụ khoa', 2005, 'Bắt đầu hành nghề từ năm 2005, bác sĩ Trần Hoài Phương dành nhiều thời gian cho theo dõi thai kỳ trong khám ngoại trú. Trong mỗi lần khám, bác sĩ kết hợp đánh giá triệu chứng hiện tại với lịch sử điều trị và nhu cầu chăm sóc tiếp theo.', 'Theo dõi thai kỳ trong khám ngoại trú; Tư vấn sức khỏe trước khi mang thai; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành sản phụ khoa; Đào tạo liên tục về chăm sóc sức khỏe phụ nữ; Cập nhật tư vấn và theo dõi thai kỳ ngoại trú', '{bcrypt}$2a$10$Ok/w4PVl7pPwU4Ur8Q3Z1uWYejiJPb2W.yTxCeMQ5UKhTabRbNiz.'),
    -- 22 | Lê Thanh Tâm | Sản phụ khoa | doctor-022.jpg
    (22, 'bs.le.thanh.tam', 'Lê Thanh Tâm', '0915291436', 'SAN_PHU', 'doctor-022.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Sản phụ khoa', 2008, 'Bác sĩ Lê Thanh Tâm thực hành chuyên môn trong lĩnh vực sản phụ khoa, đặc biệt quan tâm đến tư vấn sức khỏe trước khi mang thai. Người bệnh được hướng dẫn về sử dụng thuốc, các dấu hiệu cần tái khám và việc duy trì lịch theo dõi.', 'Tư vấn sức khỏe trước khi mang thai; Khám và theo dõi rối loạn kinh nguyệt; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành sản phụ khoa; Đào tạo liên tục về chăm sóc sức khỏe phụ nữ; Cập nhật tư vấn và theo dõi thai kỳ ngoại trú', '{bcrypt}$2a$10$y7sMR85xa/JVJ/6VeXHa9OdpxZvHIPJE9Agmf09fHomZKuvoBeEF.'),
    -- 23 | Phạm Bảo An | Sản phụ khoa | doctor-023.jpg
    (23, 'bs.pham.bao.an', 'Phạm Bảo An', '0881038737', 'SAN_PHU', 'doctor-023.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Sản phụ khoa', 2011, 'Bác sĩ Phạm Bảo An tham gia khám ngoại trú từ năm 2011. Các nội dung thường tiếp nhận gồm khám và theo dõi rối loạn kinh nguyệt và tư vấn sức khỏe phụ nữ giai đoạn tiền mãn kinh; việc tái khám được tổ chức theo diễn tiến thực tế của người bệnh.', 'Khám và theo dõi rối loạn kinh nguyệt; Theo dõi các bệnh phụ khoa sau điều trị; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành sản phụ khoa; Đào tạo liên tục về chăm sóc sức khỏe phụ nữ; Cập nhật tư vấn và theo dõi thai kỳ ngoại trú', '{bcrypt}$2a$10$Ve2tPKv5n.SC6yVLTVHAtOLo4m93IqDJqbk.6./3FWGIB6g3rQ85K'),
    -- 24 | Hoàng Khánh Minh | Sản phụ khoa | doctor-024.jpg
    (24, 'bs.hoang.khanh.minh', 'Hoàng Khánh Minh', '0813704061', 'SAN_PHU', 'doctor-024.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Sản phụ khoa', 2014, 'Trong khám và điều trị ngoại trú, bác sĩ Hoàng Khánh Minh tập trung vào theo dõi các bệnh phụ khoa sau điều trị. Bác sĩ chú trọng trao đổi thông tin với người bệnh, rà soát quá trình điều trị và xây dựng kế hoạch theo dõi có thể thực hiện được.', 'Theo dõi các bệnh phụ khoa sau điều trị; Tư vấn sức khỏe phụ nữ giai đoạn tiền mãn kinh; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành sản phụ khoa; Đào tạo liên tục về chăm sóc sức khỏe phụ nữ; Cập nhật tư vấn và theo dõi thai kỳ ngoại trú', '{bcrypt}$2a$10$wguNX6vjVDIVLLsfA4kyme.DWWJavPT1cPdlFk3y6DvF4dOAeJBde'),
    -- 25 | Vũ Hà Giang | Sản phụ khoa | doctor-025.jpg
    (25, 'bs.vu.ha.giang', 'Vũ Hà Giang', '0834616029', 'SAN_PHU', 'doctor-025.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Sản phụ khoa', 2018, 'Bác sĩ Vũ Hà Giang hành nghề từ năm 2018, tập trung vào tư vấn sức khỏe phụ nữ giai đoạn tiền mãn kinh. Khi thăm khám, bác sĩ chú trọng khai thác diễn tiến triệu chứng, bệnh nền và các thuốc đang sử dụng để lập kế hoạch theo dõi phù hợp.', 'Tư vấn sức khỏe phụ nữ giai đoạn tiền mãn kinh; Khám và tư vấn chăm sóc sức khỏe sau sinh; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về chăm sóc sức khỏe phụ nữ; Cập nhật tư vấn và theo dõi thai kỳ ngoại trú', '{bcrypt}$2a$10$f/p37KQPJclox.2m0fBytu.b.FFMHJiT3.Eqp0Mik18uFiKP6lrkW'),
    -- 26 | Đặng Gia Minh | Sản phụ khoa | doctor-026.jpg
    (26, 'bs.dang.gia.minh', 'Đặng Gia Minh', '0856741022', 'SAN_PHU', 'doctor-026.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Sản phụ khoa', 2019, 'Trong hoạt động khám sản phụ khoa, bác sĩ Đặng Gia Minh thường tiếp nhận người bệnh cần khám và tư vấn chăm sóc sức khỏe sau sinh. Bác sĩ trao đổi rõ mục tiêu điều trị, các nội dung cần theo dõi và thời điểm tái khám.', 'Khám và tư vấn chăm sóc sức khỏe sau sinh; Khám phụ khoa định kỳ và tư vấn sức khỏe sinh sản; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về chăm sóc sức khỏe phụ nữ; Cập nhật tư vấn và theo dõi thai kỳ ngoại trú', '{bcrypt}$2a$10$CpPtRohFcnlocCf0O7SMhe9/HhQvVCEd4UzeDAJA7EhyZqFRrOSsS'),
    -- 27 | Bùi Hải Bình | Ngoại tổng quát | doctor-027.jpg
    (27, 'bs.bui.hai.binh', 'Bùi Hải Bình', '0936361431', 'NGOAI_TONG_QUAT', 'doctor-027.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Ngoại tổng quát', 1998, 'Bác sĩ Bùi Hải Bình có kinh nghiệm khám và theo dõi bệnh ngoại khoa tổng quát và đánh giá các triệu chứng ngoại khoa vùng bụng. Hoạt động chuyên môn được duy trì từ năm 1998, với cách tiếp cận dựa trên đánh giá lâm sàng và theo dõi đáp ứng qua từng lần khám.', 'Khám và theo dõi bệnh ngoại khoa tổng quát; Tái khám và đánh giá vết thương sau điều trị; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành ngoại tổng quát; Đào tạo liên tục về theo dõi người bệnh ngoại khoa ngoại trú; Cập nhật chăm sóc và đánh giá hồi phục sau điều trị', '{bcrypt}$2a$10$sCTeZbhkBi6EVrF0DaPkE.fuwsIiTnGKFMsRidcSQYFZ9VS2DBy0G'),
    -- 28 | Đỗ Hoài Thanh | Ngoại tổng quát | doctor-028.jpg
    (28, 'bs.do.hoai.thanh', 'Đỗ Hoài Thanh', '0988352661', 'NGOAI_TONG_QUAT', 'doctor-028.jpg', 'Thạc sĩ, Bác sĩ', 'Phó trưởng chuyên khoa Ngoại tổng quát', 2004, 'Bác sĩ Đỗ Hoài Thanh phụ trách khám, tư vấn và tái khám trong lĩnh vực ngoại tổng quát. Trọng tâm thực hành là tái khám và đánh giá vết thương sau điều trị; kế hoạch chăm sóc được điều chỉnh theo tình trạng và khả năng theo dõi của từng người bệnh.', 'Tái khám và đánh giá vết thương sau điều trị; Đánh giá các triệu chứng ngoại khoa vùng bụng; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành ngoại tổng quát; Đào tạo liên tục về theo dõi người bệnh ngoại khoa ngoại trú; Cập nhật chăm sóc và đánh giá hồi phục sau điều trị', '{bcrypt}$2a$10$my8yMn.99GNl/l3pf2ja0uPl1fIJL1Ta30QhP3teOQ8ZgU6VfNNy2'),
    -- 29 | Ngô Khánh Dương | Ngoại tổng quát | doctor-029.jpg
    (29, 'bs.ngo.khanh.duong', 'Ngô Khánh Dương', '0917993360', 'NGOAI_TONG_QUAT', 'doctor-029.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Ngoại tổng quát', 2009, 'Bắt đầu hành nghề từ năm 2009, bác sĩ Ngô Khánh Dương dành nhiều thời gian cho đánh giá các triệu chứng ngoại khoa vùng bụng. Trong mỗi lần khám, bác sĩ kết hợp đánh giá triệu chứng hiện tại với lịch sử điều trị và nhu cầu chăm sóc tiếp theo.', 'Đánh giá các triệu chứng ngoại khoa vùng bụng; Theo dõi bệnh lý phần mềm trong khám ngoại trú; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành ngoại tổng quát; Đào tạo liên tục về theo dõi người bệnh ngoại khoa ngoại trú; Cập nhật chăm sóc và đánh giá hồi phục sau điều trị', '{bcrypt}$2a$10$pG1EvUbCbYYEZeUvxQorouquZ6cEVnis8PyjEAwvH9hvJZHHbEDi6'),
    -- 30 | Dương Minh Giang | Ngoại tổng quát | doctor-030.jpg
    (30, 'bs.duong.minh.giang', 'Dương Minh Giang', '0832291320', 'NGOAI_TONG_QUAT', 'doctor-030.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Ngoại tổng quát', 2012, 'Bác sĩ Dương Minh Giang thực hành chuyên môn trong lĩnh vực ngoại tổng quát, đặc biệt quan tâm đến theo dõi bệnh lý phần mềm trong khám ngoại trú. Người bệnh được hướng dẫn về sử dụng thuốc, các dấu hiệu cần tái khám và việc duy trì lịch theo dõi.', 'Theo dõi bệnh lý phần mềm trong khám ngoại trú; Tư vấn chăm sóc vết thương và lịch tái khám; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành ngoại tổng quát; Đào tạo liên tục về theo dõi người bệnh ngoại khoa ngoại trú; Cập nhật chăm sóc và đánh giá hồi phục sau điều trị', '{bcrypt}$2a$10$UgUvdvldFyI6MW1zqqDXwO2qbSge33KclVrIa8qcJ7FeAbm84fBqa'),
    -- 31 | Đinh Thanh Phương | Ngoại tổng quát | doctor-031.jpg
    (31, 'bs.dinh.thanh.phuong', 'Đinh Thanh Phương', '0982022507', 'NGOAI_TONG_QUAT', 'doctor-031.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Ngoại tổng quát', 2016, 'Bác sĩ Đinh Thanh Phương tham gia khám ngoại trú từ năm 2016. Các nội dung thường tiếp nhận gồm tư vấn chăm sóc vết thương và lịch tái khám và khám và theo dõi bệnh ngoại khoa tổng quát; việc tái khám được tổ chức theo diễn tiến thực tế của người bệnh.', 'Tư vấn chăm sóc vết thương và lịch tái khám; Đánh giá hồi phục sau điều trị ngoại khoa; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về theo dõi người bệnh ngoại khoa ngoại trú; Cập nhật chăm sóc và đánh giá hồi phục sau điều trị', '{bcrypt}$2a$10$6nvHmBihAHY4CDiarG6Aye4MfZRPxwSHjahxLk/9WrLdqhhN31cx2'),
    -- 32 | Hồ Bảo Minh | Ngoại tổng quát | doctor-032.jpg
    (32, 'bs.ho.bao.minh', 'Hồ Bảo Minh', '0974249094', 'NGOAI_TONG_QUAT', 'doctor-032.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Ngoại tổng quát', 2019, 'Trong khám và điều trị ngoại trú, bác sĩ Hồ Bảo Minh tập trung vào đánh giá hồi phục sau điều trị ngoại khoa. Bác sĩ chú trọng trao đổi thông tin với người bệnh, rà soát quá trình điều trị và xây dựng kế hoạch theo dõi có thể thực hiện được.', 'Đánh giá hồi phục sau điều trị ngoại khoa; Khám và theo dõi bệnh ngoại khoa tổng quát; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về theo dõi người bệnh ngoại khoa ngoại trú; Cập nhật chăm sóc và đánh giá hồi phục sau điều trị', '{bcrypt}$2a$10$.Mdu4KJR5zSKhmAwoEYLluwTTn4LNMK3UP97NNzkMltFX5ZbRqx56'),
    -- 33 | Phan Minh Tâm | Nội tim mạch | doctor-033.jpg
    (33, 'bs.phan.minh.tam', 'Phan Minh Tâm', '0895689188', 'NOI_TIM_MACH', 'doctor-033.jpg', 'Tiến sĩ, Bác sĩ', 'Trưởng chuyên khoa Nội tim mạch', 2000, 'Bác sĩ Phan Minh Tâm hành nghề từ năm 2000, tập trung vào quản lý tăng huyết áp và nguy cơ tim mạch. Khi thăm khám, bác sĩ chú trọng khai thác diễn tiến triệu chứng, bệnh nền và các thuốc đang sử dụng để lập kế hoạch theo dõi phù hợp.', 'Quản lý tăng huyết áp và nguy cơ tim mạch; Theo dõi bệnh mạch vành trong điều trị ngoại trú; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo tiến sĩ y học chuyên ngành nội tim mạch; Đào tạo liên tục về quản lý bệnh tim mạch ngoại trú; Cập nhật theo dõi điều trị và kiểm soát yếu tố nguy cơ tim mạch', '{bcrypt}$2a$10$ssnEtfx9NzsTqB4jD5vYFO9yR/XbNw6cmCqNlfF/j7SmH8nt8VbNi'),
    -- 34 | Võ Khánh Nguyên | Nội tim mạch | doctor-034.png
    (34, 'bs.vo.khanh.nguyen', 'Võ Khánh Nguyên', '0909142912', 'NOI_TIM_MACH', 'doctor-034.png', 'Thạc sĩ, Bác sĩ', 'Phó trưởng chuyên khoa Nội tim mạch', 2005, 'Trong hoạt động khám nội tim mạch, bác sĩ Võ Khánh Nguyên thường tiếp nhận người bệnh cần theo dõi bệnh mạch vành trong điều trị ngoại trú. Bác sĩ trao đổi rõ mục tiêu điều trị, các nội dung cần theo dõi và thời điểm tái khám.', 'Theo dõi bệnh mạch vành trong điều trị ngoại trú; Khám và theo dõi rối loạn nhịp tim; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành nội tim mạch; Đào tạo liên tục về quản lý bệnh tim mạch ngoại trú; Cập nhật theo dõi điều trị và kiểm soát yếu tố nguy cơ tim mạch', '{bcrypt}$2a$10$JvE4g3b7rouNm0Tc7AVmFebpWXiR6p9Zy5xdB9PYTut41cvpKw3H6'),
    -- 35 | Lý Thanh Minh | Nội tim mạch | doctor-035.jpg
    (35, 'bs.ly.thanh.minh', 'Lý Thanh Minh', '0919022271', 'NOI_TIM_MACH', 'doctor-035.jpg', 'Bác sĩ chuyên khoa II', 'Bác sĩ chuyên khoa Nội tim mạch', 2008, 'Bác sĩ Lý Thanh Minh có kinh nghiệm khám và theo dõi rối loạn nhịp tim và theo dõi rối loạn lipid máu và yếu tố nguy cơ. Hoạt động chuyên môn được duy trì từ năm 2008, với cách tiếp cận dựa trên đánh giá lâm sàng và theo dõi đáp ứng qua từng lần khám.', 'Khám và theo dõi rối loạn nhịp tim; Quản lý người bệnh suy tim ổn định; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành nội tim mạch; Đào tạo liên tục về quản lý bệnh tim mạch ngoại trú; Cập nhật theo dõi điều trị và kiểm soát yếu tố nguy cơ tim mạch', '{bcrypt}$2a$10$PDsh1PTgUI6t7TJBZIH.xewPSP6TjhYvB/.pACIqUhuneXvyQEu/m'),
    -- 36 | Mai Bảo Châu | Nội tim mạch | doctor-036.jpg
    (36, 'bs.mai.bao.chau', 'Mai Bảo Châu', '0978249222', 'NOI_TIM_MACH', 'doctor-036.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nội tim mạch', 2012, 'Bác sĩ Mai Bảo Châu phụ trách khám, tư vấn và tái khám trong lĩnh vực nội tim mạch. Trọng tâm thực hành là quản lý người bệnh suy tim ổn định; kế hoạch chăm sóc được điều chỉnh theo tình trạng và khả năng theo dõi của từng người bệnh.', 'Quản lý người bệnh suy tim ổn định; Theo dõi rối loạn lipid máu và yếu tố nguy cơ; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nội tim mạch; Đào tạo liên tục về quản lý bệnh tim mạch ngoại trú; Cập nhật theo dõi điều trị và kiểm soát yếu tố nguy cơ tim mạch', '{bcrypt}$2a$10$xH5Je6SjQoZsmt5c5E0Jhu5rTVlzEizY/Izm6uxyl.qFJRDp.6Vki'),
    -- 37 | Trịnh Hoài Anh | Nội tim mạch | doctor-037.jpg
    (37, 'bs.trinh.hoai.anh', 'Trịnh Hoài Anh', '0932366924', 'NOI_TIM_MACH', 'doctor-037.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nội tim mạch', 2015, 'Bắt đầu hành nghề từ năm 2015, bác sĩ Trịnh Hoài Anh dành nhiều thời gian cho theo dõi rối loạn lipid máu và yếu tố nguy cơ. Trong mỗi lần khám, bác sĩ kết hợp đánh giá triệu chứng hiện tại với lịch sử điều trị và nhu cầu chăm sóc tiếp theo.', 'Theo dõi rối loạn lipid máu và yếu tố nguy cơ; Tái khám sau điều trị bệnh tim mạch; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nội tim mạch; Đào tạo liên tục về quản lý bệnh tim mạch ngoại trú; Cập nhật theo dõi điều trị và kiểm soát yếu tố nguy cơ tim mạch', '{bcrypt}$2a$10$ofDAKVJYvAMmGsXTvrmgie/NziPYIzNxLWctXcRuKohzQfE2H1PwW'),
    -- 38 | Cao Nhật Anh | Nội tim mạch | doctor-038.png
    (38, 'bs.cao.nhat.anh', 'Cao Nhật Anh', '0917314640', 'NOI_TIM_MACH', 'doctor-038.png', 'Bác sĩ', 'Bác sĩ chuyên khoa Nội tim mạch', 2019, 'Bác sĩ Cao Nhật Anh thực hành chuyên môn trong lĩnh vực nội tim mạch, đặc biệt quan tâm đến tái khám sau điều trị bệnh tim mạch. Người bệnh được hướng dẫn về sử dụng thuốc, các dấu hiệu cần tái khám và việc duy trì lịch theo dõi.', 'Tái khám sau điều trị bệnh tim mạch; Quản lý tăng huyết áp và nguy cơ tim mạch; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về quản lý bệnh tim mạch ngoại trú; Cập nhật theo dõi điều trị và kiểm soát yếu tố nguy cơ tim mạch', '{bcrypt}$2a$10$/nf92g1lLTw9LIDPcanUWO4g2ITGNGmqO3IphbKKmjBd8kIW6crpO'),
    -- 39 | Nguyễn Khánh Hòa | Tai Mũi Họng | doctor-039.jpg
    (39, 'bs.nguyen.khanh.hoa', 'Nguyễn Khánh Hòa', '0978008268', 'TAI_MUI_HONG', 'doctor-039.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Tai Mũi Họng', 2003, 'Bác sĩ Nguyễn Khánh Hòa tham gia khám ngoại trú từ năm 2003. Các nội dung thường tiếp nhận gồm khám và theo dõi bệnh lý mũi xoang và đánh giá các triệu chứng vùng họng và thanh quản; việc tái khám được tổ chức theo diễn tiến thực tế của người bệnh.', 'Khám và theo dõi bệnh lý mũi xoang; Khám tai mũi họng ở trẻ em; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành tai mũi họng; Đào tạo liên tục về khám tai mũi họng ngoại trú; Cập nhật theo dõi bệnh lý tai mũi họng ở người lớn và trẻ em', '{bcrypt}$2a$10$zoar5.Dai0XXeQAWAjYf7eOiz04rJsITa3VxsyzsxIjJytc1WXDyu'),
    -- 40 | Trần Gia Anh | Tai Mũi Họng | doctor-040.jpg
    (40, 'bs.tran.gia.anh', 'Trần Gia Anh', '0902634431', 'TAI_MUI_HONG', 'doctor-040.jpg', 'Thạc sĩ, Bác sĩ', 'Phó trưởng chuyên khoa Tai Mũi Họng', 2008, 'Trong khám và điều trị ngoại trú, bác sĩ Trần Gia Anh tập trung vào khám tai mũi họng ở trẻ em. Bác sĩ chú trọng trao đổi thông tin với người bệnh, rà soát quá trình điều trị và xây dựng kế hoạch theo dõi có thể thực hiện được.', 'Khám tai mũi họng ở trẻ em; Đánh giá các triệu chứng vùng họng và thanh quản; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành tai mũi họng; Đào tạo liên tục về khám tai mũi họng ngoại trú; Cập nhật theo dõi bệnh lý tai mũi họng ở người lớn và trẻ em', '{bcrypt}$2a$10$/zhObw9Lzyh53aklEzFheuQK9bevJlLqGdYtG1xVfFu.RpOCTlppy'),
    -- 41 | Lê Hoài Thanh | Tai Mũi Họng | doctor-041.png
    (41, 'bs.le.hoai.thanh', 'Lê Hoài Thanh', '0839326446', 'TAI_MUI_HONG', 'doctor-041.png', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Tai Mũi Họng', 2011, 'Bác sĩ Lê Hoài Thanh hành nghề từ năm 2011, tập trung vào đánh giá các triệu chứng vùng họng và thanh quản. Khi thăm khám, bác sĩ chú trọng khai thác diễn tiến triệu chứng, bệnh nền và các thuốc đang sử dụng để lập kế hoạch theo dõi phù hợp.', 'Đánh giá các triệu chứng vùng họng và thanh quản; Theo dõi bệnh lý tai trong khám ngoại trú; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành tai mũi họng; Đào tạo liên tục về khám tai mũi họng ngoại trú; Cập nhật theo dõi bệnh lý tai mũi họng ở người lớn và trẻ em', '{bcrypt}$2a$10$mRTsy0kFVbWrPFYsoNJBt.a.Mb2kMIG1PuaA2YFd7Ud6z1bN2de4O'),
    -- 42 | Phạm An Bình | Tai Mũi Họng | doctor-042.jpg
    (42, 'bs.pham.an.binh', 'Phạm An Bình', '0819577068', 'TAI_MUI_HONG', 'doctor-042.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Tai Mũi Họng', 2014, 'Trong hoạt động khám tai mũi họng, bác sĩ Phạm An Bình thường tiếp nhận người bệnh cần theo dõi bệnh lý tai trong khám ngoại trú. Bác sĩ trao đổi rõ mục tiêu điều trị, các nội dung cần theo dõi và thời điểm tái khám.', 'Theo dõi bệnh lý tai trong khám ngoại trú; Tái khám các bệnh tai mũi họng tái diễn; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành tai mũi họng; Đào tạo liên tục về khám tai mũi họng ngoại trú; Cập nhật theo dõi bệnh lý tai mũi họng ở người lớn và trẻ em', '{bcrypt}$2a$10$SAgLhuvCyU/.TAN0T9NVh.xwBx588UrTBjfB5GeDZXomDzdu6H3E6'),
    -- 43 | Hoàng Minh Nguyên | Tai Mũi Họng | doctor-043.jpg
    (43, 'bs.hoang.minh.nguyen', 'Hoàng Minh Nguyên', '0979729425', 'TAI_MUI_HONG', 'doctor-043.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Tai Mũi Họng', 2019, 'Bác sĩ Hoàng Minh Nguyên có kinh nghiệm tái khám các bệnh tai mũi họng tái diễn và khám tai mũi họng ở trẻ em. Hoạt động chuyên môn được duy trì từ năm 2019, với cách tiếp cận dựa trên đánh giá lâm sàng và theo dõi đáp ứng qua từng lần khám.', 'Tái khám các bệnh tai mũi họng tái diễn; Khám và theo dõi bệnh lý mũi xoang; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về khám tai mũi họng ngoại trú; Cập nhật theo dõi bệnh lý tai mũi họng ở người lớn và trẻ em', '{bcrypt}$2a$10$C302XdTt9apcUMv8yQSfruKT0eZvVYWdM8cKwnRZo/fyd.oL70lfO'),
    -- 44 | Vũ Bảo An | Mắt | doctor-044.jpg
    (44, 'bs.vu.bao.an', 'Vũ Bảo An', '0896829006', 'MAT', 'doctor-044.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Mắt', 2004, 'Bác sĩ Vũ Bảo An phụ trách khám, tư vấn và tái khám trong lĩnh vực mắt. Trọng tâm thực hành là khám mắt tổng quát và theo dõi sức khỏe thị giác; kế hoạch chăm sóc được điều chỉnh theo tình trạng và khả năng theo dõi của từng người bệnh.', 'Khám mắt tổng quát và theo dõi sức khỏe thị giác; Đánh giá khô mắt và bệnh lý bề mặt nhãn cầu; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành mắt; Đào tạo liên tục về khám và chăm sóc mắt ngoại trú; Cập nhật theo dõi bệnh lý bề mặt nhãn cầu và sức khỏe thị giác', '{bcrypt}$2a$10$nDdaWE4f84MSXGa0N02s4u0kAiPZ2hKbBtVwfG8vx2WBW.k07TE96'),
    -- 45 | Đặng Minh Phương | Mắt | doctor-045.jpg
    (45, 'bs.dang.minh.phuong', 'Đặng Minh Phương', '0938671640', 'MAT', 'doctor-045.jpg', 'Thạc sĩ, Bác sĩ', 'Bác sĩ chuyên khoa Mắt', 2009, 'Bắt đầu hành nghề từ năm 2009, bác sĩ Đặng Minh Phương dành nhiều thời gian cho đánh giá khô mắt và bệnh lý bề mặt nhãn cầu. Trong mỗi lần khám, bác sĩ kết hợp đánh giá triệu chứng hiện tại với lịch sử điều trị và nhu cầu chăm sóc tiếp theo.', 'Đánh giá khô mắt và bệnh lý bề mặt nhãn cầu; Khám và theo dõi bệnh mắt ở người có bệnh nền; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành mắt; Đào tạo liên tục về khám và chăm sóc mắt ngoại trú; Cập nhật theo dõi bệnh lý bề mặt nhãn cầu và sức khỏe thị giác', '{bcrypt}$2a$10$IjH/UNZeYRHCcDFaGk1CzemdJ8efUJrh5wNMSREu0lZrjnfJgsui.'),
    -- 46 | Bùi Thanh Hải | Mắt | doctor-046.jpg
    (46, 'bs.bui.thanh.hai', 'Bùi Thanh Hải', '0964660005', 'MAT', 'doctor-046.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Mắt', 2013, 'Bác sĩ Bùi Thanh Hải thực hành chuyên môn trong lĩnh vực mắt, đặc biệt quan tâm đến khám và theo dõi bệnh mắt ở người có bệnh nền. Người bệnh được hướng dẫn về sử dụng thuốc, các dấu hiệu cần tái khám và việc duy trì lịch theo dõi.', 'Khám và theo dõi bệnh mắt ở người có bệnh nền; Tư vấn chăm sóc mắt và theo dõi sau điều trị; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành mắt; Đào tạo liên tục về khám và chăm sóc mắt ngoại trú; Cập nhật theo dõi bệnh lý bề mặt nhãn cầu và sức khỏe thị giác', '{bcrypt}$2a$10$aD3IgQH86UuxiL8IOHKdle9UGQTja9etb3r/JkJ7oGJwFbJoex8vK'),
    -- 47 | Đỗ Khánh Anh | Mắt | doctor-047.jpg
    (47, 'bs.do.khanh.anh', 'Đỗ Khánh Anh', '0975889403', 'MAT', 'doctor-047.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Mắt', 2018, 'Bác sĩ Đỗ Khánh Anh tham gia khám ngoại trú từ năm 2018. Các nội dung thường tiếp nhận gồm tư vấn chăm sóc mắt và theo dõi sau điều trị và đánh giá khô mắt và bệnh lý bề mặt nhãn cầu; việc tái khám được tổ chức theo diễn tiến thực tế của người bệnh.', 'Tư vấn chăm sóc mắt và theo dõi sau điều trị; Khám mắt tổng quát và theo dõi sức khỏe thị giác; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ y khoa; Đào tạo liên tục về khám và chăm sóc mắt ngoại trú; Cập nhật theo dõi bệnh lý bề mặt nhãn cầu và sức khỏe thị giác', '{bcrypt}$2a$10$Sm2TVX5IVqbB6Ka2j8fEp.J.87zU2GmMOEpC/dkF6AewlTCN0sT6K'),
    -- 48 | Ngô Gia Khánh | Răng Hàm Mặt | doctor-048.jpg
    (48, 'bs.ngo.gia.khanh', 'Ngô Gia Khánh', '0986577409', 'RANG_HAM_MAT', 'doctor-048.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Răng Hàm Mặt', 2005, 'Trong khám và điều trị ngoại trú, bác sĩ Ngô Gia Khánh tập trung vào khám răng miệng tổng quát và đánh giá tình trạng nha chu. Bác sĩ chú trọng trao đổi thông tin với người bệnh, rà soát quá trình điều trị và xây dựng kế hoạch theo dõi có thể thực hiện được.', 'Khám răng miệng tổng quát và đánh giá tình trạng nha chu; Theo dõi bệnh lý nướu và chăm sóc răng miệng; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành răng hàm mặt; Đào tạo liên tục về khám răng hàm mặt ngoại trú; Cập nhật kiểm soát nhiễm khuẩn và chăm sóc răng miệng', '{bcrypt}$2a$10$ip.NQUPBdJBJKVIOt4Hj5.brYUfscYQ0mEeEb5gxsaXKyGi7jXk02'),
    -- 49 | Dương Thanh Anh | Răng Hàm Mặt | doctor-049.jpg
    (49, 'bs.duong.thanh.anh', 'Dương Thanh Anh', '0857370305', 'RANG_HAM_MAT', 'doctor-049.jpg', 'Thạc sĩ, Bác sĩ', 'Bác sĩ chuyên khoa Răng Hàm Mặt', 2010, 'Bác sĩ Dương Thanh Anh hành nghề từ năm 2010, tập trung vào theo dõi bệnh lý nướu và chăm sóc răng miệng. Khi thăm khám, bác sĩ chú trọng khai thác diễn tiến triệu chứng, bệnh nền và các thuốc đang sử dụng để lập kế hoạch theo dõi phù hợp.', 'Theo dõi bệnh lý nướu và chăm sóc răng miệng; Khám và tư vấn sức khỏe răng miệng trẻ em; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành răng hàm mặt; Đào tạo liên tục về khám răng hàm mặt ngoại trú; Cập nhật kiểm soát nhiễm khuẩn và chăm sóc răng miệng', '{bcrypt}$2a$10$s41unG/do7pe3j81TIYVHOzRzkEVXgobYAgTM7RlH2y3H2ViaB7VW'),
    -- 50 | Đinh Hoài Minh | Răng Hàm Mặt | doctor-050.jpg
    (50, 'bs.dinh.hoai.minh', 'Đinh Hoài Minh', '0859830332', 'RANG_HAM_MAT', 'doctor-050.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Răng Hàm Mặt', 2014, 'Trong hoạt động khám răng hàm mặt, bác sĩ Đinh Hoài Minh thường tiếp nhận người bệnh cần khám và tư vấn sức khỏe răng miệng trẻ em. Bác sĩ trao đổi rõ mục tiêu điều trị, các nội dung cần theo dõi và thời điểm tái khám.', 'Khám và tư vấn sức khỏe răng miệng trẻ em; Tái khám và theo dõi sau điều trị nha khoa; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành răng hàm mặt; Đào tạo liên tục về khám răng hàm mặt ngoại trú; Cập nhật kiểm soát nhiễm khuẩn và chăm sóc răng miệng', '{bcrypt}$2a$10$EzRbxH.r.V6OBbbc2WzhAu0nFyJXR9LNHhhrSjInuYN4tX.bLIXJi'),
    -- 51 | Hồ Nhật An | Răng Hàm Mặt | doctor-051.jpg
    (51, 'bs.ho.nhat.an', 'Hồ Nhật An', '0855599499', 'RANG_HAM_MAT', 'doctor-051.jpg', 'Bác sĩ', 'Bác sĩ chuyên khoa Răng Hàm Mặt', 2019, 'Bác sĩ Hồ Nhật An có kinh nghiệm tái khám và theo dõi sau điều trị nha khoa và theo dõi bệnh lý nướu và chăm sóc răng miệng. Hoạt động chuyên môn được duy trì từ năm 2019, với cách tiếp cận dựa trên đánh giá lâm sàng và theo dõi đáp ứng qua từng lần khám.', 'Tái khám và theo dõi sau điều trị nha khoa; Khám răng miệng tổng quát và đánh giá tình trạng nha chu; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ răng hàm mặt; Đào tạo liên tục về khám răng hàm mặt ngoại trú; Cập nhật kiểm soát nhiễm khuẩn và chăm sóc răng miệng', '{bcrypt}$2a$10$erBZQR6RY7WMa55pMg8sYuzpRI0uYjASiI3yRbvfnQ2BO6sNnefoa'),
    -- 52 | Phan Bảo Bình | Nội tiết | doctor-052.jpg
    (52, 'bs.phan.bao.binh', 'Phan Bảo Bình', '0981876597', 'NOI_TIET', 'doctor-052.jpg', 'Tiến sĩ, Bác sĩ', 'Trưởng chuyên khoa Nội tiết', 2006, 'Bác sĩ Phan Bảo Bình phụ trách khám, tư vấn và tái khám trong lĩnh vực nội tiết. Trọng tâm thực hành là quản lý đái tháo đường trong điều trị ngoại trú; kế hoạch chăm sóc được điều chỉnh theo tình trạng và khả năng theo dõi của từng người bệnh.', 'Quản lý đái tháo đường trong điều trị ngoại trú; Khám và theo dõi bệnh lý tuyến giáp; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo tiến sĩ y học chuyên ngành nội tiết; Đào tạo liên tục về quản lý bệnh nội tiết và chuyển hóa; Cập nhật theo dõi người bệnh đái tháo đường ngoại trú', '{bcrypt}$2a$10$JUYv3Gsa/D3i2DNr94en6ujukb0VauMvQgl3n/IOzQ659S4vsWtjS'),
    -- 53 | Võ Minh Châu | Nội tiết | doctor-053.jpg
    (53, 'bs.vo.minh.chau', 'Võ Minh Châu', '0986222025', 'NOI_TIET', 'doctor-053.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Nội tiết', 2012, 'Bắt đầu hành nghề từ năm 2012, bác sĩ Võ Minh Châu dành nhiều thời gian cho khám và theo dõi bệnh lý tuyến giáp. Trong mỗi lần khám, bác sĩ kết hợp đánh giá triệu chứng hiện tại với lịch sử điều trị và nhu cầu chăm sóc tiếp theo.', 'Khám và theo dõi bệnh lý tuyến giáp; Theo dõi rối loạn chuyển hóa và nguy cơ biến chứng; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành nội tiết; Đào tạo liên tục về quản lý bệnh nội tiết và chuyển hóa; Cập nhật theo dõi người bệnh đái tháo đường ngoại trú', '{bcrypt}$2a$10$aASlS2fx3YxUGWIt4JuJb.I1fA54n/QZOfCXnEcneIQIjaYunv3xG'),
    -- 54 | Lý Hoài An | Nội tiết | doctor-054.jpg
    (54, 'bs.ly.hoai.an', 'Lý Hoài An', '0896099578', 'NOI_TIET', 'doctor-054.jpg', 'Thạc sĩ, Bác sĩ', 'Bác sĩ chuyên khoa Nội tiết', 2015, 'Bác sĩ Lý Hoài An thực hành chuyên môn trong lĩnh vực nội tiết, đặc biệt quan tâm đến theo dõi rối loạn chuyển hóa và nguy cơ biến chứng. Người bệnh được hướng dẫn về sử dụng thuốc, các dấu hiệu cần tái khám và việc duy trì lịch theo dõi.', 'Theo dõi rối loạn chuyển hóa và nguy cơ biến chứng; Quản lý đái tháo đường trong điều trị ngoại trú; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành nội tiết; Đào tạo liên tục về quản lý bệnh nội tiết và chuyển hóa; Cập nhật theo dõi người bệnh đái tháo đường ngoại trú', '{bcrypt}$2a$10$APVJwAZ9hwlkz6Q1x3pP9ODyZPvXEfDm.wwct.2xAefl6Gfs3hqSa'),
    -- 55 | Mai Khánh An | Cơ xương khớp | doctor-055.jpg
    (55, 'bs.mai.khanh.an', 'Mai Khánh An', '0977114107', 'CO_XUONG_KHOP', 'doctor-055.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Cơ xương khớp', 2004, 'Bác sĩ Mai Khánh An tham gia khám ngoại trú từ năm 2004. Các nội dung thường tiếp nhận gồm khám và theo dõi các bệnh khớp mạn tính và đánh giá đau cơ xương khớp và tư vấn vận động; việc tái khám được tổ chức theo diễn tiến thực tế của người bệnh.', 'Khám và theo dõi các bệnh khớp mạn tính; Theo dõi gút và rối loạn chuyển hóa liên quan; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành cơ xương khớp; Đào tạo liên tục về khám cơ xương khớp ngoại trú; Cập nhật theo dõi bệnh khớp mạn tính và tư vấn vận động', '{bcrypt}$2a$10$xe7b0F.uFTwZS12.Tg1Kv.44UiBWRAgq0.TFsCn8ybxq0R.SNjtHK'),
    -- 56 | Trịnh Thanh Giang | Cơ xương khớp | doctor-056.jpg
    (56, 'bs.trinh.thanh.giang', 'Trịnh Thanh Giang', '0895860950', 'CO_XUONG_KHOP', 'doctor-056.jpg', 'Thạc sĩ, Bác sĩ', 'Bác sĩ chuyên khoa Cơ xương khớp', 2010, 'Trong khám và điều trị ngoại trú, bác sĩ Trịnh Thanh Giang tập trung vào theo dõi gút và rối loạn chuyển hóa liên quan. Bác sĩ chú trọng trao đổi thông tin với người bệnh, rà soát quá trình điều trị và xây dựng kế hoạch theo dõi có thể thực hiện được.', 'Theo dõi gút và rối loạn chuyển hóa liên quan; Đánh giá đau cơ xương khớp và tư vấn vận động; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành cơ xương khớp; Đào tạo liên tục về khám cơ xương khớp ngoại trú; Cập nhật theo dõi bệnh khớp mạn tính và tư vấn vận động', '{bcrypt}$2a$10$LyPuTyPXqecsLp0dfFTdjOSU9z6SkRsyYvhyjXN06FUgiRdKD2AsC'),
    -- 57 | Cao Minh Anh | Cơ xương khớp | doctor-057.png
    (57, 'bs.cao.minh.anh', 'Cao Minh Anh', '0811680591', 'CO_XUONG_KHOP', 'doctor-057.png', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Cơ xương khớp', 2015, 'Bác sĩ Cao Minh Anh hành nghề từ năm 2015, tập trung vào đánh giá đau cơ xương khớp và tư vấn vận động. Khi thăm khám, bác sĩ chú trọng khai thác diễn tiến triệu chứng, bệnh nền và các thuốc đang sử dụng để lập kế hoạch theo dõi phù hợp.', 'Đánh giá đau cơ xương khớp và tư vấn vận động; Khám và theo dõi các bệnh khớp mạn tính; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành cơ xương khớp; Đào tạo liên tục về khám cơ xương khớp ngoại trú; Cập nhật theo dõi bệnh khớp mạn tính và tư vấn vận động', '{bcrypt}$2a$10$Sdew3ZaU8lvhiPrxDIGBG.Xg8kNmb0Jy6hk6Z5SWJn.qm0ZaK1LKS'),
    -- 58 | Nguyễn Tuệ An | Thần kinh | doctor-058.jpg
    (58, 'bs.nguyen.tue.an', 'Nguyễn Tuệ An', '0884669751', 'THAN_KINH', 'doctor-058.jpg', 'Tiến sĩ, Bác sĩ', 'Trưởng chuyên khoa Thần kinh', 2002, 'Trong hoạt động khám thần kinh, bác sĩ Nguyễn Tuệ An thường tiếp nhận người bệnh cần khám và theo dõi đau đầu, chóng mặt. Bác sĩ trao đổi rõ mục tiêu điều trị, các nội dung cần theo dõi và thời điểm tái khám.', 'Khám và theo dõi đau đầu, chóng mặt; Theo dõi bệnh lý thần kinh ngoại biên; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo tiến sĩ y học chuyên ngành thần kinh; Đào tạo liên tục về khám thần kinh ngoại trú; Cập nhật theo dõi triệu chứng và đáp ứng điều trị thần kinh', '{bcrypt}$2a$10$/gq6JoitOeQfd0blmTgixuKxsiZ/i4bBxE0LGAHBO4.P.E18ZbjF.'),
    -- 59 | Trần Hải Minh | Thần kinh | doctor-059.jpg
    (59, 'bs.tran.hai.minh', 'Trần Hải Minh', '0833695761', 'THAN_KINH', 'doctor-059.jpg', 'Bác sĩ chuyên khoa I', 'Bác sĩ chuyên khoa Thần kinh', 2010, 'Bác sĩ Trần Hải Minh có kinh nghiệm theo dõi bệnh lý thần kinh ngoại biên và khám và theo dõi đau đầu, chóng mặt. Hoạt động chuyên môn được duy trì từ năm 2010, với cách tiếp cận dựa trên đánh giá lâm sàng và theo dõi đáp ứng qua từng lần khám.', 'Theo dõi bệnh lý thần kinh ngoại biên; Tái khám và quản lý bệnh thần kinh mạn tính; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa I chuyên ngành thần kinh; Đào tạo liên tục về khám thần kinh ngoại trú; Cập nhật theo dõi triệu chứng và đáp ứng điều trị thần kinh', '{bcrypt}$2a$10$ZSgYy7/w6fxhAHuD7Ygh9eSgbudf59EMhbdL3kn6ymBOKra10ctD6'),
    -- 60 | Lê An Khánh | Thần kinh | doctor-060.jpg
    (60, 'bs.le.an.khanh', 'Lê An Khánh', '0857499139', 'THAN_KINH', 'doctor-060.jpg', 'Thạc sĩ, Bác sĩ', 'Bác sĩ chuyên khoa Thần kinh', 2014, 'Bác sĩ Lê An Khánh phụ trách khám, tư vấn và tái khám trong lĩnh vực thần kinh. Trọng tâm thực hành là tái khám và quản lý bệnh thần kinh mạn tính; kế hoạch chăm sóc được điều chỉnh theo tình trạng và khả năng theo dõi của từng người bệnh.', 'Tái khám và quản lý bệnh thần kinh mạn tính; Khám và theo dõi đau đầu, chóng mặt; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành thần kinh; Đào tạo liên tục về khám thần kinh ngoại trú; Cập nhật theo dõi triệu chứng và đáp ứng điều trị thần kinh', '{bcrypt}$2a$10$4kahf53HbvD3CfbcM4oUK.BWVUYFKE2z57tAGFBsql9Ma4DxShf7y'),
    -- 61 | Phạm Thanh An | Da liễu | doctor-061.jpg
    (61, 'bs.pham.thanh.an', 'Phạm Thanh An', '0975690992', 'DA_LIEU', 'doctor-061.jpg', 'Bác sĩ chuyên khoa II', 'Trưởng chuyên khoa Da liễu', 2007, 'Bắt đầu hành nghề từ năm 2007, bác sĩ Phạm Thanh An dành nhiều thời gian cho khám và theo dõi các bệnh da mạn tính. Trong mỗi lần khám, bác sĩ kết hợp đánh giá triệu chứng hiện tại với lịch sử điều trị và nhu cầu chăm sóc tiếp theo.', 'Khám và theo dõi các bệnh da mạn tính; Đánh giá bệnh da thường gặp và tư vấn chăm sóc da; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo bác sĩ chuyên khoa II chuyên ngành da liễu; Đào tạo liên tục về khám da liễu ngoại trú; Cập nhật theo dõi sử dụng thuốc và chăm sóc da', '{bcrypt}$2a$10$xI28bn4H68qeJuTgQN.QVOkBc7i/mL3UlQyuUf..wE0RP4qfUgtae'),
    -- 62 | Hoàng Hoài Anh | Da liễu | doctor-062.jpg
    (62, 'bs.hoang.hoai.anh', 'Hoàng Hoài Anh', '0987850590', 'DA_LIEU', 'doctor-062.jpg', 'Thạc sĩ, Bác sĩ', 'Bác sĩ chuyên khoa Da liễu', 2014, 'Bác sĩ Hoàng Hoài Anh thực hành chuyên môn trong lĩnh vực da liễu, đặc biệt quan tâm đến đánh giá bệnh da thường gặp và tư vấn chăm sóc da. Người bệnh được hướng dẫn về sử dụng thuốc, các dấu hiệu cần tái khám và việc duy trì lịch theo dõi.', 'Đánh giá bệnh da thường gặp và tư vấn chăm sóc da; Khám và theo dõi các bệnh da mạn tính; Theo dõi diễn tiến và đánh giá đáp ứng điều trị; Tư vấn sử dụng thuốc và phối hợp chăm sóc sau khám', 'Đào tạo thạc sĩ y học chuyên ngành da liễu; Đào tạo liên tục về khám da liễu ngoại trú; Cập nhật theo dõi sử dụng thuốc và chăm sóc da', '{bcrypt}$2a$10$HInqEPuhDzdl6HfOSNeTtuy/XyhSYWXE9TqEIj/M9D1oTBIc6vNNm');

START TRANSACTION;

-- Mỗi kiểm tra chỉ tham chiếu bảng tạm một lần trong một câu SQL.
SET @htac_doctor_input_count = (SELECT COUNT(*) FROM _htac_seed_doctor_input);

SET @htac_doctor_specialty_matches = (
    SELECT COUNT(*)
    FROM _htac_seed_doctor_input d
    JOIN specialty s ON s.code = d.specialty_code COLLATE utf8mb4_unicode_ci
    WHERE s.is_active = TRUE
);

SET @htac_doctor_invalid_fields = (
    SELECT COUNT(*)
    FROM _htac_seed_doctor_input d
    WHERE d.practice_start_year < 1900
       OR d.practice_start_year > YEAR(DATE_ADD(UTC_TIMESTAMP(), INTERVAL 7 HOUR))
       OR d.phone NOT REGEXP '^0[0-9]{9}$'
       OR d.username NOT REGEXP '^[A-Za-z0-9._-]{3,50}$'
       OR CHAR_LENGTH(CONCAT(@htac_doctor_avatar_base, d.image_file)) > 500
);

SET @htac_doctor_account_conflicts = (
    SELECT COUNT(*)
    FROM _htac_seed_doctor_input d
    JOIN user_account a ON a.username = d.username COLLATE utf8mb4_unicode_ci
    WHERE a.role <> 'DOCTOR'
       OR a.is_active <> TRUE
       OR a.full_name <> d.full_name COLLATE utf8mb4_unicode_ci
       OR a.phone <> d.phone COLLATE utf8mb4_unicode_ci
);

SET @htac_doctor_profile_conflicts = (
    SELECT COUNT(*)
    FROM _htac_seed_doctor_input d
    JOIN user_account a ON a.username = d.username COLLATE utf8mb4_unicode_ci
    JOIN doctor_profile p ON p.user_id = a.id
    JOIN specialty s ON s.code = d.specialty_code COLLATE utf8mb4_unicode_ci
    WHERE p.specialty_id <> s.id
       OR p.is_public <> TRUE
       OR p.avatar_url IS NULL
       OR p.avatar_url <> CONCAT(@htac_doctor_avatar_base, d.image_file) COLLATE utf8mb4_bin
);

SET @htac_doctor_error = CASE
    WHEN @htac_doctor_input_count <> 62
        THEN 'Số dòng đầu vào phải là 62.'
    WHEN @htac_doctor_avatar_base IS NULL
      OR @htac_doctor_avatar_base NOT LIKE 'https://%'
      OR RIGHT(@htac_doctor_avatar_base, 1) <> '/'
      OR LOCATE('@', @htac_doctor_avatar_base) > 0
      OR @htac_doctor_avatar_base REGEXP '[[:space:]]'
      OR SUBSTRING_INDEX(SUBSTRING(@htac_doctor_avatar_base, 9), '/', 1) = ''
        THEN 'URL ảnh phải bắt đầu bằng HTTPS, có hostname và kết thúc bằng dấu /.'
    WHEN @htac_doctor_specialty_matches <> 62
        THEN 'Thiếu chuyên khoa hoặc chuyên khoa ngừng hoạt động. Chạy seed dữ liệu nền và kiểm tra code.'
    WHEN @htac_doctor_invalid_fields > 0
        THEN 'Có trường dữ liệu không hợp lệ: username, số điện thoại, năm hành nghề hoặc độ dài URL.'
    WHEN @htac_doctor_account_conflicts > 0
        THEN 'Username đã tồn tại với thông tin khác hoặc tài khoản ngừng hoạt động; không ghi đè.'
    WHEN @htac_doctor_profile_conflicts > 0
        THEN 'Hồ sơ đã có khác chuyên khoa, khác ảnh hoặc đang ẩn; không tự thay đổi liên kết.'
    ELSE NULL
END;
SET @htac_doctor_ready = (@htac_doctor_error IS NULL);

-- 1. TẠO TÀI KHOẢN | Giữ nguyên mọi thuộc tính của tài khoản đã tồn tại hợp lệ.
INSERT INTO user_account (
    username, password_hash, full_name, phone, role, is_active, credential_version,
    created_at, updated_at, created_by, updated_by
)
SELECT d.username, d.password_hash, d.full_name, d.phone, 'DOCTOR', TRUE, 0,
       @htac_doctor_seed_time, @htac_doctor_seed_time, NULL, NULL
FROM _htac_seed_doctor_input d
WHERE @htac_doctor_ready = TRUE
ORDER BY d.seq
ON DUPLICATE KEY UPDATE id = user_account.id;

-- 2. TẠO HỒ SƠ | user_id là PK/FK; không có cột id độc lập trong doctor_profile.
INSERT INTO doctor_profile (
    user_id, specialty_id, avatar_url, professional_title, position, practice_start_year,
    introduction, clinical_expertise, certifications, is_public,
    created_at, updated_at, created_by, updated_by
)
SELECT a.id, s.id, CONCAT(@htac_doctor_avatar_base, d.image_file),
       d.professional_title, d.position, d.practice_start_year,
       d.introduction, d.clinical_expertise, d.certifications, TRUE,
       @htac_doctor_seed_time, @htac_doctor_seed_time, NULL, NULL
FROM _htac_seed_doctor_input d
JOIN user_account a ON a.username = d.username COLLATE utf8mb4_unicode_ci
JOIN specialty s ON s.code = d.specialty_code COLLATE utf8mb4_unicode_ci
WHERE @htac_doctor_ready = TRUE
  AND a.role = 'DOCTOR' AND a.is_active = TRUE AND s.is_active = TRUE
ORDER BY d.seq
ON DUPLICATE KEY UPDATE user_id = doctor_profile.user_id;

-- 3. ĐỐI CHIẾU TRƯỚC KHI COMMIT
SET @htac_doctor_account_matches = (
    SELECT COUNT(*)
    FROM _htac_seed_doctor_input d
    JOIN user_account a ON a.username = d.username COLLATE utf8mb4_unicode_ci
    WHERE a.role = 'DOCTOR' AND a.is_active = TRUE
      AND a.full_name = d.full_name COLLATE utf8mb4_unicode_ci
      AND a.phone = d.phone COLLATE utf8mb4_unicode_ci
);
SET @htac_doctor_profile_matches = (
    SELECT COUNT(*)
    FROM _htac_seed_doctor_input d
    JOIN user_account a ON a.username = d.username COLLATE utf8mb4_unicode_ci
    JOIN specialty s ON s.code = d.specialty_code COLLATE utf8mb4_unicode_ci
    JOIN doctor_profile p ON p.user_id = a.id AND p.specialty_id = s.id
    WHERE p.is_public = TRUE AND a.role = 'DOCTOR'
      AND a.is_active = TRUE AND s.is_active = TRUE
      AND p.avatar_url = CONCAT(@htac_doctor_avatar_base, d.image_file) COLLATE utf8mb4_bin
);

SET @htac_doctor_success = (
    @htac_doctor_ready = TRUE
    AND @htac_doctor_account_matches = 62
    AND @htac_doctor_profile_matches = 62
);
SET @htac_doctor_error = CASE
    WHEN @htac_doctor_error IS NOT NULL THEN @htac_doctor_error
    WHEN @htac_doctor_success <> TRUE THEN 'Đối chiếu sau khi ghi chưa đủ 62 tài khoản và 62 hồ sơ.'
    ELSE NULL
END;

-- COMMIT/ROLLBACK là hằng số do script chọn; không tạo stored procedure.
SET @htac_doctor_transaction_sql = IF(@htac_doctor_success = TRUE, 'COMMIT', 'ROLLBACK');
PREPARE htac_doctor_transaction FROM @htac_doctor_transaction_sql;
EXECUTE htac_doctor_transaction;
DEALLOCATE PREPARE htac_doctor_transaction;

-- 4. KẾT QUẢ | Kiểm tra dòng này trước khi sử dụng các tài khoản.
SELECT IF(@htac_doctor_success = TRUE, 'THANH_CONG', 'KHONG_GHI_DU_LIEU') AS trang_thai,
       COALESCE(@htac_doctor_error, '') AS thong_bao,
       @htac_doctor_input_count AS so_ho_so_dau_vao,
       @htac_doctor_account_matches AS so_tai_khoan_khop,
       @htac_doctor_profile_matches AS so_ho_so_khop;

-- Phân bổ theo chuyên khoa; đây là số thuộc bộ seed, không phải tổng nhân sự bệnh viện.
SELECT s.code AS ma_chuyen_khoa, s.name AS chuyen_khoa,
       COUNT(*) AS so_ho_so_seed
FROM _htac_seed_doctor_input d
JOIN specialty s ON s.code = d.specialty_code COLLATE utf8mb4_unicode_ci
GROUP BY s.id, s.code, s.name
ORDER BY MIN(d.seq);

-- Ánh xạ ảnh, tên, username và ID thực tế cho các bước tạo lịch khám tiếp theo.
SELECT d.seq AS stt, d.image_file AS tep_anh, d.full_name AS ho_ten_du_kien,
       d.username AS ten_dang_nhap, a.id AS user_id, s.code AS ma_chuyen_khoa,
       p.professional_title AS chuc_danh, p.position AS chuc_vu,
       p.practice_start_year AS nam_bat_dau_hanh_nghe,
       p.avatar_url AS url_anh, p.is_public AS cong_khai
FROM _htac_seed_doctor_input d
LEFT JOIN user_account a ON a.username = d.username COLLATE utf8mb4_unicode_ci
LEFT JOIN specialty s ON s.code = d.specialty_code COLLATE utf8mb4_unicode_ci
LEFT JOIN doctor_profile p ON p.user_id = a.id
ORDER BY d.seq;

DROP TEMPORARY TABLE IF EXISTS _htac_seed_doctor_input;
