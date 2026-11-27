# Hướng dẫn tạo dữ liệu demo cho HTAC Hospital

Cập nhật ngày 12/11/2026. Dành cho Agent tiếp nhận công việc tạo dữ liệu ở phiên làm việc tiếp theo.

Tài liệu này chuyển nội dung phân nhóm bảng từ file Word “Docs HTAC Hospital.docx” sang Markdown, đồng thời bổ sung bối cảnh dự án, ràng buộc dữ liệu và cách bàn giao. Mục tiêu là tạo dữ liệu có thể sử dụng với backend hiện tại để xây dựng và demo frontend.

## 1 Bối cảnh và phạm vi công việc

- HTAC Hospital là hệ thống quản lý khám ngoại trú và dược cho một bệnh viện.
- Backend sử dụng Java, Spring Boot, Spring Security, JPA/Hibernate, MySQL và Flyway.
- Theo chủ dự án, backend đã triển khai đến M08. Giữ nguyên backend, cấu trúc database và luồng nghiệp vụ đã hoàn thiện.
- Ưu tiên hoàn thiện phần web. M09 cùng hai mô hình dự báo lượng khám và nhu cầu thuốc, cũng như dữ liệu huấn luyện cho chúng, được triển khai ở phiên riêng.
- Ưu tiên hiện tại là nhóm dữ liệu nền. Chỉ triển khai dữ liệu nghiệp vụ khi yêu cầu của phiên tiếp theo bao gồm phần đó.

Tài liệu này là hướng dẫn tạo dữ liệu, không chứa SQL hay script thực thi. Những quyết định mới của chủ dự án trong phiên tiếp theo được ưu tiên áp dụng.

## 2 Các nguồn Agent cần đọc trước khi sinh dữ liệu

Đọc các file trong repository được cung cấp ở phiên thực hiện, dùng đường dẫn tương đối từ thư mục gốc dự án:

| Nguồn | Mục đích |
|---|---|
| `src/main/resources/db/migration/*.sql` | Xác định schema thực tế sau toàn bộ migration, khóa ngoại, khóa duy nhất, CHECK và giá trị mặc định |
| `src/main/java/com/htac_backend/modules/**/entity/*.java` | Đối chiếu kiểu dữ liệu, ánh xạ cột và enum |
| Các DTO và service trong module liên quan | Kiểm tra validation và quy tắc nghiệp vụ mà database không tự kiểm soát |
| `src/main/java/com/htac_backend/security/SecurityConfig.java` | Kiểm tra PasswordEncoder, session, CSRF nếu tạo dữ liệu qua API |
| `docs/DATABASE.md`, `docs/SCHEMA_DECISIONS.md` | Hiểu thiết kế và các quyết định về dữ liệu |
| `docs/PHAM_VI_DU_AN.md`, `docs/PLAN_BACKEND.md` | Giữ đúng phạm vi và tiến độ |
| Các file `docs/API_*.md` | Đối chiếu API có sẵn và thứ tự thao tác |

Migrations và code hiện hành là căn cứ để xác định dữ liệu hợp lệ. Không suy đoán cấu trúc bảng chỉ từ tên hoặc từ tài liệu thiết kế cũ.

Bản code đã rà soát có migrations V1 đến V4. Ví dụ, V2 bổ sung cặp trường xác minh đăng ký của bệnh nhân; V3 bổ sung `credential_version` và bảng audit đặt lại mật khẩu; V4 bổ sung ghi chú duyệt và kết thúc đề nghị mua. Khi nhận source mới, phải kiểm tra thêm các migration phát sinh.

18 bảng được phân nhóm dưới đây là phạm vi dữ liệu danh mục và nghiệp vụ của tài liệu, không phải khẳng định toàn bộ database chỉ có 18 bảng. Không tự sinh lịch sử Flyway hoặc audit đặt lại mật khẩu để làm đầy dữ liệu.

## 3 Nhóm dữ liệu nền có thể chuẩn bị trước

### 3.1 Năm bảng ổn định phù hợp với SQL seed

| Bảng | Nội dung dữ liệu | Điều kiện cần giữ |
|---|---|---|
| `hospital_config` | Cấu hình chung của bệnh viện | Một bản ghi với `id = 1`; số ngày cho phép đặt trước phải dương |
| `specialty` | Danh sách chuyên khoa | Mã chuyên khoa duy nhất; tên rõ nghĩa; có trạng thái hoạt động |
| `clinic_room` | Danh sách phòng khám | Mã phòng duy nhất; tham chiếu chuyên khoa đã tồn tại |
| `medicine` | Danh mục thuốc | Mã thuốc duy nhất; đủ tên, hoạt chất, hàm lượng, dạng bào chế và đơn vị cơ sở |
| `supplier` | Danh sách nhà cung cấp | Mã nhà cung cấp duy nhất; thông tin liên hệ phù hợp dữ liệu demo |

Có thể seed trực tiếp các bảng này, nhưng vẫn phải tuân thủ validation của backend. Ví dụ, `minimum_stock` và `lead_time_days` của thuốc không được âm.

### 3.2 Bốn bảng có thể seed nhưng phải đúng liên kết

