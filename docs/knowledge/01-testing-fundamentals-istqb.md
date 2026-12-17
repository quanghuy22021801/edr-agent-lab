# 01. Nền tảng kiểm thử (theo ISTQB Foundation)

Mục tiêu: nói được bằng lời của mình, và chỉ ra được ví dụ trong chính repo này.

## 1. Khái niệm phải phân biệt được

| Cặp khái niệm | Khác nhau ở đâu |
|---|---|
| **Error → Defect → Failure** | Con người mắc *lỗi* (error) → để lại *khiếm khuyết* trong code (defect/bug) → khi chạy thì gây *hỏng hóc* quan sát được (failure). Tester thấy failure, báo defect. |
| **Verification vs Validation** | Verification: làm *đúng* theo đặc tả chưa ("build the product right"). Validation: làm *đúng thứ* người dùng cần chưa ("build the right product"). |
| **QA vs QC vs Testing** | QA: phòng ngừa, cải tiến *quy trình*. QC: kiểm tra *sản phẩm*. Testing: một hoạt động của QC. |
| **Retest (confirmation) vs Regression** | Retest: chạy lại đúng case đã fail để xác nhận đã sửa. Regression: chạy các case liên quan để chắc chỗ khác không bị hỏng theo. |
| **Severity vs Priority** | Severity: mức độ nghiêm trọng kỹ thuật. Priority: cần sửa gấp đến đâu. Xem ví dụ trong [bug-reports/TEMPLATE.md](../../bug-reports/TEMPLATE.md). |
| **Static vs Dynamic testing** | Static: không chạy code (review tài liệu yêu cầu, review code). Dynamic: chạy phần mềm. Review yêu cầu sớm phát hiện lỗi rẻ nhất. |

## 2. Bảy nguyên tắc kiểm thử

1. Kiểm thử cho thấy *có* lỗi, không chứng minh được *không có* lỗi.
2. Không thể kiểm thử toàn bộ (exhaustive testing): phải chọn bằng rủi ro và kỹ thuật thiết kế.
3. Kiểm thử sớm tiết kiệm chi phí (shift-left).
4. Lỗi thường tập trung ở một số module (defect clustering).
5. Chạy mãi một bộ test thì nó mất tác dụng (pesticide paradox): phải cập nhật test.
6. Kiểm thử phụ thuộc ngữ cảnh: test agent bảo mật khác test web bán hàng.
7. "Không có lỗi" không có nghĩa là hệ thống dùng được (absence-of-errors fallacy).

## 3. Cấp độ và loại kiểm thử

**Cấp độ:** Component (unit) → Integration → System → Acceptance. Dự án này chủ yếu ở mức **System** (endpoint → agent → server), còn `automation/python/tests` là mức **Component**.

**Loại:**
- Functional: phát hiện, phản ứng, cài đặt (TC-DET, TC-INST).
- Non-functional: hiệu năng, độ ổn định, tương thích, khả năng cài đặt (TC-PERF, TC-COMP), bảo mật (TC-SP).
- Black-box (dựa trên đặc tả) và white-box (dựa trên cấu trúc code).
- Change-related: retest và regression (bộ smoke P1 chạy lại mỗi phiên bản).

## 4. Kỹ thuật thiết kế test case (phần hay bị hỏi nhất)

| Kỹ thuật | Ý tưởng | Ví dụ trong repo |
|---|---|---|
| **Equivalence Partitioning (EP)** | Chia dữ liệu thành các lớp mà phần mềm xử lý giống nhau; mỗi lớp test một giá trị | User admin vs user thường (SP-06/07); OS được hỗ trợ vs không (COMP) |
| **Boundary Value Analysis (BVA)** | Lỗi hay nằm ở biên: test giá trị ngay dưới, đúng bằng, ngay trên biên | Buffer offline: queue_size − 1, = queue_size, + 1000 (OFF-03/04/05); ngưỡng CPU 2,00 vs 2,01 trong unit test |
| **Decision Table** | Tổ hợp điều kiện → hành động, tránh bỏ sót tổ hợp | Hành động phản ứng × hệ điều hành (DET-11..19) |
| **State Transition** | Hệ thống có trạng thái; test các chuyển trạng thái hợp lệ và không hợp lệ | Kết nối: Active → Disconnected → Active (OFF-02); Normal → Isolated → Normal (DET-15/16) |
| **Error Guessing** | Dựa trên kinh nghiệm đoán chỗ dễ lỗi | Đường dẫn Unicode, lệch múi giờ, reboot khi offline (COMP-10/11, OFF-08) |
| **Exploratory Testing** | Vừa học vừa thiết kế vừa chạy, theo "charter" có giới hạn thời gian | SP-12, PERF-11 |

**Độ bao phủ:** với EP và BVA, đếm số lớp/biên đã test trên tổng số; với state transition, đếm số chuyển trạng thái đã đi qua.

## 5. Quy trình kiểm thử

Planning → Monitoring & Control → Analysis (test cái gì) → Design (test như thế nào) → Implementation (chuẩn bị dữ liệu, môi trường) → Execution → Completion (báo cáo, rút kinh nghiệm).

Ánh xạ: [TEST-PLAN.md](../../test-plan/TEST-PLAN.md) = planning; các file CSV = design; [LAB-SETUP.md](../../environment/LAB-SETUP.md) = implementation; cột `status` = execution; `edrtest.report` = completion.

**Entry/Exit criteria:** điều kiện để bắt đầu và kết thúc kiểm thử (xem mục 5 của test plan). **Traceability:** yêu cầu (REQ-*) ↔ test case ↔ defect; linter kiểm tra mọi REQ trong CSV đều có trong test plan.

## 6. Vòng đời defect

New → Triaged (Open/Assigned) → In progress → Fixed → Retest → Closed, hoặc Reopened. Các trạng thái khác: Rejected (không phải lỗi), Duplicate, Deferred (để bản sau), Cannot reproduce.

## 7. Mô hình phát triển phần mềm

- **Waterfall:** tuần tự, test ở cuối.
- **V-Model:** mỗi giai đoạn phát triển có một mức test tương ứng (yêu cầu ↔ acceptance, thiết kế hệ thống ↔ system test…).
- **Agile/Scrum:** sprint 1–4 tuần, tester tham gia từ đầu sprint, automation và regression liên tục, Definition of Done có cả tiêu chí test.
- **Test pyramid:** nhiều unit test, ít hơn integration, ít nhất là UI/end-to-end.

## 8. Thi ISTQB CTFL

Chứng chỉ Foundation Level (CTFL) bản 4.0: 40 câu trắc nghiệm, 60 phút, cần đúng 26 câu (65 %). Syllabus và đề mẫu tải miễn phí ở istqb.org. Lệ phí và nơi thi tại Việt Nam: kiểm tra với hội đồng thi ISTQB khu vực trước khi đăng ký.
