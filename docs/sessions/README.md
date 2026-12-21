# Lộ trình triển khai: EDR Operations Lab (10 buổi)

Mỗi buổi khoảng 2–3 tiếng, tổng khoảng 3 tuần. Mỗi file buổi có cùng cấu trúc:

1. **Mục tiêu** và **máy cần bật**
2. **Hiểu bản chất**: khái niệm, EDR thương mại làm thế nào, Wazuh thiếu gì
3. **Các bước**: lệnh chạy được ngay
4. **Kết quả phải có**: bằng chứng, case cần cập nhật, snapshot
5. **Câu hỏi phỏng vấn** kèm ý trả lời

| Buổi | File | Bản chất nghề EDR | Case cập nhật |
|---|---|---|---|
| 0 | [BUOI-0-CHUAN-BI-REPO.md](BUOI-0-CHUAN-BI-REPO.md) | Làm việc có bằng chứng, có version | – |
| 1 | [BUOI-1-DANH-GIA-HIEN-TRANG.md](BUOI-1-DANH-GIA-HIEN-TRANG.md) | Khảo sát trước triển khai | – (báo cáo hiện trạng) |
| 2 | [BUOI-2-TELEMETRY.md](BUOI-2-TELEMETRY.md) | Agent "nhìn thấy" gì, lấy từ đâu | OPS-10, COMP-07 |
| 3 | [BUOI-3-DETECTION-AS-CODE.md](BUOI-3-DETECTION-AS-CODE.md) | Rule hành vi, ATT&CK, cảnh báo sai | DET-01, 03, 04, 05, 06, 07, 08, 09, 10 |
| 4 | [BUOI-4-XAM-NHAP-DIEU-TRA.md](BUOI-4-XAM-NHAP-DIEU-TRA.md) | Cây tiến trình, timeline, phạm vi | INC-01 |
| 5 | [BUOI-5-PHAN-UNG.md](BUOI-5-PHAN-UNG.md) | Kill, quarantine, isolate có kiểm soát | DET-11 → DET-19 |
| 6 | [BUOI-6-LIVE-RESPONSE-HUNTING.md](BUOI-6-LIVE-RESPONSE-HUNTING.md) | Thu bằng chứng từ xa, săn IOC | – (hunting report) |
| 7 | [BUOI-7-TU-BAO-VE-MAT-KET-NOI.md](BUOI-7-TU-BAO-VE-MAT-KET-NOI.md) | Kẻ tấn công làm mù EDR thế nào | SP-01 → 05, SP-09, SP-10, OFF-01, 02, 09 |
| 8 | [BUOI-8-VAN-HANH-HIEU-NANG.md](BUOI-8-VAN-HANH-HIEU-NANG.md) | Triển khai, vận hành, hỗ trợ, hiệu năng | OPS-01 → 06, OPS-08, OPS-11, INST-02, 05, 09, PERF-02, 03, 06 |
| 9 | [BUOI-9-BAO-CAO-DEMO.md](BUOI-9-BAO-CAO-DEMO.md) | Báo cáo cho khách hàng và nhà tuyển dụng | OPS-12, báo cáo phát hành |

**Bộ case lõi:** khoảng 45 case P1/P2 ở bảng trên. Các case còn lại trong `test-cases/` (tương thích hệ điều hành cũ, GPO, crash dump, 72 giờ, WPR/WPA) giữ nguyên `Not Run` làm phần mở rộng, chỉ làm khi còn thời gian.

## Máy trong runbook

| Tên trong runbook | Máy thật (SOC V4) | IP |
|---|---|---|
| WAZUH-SIEM | Wazuh manager trên Oracle Cloud, qua WireGuard từ pfSense | 10.99.0.1 |
| WINDOWS-ENDPOINT | win-assets-01 (agent 002) | 10.10.50.30 |
| UBUNTU-ENDPOINT | Ubuntu endpoint (agent 001) | 10.10.30.20 |
| pfSense | pfSense V4 | gateway từng zone |

