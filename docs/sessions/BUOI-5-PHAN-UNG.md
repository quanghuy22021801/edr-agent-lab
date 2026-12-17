# Buổi 5: Phản ứng theo playbook (kill, quarantine, gỡ persistence, isolate)

[← Lộ trình](README.md)

**Mục tiêu:** xử lý INC-01 đến khi sạch bằng các hành động phản ứng gửi từ server, có lý do và người duyệt cho từng hành động; sau đó kiểm thử từng hành động như một tính năng sản phẩm (cả trường hợp lỗi).
**Thời gian:** khoảng 3 tiếng. **Máy:** pfSense, WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT. Endpoint ở trạng thái `S4-compromised`.
**Case:** DET-11 → DET-18 (Windows), DET-19 (Linux, làm nếu kịp).
**File đã có:** `automation/active-response/edr-response.ps1` + `.cmd`, `automation/linux/edr-respond.sh`.
**Tạo trong buổi:** `playbooks/PB-01-host-isolation.md`, `PB-02-malicious-process-and-file.md`, `PB-03-persistence-removal.md`, `PB-04-compromised-account.md`.

---

## Hiểu bản chất

| Hành động | Giải quyết | Không giải quyết | Rủi ro |
|---|---|---|---|
| **Isolate máy** | Chặn lan ngang và C2 ngay lập tức | Persistence, credential đã lộ | Người dùng mất việc; isolate nhầm máy chủ là sự cố cho doanh nghiệp |
| **Kill tiến trình** | Dừng hành vi đang chạy | Lần khởi động sau sẽ chạy lại nếu còn persistence | Mất bằng chứng trong bộ nhớ |
| **Quarantine file** | Ngăn chạy lại, **giữ mẫu** để phân tích | Bản sao ở nơi khác | Quarantine nhầm file hệ thống |
| **Gỡ persistence** | Ngăn quay lại sau khởi động lại | Tài khoản kẻ tấn công tạo | Sót một điểm persistence là kẻ tấn công quay lại |
| **Khoá/đổi mật khẩu tài khoản** | Credential đã lộ | Phiên đang mở | Khoá nhầm tài khoản dịch vụ làm dừng ứng dụng |

**Nguyên tắc:**
1. **Thu bằng chứng trước, kill sau.**
2. **Isolate trước khi dọn dẹp** nếu có lan ngang, để kẻ tấn công không phản ứng lại trong lúc bạn dọn.
3. **Dọn cùng lúc** mọi máy và tài khoản trong phạm vi.
4. **Mỗi hành động có lý do và người duyệt.** Ở công ty dịch vụ, isolate máy của khách hàng phải được khách hàng đồng ý, trừ khi hợp đồng cho phép tự động.

**Tự động hay thủ công?** Chỉ tự động khi độ tin cậy cao và tác động thấp (ví dụ quarantine file khớp hash độc đã biết). Isolate và khoá tài khoản để người duyệt. Lab này làm thủ công có lý do, giống quy trình MSSP.

**EDR thương mại:** Defender for Endpoint có *Isolate device* (vẫn giữ kết nối về cloud của Defender), *Stop and quarantine file*, *Collect investigation package*, *Restrict app execution*. Script `edr-response.ps1` mô phỏng các hành động này trên Wazuh. Isolation giữ lại TCP 1514/1515 về manager, đúng nguyên lý "cách ly nhưng vẫn quản lý được".

---

## Bước 1: Triển khai hành động phản ứng (20 phút)

