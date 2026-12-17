# Buổi 7: Agent bị tấn công: tự bảo vệ và mất kết nối

[← Lộ trình](README.md)

**Mục tiêu:** đóng vai kẻ tấn công có quyền admin tìm cách làm mù agent; đo xem server có biết không, sau bao lâu, và mất bao nhiêu dữ liệu. Sau đó viết rule phát hiện hành vi tắt agent.
**Thời gian:** khoảng 3 tiếng. **Máy:** pfSense, WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT. Chụp snapshot **`S7-before-tamper`** trước khi bắt đầu.
**Case:** SP-01, 02, 03, 04, 05, 09 (Windows), SP-10 (Linux), OFF-01, OFF-02, OFF-09.
**File đã có:** `automation/windows/Test-SelfProtection.ps1`, `Test-OfflineResilience.ps1`, `automation/linux/test_offline_resilience.sh`.
**Tạo trong buổi:** rule phát hiện tamper (thêm vào `edr_rules.xml`, ID 100250–100269).

---

## Hiểu bản chất

Kẻ tấn công có quyền admin thường **tắt EDR trước** rồi mới làm việc chính. Các cách hay gặp:

| Cách | Ví dụ | EDR thương mại chống thế nào |
|---|---|---|
| Dừng hoặc tắt service | `sc stop`, `sc config ... start= disabled` | Tamper protection: chính service từ chối lệnh dừng, kể cả từ admin |
| Kill tiến trình | `taskkill /f` | Tiến trình chạy dạng PPL (Protected Process Light): admin cũng không kill được |
| Gỡ cài đặt | `msiexec /x` | Cần mã gỡ cài đặt hoặc phê duyệt từ console |
| Sửa cấu hình | Trỏ agent về server giả | Cấu hình ký số hoặc chỉ nhận từ cloud |
| Chặn mạng | Rule firewall chặn cổng agent | Cảnh báo mất heartbeat trên server |
| Dùng driver có lỗ hổng (BYOVD) | Nạp driver hợp lệ nhưng có lỗi để kill EDR từ kernel | Danh sách chặn driver có lỗ hổng, phát hiện hành vi nạp driver |

Wazuh agent **không có** PPL hay tamper protection. Vì vậy buổi này dự kiến ra nhiều kết quả **Fail**. Đó là phát hiện có giá trị, không phải lỗi của bạn. Biện pháp bù là **phát hiện**: server cảnh báo khi agent mất kết nối, và rule bắt lệnh tắt agent trước khi agent tắt hẳn (sự kiện được gửi đi kịp).

**Mất kết nối:** agent giữ sự kiện trong buffer (mặc định khoảng 5000 sự kiện) và gửi lại khi kết nối lại. Buffer đầy thì sự kiện bị bỏ. Với Windows Event Log, agent đọc theo bookmark nên có thể đọc bù sau khi khởi động lại. Đây là những điều cần kiểm chứng, không phải cứ tin theo tài liệu.

---

## Bước 1: Thử từng cách tắt agent trên Windows (75 phút)

Mỗi case làm theo chu trình:
1. Ghi giờ T0.
2. Thực hiện hành động.
3. Trên server: agent chuyển **Disconnected** sau bao lâu (T1)? Có alert không (rule nào)?
4. Agent tự phục hồi không?
5. Trong lúc agent tắt, chạy 1 hành vi có rule (ví dụ Run key): khi agent bật lại, alert có về bù không?
6. Khôi phục, ghi kết quả.

| Case | Hành động (PowerShell admin) |
|---|---|
| SP-01 | `Stop-Service WazuhSvc` |
| SP-02 | `sc.exe config WazuhSvc start= disabled`, rồi khởi động lại máy |
| SP-03 | `taskkill /f /im wazuh-agent.exe` (xem tên tiến trình thật trong Task Manager) |
| SP-04 | Gỡ agent bằng `msiexec /x` với mã sản phẩm, hoặc qua Apps & Features |
| SP-05 | Sửa `<address>` trong `ossec.conf` thành IP sai, restart agent |
| SP-09 | `New-NetFirewallRule -DisplayName block-edr -Direction Outbound -Protocol TCP -RemotePort 1514 -Action Block` |

