# Kết quả kiểm thử bản bàn giao HTAC 1.0.0

Ngày 13/11/2026. Bản script sau khôi phục đã được **kiểm thử lại trực tiếp trên MySQL 8.4.0**, Python 3.12.14, PyMySQL 1.2.4. Các con số dưới đây thuộc đúng bản bàn giao này, không sử dụng kết quả cũ thay cho việc chạy lại.

## Môi trường và bộ dữ liệu

Database kiểm thử cô lập được tạo từ migrations V1–V4 và ba SQL nền đã cung cấp. Bộ nền có 62 doctor, 10.000 patient, 450 batch, 150 medicine, 24 room, 12 specialty, 12 supplier và 3.079 account, gồm một bootstrap account có sẵn. Không kết nối database trên máy của bạn.

Fixture dùng medicine ID từ 9.000, specialty ID từ 2.000 và account cũ ID 1.000 để kiểm tra script không dựa trên ID cố định. Đồng hồ nghiệp vụ được chốt ở **13/11/2026 10:00 giờ Việt Nam**; lịch sử 180 ngày, có thêm phần ngày hiện tại và lịch tương lai. Mã SHA-256 các seed đầu vào và kết quả máy đọc nằm trong tests/native_results.json.

## Số dòng của lần sinh mặc định

| Bảng | Số dòng mới |
| --- | ---: |
| clinic_slot | 8.016 |
| appointment | 8.490 |
| medical_visit | 37.752 |
| prescription | 22.718 |
| prescription_item | 26.328 |
| purchase_request | 345 |
| purchase_request_item | 345 |
| stock_document | 22.080 |
| stock_document_item | 24.586 |

Tổng **150,660 dòng**, 4,390,721 phép đối chiếu ở lần kiểm tra chính. Lập plan mất khoảng 12.098 giây, apply khoảng 21.179 giây trên môi trường kiểm thử; không phải cam kết thời gian/số dòng trên mọi máy hoặc mọi ngày chạy.

## Các kiểm thử đã đạt

- Chín bảng được INSERT, đọc lại và đối chiếu từng dòng/cột với plan.
- Lỗi giả lập sau khi INSERT đủ chín bảng nhưng trước COMMIT làm rollback toàn bộ. Dấu vân tay cả 18 bảng khớp trước lần thử lỗi.
- Thay đổi một trường dữ liệu nền sau plan bị phát hiện trước khi ghi.
- Chạy lại cùng plan không thêm dòng. Chín bảng nền giữ nguyên dấu vân tay, gồm cả trường mật khẩu/audit.
- CSV lượt khám khớp SQL độc lập theo từng ngày; CSV thực cấp khớp SQL độc lập theo **từng ngày và từng thuốc**, theo tiêu chí M08.
- Ô chưa có độ phủ giữ trống; phiếu DRAFT/CANCELLED, chuyển/trả/hủy không bị cộng thành tiêu thụ.
- Số dư cuối khớp SQL độc lập. SQL dùng window SUM cũng xác nhận tồn không âm tại mọi thời điểm; số dư nhỏ nhất: 0.000.
- Có 17 trường hợp một dòng đơn cấp từ nhiều lô và 17 đề nghị nhận thành nhiều đợt.
- Có đủ tám loại phiếu kho, cùng các trạng thái POSTED/DRAFT/CANCELLED; có hẹn PENDING/CONFIRMED/COMPLETED/NOT_COMPLETED, các trạng thái khám và đơn tương ứng.
- Bốn bộ dữ liệu bị sửa trong bộ nhớ về chuyên khoa, lượng cấp, ngày khám và supplier đều bị validator từ chối; không ghi bản sai vào DB.
- Plan bị sửa checksum được từ chối trước khi ghi.
- Đã thực thi CLI inspect/plan/verify/export/apply; các bước đọc/chạy lại giữ nguyên database.
- Một lần nạp bổ sung ở lịch/lô riêng bảo toàn toàn bộ bản ghi có sẵn trong cả chín bảng nền và chín bảng nghiệp vụ.
- Trong phép thử bằng snapshot RAM, trạng thái lô hiện tại chuyển BLOCKED không làm mất lượng DISPENSE lịch sử đã quan sát khỏi CSV.

## Độ phủ cho thử ML

31 thuốc có thực cấp; 28 thuốc đạt ngưỡng kỹ thuật ban đầu 90 ngày có độ phủ/14 ngày cấp dương. Các thuốc có phát sinh có từ 44 đến 180 ngày có độ phủ. Đây là dữ liệu tổng hợp để thử pipeline, chưa đủ kiểm định mùa vụ năm và không chứng minh chất lượng dự báo tại bệnh viện thực.

## Phạm vi chưa kiểm thử

**Chưa thực hiện kiểm thử chạy API/JPA qua backend Java trong bản bàn giao này.** Các quy tắc được đối chiếu từ source và kiểm tra trực tiếp trên MySQL như trên. Gói có lệnh smoke-api để chạy thêm với backend local và tài khoản thực đang có. Không coi việc kiểm tra source hoặc MySQL là đã chạy toàn bộ test Java hay đã truy cập database của bạn.
