# HTAC — Script sinh dữ liệu nghiệp vụ

Phiên bản 1.0.0, đối chiếu source và migrations V1–V4 đã cung cấp ngày 13/11/2026.

Script Python đọc **ID thực tế trong database**, mô phỏng luồng nghiệp vụ theo thời gian, kiểm tra độc lập rồi INSERT chín bảng trong **một transaction InnoDB**. Không sửa backend và không đưa dữ liệu demo vào Flyway migration. Đây là công cụ nạp lịch sử hàng loạt, không gọi API ghi từng lượt và không thực thi trực tiếp service Java.

## 1. Phạm vi

| Bảng được INSERT | Nội dung |
| --- | --- |
| clinic_slot | Phân công bác sĩ/phòng/ca |
| appointment | Đặt hẹn và kết quả hẹn |
| medical_visit | Tiếp nhận, hàng đợi, kết quả khám |
| prescription | Đơn, phát hành, kiểm tra cấp thuốc |
| prescription_item | Thuốc kê và phần chưa nhận |
| purchase_request | Đề nghị, duyệt, đặt mua, kết thúc nhận |
| purchase_request_item | Thuốc và lượng đề nghị |
| stock_document | Nhập, điều chuyển, cấp, trả, xử lý, kiểm kê |
| stock_document_item | Chi tiết theo lô và liên kết nguồn |

Chín bảng nền chỉ được đọc: `hospital_config`, `specialty`, `clinic_room`, `medicine`, `supplier`, `user_account`, `doctor_profile`, `patient`, `medicine_batch`. Giữ nguyên tài khoản, mật khẩu, bệnh nhân, lô, hạn dùng và audit. Không ghi bảng audit đặt lại mật khẩu hoặc flyway_schema_history.

Mặc định sinh **180 ngày lịch sử**, phần nghiệp vụ đã xảy ra trong ngày chạy và tối đa **14 ngày lịch tương lai**, theo giới hạn đặt hẹn của hospital_config. Cường độ 260 lượt/ngày làm việc trước các hệ số; số thực tế thay đổi theo thứ, mùa, phòng, sức chứa và dữ liệu nền. Làm việc thứ Hai–thứ Bảy, ca 08:00–11:30 và 13:30–17:00 giờ Việt Nam.

Kịch bản có hẹn/đi trực tiếp, tái khám, không kê thuốc, vắng hẹn, bỏ khám, hủy tiếp nhận, đơn nháp/đã phát hành/đã hủy, cấp thiếu, cấp nhiều lô khi có nguồn, trả thuốc cách ly, nhận hàng từng đợt và kiểm kê. Có đủ tám loại phiếu kho khi khoảng dữ liệu/lô cho phép.

**Dữ liệu được sinh là dữ liệu tổng hợp**, không phải số liệu đã quan sát từ bệnh viện. Phân bố thứ/mùa và số lượng là giả định mô phỏng. Đơn mẫu không được thẩm định để làm hướng dẫn điều trị hoặc huấn luyện mô hình kê đơn/chẩn đoán. Gói phục vụ demo vận hành và thử pipeline hai bài toán dự báo.

## 2. Cài đặt trên Windows

Cần Python **3.11+**, MySQL **8.0.16+**, đủ migrations V1–V4 và chín bảng nền đã seed. Phiên bản này không hỗ trợ MariaDB.

Giải nén vào một thư mục riêng, ví dụ `D:\HIS\backend_his\seed\htac_workflow_seed`, rồi mở PowerShell tại đó:

```powershell
py -3 --version
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
Copy-Item config.example.json config.json
```

Nếu máy dùng `python` thay `py`, dùng `python -m venv .venv`. Các lệnh dưới gọi thẳng Python trong môi trường ảo, không cần chạy Activate.ps1.

Sửa `database.host`, `port`, `database`, `user` trong `config.json` theo cấu hình thực của bạn. Mật khẩu không ghi trong JSON: mỗi lần kết nối sẽ hỏi bằng ô nhập ẩn. Có thể cung cấp qua biến môi trường `HTAC_DB_PASSWORD` nếu bạn đã quản lý biến đó.

