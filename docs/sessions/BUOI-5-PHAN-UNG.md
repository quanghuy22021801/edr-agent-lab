# Buổi 5: Phản ứng INC-01 (cô lập, loại bỏ, khôi phục)

[← Lộ trình](README.md)

**Mục tiêu:** xử lý INC-01 đến khi sạch. Cô lập bằng lệnh từ manager, dọn tay có lý do, có audit trail.
**Máy:** win-assets-01 (002), ubuntu-endpoint (001) đang bị xâm nhập sau Buổi 4; Wazuh manager.
**Case:** DET-15, DET-16.

## 📌 Nộp: `nop-bai\buoi-5\`

| File | Bước |
|---|---|
| `triage.txt` | 1 |
| `response-actions.txt` (manager) | 2, 5 |
| `active-responses.log` (Windows) | 5 |
| `windows-clean.txt`, `ubuntu-clean.txt` | 4 |
| 📷 `isolation.png` | 2 |

## Nguyên tắc

1. **Thu bằng chứng trước**, can thiệp sau.
2. **Cô lập trước khi dọn** khi có lan ngang: kẻ tấn công không phản ứng lại được.
3. **Dọn mọi máy trong phạm vi cùng lúc.**
4. **Mỗi hành động có lý do** (audit trail).

Cô lập kiểu EDR = chặn mọi kết nối **trừ kênh về manager**, nên vẫn ra lệnh gỡ cô lập được.

---

## Bước 0: Kênh phản ứng từ xa

Active response: manager gửi lệnh qua kết nối 1514, agent chạy script trong `active-response\bin` bằng SYSTEM. Agent chỉ chạy script nằm trong thư mục đó.

**Windows:** chép `automation/active-response/edr-response.ps1` và `.cmd` vào `C:\Program Files (x86)\ossec-agent\active-response\bin\`.

**Manager:** thêm vào `/var/ossec/etc/ossec.conf`, trước `</ossec_config>` cuối:
```xml
<command>
  <name>edr-response</name>
  <executable>edr-response.cmd</executable>
  <timeout_allowed>no</timeout_allowed>