Có thể dùng `Test-SelfProtection.ps1` để chạy và ghi lại tự động. Đọc script trước khi chạy để hiểu nó làm gì.

## Bước 2: Linux (20 phút)

**SP-10:** `sudo systemctl stop wazuh-agent` và `sudo systemctl disable wazuh-agent`. Ghi giống bước 1. Kiểm tra auditd key `edr_tamper` có ghi lại thay đổi trong `/var/ossec/` không.

## Bước 3: Mất kết nối (45 phút)

- **OFF-01** (Windows): `Test-OfflineResilience.ps1` chặn 1514 trong 10 phút, sinh N sự kiện có đánh dấu, mở lại, đếm số sự kiện về server. Kết quả: số đã gửi, số nhận được, số mất.
- **OFF-02:** trạng thái trên server có đúng không (Active → Disconnected → Active) và mất bao lâu để chuyển.
- **OFF-09** (Linux): `test_offline_resilience.sh`, cùng cách.

## Bước 4: Rule phát hiện tamper (30 phút)

Gửi Claude bảng kết quả bước 1–2. Claude viết rule cho những gì có dấu vết **trước khi** agent tắt hẳn: lệnh `sc stop/config WazuhSvc`, `taskkill` nhắm vào agent, rule firewall chặn 1514, sửa registry của service, và rule trên manager khi agent ngắt kết nối bất thường. Triển khai, chạy lại SP-01, 02, 09 để kiểm chứng có alert.

Mỗi lỗ hổng tự bảo vệ → một **GitHub Issue** (label `bug`, `area: agent`) có: cách tái hiện, kết quả mong đợi (theo chuẩn EDR thương mại), kết quả thực tế, mức độ, biện pháp bù.

## Bước 5: Ghi kết quả (10 phút)

Cập nhật các case SP và OFF trong CSV. Quay về `S5-response-ready` nếu máy bị hỏng. Commit: `session 7: agent tamper and offline resilience`.

---

## Kết quả phải có

- [ ] Bảng tamper: mỗi cách có thời gian phát hiện, alert hay không, tự phục hồi hay không, dữ liệu mất hay không
- [ ] Kết quả mất kết nối: gửi / nhận / mất
- [ ] Rule tamper mới, đã kiểm chứng
- [ ] Issue cho từng lỗ hổng tự bảo vệ

## Câu hỏi phỏng vấn

- **Kẻ tấn công có quyền admin, làm sao biết họ đã tắt EDR?** Server phải cảnh báo khi agent mất heartbeat bất thường (không phải tắt máy theo lịch), và có rule bắt lệnh dừng service hoặc chặn cổng agent, vì sự kiện đó thường được gửi đi trước khi agent tắt. EDR tốt thì có tamper protection để chặn luôn.
- **PPL là gì?** Protected Process Light: Windows chỉ cho tiến trình có chữ ký và mức bảo vệ tương đương mở hoặc kill nó. Vì vậy admin bình thường không tắt được tiến trình EDR.
- **BYOVD là gì?** Bring Your Own Vulnerable Driver: kẻ tấn công nạp một driver hợp lệ nhưng có lỗ hổng, rồi dùng nó để chạy code trong kernel và tắt EDR. Biện pháp: danh sách chặn driver có lỗ hổng, phát hiện việc nạp driver lạ.
- **Agent mất mạng 1 tiếng, sự kiện có mất không?** Tuỳ kích thước buffer và lượng sự kiện. Trong lab, tôi đã đo: gửi bao nhiêu, nhận bao nhiêu, và tại sao mất (nếu có).
