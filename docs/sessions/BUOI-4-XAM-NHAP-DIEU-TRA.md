# Buổi 4: Xâm nhập mô phỏng INC-01 và điều tra

[← Lộ trình](README.md)

**Mục tiêu:** chạy một chuỗi tấn công hoàn chỉnh trên WINDOWS-ENDPOINT, lan sang UBUNTU-ENDPOINT, rồi điều tra như analyst: phân loại alert đầu tiên, dựng cây tiến trình, timeline, xác định phạm vi, đề xuất ngăn chặn.
**Thời gian:** khoảng 3 tiếng. **Máy:** pfSense, WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT. Bắt đầu từ snapshot `S2-telemetry` của endpoint (rule trên manager giữ nguyên).
**Tạo trong buổi:** `automation/windows/Invoke-Inc01Simulation.ps1` (chạy chuỗi tấn công có đánh dấu thời gian từng bước, dùng Atomic Red Team cho bước LSASS), `incidents/INC-01/README.md` (báo cáo).

---

## Hiểu bản chất

Một alert đơn lẻ hiếm khi là cả câu chuyện. Việc của analyst là trả lời 5 câu hỏi:

1. **Chuyện gì đã xảy ra?** Alert là thật hay báo sai?
2. **Bắt đầu từ đâu?** Đi ngược cây tiến trình đến điểm vào ban đầu.
3. **Kẻ tấn công đã làm gì?** Timeline theo ATT&CK.
4. **Lan đến đâu?** Phạm vi: máy nào khác, tài khoản nào, có cùng IOC không.
5. **Làm gì tiếp?** Ngăn chặn, loại bỏ, khôi phục, theo đúng thứ tự.

**Cây tiến trình** là công cụ chính của EDR. Sysmon gắn cho mỗi tiến trình một `ProcessGuid` và ghi `ParentProcessGuid`; nối các GUID lại ra cây. EDR thương mại vẽ sẵn cây này trên giao diện. Với Wazuh bạn tự dựng, nên bạn hiểu nó hình thành thế nào.

**Thứ tự ngăn chặn:** thu bằng chứng dễ mất trước (tiến trình, kết nối mạng, bộ nhớ), sau đó mới kill hoặc isolate. Kill trước thì mất dấu vết.

## Chuỗi tấn công INC-01

| Bước | Hành động mô phỏng | ATT&CK |
|---|---|---|
| 1 | User chạy `C:\Users\Public\invoice_update.ps1` qua lệnh PowerShell mã hoá | T1059.001 |
| 2 | Script dò hệ thống: `whoami /all`, `net user`, `net localgroup administrators`, `ipconfig /all` | T1033, T1087.001, T1016 |
| 3 | Persistence: Run key `OneDriveUpdate` và scheduled task `MicrosoftEdgeUpdateCheck` | T1547.001, T1053.005 |
| 4 | Đọc bộ nhớ LSASS bằng `comsvcs.dll MiniDump` | T1003.001 |
| 5 | Tạo admin cục bộ `svc_backup` | T1136.001, T1098 |
| 6 | SSH từ Windows sang UBUNTU-ENDPOINT, tạo user sudo `svc_backup` | T1021.004, T1136.001 |

Tên Run key và task được chọn giống phần mềm hợp lệ, đúng như kẻ tấn công thật hay làm. Mọi bước đều có lệnh dọn dẹp.

---

## Bước 1: Chuẩn bị (20 phút)

1. Endpoint về snapshot `S2-telemetry`. Kiểm tra rule Buổi 3 vẫn có trên manager: `ls -l /var/ossec/etc/rules/edr_rules.xml`.
2. Ubuntu: bật SSH (`sudo apt-get install -y openssh-server`), tạo sẵn tài khoản "bị lộ" `devops` có mật khẩu (giả lập credential kẻ tấn công lấy được).
3. Đồng bộ giờ các máy, ghi giờ bắt đầu.
4. Kiểm tra pfSense có cho USER (10.10.50.30) SSH sang APP_SERVER (10.10.30.20) không. Nếu bị chặn, **đó là một phát hiện tốt**: phân vùng mạng đã chặn bước lan ngang. Ghi lại, rồi mở rule tạm thời để chạy hết chuỗi, xong thì đóng lại.
5. Một người hai vai: **đóng vai kẻ tấn công** thì chỉ chạy script; **đóng vai analyst** thì chỉ dùng dashboard và log, coi như chưa biết kịch bản.

## Bước 2: Chạy tấn công (20 phút)

```powershell
cd C:\EDRLab\automation\windows
.\Invoke-Inc01Simulation.ps1 -LinuxTarget <IP_UBU> -LinuxUser devops *>&1 | Out-File -Encoding utf8 C:\EDRLab\INC-01-attacker-log.txt
```
Script dừng sau mỗi bước để bạn ghi giờ. **Không chạy Cleanup**: máy giữ trạng thái bị xâm nhập cho bước điều tra và cho Buổi 5–6.

Chụp snapshot **`S4-compromised`** cho WINDOWS-ENDPOINT và UBUNTU-ENDPOINT (để Buổi 6 dùng lại).

## Bước 3: Phân loại alert đầu tiên (20 phút)

