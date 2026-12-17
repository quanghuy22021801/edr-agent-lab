# 04. Kiến trúc EDR và cơ chế tự bảo vệ

Hiểu sản phẩm thì mới biết nên test chỗ nào. Đây là phần giúp bạn khác hẳn một tester thông thường.

## 1. Các thành phần của một agent EDR

| Thành phần | Windows | Linux | Tester cần nghĩ tới |
|---|---|---|---|
| Thu thập ở kernel | Driver: minifilter (file), callback tạo tiến trình/luồng/nạp image, callback registry, WFP (mạng) | eBPF, kprobe, fanotify, audit | Ổn định (lỗi kernel = màn hình xanh hoặc kernel panic), hiệu năng |
| Thu thập ở user mode | ETW (Event Tracing for Windows), Event Log, AMSI | auditd, journald, /proc | Mất sự kiện khi tải cao |
| Service chính | Xử lý, lọc, phát hiện cục bộ, hàng đợi, gửi lên server | | CPU, RAM, hàng đợi offline |
| Giao tiếp server | TLS, heartbeat/keepalive, nhận policy, nhận lệnh phản ứng | | Mất kết nối, kết nối lại, gửi bù |
| Phản ứng | Kill, quarantine, cách ly mạng, xóa persistence, rollback | | Đúng mục tiêu, ghi log, hoàn tác được |
| Updater | Cập nhật agent và bộ luật | | Upgrade, rollback |

Wazuh agent (sản phẩm được test trong lab) thu thập ở user mode: đọc event log, FIM, rootcheck, inventory, cộng với active response. EDR thương mại có thêm driver kernel và lớp tự bảo vệ, nên nhiều case SP sẽ "Fail theo thiết kế". Ghi nhận khoảng trống đó chính là kết quả kiểm thử có giá trị.

## 2. Phương pháp phát hiện

- **Signature / hash:** nhanh, chính xác với mẫu đã biết; bỏ sót biến thể. EICAR thuộc loại này.
- **IOC:** IP, domain, hash từ threat intelligence.
- **Hành vi (behavioral rules):** chuỗi sự kiện, ví dụ Office sinh ra PowerShell có mã hóa, tạo Run key. Đây là lõi của EDR.
- **Machine learning:** chấm điểm file hoặc hành vi.

Khi test phát hiện, luôn kiểm tra cả **true positive** (DET-01..08), **false positive** (DET-10) và **độ trễ** (DET-09).

## 3. Tự bảo vệ (self-protection / anti-tamper)

Kẻ tấn công có quyền admin thường tìm cách tắt EDR trước. Các lớp bảo vệ thường gặp:

| Cơ chế | Chống lại |
|---|---|
| Tiến trình PPL (antimalware), driver ELAM | Kill tiến trình, đọc hay ghi bộ nhớ, inject |
| Kernel callback chặn mở handle (`ObRegisterCallbacks`) | `taskkill`, Process Explorer kill |
| Minifilter bảo vệ thư mục cài đặt | Xóa hoặc sửa binary, config |
| Registry callback bảo vệ khóa service | `sc config start= disabled` |
| Mật khẩu hoặc token gỡ cài đặt | `msiexec /x` |
| Watchdog: hai tiến trình canh nhau | Kill một tiến trình |
| Báo cáo can thiệp lên server | Mọi trường hợp chặn không được thì ít nhất phải *được thấy* |
| Phát hiện mất heartbeat | Chặn tường lửa, tắt mạng |

Kịch bản test tương ứng nằm ở [TC-SP](../../test-cases/TC-SP-self-protection.csv). Cách nghĩ của tester: *"Với quyền admin cục bộ, có cách nào làm agent im lặng mà server không biết không?"* Mỗi cách tìm được là một defect mức High.

## 4. Hoạt động khi mất kết nối