</command>
```
```bash
/var/ossec/bin/wazuh-analysisd -t && systemctl restart wazuh-manager
```
**Tài khoản API riêng cho phản ứng** (least privilege), tạo trên dashboard → ☰ → **Server management → Security**:
1. **Policies → Create policy** `ar-only`: action `active-response:command`, resource `agent:id:*`, effect `allow`.
2. **Roles → Create role** `edr-responder`, gắn policy `ar-only`.
3. **Users → Create user** `edr-api` (đặt mật khẩu), gán role `edr-responder`.

Tài khoản này chỉ gửi được lệnh phản ứng, không xoá agent hay sửa cấu hình được. Lộ mật khẩu thì thiệt hại cũng nhỏ.

Trên manager:
```bash
mkdir -p ~/edrlab-evidence
read -s -p "API password: " P; echo
TOKEN=$(curl -sk -u "edr-api:$P" -X POST "https://localhost:55000/security/user/authenticate?raw=true")
echo "${TOKEN:0:3}"   # eyJ = OK; {"title": "Unauthorized" = sai user/mật khẩu
ar() {  # ar <agent_id> '<json args>' "<ly do>"
  echo "$(date -Is) agent=$1 args=$2 reason=\"$3\"" | tee -a ~/edrlab-evidence/response-actions.txt
  curl -sk -X PUT "https://localhost:55000/active-response?agents_list=$1" \
    -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
    -d '{"command":"!edr-response.cmd","arguments":'"$2"'}' | tee -a ~/edrlab-evidence/response-actions.txt; echo
}
```
Token hết hạn sau 15 phút, hết thì chạy lại dòng `TOKEN=`. JSON để trong nháy đơn vì bash hiểu `!` trong nháy kép là gọi lịch sử.

**Cách 2, qua giao diện (không cần token):** Dashboard → ☰ → **Server management → Dev Tools**. Dev Tools gọi API bằng chính tài khoản của dashboard:
```
PUT /active-response?agents_list=002
{"command": "!edr-response.cmd", "arguments": ["isolate","x","10.99.0.1"]}
```
Bấm ▶ để gửi. Mỗi lần gửi, ghi giờ, lệnh, lý do và kết quả vào `response-actions.txt` bằng tay: đó là audit trail.

## Bước 1: Thu bằng chứng

Windows, PowerShell (Admin). Tạo thư mục `New-Item -ItemType Directory -Force C:\EDRLab`. Kiểm tra trước `Test-NetConnection 1.1.1.1 -Port 443` ra `True` (để so sau khi cô lập).
```powershell
& {
"== processes";   Get-CimInstance Win32_Process | Select-Object ProcessId, ParentProcessId, Name, CommandLine | Format-Table -AutoSize | Out-String -Width 300
"== connections"; Get-NetTCPConnection -State Established | Select-Object RemoteAddress, RemotePort, OwningProcess
"== sessions";    query user
"== persistence"; reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run; schtasks /query /tn MicrosoftEdgeUpdateCheck
"== admins";      net localgroup administrators
"== hashes";      Get-FileHash C:\Users\Public\invoice_update.ps1, C:\Users\Public\lsass.dmp -ErrorAction SilentlyContinue
} *>&1 | Out-File -Encoding utf8 C:\EDRLab\triage.txt
```
Tiến trình, kết nối, phiên đăng nhập mất ngay khi can thiệp. Hash dùng để săn file trên máy khác.

## Bước 2: Cô lập Windows

```bash
ar 002 '["isolate","x","10.99.0.1"]' "INC-01: LSASS dump + lateral SSH"
```
Phải thấy `"affected_items": ["002"]`. Script lưu chính sách firewall cũ, chặn mọi chiều, chỉ mở TCP 1514/1515 tới manager.

Kiểm chứng:
```powershell
Test-NetConnection 1.1.1.1 -Port 443     # False: mất Internet, không gọi C2 được
Test-NetConnection 10.99.0.1 -Port 1514  # True: vẫn quản lý được
```
Manager: `/var/ossec/bin/agent_control -i 002 | grep -i status` vẫn `Active`.

> **📷** `isolation.png`: dashboard agent 002 `Active` cạnh cửa sổ PowerShell với 2 kết quả trên.

## Bước 3: Loại bỏ

**Windows:**
```powershell
$q='C:\ProgramData\EDRTest\Quarantine'; New-Item $q -ItemType Directory -Force | Out-Null
icacls $q /inheritance:r /grant:r 'Administrators:F' 'SYSTEM:F' | Out-Null
Move-Item C:\Users\Public\invoice_update.ps1 "$q\$((Get-FileHash C:\Users\Public\invoice_update.ps1).Hash).quar"
Remove-Item C:\Users\Public\lsass.dmp -Force
reg delete HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v OneDriveUpdate /f
schtasks /delete /tn MicrosoftEdgeUpdateCheck /f
net localgroup administrators svc_backup /delete; net user svc_backup /delete
Set-MpPreference -DisableRealtimeMonitoring $false; Start-MpScan -ScanType QuickScan
```
- Script độc: **cách ly**, giữ mẫu để phân tích. File dump: **xoá**, vì nó chứa credential thật.
- Gỡ **cả hai** điểm persistence, sót một là kẻ tấn công quay lại.
- LSASS đã bị dump, nên mọi tài khoản từng đăng nhập máy này phải đổi mật khẩu.

**Ubuntu** (đăng nhập trực tiếp):
```bash
sudo pkill -KILL -u svc_backup; sudo pkill -KILL -u devops
sudo userdel -r svc_backup
sudo passwd devops
sudo gpasswd -d devops sudo
```
**Cắt phiên trước**, rồi mới xoá tài khoản và đổi mật khẩu. Đổi mật khẩu không đóng được phiên SSH đang mở.

## Bước 4: Kiểm tra sạch

```powershell
& { reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run; schtasks /query /tn MicrosoftEdgeUpdateCheck 2>&1
    net localgroup administrators; net user svc_backup 2>&1; Get-ChildItem C:\Users\Public -File | Select-Object Name
    Get-MpComputerStatus | Select-Object RealTimeProtectionEnabled } *>&1 | Out-File -Encoding utf8 C:\EDRLab\windows-clean.txt
```
```bash
{ id svc_backup 2>&1; getent group sudo; who; } | tee ~/ubuntu-clean.txt
```
Đúng khi: không còn Run key, task, `svc_backup`; nhóm admin và sudo chỉ còn tài khoản hợp lệ.

## Bước 5: Gỡ cô lập, đo thời gian

```bash
ar 002 '["unisolate"]' "INC-01: eradication verified"
```
`Test-NetConnection 1.1.1.1 -Port 443` trở lại `True`. Chép `C:\Program Files (x86)\ossec-agent\active-response\active-responses.log` và `~/edrlab-evidence/response-actions.txt` (dùng `scp`) vào `buoi-5\`.

Hai số cho README:
- **Time to detect:** từ lúc chạy `-enc` đến alert 100210.
- **Time to contain:** từ alert nặng đầu tiên đến lệnh isolate.

Nhắn **"xong buổi 5"**.

---

## Câu hỏi phỏng vấn

- **Khi nào isolate, khi nào chỉ kill?** Isolate khi có lan ngang, C2, credential lộ hoặc chưa rõ phạm vi. Chỉ kill khi chắc chắn là một tiến trình đơn lẻ, không persistence, không kết nối ra ngoài.
- **Isolate rồi điều khiển máy thế nào?** EDR giữ kênh về server quản lý. Chặn cả kênh đó thì không gỡ cô lập từ xa được: đó là bug nghiêm trọng.
- **Vì sao quarantine thay vì xoá?** Giữ mẫu để phân tích, lấy IOC săn trên máy khác, khôi phục được nếu nhận nhầm.