Tài khoản MySQL cần đọc 18 bảng, INSERT chín bảng đích và quyền locking read phù hợp server. Có thể dùng tài khoản local backend hiện tại. Script không cấp quyền, không CREATE/ALTER/DROP bảng, không UPDATE/DELETE bản ghi cũ và không tắt FK/CHECK.

**Tạm dừng backend và các tác vụ ghi database trong lúc plan/apply.** Hãy lưu bản sao hiện trạng trước lần nạp đầu tiên. Khóa và đối chiếu snapshot của script không thay thế việc dừng các tác vụ ghi đồng thời khác.

## 3. Chạy theo thứ tự

### Bước 1 — Kiểm tra nền, chỉ đọc

```powershell
.\.venv\Scripts\python.exe seed.py inspect --config config.json
```

Bộ nền dự kiến: 62 doctor, 10.000 patient, 450 batch, 150 medicine, 24 room, 12 specialty, 12 supplier. Số user có thể hơn 3.078 vì có bootstrap/tài khoản khác. Script không giả định ID bắt đầu từ 1 hoặc các số lượng phải khớp cứng; lấy liên kết thực tế từ database.

### Bước 2 — Lập plan, chưa ghi database

```powershell
.\.venv\Scripts\python.exe seed.py plan --config config.json
```

Đọc `generated/generation_report.json` để xem số dòng, các phép kiểm tra và ngày bắt đầu có lô hợp lệ theo thuốc. `inventory_expected.json` là tồn dự kiến; `demo_manifest.json` chứa ID để mở thử frontend, không chứa mật khẩu.

`plan.json.gz` là bộ dữ liệu đã chốt; không cần tự giải nén. `plan.sha256` phát hiện file bị thay đổi. Lập lại cùng thư mục/cấu hình sẽ giữ plan cũ. Giữ nguyên thư mục này cho apply/verify/export.

### Bước 3 — Nạp dữ liệu

```powershell
.\.venv\Scripts\python.exe seed.py apply --config config.json
```

Đây là lệnh ghi. Script kiểm tra checksum, schema và dấu vân tay dữ liệu nền/nghiệp vụ so với thời điểm plan, sau đó INSERT chín bảng theo thứ tự FK. Đọc lại và kiểm tra trước COMMIT; lỗi trước COMMIT rollback toàn bộ lần nạp. Khoảng trống AUTO_INCREMENT sau rollback là bình thường.

Kết quả thành công có thông báo `THANH_CONG: đã COMMIT...` và `generated/apply_report.json`. Nếu mất kết nối quanh COMMIT, chạy lại **apply với cùng plan**. Nếu dữ liệu đã đủ và khớp, script không INSERT thêm. Không đổi seed/xóa plan để xử lý trường hợp này.

### Bước 4 — Đối chiếu dữ liệu thực

```powershell
.\.venv\Scripts\python.exe seed.py verify --config config.json
```

Kết quả ở `generated/verification_report.json`. Chạy ngay sau nạp, trước khi dùng frontend sửa các bản ghi. Verify đối chiếu chính xác với plan gốc; thao tác hợp lệ sau này có thể làm đối chiếu không còn khớp. Script không tự hoàn nguyên thay đổi.

### Bước 5 — Xuất dữ liệu ngày

```powershell
.\.venv\Scripts\python.exe seed.py export --config config.json
```

Tạo `visits_daily.csv`, `medicines_daily.csv`, `coverage_report.json`. Export đọc dữ liệu thực trong database, gồm cả nghiệp vụ cũ nằm trong khoảng lọc, và yêu cầu dữ liệu vừa nạp còn khớp plan. Ngày hiện tại chưa hoàn tất bị loại khỏi CSV. Gói chưa chạy mô hình.

Sau verify/export, khởi động lại backend bình thường để dùng frontend.

### Tùy chọn — Kiểm thử đọc API

Khi backend local đang chạy:

```powershell
$env:HTAC_DEMO_PASSWORD = 'Htac@2026'
.\.venv\Scripts\python.exe seed.py smoke-api --config config.json
Remove-Item Env:HTAC_DEMO_PASSWORD
```