- Agent tiếp tục thu thập và phát hiện cục bộ theo policy đã lưu.
- Sự kiện vào **hàng đợi** (bộ nhớ hoặc đĩa), có giới hạn kích thước.
- Kết nối lại: gửi bù, giữ timestamp gốc, không trùng lặp.
- Vượt giới hạn: phải bỏ có kiểm soát và ghi cảnh báo, không được crash hay mất toàn bộ.

Với Wazuh, hàng đợi phía agent là `client_buffer` (cấu hình `queue_size`, `events_per_second`), nằm trong bộ nhớ. Vì vậy OFF-08 (khởi động lại máy khi offline) quan trọng: hàng đợi trong RAM sẽ mất khi restart. Kiểm tra giá trị mặc định trong tài liệu đúng phiên bản bạn dùng.

## 5. Chạy chung với phần mềm diệt virus khác

- Hai sản phẩm cùng quét một file gây CPU cao, khóa file, có khi deadlock.
- Minifilter có "altitude" (thứ tự xếp chồng); xung đột có thể gây treo.
- Defender tự chuyển sang **passive mode** khi có AV khác đăng ký với Windows Security Center (trên máy trạm).
- Giải pháp thường là **exclusion** lẫn nhau, và đó là nội dung phải ghi vào user guide (COMP-08).

## 6. Các bài kiểm thử công khai

AV-TEST, AV-Comparatives, SE Labs và MITRE ATT&CK Evaluations đánh giá sản phẩm theo các tiêu chí: tỉ lệ phát hiện, false positive, ảnh hưởng hiệu năng (thời gian copy file, mở ứng dụng, cài phần mềm) và khả năng nhìn thấy từng bước tấn công. Đọc phương pháp của họ để học cách thiết kế bộ test hiệu năng và phát hiện cho chuẩn.

## 7. Thuật ngữ của mảng (phải nói rõ được sự khác nhau)

| Thuật ngữ | Là gì | Quan hệ với agent |
|---|---|---|
| **AV (antivirus)** | Chặn mã độc đã biết, chủ yếu bằng chữ ký | Thế hệ đầu của bảo vệ máy trạm |
| **EPP** (Endpoint Protection Platform) | AV + firewall máy trạm + kiểm soát thiết bị, tập trung vào **ngăn chặn** | Cùng agent hoặc agent riêng |
| **EDR** (Endpoint Detection & Response) | Ghi lại hành vi trên máy, **phát hiện** tấn công vượt qua ngăn chặn, cho phép **điều tra và phản ứng** (cô lập, kill, quarantine) | Chính là loại agent trong lab |
| **XDR** (Extended Detection & Response) | Mở rộng EDR sang email, mạng, cloud, danh tính, và tương quan chung trên một nền tảng | Agent EDR là một nguồn dữ liệu của XDR |
| **NDR** | Phát hiện dựa trên lưu lượng mạng | Bổ sung cho EDR (như Suricata trong lab SOC cũ) |
| **SIEM** | Thu thập, lưu, tìm kiếm, tương quan log từ mọi nguồn | Wazuh manager + indexer đóng vai trò này; Splunk, QRadar, Sentinel cũng vậy |
| **SOAR** | Tự động hóa quy trình phản ứng theo playbook (làm giàu IOC, mở ticket, gọi lệnh cô lập) | Gọi API của EDR để thực hiện phản ứng |
| **SOC** | Đội ngũ và quy trình giám sát 24/7 | Người dùng cuối của dữ liệu agent |
| **MDR** | Dịch vụ SOC thuê ngoài, thường kèm EDR của nhà cung cấp | Mô hình kinh doanh phổ biến ở các công ty bảo mật Việt Nam |

Một câu tóm tắt để trả lời phỏng vấn: *"Agent EDR thu thập và phản ứng trên máy trạm; SIEM gom dữ liệu từ mọi nguồn; SOAR tự động hóa phản ứng; XDR gộp nhiều lớp phát hiện vào một nền tảng; SOC là đội vận hành tất cả."*