| Bảng | Nội dung dữ liệu | Điều kiện cần giữ |
|---|---|---|
| `user_account` | Tài khoản với 5 vai trò | Vai trò thuộc `ADMIN`, `RECEPTIONIST`, `DOCTOR`, `PHARMACIST`, `PATIENT`; username duy nhất; mật khẩu phải được mã hóa đúng |
| `doctor_profile` | Hồ sơ bác sĩ | `user_id` là khóa chính đồng thời tham chiếu tài khoản `DOCTOR`; chuyên khoa phải tồn tại |
| `patient` | Hồ sơ bệnh nhân | Có thể không có tài khoản; nếu có, liên kết đúng tài khoản `PATIENT` và không dùng một tài khoản cho nhiều hồ sơ |
| `medicine_batch` | Lô thuốc | Tham chiếu đúng thuốc; cặp `medicine_id, batch_number` duy nhất; ngày hết hạn và trạng thái hợp lệ |

**Tạo lô thuốc không tạo ra tồn kho.** `medicine_batch` chỉ mô tả lô. Muốn demo nhập, chuyển hoặc cấp thuốc thì cần thêm nghiệp vụ kho hợp lệ ở nhóm tiếp theo.

### 3.3 Thứ tự phụ thuộc khi chuẩn bị dữ liệu nền

1. Kiểm tra migrations đã chạy và tài khoản quản trị đã có từ cơ chế bootstrap.
2. Chuẩn bị tài khoản cần thiết; giữ nguyên tài khoản đã tồn tại và không tự đặt lại mật khẩu của chúng.
3. Chuẩn bị cấu hình bệnh viện, chuyên khoa, thuốc và nhà cung cấp.
4. Tạo phòng khám sau chuyên khoa.
5. Tạo hồ sơ bác sĩ sau tài khoản bác sĩ và chuyên khoa.
6. Tạo hồ sơ bệnh nhân sau tài khoản bệnh nhân nếu có liên kết.
7. Tạo lô thuốc sau danh mục thuốc.

Không mặc định ID trong database liên tiếp hoặc bắt đầu từ 1, ngoại trừ bản ghi singleton `hospital_config`. Ánh xạ quan hệ bằng mã nghiệp vụ, username hoặc ID trả về khi tạo.

## 4 Nhóm dữ liệu nghiệp vụ nên tạo bằng script theo kịch bản

Không insert rời rạc chín bảng này rồi ghép liên kết sau. Cần tạo theo một luồng có cùng bệnh nhân, bác sĩ, ca khám, thuốc và thời điểm.

| Bảng | Ý nghĩa | Ràng buộc khiến việc insert độc lập dễ sai |
|---|---|---|
| `clinic_slot` | Khung giờ khám | Bác sĩ và phòng đúng chuyên khoa, đang hoạt động; lịch bác sĩ và phòng không chồng giờ; thời gian và sức chứa hợp lệ; ngày phù hợp lúc demo |
| `appointment` | Lịch hẹn online | Đúng bệnh nhân và khung khám; `PENDING` và `CONFIRMED` giữ suất; kiểm soát sức chứa và thời điểm xác nhận, kết thúc |
| `medical_visit` | Lượt khám | Khớp bệnh nhân, lịch hẹn nếu có, khung và phòng; số thứ tự duy nhất theo phòng/ngày; trạng thái và các mốc thời gian nhất quán |
| `prescription` | Đơn thuốc | Đúng lượt và bác sĩ phụ trách; trạng thái `DRAFT`, `ISSUED`, `CANCELLED` phù hợp thời điểm phát hành và điều kiện hủy |
| `prescription_item` | Chi tiết đơn thuốc | Không trùng thuốc trong cùng đơn; lượng kê hợp lệ; lượng chưa nhận phù hợp lượng đã cấp và kết quả kiểm tra của dược sĩ |
| `stock_document` | Phiếu nghiệp vụ kho | Mỗi loại phiếu có điều kiện riêng về nguồn, đích, nhà cung cấp, đơn thuốc hoặc đề nghị mua; chỉ `POSTED` tác động tồn |
| `stock_document_item` | Chi tiết phiếu kho | Đúng phiếu, lô, thuốc và dòng đơn; không xuất quá tồn, cấp quá lượng kê hoặc trả quá lượng đã cấp |
| `purchase_request` | Đề nghị mua thuốc | Đúng luồng lập, gửi, duyệt hoặc từ chối, theo dõi nhận hàng và kết thúc; đúng người thực hiện và thời điểm |
| `purchase_request_item` | Chi tiết đề nghị mua | Thuộc đúng đề nghị; mỗi thuốc một dòng; lượng nhận qua phiếu nhập liên kết không vượt lượng duyệt |

Tên bảng đã được chuẩn hóa theo migration: `stock_document_item`. Trạng thái lịch hẹn là `PENDING`.

### 4.1 Các giá trị trạng thái phải dùng đúng

| Đối tượng | Giá trị hợp lệ |
|---|---|
| Ca khám | `OPEN`, `CLOSED` |
| Lịch hẹn | `PENDING`, `CONFIRMED`, `COMPLETED`, `NOT_COMPLETED` |
| Lượt khám | `WAITING`, `IN_PROGRESS`, `COMPLETED`, `NOT_COMPLETED`, `VOIDED` |
| Đơn thuốc | `DRAFT`, `ISSUED`, `CANCELLED` |
| Lô thuốc | `ACTIVE`, `BLOCKED` |
| Phiếu kho | `DRAFT`, `POSTED`, `CANCELLED` |
| Đề nghị mua | `DRAFT`, `PENDING`, `APPROVED`, `REJECTED`, `CANCELLED` |

Đây là tập giá trị hợp lệ, không phải mô tả mọi bước chuyển trạng thái đều được phép. Script phải làm theo service hiện có. Không tự thêm trạng thái như `DONE`, `PAID` hoặc `RECEIVED` vào các cột trên.