Mật khẩu trên là mật khẩu demo trong các seed tài khoản trước; nếu đã đổi, dùng mật khẩu hiện tại. Script không tạo/đổi/reset mật khẩu. `api.base_url` mặc định `http://localhost:8080`. Lệnh đăng nhập qua session/CSRF, đọc báo cáo, hàng chờ, tồn, thực cấp và lịch sử bệnh nhân; không gọi API ghi nghiệp vụ.

Có thể thêm `api.accounts` để chọn tài khoản/biến mật khẩu riêng theo role, ví dụ giá trị của accounts:

```json
{"ADMIN":{"username":"qt.nguyen.trung.kien","password_env":"HTAC_ADMIN_PASSWORD"}}
```

Đặt biến tương ứng trong môi trường trước khi chạy. Tài khoản DOCTOR mặc định lấy từ lượt đang chờ/đang khám; nếu không có lượt loại này và không cấu hình riêng, phần DOCTOR được bỏ qua. Phạm vi API đã/chưa thực thi được ghi trong `TEST_RESULTS.md`.

## 4. Thay đổi quy mô trước khi nạp

Ví dụ lập bộ khác với 365 ngày và cường độ 320 lượt/ngày:

```powershell
.\.venv\Scripts\python.exe seed.py plan --config config.json --history-days 365 --daily-visits 320 --out generated_365
.\.venv\Scripts\python.exe seed.py apply --config config.json --out generated_365
.\.venv\Scripts\python.exe seed.py verify --config config.json --out generated_365
.\.venv\Scripts\python.exe seed.py export --config config.json --out generated_365
```

`--history-days`, `--daily-visits`, `--future-days`, `--seed` quyết định nội dung khi plan. Apply đọc bộ đã chốt, không sinh lại theo tham số mới. Dùng nhất quán `--out`. Sức chứa/độ dài ca giới hạn số khám; tăng cường độ không thể vượt giới hạn này.

`working_weekdays`: 0=thứ Hai, ..., 6=Chủ Nhật. `day_multipliers` điều chỉnh ngày lễ/nghỉ riêng theo cơ sở; 0 bỏ lịch khám ngày đó. Các hệ số mặc định không phải lịch nghỉ đã xác minh cho bệnh viện thực.

`--as-of 2026-11-13T03:00:00Z` dành cho tái lập kiểm thử, không được lớn hơn đồng hồ MySQL. Tái lập cần cùng snapshot, cấu hình, thời điểm tham chiếu, script và phiên bản Python/thư viện. Giữ plan là cách chạy lại đúng bộ, không phụ thuộc việc sinh ngẫu nhiên lần nữa.

## 5. Quy tắc được kiểm tra

| Nhóm | Kiểm soát |
| --- | --- |
| Khóa/liên kết | ID thực, mã duy nhất, FK, số lượng/độ dài/precision theo schema |
| Lịch | Bác sĩ đúng chuyên khoa, hoạt động; phòng hoạt động; không trùng phòng/bác sĩ; sức chứa không cộng hai lần hẹn đã nhận |
| Tiếp đón | Đúng hồ sơ/hẹn/ca/ngày; một hẹn tối đa một lượt; queue theo thời điểm đến, không dùng lại số VOIDED |
| Khám/đơn | Đúng bác sĩ; mốc bắt đầu/kết thúc; hoàn thành có chẩn đoán; thuốc duy nhất trong đơn; ISSUED mới được cấp |
| Kho | Chỉ POSTED tác động tồn; không âm tại **mọi tiền tố thời gian**, không chỉ tổng cuối |
| Cấp | COUNTER/AVAILABLE; batch ACTIVE và chưa hết hạn; đúng thuốc/dòng đơn; sau phát hành; tổng cấp không quá kê |
| Trả | Đúng dòng DISPENSE POSTED nguồn/lô/đơn; không vượt nguồn; về QUARANTINE; không mở lại quyền cấp trên đơn cũ |
| Mua/nhập | PHARMACIST lập, ADMIN duyệt; đúng supplier/medicine; không nhận quá duyệt hoặc sau khi đóng đề nghị |
| Kiểm kê | Book đúng số dư tại thời điểm kiểm kê; delta = counted − book |
| Audit | UTC DATETIME(6), ngày Việt Nam; nhân viên tồn tại đủ sớm; không chuyển động kho trước created_at của lô |