Chi tiết zone và rule firewall: [LAB-SETUP.md](../../environment/LAB-SETUP.md).

## Quy ước chung

- **Nộp bài thay vì tự commit:** chỗ nào có **📌 LƯU** thì lưu file đúng tên vào `C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-N\`. Bảng "📌 Nộp cuối buổi" ở đầu mỗi runbook liệt kê đủ file. Cuối buổi nhắn Claude "xong buổi N": Claude rà, xoá thông tin nhạy cảm, viết báo cáo tiếng Anh, cập nhật CSV và đưa lên GitHub.
- **Bằng chứng: ít mà chắc.** Mỗi buổi chỉ 3–5 file output và một file `ghi-chu.txt`. Ảnh chụp chỉ dùng khi dashboard là bằng chứng duy nhất. Dữ liệu thô chỉ để Claude đọc, không đưa lên git.
- **Trung thực:** chưa chạy thì để `Not Run`; không làm được thì `Blocked` kèm lý do. Fail là kết quả tốt nếu có nguyên nhân rõ: đó là bug tìm được.
- **PowerShell:** mở bằng *Run as administrator*, chạy `Set-ExecutionPolicy -Scope Process Bypass` một lần mỗi cửa sổ.
- **Chép log ra file UTF-8:** `... *>&1 | Out-File -Encoding utf8 <file>`
- **File "sẽ tạo trong buổi":** những rule, script và playbook mà runbook ghi *(tạo trong buổi)* sẽ được viết khi bắt đầu buổi đó, dựa trên dữ liệu thật của lab, không viết sẵn từ trước.
- **Cuối buổi:** chụp snapshot theo [LAB-SETUP.md](../../environment/LAB-SETUP.md).

### Ảnh cần chụp (cả dự án chỉ 6 ảnh)

Ảnh dùng cho README và báo cáo, để nhà tuyển dụng nhìn là hiểu ngay. Mọi bằng chứng khác đã có trong file txt. Ảnh chụp cả màn hình dashboard, che IP public và user nếu có. Lưu đúng tên vào `buoi-N\`.

| Buổi | Tên file | Chụp gì |
|---|---|---|
| 1–2 | không cần | file txt đã đủ |
| 3 | `alert-100210.png` | Threat Hunting → mở 1 alert rule 100210: thấy rule ID, mô tả có command line, MITRE T1059.001 |
| 3 | `mitre-coverage.png` | Dashboard → MITRE ATT&CK, lọc 24 giờ: các kỹ thuật rule đã bắt |
| 4 | `inc01-alerts.png` | Danh sách alert của INC-01 theo thời gian, lọc 2 agent: thấy cả chuỗi tấn công |
| 5 | `isolation.png` | Sau khi cô lập: agent vẫn `Active` trên dashboard, còn trên máy `Test-NetConnection` ra Internet thất bại |
| 6 | `velociraptor-hunt.png` | Kết quả một hunt trên GUI Velociraptor, chỗ thấy được thứ Wazuh không báo |
| 7 | `tamper-alert.png` | Alert khi agent bị dừng hoặc mất kết nối |


## Khi gặp lỗi

| Tình huống | Làm gì |
|---|---|
| Script PowerShell báo lỗi | Chụp nguyên thông báo và lệnh đã chạy, gửi để sửa script |
| Agent mất kết nối sau khi đổi cấu hình | `Test-AgentConnectivity.ps1`, 50 dòng cuối `ossec.log`, [TROUBLESHOOTING.md](../../support/TROUBLESHOOTING.md) |
| Manager không khởi động lại | `sudo /var/ossec/bin/wazuh-control status`, `sudo tail -50 /var/ossec/logs/ossec.log`; sai XML thì sửa, hoặc quay về snapshot |
| Hỏng nặng | Quay về snapshot gần nhất |