Trên dashboard, lọc alert của 2 agent từ giờ bắt đầu, sắp theo level. Chọn alert nghiêm trọng nhất (thường là truy cập LSASS) và trả lời:
- Thật hay báo sai? Dựa vào đâu (tiến trình nguồn, đường dẫn, user, quyền truy cập)?
- Mức độ: P1/P2/P3 theo [TICKET-WORKFLOW.md](../../support/TICKET-WORKFLOW.md).

## Bước 4: Dựng cây tiến trình (40 phút)

Từ alert LSASS lấy `processGuid` của tiến trình nguồn, rồi đi ngược lên:
```bash
G=<processGuid>
sudo jq -c --arg g "$G" 'select(.data.win.eventdata.processGuid==$g and .data.win.system.eventID=="1") | {t:.timestamp, img:.data.win.eventdata.image, cmd:.data.win.eventdata.commandLine, parent:.data.win.eventdata.parentProcessGuid}' /var/ossec/logs/archives/archives.json
```
Lặp lại với `parent` đến khi gặp `explorer.exe` hoặc tiến trình hệ thống. Tên field phải khớp với `telemetry-map.md` của bạn (có bản Wazuh viết khác hoa thường).

Vẽ kết quả vào báo cáo:
```
explorer.exe
└─ powershell.exe -enc ...                       (T1059.001)
   └─ powershell.exe -File C:\Users\Public\invoice_update.ps1
      ├─ whoami.exe /all                          (T1033)
      ├─ net.exe user                             (T1087.001)
      ├─ reg.exe add ...\Run /v OneDriveUpdate     (T1547.001)
      ├─ schtasks.exe /create /tn MicrosoftEdgeUpdateCheck  (T1053.005)
      ├─ rundll32.exe comsvcs.dll, MiniDump <lsass pid> ...  (T1003.001)
      ├─ net.exe user svc_backup ... /add         (T1136.001)
      └─ ssh.exe devops@<IP_UBU>                  (T1021.004)
```

## Bước 5: Timeline và phạm vi (40 phút)

1. **Timeline:** mỗi dòng gồm giờ, máy, sự kiện, nguồn log, ATT&CK, alert (rule ID) hoặc "không có alert".
2. **IOC:** đường dẫn và hash của `invoice_update.ps1`, tên Run key, tên task, file dump, user `svc_backup`, IP nguồn SSH.
3. **Phạm vi:** tìm từng IOC trên mọi agent:
   ```bash
   sudo grep "svc_backup" /var/ossec/logs/archives/archives.json | jq -c '{t:.timestamp, a:.agent.name, src:.location}' | sort -u | head -20
   ```
   Kết luận: máy nào bị ảnh hưởng, tài khoản nào bị lộ (`devops`, credential trong bộ nhớ LSASS).
4. **Khoảng trống phát hiện:** bước nào không có alert? Vì sao (thiếu telemetry hay thiếu rule)? Đây là đầu vào cải tiến rule.

## Bước 6: Viết báo cáo INC-01 (40 phút)

`incidents/INC-01/README.md`, viết bằng tiếng Anh, theo khung:

1. **Executive summary:** 3–4 câu cho người không chuyên.
2. **Timeline**
3. **Process tree**
4. **IOCs**
5. **ATT&CK mapping:** kỹ thuật, có phát hiện không, rule ID
6. **Scope:** máy, tài khoản
7. **Root cause:** user chạy script không rõ nguồn, có quyền admin cục bộ
8. **Containment, eradication, recovery:** đề xuất ở buổi này; Buổi 5 làm thật và điền kết quả
9. **Detection gaps and improvements**
10. **Lessons learned**

Bằng chứng (ảnh alert, kết quả jq) để ở `incidents/INC-01/evidence/`.

Cuối buổi: tắt `logall_json`, restart manager. Commit `session 4: INC-01 intrusion and investigation`.

---

## Kết quả phải có

- [ ] Log bên tấn công có giờ từng bước
- [ ] Cây tiến trình dựng từ dữ liệu thật
- [ ] Timeline, IOC, phạm vi, khoảng trống phát hiện
- [ ] Báo cáo INC-01 mục 1–7, 9, 10
- [ ] Snapshot `S4-compromised`

## Câu hỏi phỏng vấn

- **Bạn nhận alert "LSASS access", làm gì đầu tiên?** Xác định tiến trình nguồn và đường dẫn, user, quyền truy cập được cấp. Công cụ quản trị hay bảo mật hợp lệ thì có đường dẫn và chữ ký rõ ràng; `rundll32 comsvcs.dll MiniDump` từ một script trong `C:\Users\Public` là dấu hiệu rõ của dump credential. Tiếp theo đi ngược cây tiến trình, xác định phạm vi, rồi báo ngay theo mức P1 vì credential có thể đã bị lấy.
- **Vì sao phải xác định phạm vi trước khi dọn dẹp?** Nếu chỉ dọn một máy trong khi kẻ tấn công đã có credential và ở máy khác, họ quay lại ngay. Phải biết hết máy và tài khoản bị ảnh hưởng rồi xử lý cùng lúc.
- **Sau khi LSASS bị dump, cần làm gì ngoài dọn máy?** Coi mọi credential từng đăng nhập trên máy đó là đã lộ: đổi mật khẩu, thu hồi phiên, kiểm tra đăng nhập bất thường của các tài khoản đó trên máy khác.