Hồ sơ bác sĩ mới seed được xem là **nhập danh mục hồi cứu**: ngày tạo account/profile không phải ngày bắt đầu hành nghề. Lịch sử phân công dựa trên `practice_start_year`. Đây là giả định được công bố; script không sửa audit nền. Ngày tạo bệnh nhân, tài khoản PATIENT và lô thuốc vẫn được ràng buộc chặt.

## 6. Nếu đã có dữ liệu ở chín bảng đích

Mục tiêu chính là nạp lần đầu sau chín bảng nền. Script giữ nguyên bản ghi cũ, bỏ lịch trùng phòng/bác sĩ và bỏ phòng/ngày đã có lượt để bảo toàn queue. Kho mới chỉ dùng lô **chưa có bất kỳ dòng chứng từ nào**, kể cả DRAFT/CANCELLED, để không làm sai snapshot kiểm kê hay trạng thái đơn cũ. Vì vậy quy mô có thể giảm nếu nhiều lô đã được dùng.

Nếu không còn lô chưa dùng đủ điều kiện, hoặc dữ liệu thay đổi giữa plan/apply, script dừng. Không có chức năng tự dọn/xóa/ghi đè để chạy lại. Đây không phải cron sinh thêm dữ liệu mỗi ngày cho database đang vận hành. Không đổi seed để chồng nhiều bộ lịch sử; hãy chuẩn bị database demo riêng nếu muốn thay toàn bộ dataset.

## 7. Cách dùng cho ML và giới hạn

Kịch bản hiện tại dùng **31 mã thuốc** trong danh mục 150. Không ép mọi thuốc phát sinh nhu cầu giả. Chọn thuốc có độ phủ từ báo cáo thay vì huấn luyện cả danh mục mặc định.

**Lượt khám:** đếm theo arrived_at, loại VOIDED, giữ NOT_COMPLETED theo M08; không dùng số hẹn thay số đã đến.

**Thuốc:** lượng kê từ đơn ISSUED theo issued_at; lượng thực cấp chỉ từ DISPENSE/POSTED theo occurred_at và medicine qua batch. Không cộng TRANSFER, PATIENT_RETURN, DISPOSAL, DRAFT/CANCELLED vào tiêu thụ. Số lượng theo base_unit, không tự quy đổi hộp/vỉ.

`has_stock_history=0` và ô dispensed trống trước nguồn nhập khả dụng hợp lệ đầu tiên. Nhập cách ly/hết hạn không tạo độ phủ khả dụng. Dữ liệu cũ có DISPENSE POSTED cũng là bằng chứng lịch sử thực cấp, kể cả lô hiện tại đã khóa. Sau mốc có độ phủ, thực cấp 0 không chứng minh nhu cầu bằng 0: có thể hết thuốc hoặc mua ngoài.

Các lô còn hạn trong bộ nền chỉ bắt đầu có mốc tạo từ khoảng **tháng 5/2026**, nhiều thuốc còn ngắn hơn. Tăng số ngày khám không tạo được vài năm lịch sử cấp thuốc hợp lệ khi vẫn giữ nguyên lô nền. Mặc định 180 ngày phục vụ thử pipeline, chưa đủ kiểm định mùa vụ năm. Muốn dữ liệu nhiều năm cần bổ sung lô lịch sử theo thiết kế riêng hoặc dữ liệu vận hành thực.