1. Trên WINDOWS-ENDPOINT, chép `edr-response.ps1` và `edr-response.cmd` vào `C:\Program Files (x86)\ossec-agent\active-response\bin\`.
2. Kiểm tra chạy tay được (với một tiến trình vô hại):
   ```powershell
   Start-Process notepad
   & 'C:\Program Files (x86)\ossec-agent\active-response\bin\edr-response.ps1' -Action kill-process -Target notepad
   Get-Content 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log' -Tail 3
   ```
3. Trên WAZUH-SIEM, chép `edr-respond.sh` vào `~/edrlab/`, `chmod +x`, thử gửi qua API:
   ```bash
   export WAZUH_API_USER=<API_USER>
   ./edr-respond.sh <WIN_ID> kill-process notepad --reason "test: verify API path"
   ```
   Mỗi lệnh được ghi vào `~/edr-response-requests.log` (ai, lúc nào, hành động gì, lý do gì): đó là audit trail.

## Bước 2: Xử lý INC-01 theo thứ tự (60 phút)

Ghi giờ từng bước vào mục 8 của báo cáo INC-01.

| # | Việc | Lệnh (WAZUH-SIEM) | Kiểm chứng |
|---|---|---|---|
| 1 | Thu bằng chứng nhanh | Trên Windows: `Get-Process`, `Get-NetTCPConnection`, `schtasks /query /fo csv /v` ra file; hoặc làm ở Buổi 6 bằng Velociraptor | Có file trong `incidents/INC-01/evidence/` |
| 2 | **Isolate** Windows | `./edr-respond.sh <WIN_ID> isolate x <IP_MGR> --reason "INC-01: LSASS dump + lateral SSH"` | `ping <IP_UBU>` thất bại; agent vẫn Active trên dashboard; alert vẫn về |
| 3 | Kill tiến trình độc còn chạy (nếu có) | `./edr-respond.sh <WIN_ID> kill-process <pid> --reason "..."` | Tiến trình biến mất, log ghi `ok` |
| 4 | Quarantine script và file dump | `./edr-respond.sh <WIN_ID> quarantine-file 'C:\Users\Public\invoice_update.ps1' --reason "..."` | File chuyển vào `C:\ProgramData\EDRTest\Quarantine\<sha256>.quar` |
| 5 | Gỡ Run key | `./edr-respond.sh <WIN_ID> remove-run-key OneDriveUpdate --reason "..."` | Autoruns không còn mục này |
| 6 | Gỡ scheduled task, khoá `svc_backup` | Trên console máy: `schtasks /delete /tn MicrosoftEdgeUpdateCheck /f`, `net user svc_backup /active:no` | Ghi rõ là thao tác tay: script chưa hỗ trợ, đây là một khoảng trống |
| 7 | Ubuntu: khoá `svc_backup`, đổi mật khẩu `devops`, kill phiên SSH | `sudo usermod -L svc_backup; sudo passwd devops; sudo pkill -KILL -u svc_backup` | `sudo -l -U svc_backup`, `who` |
| 8 | Kiểm tra sạch | Autoruns, `schtasks /query`, `net localgroup administrators`, FIM không còn thay đổi lạ | Ảnh chụp |
| 9 | **Unisolate** | `./edr-respond.sh <WIN_ID> unisolate --reason "INC-01 eradication verified"` | Ping và mạng trở lại bình thường |

Điền mục 8 của báo cáo INC-01 với giờ thật: **thời gian từ alert đầu tiên đến khi isolate** chính là số "time to contain" trên README.

## Bước 3: Kiểm thử từng hành động như tính năng (60 phút)

Endpoint về `S2-telemetry`, chép lại script phản ứng vào `active-response\bin`. Làm từng case theo bước trong CSV, chú ý các trường hợp biên trong [active-response/README.md](../../automation/active-response/README.md):

| Case | Điểm cần thử thêm |
|---|---|
| DET-12 kill | Kill `lsass.exe` phải bị Windows từ chối; script ghi lỗi chứ không treo |
| DET-13 quarantine | File đang mở hoặc bị khoá; đường dẫn tiếng Việt; restore lại đúng hash |
| DET-14 run key | Run key ở HKCU của user khác (script chạy bằng SYSTEM) |
| DET-15/16 isolate | Isolate 2 lần liên tiếp; unisolate khi chưa isolate; khởi động lại máy khi đang isolate thì còn isolate không? |
| DET-17 | Kết quả hành động có hiện trên dashboard không (log `active-responses.log`) |
| DET-18 | Target không tồn tại, action sai tên: phải báo lỗi rõ, không làm gì khác |
| DET-11 | Chặn IP kẻ tấn công: dùng lệnh có sẵn của Wazuh (`netsh` trên Windows, `firewall-drop` trên Linux); Claude gửi lệnh API cụ thể khi làm |

Mỗi kết quả Fail hoặc hành vi bất ngờ → tạo **GitHub Issue** (label `bug`, `area: response`), ghi số vào cột `linked_bug`.

## Bước 4: Playbook (30 phút)

Claude viết 4 playbook từ những gì bạn đã làm thật ở bước 2. Mỗi playbook gồm: khi nào dùng, ai duyệt, các bước, cách kiểm chứng, cách hoàn tác, rủi ro. Bạn đọc và sửa cho khớp thực tế.

Commit: `session 5: response playbooks and INC-01 containment`. Snapshot **`S5-response-ready`** (endpoint sạch, có script phản ứng).

---

## Kết quả phải có

- [ ] INC-01 được ngăn chặn, loại bỏ, khôi phục, có giờ từng bước; báo cáo mục 8 hoàn chỉnh
- [ ] `edr-response-requests.log` (audit trail)
- [ ] DET-11 → 18 cập nhật, bug (nếu có) trên GitHub Issues
- [ ] 4 playbook trong `playbooks/`

## Câu hỏi phỏng vấn

- **Khi nào isolate, khi nào chỉ kill tiến trình?** Isolate khi có dấu hiệu lan ngang, C2 hoặc credential bị lộ, hay khi chưa rõ phạm vi. Chỉ kill khi đã chắc chắn là một tiến trình đơn lẻ, không có kết nối ra ngoài và không có persistence. Với máy chủ quan trọng, isolate cần chủ hệ thống đồng ý.
- **Isolate rồi thì làm sao điều khiển máy đó?** EDR giữ kênh về server quản lý (ở đây là TCP 1514/1515 tới manager). Nếu isolate chặn cả kênh này thì không thể gỡ isolate từ xa, và đó là một bug nghiêm trọng.
- **Vì sao quarantine thay vì xoá?** Giữ mẫu để phân tích, lấy IOC săn trên máy khác, và khôi phục được nếu là file hợp lệ bị nhận nhầm.
- **Sau khi dọn máy, làm sao chắc kẻ tấn công không quay lại?** Kiểm tra mọi điểm persistence (Run key, task, service, WMI, Startup), khoá tài khoản do kẻ tấn công tạo, đổi mật khẩu tài khoản bị lộ, rồi theo dõi chặt máy và tài khoản đó thêm vài ngày.
