# Căn cứ nghiệp vụ

Đối chiếu source Java, migrations V1–V4, `pom.xml`, `DATABASE.md`, `SCHEMA_DECISIONS.md`, `PHAM_VI_DU_AN.md`, `PLAN_BACKEND.md` và các hợp đồng API M01–M08 đã gửi. Cây file nguồn được ghi SHA-256 trong SOURCE_MANIFEST.json để nhận diện phiên bản. Backend vẫn giữ session/CSRF; script không thêm JWT hoặc sửa backend.

| Căn cứ trong source | Quy tắc đưa vào script |
| --- | --- |
| scheduling: ClinicSlotAdminService, cơ chế slot capacity, booking/lifecycle | Bác sĩ đúng chuyên khoa/phòng, hoạt động, không trùng giờ; hẹn giữ suất và lượt đã nhận không bị đếm đôi; cửa sổ đặt hẹn theo hospital_config |
| reception: ReceptionService, ReceptionOutcomeService | Ngày Việt Nam; patient/slot/room của hẹn khớp lượt; một hẹn tối đa một lượt; queue phòng/ngày và số VOIDED không tái sử dụng |
| outpatient: ClinicalVisitService, DoctorPrescriptionService, PrescriptionDispensingStateService | Đúng bác sĩ được phân công; trạng thái khám; hoàn thành có chẩn đoán; ISSUED mới được cấp; phần chưa nhận là hiện trạng lần kiểm tra gần nhất |
| pharmacy: StockDraftFactory, StockDocumentService, StockBalanceService | 1–100 dòng/phiếu; chỉ POSTED tác động tồn; khóa/kiểu liên kết; tồn theo batch/location/bucket |
| InboundStockService, TransferStockService | Nhập, tồn đầu, chuyển nguồn/đích; cách ly có lý do; giải phóng cách ly cần tiền tố xác nhận của backend |
| DispenseStockService, DispensedQuantityService | COUNTER/AVAILABLE; batch ACTIVE, thuốc hoạt động, expiry sau ngày cấp; tổng cấp không vượt lượng kê |
| PatientReturnService, PatientReturnReferenceService | Trả về QUARANTINE, đúng dòng nguồn POSTED; không vượt lượng nguồn; không mở lại quyền cấp trên đơn cũ |
| UnfilledReviewService | Chưa kiểm tra khác đã kiểm tra; lượng/lý do chưa nhận hợp lệ; không biến hiện trạng thành lịch sử thiếu thuốc |
| StockCorrectionService | Trả/hủy có lý do; counted − book = delta, book đúng số dư tại thời điểm kiểm kê |
| procurement: PurchaseReceiptValidationService và các service request | PHARMACIST lập, ADMIN duyệt; đúng supplier/medicine; không nhận quá lượng duyệt; không nhận sau khi đóng |
| reporting: ClinicalReportService, báo cáo dược và API_M08_REPORTS | Lượt theo arrived_at loại VOIDED, giữ NOT_COMPLETED; tiêu thụ chỉ DISPENSE/POSTED theo occurred_at và medicine qua lô |
| shared/audit, datasource properties, migrations | DATETIME(6) UTC, ngày nghiệp vụ Asia/Ho_Chi_Minh; PK/FK/unique/nullability/enum/precision |

Các tên class là căn cứ đọc quy tắc; script nạp trực tiếp bằng transaction MySQL, không giả rằng nó gọi lại các service Java. Kiểm tra độc lập trước và sau nạp dùng snapshot thực, trong khi kiểm thử MySQL xác minh ràng buộc cơ sở dữ liệu. Phạm vi thực thi nằm trong TEST_RESULTS.md; không đánh đồng rà soát source với chạy toàn bộ test Java.

## Quyết định tạo lịch sử

1. Không sinh riêng từng bảng. Chuỗi gồm lịch → hẹn/tiếp nhận → khám/đơn → cấp thuốc; mua/duyệt/nhập/điều chuyển cấp nguồn cho các lần cấp tương ứng.
2. Không dùng ngày import thay arrived_at/issued_at/occurred_at. Không có lượt, đơn phát hành hoặc phiếu POSTED trong tương lai.
3. Không sửa lô để có lịch sử dài hơn. Chuyển động kho sau created_at, cấp khi còn hạn; lô khóa chỉ vào cách ly/xử lý. OPENING dùng đầu kỳ với lô đã có, các lần nhận sau là RECEIPT.
4. Ngày tạo profile/account bác sĩ được xem là nhập danh mục hồi cứu; kiểm tra practice_start_year. Ngày tạo bệnh nhân, tài khoản PATIENT và lô vẫn được kiểm soát. Nhân viên ADMIN/RECEPTIONIST/PHARMACIST phải đã tồn tại đủ sớm.
5. Đặt bổ sung dựa trên tồn và 28 ngày nhu cầu đã ghi nhận, không đọc nhu cầu tương lai. Nhập lô mới có thể cùng tồn tại với lô cũ; cấp theo FEFO.
6. Replay sổ theo (occurred_at,id), kiểm tra không âm ở mọi thời điểm và snapshot kiểm kê. Phiếu POSTED bất biến; trả/xử lý/điều chỉnh là phiếu mới.
7. Đề nghị mua ở trạng thái cuối có thể đã đóng; RECEIPT trước closed_at vẫn hợp lệ trong lịch sử. Không áp điều kiện closed_at phải NULL ở hiện tại lên mọi lần nhận quá khứ.
8. Bảo toàn nghiệp vụ có sẵn bằng loại các khoảng lịch trùng, phòng/ngày đã có lượt và lô đã có bất kỳ dòng chứng từ nào khỏi phần tạo mới tương ứng.
9. CSV không đưa định danh bệnh nhân vào dự báo vận hành; không cộng nhập/chuyển/trả/hủy thành tiêu thụ; không dùng lượng kê thay lượng thực cấp.

Plan có 18 bảng nghiệp vụ. V3 còn thêm account_password_reset_audit ngoài nhóm 18, không cần seed trong gói. V4 thêm review_note/close_note để giữ riêng lịch sử quyết định, không ghi đè note.

Gói phục vụ dữ liệu M09.01 và phần kiểm tra/xuất chuỗi ban đầu M09.02. M09.03–M09.05, huấn luyện/đánh giá và tích hợp dự báo chưa thực hiện. Giới hạn lịch sử thuốc và tính tổng hợp của dữ liệu được công bố trong README.