`coverage_report.json` có ngày có nguồn, số ngày có độ phủ và ngày cấp dương theo thuốc. Cờ `enough_for_initial_experiment` dùng ngưỡng kỹ thuật 90 ngày có độ phủ/14 ngày cấp dương để lọc thử; không khẳng định đủ chất lượng thống kê. Khi làm ML, chia tập theo thời gian; đặc trưng chỉ dùng quá khứ. Không dùng unfilled_quantity hiện tại làm nhãn thiếu thuốc lịch sử. Đánh giá bằng dữ liệu tổng hợp không chứng minh độ chính xác tại bệnh viện thực.

### Schema CSV

| Cột | Ý nghĩa |
| --- | --- |
| date | Ngày Việt Nam YYYY-MM-DD, trong [history_start, history_end) |
| visits: weekday, configured_workday | Thứ 0–6 và cờ thuộc working_weekdays; không phải nhãn ngày nghỉ đã khảo sát |
| visits: visits | Tổng lượt không VOIDED |
| visits: completed, not_completed | Số lượt tương ứng hai trạng thái |
| medicines: medicine_id, medicine_code, base_unit | ID thực, mã danh mục, đơn vị |
| medicines: has_stock_history | Cờ độ phủ nguồn khả dụng/quan sát thực cấp |
| medicines: prescribed_quantity | Lượng ISSUED theo ngày phát hành |
| medicines: dispensed_quantity | Lượng DISPENSE/POSTED theo ngày xảy ra; trống trước độ phủ |

CSV là UTF-8 BOM để mở tiếng Việt trên Excel, không chứa tên/CCCD/ngày sinh/địa chỉ/mã bệnh nhân. Đây là dữ liệu đầu vào thô cho bước ML sau, chưa có mô hình hoặc kết quả dự báo.

## 8. File và xử lý sự cố

`seed.py`: CLI/DB/plan/transaction/export. `workflow.py`: mô phỏng sự kiện. `validation.py`: kiểm tra độc lập. `common.py`: cột/kiểu/ngày. `scenarios.json`: chuyên khoa/thuốc. `smoke_api.py`: đọc API tùy chọn. `SOURCE_REVIEW.md`: căn cứ source. `TEST_RESULTS.md`: kết quả thực thi của bản bàn giao.

Có thể chạy bộ thử sửa dữ liệu **trong RAM**, chỉ SELECT database:

```powershell
.\.venv\Scripts\python.exe tests/check_guards.py --config config.json --out generated
```

Bộ thử làm sai chuyên khoa, lượng cấp, ngày khám và supplier để xác nhận validator từ chối. Không ghi các bản ghi sai vào database. Với bộ cực nhỏ thiếu chứng từ/ca tương ứng, có thể không đủ mẫu cho bộ thử này; không dùng lỗi thiếu mẫu đó thay cho kết luận tính hợp lệ của dữ liệu.

| Vấn đề | Xử lý |
| --- | --- |
| Thiếu pymysql/cryptography/timezone | Cài requirements bằng đúng Python trong .venv |
| Access denied/connection refused | Đối chiếu host/port/database/user/mật khẩu; dùng 127.0.0.1 cho TCP local |
| Thiếu V4/không phải InnoDB | Áp dụng đúng migrations bằng backend, giữ các ràng buộc |
| Thiếu mã thuốc/bác sĩ phù hợp | Đối chiếu nền và scenarios.json; script không tự tạo ID/mã bù |
| Thiếu nhân viên tồn tại đủ sớm | Giảm history_days hoặc đối chiếu audit nền, không backdate để vượt lỗi |
| Bảng thay đổi sau plan | Dừng tác vụ ghi, lập plan mới ở --out khác; không dùng plan lỗi thời |
| ID trùng/dữ liệu một phần | Đối chiếu database/plan gốc, không tự xóa bản ghi |
| Đã có mã lần sinh | Dùng apply/verify với thư mục ban đầu |
| Verify lệch sau thao tác frontend | Bản ghi đã thay đổi so với snapshot; script không tự ghi đè |
| API 401/403/404 | Đối chiếu tài khoản, mật khẩu, base_url, role và phiên bản backend |

Không cần chạy lại ba SQL nền. Giữ thư mục generated và cấu hình của lần nạp thành công để truy vết; không commit mật khẩu, .venv hoặc dữ liệu generated lên Git chung.
