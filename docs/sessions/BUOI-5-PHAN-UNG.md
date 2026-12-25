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
| `task-evidence.xml`, `svc_backup-evidence.txt`, `lsass-ppl.txt` (Windows) | 3 |
| `eradication.txt` (manager) | 4 |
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

> Mỗi khối lệnh có 2 dòng: **Vai trò** (khối đó làm gì trong lab) và **Thực tế** (doanh nghiệp làm việc đó thế nào).

## Bước 0: Dựng kênh phản ứng (làm một lần khi triển khai)

Manager **ra lệnh** qua kết nối 1514, agent **thực thi** bằng SYSTEM. Agent chỉ chạy file có sẵn trong `active-response\bin`, nên script phải nằm trên máy từ trước.

### 0.1 Đặt script lên endpoint (Windows, PowerShell Admin, đứng ở thư mục repo)
```powershell
$bin = "C:\Program Files (x86)\ossec-agent\active-response\bin"
Copy-Item .\automation\active-response\edr-response.ps1, .\automation\active-response\edr-response.cmd $bin
Get-FileHash .\automation\active-response\edr-response.*, "$bin\edr-response.*" | Select-Object Hash, Path
(Get-Acl $bin).Access | Select-Object IdentityReference, FileSystemRights
```
- **Vai trò:** đưa "cánh tay" xuống máy. Hash trùng từng cặp nghĩa là đúng bản trong git. ACL phải cho thấy user thường không ghi được, vì ai sửa được script này là chiếm được quyền SYSTEM.
- **Thực tế:** đẩy hàng loạt bằng GPO, Intune, SCCM hoặc Ansible, script được ký số. EDR thương mại có sẵn chức năng này trong agent. FIM canh thư mục `bin` (đã bật ở Buổi 2), ai sửa script là có alert.

**Cập nhật script về sau**, phát qua nhóm agent thay vì chép tay. Manager (`root`), sau khi `scp` file lên `/tmp`:
```bash
install -o wazuh -g wazuh -m 660 /tmp/edr-response.ps1 /var/ossec/etc/shared/workstations/edr-response.ps1
```
Windows, sau khoảng một phút (chưa thấy file mới thì `Restart-Service WazuhSvc`):
```powershell
cd "C:\Program Files (x86)\ossec-agent"
Get-FileHash shared\edr-response.ps1          # kiểm trước khi chép đè
copy shared\edr-response.ps1 active-response\bin\ -Force
```
Wazuh chỉ phát tới `shared\`, phải tự chép sang `bin`. Khi phát, nó đổi xuống dòng LF thành CRLF nên hash khác bản trong git. Tính hash đúng để so, chạy trên manager: `sed 's/$/\r/' /tmp/edr-response.ps1 | sha256sum`.

### 0.2 Khai báo lệnh (manager)
Thêm vào `/var/ossec/etc/ossec.conf`, trước `</ossec_config>` cuối:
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
- **Vai trò:** đăng ký tên lệnh ứng với tên file. `-t` kiểm tra cú pháp trước, sai thì không restart. Buổi này gọi thẳng tên file qua API nên khối này chưa bắt buộc; nó cần khi muốn rule tự kích hoạt.
- **Thực tế:** muốn tự động thì thêm `<active-response>` gắn với rule. Chỉ tự động hành động nhẹ và có hạn giờ, ví dụ chặn IP brute-force 10 phút. Cô lập cả máy cần người duyệt, vì một alert nhầm có thể làm ngừng việc của cả phòng ban.

### 0.3 Quyền ra lệnh (dashboard → ☰ → Server management → Security)
1. **Policies:** không cần tạo, dùng policy có sẵn `agents_commands_agents` (action `active-response:command`, resource `agent:id:*`, allow). Tạo policy trùng nội dung sẽ báo lỗi 4009, dù đặt tên khác.
2. **Roles → Create role** `edr-responder`, gắn `agents_commands_agents`.
3. **Users → Create user** `edr-api`, chỉ gán role `edr-responder`.

- **Vai trò:** tài khoản chỉ gửi được lệnh phản ứng, không xoá agent hay sửa cấu hình.
- **Thực tế:** SOAR dùng đúng loại tài khoản này. Analyst L1 thường chỉ được xem, L2 trở lên mới được cô lập. Tài khoản này vẫn cô lập được mọi máy, nên mật khẩu phải để trong vault.

### 0.4 Hàm ra lệnh (manager, user `root`)
Tạo file, làm một lần. File không chứa mật khẩu:
```bash
mkdir -p ~/edrlab-evidence
cat > ~/edr-response.sh <<'EOS'
edr_login() {
  local P; read -s -p "API password: " P; echo
  TOKEN=$(curl -sk -u "edr-api:$P" -X POST "https://localhost:55000/security/user/authenticate?raw=true")
  [ "${TOKEN:0:3}" = "eyJ" ] && echo "Dang nhap OK" || echo "SAI mat khau hoac API loi"
}
edr_ar() {  # edr_ar <agent_id> '<json args>' "<ly do>"
  echo "$(date -Is) by=$USER agent=$1 args=$2 reason=\"$3\"" | tee -a ~/edrlab-evidence/response-actions.txt
  curl -sk -X PUT "https://localhost:55000/active-response?agents_list=$1" \
    -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
    -d '{"command":"!edr-response.cmd","arguments":'"$2"'}' | tee -a ~/edrlab-evidence/response-actions.txt; echo
}
EOS
```
Mỗi lần mở terminal (token hết hạn sau 15 phút thì chạy lại `edr_login`):
```bash
source ~/edr-response.sh; edr_login
```
- **Vai trò:** `edr_login` đổi mật khẩu lấy token. `edr_ar` gửi lệnh và tự ghi giờ, người, máy, lý do, kết quả. Dấu `!` nghĩa là gọi thẳng tên file script.
- **Thực tế:** nút "Isolate" trên console EDR cũng gọi API như vậy và bắt nhập lý do. Nhật ký này trả lời câu "ai cắt mạng máy này, lúc nào, vì sao" khi audit.

**Cách khác, chỉ để thử:** ☰ → **Server management → Dev Tools**, dòng đầu là `PUT /active-response?agents_list=002`, JSON `{"command": "!edr-response.cmd", "arguments": ["isolate","x","10.99.0.1"]}` để ở **dòng dưới**. Dev Tools không ghi nhật ký lý do, phải tự ghi.

### 0.5 Thử kênh bằng lệnh vô hại
**Manager:**
```bash
edr_ar 002 '["restore-file","0000"]' "test: response channel"
```
**Windows**, sau 10 giây:
```powershell
Select-String "C:\Program Files (x86)\ossec-agent\active-response\active-responses.log" -Pattern 'edr-response' | Select-Object -Last 1
```
Phải có dòng `hash not in quarantine`. Chữ `error` ở đây là đúng, vì cố tình đưa một hash không tồn tại.
- **Vai trò:** chứng minh cả đường đi: API, agent, script, nhật ký phía máy. Không đụng tới mạng.
- **Thực tế:** kênh phản ứng phải được thử định kỳ. Đừng để đến lúc có sự cố mới biết nó hỏng.

## Bước 1: Thu bằng chứng (Windows, PowerShell Admin)

```powershell
New-Item -ItemType Directory -Force C:\EDRLab | Out-Null
Test-NetConnection 1.1.1.1 -Port 443   # True: mốc so sánh trước khi cô lập
& {
"== collected";   hostname; Get-Date -Format o
"== processes";   Get-CimInstance Win32_Process | Select-Object ProcessId, ParentProcessId, Name, CommandLine | Format-Table -AutoSize | Out-String -Width 300
"== connections"; Get-NetTCPConnection -State Established | Select-Object RemoteAddress, RemotePort, OwningProcess | Format-Table | Out-String
"== sessions";    query user
"== persistence"; reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run; schtasks /query /tn MicrosoftEdgeUpdateCheck
"== admins";      net localgroup administrators
"== hashes";      Get-FileHash C:\Users\Public\invoice_update.ps1, C:\Users\Public\lsass.dmp -ErrorAction SilentlyContinue | Format-List | Out-String
} *>&1 | Out-File -Encoding utf8 C:\EDRLab\triage.txt
```
- **Vai trò:** chụp trạng thái máy trước khi can thiệp. Mỗi mục trả lời một câu hỏi:

| Mục | Trả lời |
|---|---|
| collected | máy nào, lúc nào (không có thì bằng chứng mất giá trị) |
| processes | cái gì đang chạy, ai gọi nó |
| connections | đang nói chuyện với đâu (C2, lan ngang) |
| sessions | ai đang đăng nhập |
| persistence, admins | kẻ tấn công quay lại bằng đường nào |
| hashes | IOC để săn cùng file trên máy khác |

- **Thực tế:** thu theo thứ tự dễ mất trước (RAM, kết nối, tiến trình, rồi mới tới đĩa). SOC thu từ xa bằng Velociraptor, KAPE hoặc "Collect investigation package" của Defender. Vụ nặng thì dump cả RAM.

## Bước 2: Cô lập Windows

**Manager:**
```bash
edr_ar 002 '["isolate","x","10.99.0.1"]' "INC-01: LSASS dump attempt + lateral SSH"
```
Phải thấy `"affected_items": ["002"]`. Đây mới là **đã gửi lệnh**. Đợi khoảng **1 phút** cho script tắt hết rule rồi kiểm chứng. **Chỉ gửi một lần.**

- **Vai trò:** cắt kẻ tấn công khỏi máy mà không tắt máy, nên RAM và file còn nguyên. Trên endpoint, script chạy lần lượt:

| Lệnh trong `edr-response.ps1` | Để làm gì |
|---|---|
| `netsh advfirewall export` | sao lưu firewall để gỡ cô lập về đúng như cũ |
| `Disable-NetFirewallRule` (outbound allow) | rule allow thắng chặn mặc định, không tắt thì vẫn lọt ra ngoài |
| `New-NetFirewallRule` TCP 1514, 1515 | giữ kênh về manager để còn gỡ được |
| `Set-NetFirewallProfile ... Block` | chặn mọi thứ còn lại, cả vào lẫn ra |

- **Thực tế:** tương đương "Network containment" của CrowdStrike hay "Isolate device" của Defender. Làm khi có lan ngang, C2 hoặc lộ credential. DC và server lõi phải có người chịu trách nhiệm duyệt.

**Kiểm chứng (console VM, vì RDP sẽ rớt):**
```powershell
hostname; Get-Date -Format o   # WIN-ENDPOINT, không phải máy host
Test-NetConnection 1.1.1.1 -Port 443 | Select-Object RemoteAddress, RemotePort, TcpTestSucceeded     # False: hết đường ra Internet
Test-NetConnection 10.99.0.1 -Port 1514 | Select-Object RemoteAddress, RemotePort, TcpTestSucceeded  # True: vẫn quản lý được
Get-ChildItem C:\ProgramData\EDRTest | Select-Object Name, LastWriteTime | Format-Table
```
`firewall-before-isolation.wfw` phải có, giờ trùng lúc cô lập. Đây là đường quay về, **không xoá thư mục này**.
- **Vai trò:** chứng minh đủ ba vế: đã cắt mạng, còn điều khiển được, và gỡ lại được.
- **Thực tế:** console báo "đã gửi lệnh" chưa phải là đã cô lập. Analyst kiểm tra rồi mới ghi vào ticket.

> **📷** `isolation.png`: cửa sổ PowerShell này cạnh dashboard agent 002 `Active`.

**Khi gặp lỗi:**

| Lỗi | Nguyên nhân | Xử lý |
|---|---|---|
| `Invalid token`, `Unauthorized` | token hết hạn hoặc sai mật khẩu | chạy lại `edr_login` |
| `3021 Timeout executing API request` | agent không trả lời manager | **kiểm tra endpoint trước** vì lệnh có thể đã tới; tìm `Agent key already in use` trong `/var/ossec/logs/ossec.log`; agent ổn định lại rồi mới gửi lại, chưa ổn thì `Restart-Service WazuhSvc` trên endpoint |
| Cô lập được nhưng log không có dòng `edr-response` | file log đang bị tiến trình khác mở | xem Event 4100 trong `Microsoft-Windows-PowerShell/Operational`; dùng bản script mới, và xem thêm `C:\ProgramData\EDRTest\edr-response-fallback.log` |
| `edr_ar: command not found` | terminal mới, hàm chưa nạp | `source ~/edr-response.sh` |

Lần gửi lỗi vẫn giữ trong `response-actions.txt`. Lúc cô lập có thể xuất hiện loạt alert 92307 "new service creation": đó là script đang đổi rule firewall, ghi chú vào hồ sơ để khỏi nhầm là tấn công.

## Bước 3: Loại bỏ

Phạm vi INC-01, lấy từ log trên manager:

| Máy | Phải dọn | Giữ nguyên |
|---|---|---|
| win-assets-01 (002) | `invoice_update.ps1`, Run key `OneDriveUpdate`, task `MicrosoftEdgeUpdateCheck`, user `svc_backup`, `lsass.dmp` nếu có | 5 tài khoản quản trị hợp lệ của lab (đối chiếu với danh sách của bạn, không ghi tên vào repo công khai) |
| ubuntu-endpoint (001) | user `svc_backup`, mật khẩu và quyền sudo của `devops` | `bunny2202` |

**Trước khi dọn:** bật máy ảo Ubuntu, rồi kiểm tra trên manager. Cả 001 và 002 phải `Active`. Dọn lúc agent mất kết nối thì manager chưa có log để đối chiếu ở Bước 4.
```bash
/var/ossec/bin/agent_control -l
```

### 3.1 Windows: giữ bằng chứng

PowerShell Admin, đăng nhập đúng user `bunny2202`, vì Run key nằm trong HKCU của user này.
```powershell
whoami                                                                     # ...\bunny2202
Copy-Item C:\ProgramData\EDRTest\firewall-before-isolation.wfw C:\EDRLab\  # báo lỗi thì DỪNG
Get-Item C:\EDRLab\firewall-before-isolation.wfw | Select-Object Length, LastWriteTime
schtasks /query /tn MicrosoftEdgeUpdateCheck /xml > C:\EDRLab\task-evidence.xml
net user svc_backup > C:\EDRLab\svc_backup-evidence.txt
Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='Microsoft-Windows-Wininit';Id=12} | Select-Object TimeCreated, Message | Format-List | Out-File -Encoding utf8 C:\EDRLab\lsass-ppl.txt
Get-Content C:\EDRLab\lsass-ppl.txt
```

| Dòng | Vai trò |
|---|---|
| `Copy-Item ... .wfw` | giữ thêm một bản firewall gốc. `unisolate` xoá bản của nó sau khi nạp lại mà không kiểm tra `netsh` có thành công không |
| `schtasks /xml`, `net user` | lưu cấu hình task và thông tin tài khoản trước khi xoá |
| `lsass-ppl.txt` | xem LSASS có được bảo vệ (PPL) **lúc bị tấn công** không |

**Đọc `lsass-ppl.txt`:** dump chạy lúc 14:48:37 ngày 21/12. Tìm lần khởi động cuối cùng **trước** giờ đó:
- Lần đó có dòng `protected process with level: 4`: PPL đã bật, dump theo cách này không đọc được LSASS. Đổi mật khẩu các tài khoản kẻ tấn công đã dùng là đủ.
- Không có dòng nào như vậy: chưa chứng minh được dump thất bại. Đổi mật khẩu **mọi** tài khoản từng đăng nhập máy này.

Dòng ngày 23/12 là của lần khởi động sau, không dùng để kết luận được.

### 3.2 Windows: dọn

```powershell
if ((hostname) -ne 'WIN-ENDPOINT') { Write-Warning 'SAI MAY, DUNG LAI' } else {
  # 1. Cách ly script độc
  Get-Process Notepad -ErrorAction SilentlyContinue | Stop-Process -Force
  $q='C:\ProgramData\EDRTest\Quarantine'; $f='C:\Users\Public\invoice_update.ps1'
  New-Item $q -ItemType Directory -Force | Out-Null
  icacls $q /inheritance:r /grant:r 'Administrators:(OI)(CI)F' 'SYSTEM:(OI)(CI)F' | Out-Null
  if (Test-Path $f) { $h=(Get-FileHash $f).Hash; $h; Move-Item $f "$q\$h.quar"; icacls "$q\$h.quar" /reset | Out-Null }
  # 2. Xoá file dump nếu có
  Remove-Item C:\Users\Public\lsass.dmp -Force -ErrorAction SilentlyContinue
  # 3. Gỡ persistence
  reg delete HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v OneDriveUpdate /f
  schtasks /delete /tn MicrosoftEdgeUpdateCheck /f
  # 4. Xoá tài khoản cửa hậu
  net localgroup administrators svc_backup /delete
  net user svc_backup /delete
  # 5. Bật lại Defender và quét
  Set-MpPreference -DisableRealtimeMonitoring $false
  Start-MpScan -ScanType QuickScan
}
```
SHA256 in ra phải khớp với `triage.txt`: `96D7F4BA7A9C9C45DC6E041299A07867A0F3FB0807BB003FFB91858DE791F9F0`.

| Khối | Vai trò | Thực tế |
|---|---|---|
| 1 | Chuyển mẫu vào thư mục khoá quyền, đổi đuôi để không chạy nhầm. `/reset` để file nhận quyền của thư mục cách ly thay vì giữ quyền cũ | EDR quarantine cũng vậy: giữ mẫu để phân tích, khôi phục được nếu nhận nhầm |
| 2 | Xoá hẳn vì file này có thể chứa credential thật | File dump là bằng chứng nhạy cảm: cần giữ thì mã hoá, giới hạn người đọc |
| 3 | Gỡ **cả hai** đường quay lại, sót một là tái nhiễm | Tìm cùng tên và cùng hash trên toàn hệ thống, không chỉ máy này |
| 4 | Bỏ quyền admin rồi xoá tài khoản cửa hậu | Thường **khoá** trước, giữ SID và log cho điều tra, rồi mới xoá |
| 5 | Khôi phục lớp bảo vệ bị tắt ở Buổi 4. Máy đang mất mạng nên Defender quét bằng signature đã có | Bật Tamper Protection để admin cục bộ cũng không tắt được |

### 3.3 Ubuntu: giữ bằng chứng

Đăng nhập trực tiếp bằng `bunny2202`, **không** dùng `devops`. Lab chỉ cô lập Windows, vì đó là nơi kẻ tấn công đứng để nhảy sang đây; cắt nó là cắt đường SSH. Máy này vẫn có mạng nên làm **liền sau** Windows. Thực tế nếu nghi có đường vào khác thì cô lập cả hai.
```bash
sudo tar czf ~/inc01-homes.tgz /home/devops /home/svc_backup && sudo tar tzf ~/inc01-homes.tgz | wc -l
sudo find /home/devops /home/svc_backup /root -name authorized_keys -exec ls -l {} \;
for u in devops svc_backup; do echo "== $u"; sudo crontab -l -u $u; done
```
`no crontab for ...` là kết quả tốt. Có key hoặc cron lạ thì lưu lại và xử lý trước khi đi tiếp.

### 3.4 Ubuntu: dọn

```bash
sudo pkill -KILL -u svc_backup; sudo pkill -KILL -u devops   # 1. cắt phiên
sudo userdel -r svc_backup                                   # 2. xoá tài khoản cửa hậu
sudo passwd devops                                           # 3. đổi mật khẩu đã lộ
sudo gpasswd -d devops sudo                                  # 4. thu quyền sudo
```
`userdel` báo `mail spool not found` là bình thường.

- **Vai trò:** cắt phiên **trước**, vì đổi mật khẩu không đóng được phiên SSH đang mở. Sau đó mới bịt đường vào lại.
- **Thực tế:** `userdel -r` xoá luôn thư mục home, nên phải có `inc01-homes.tgz` trước. SSH key không mất khi đổi mật khẩu, vì vậy phải kiểm tra `authorized_keys`. Máy bị chiếm quyền root thì thường cài lại từ image sạch.

### 3.5 Đóng đường lan ngang (pfSense)

Tắt rule tạm mở ở Buổi 4 (USER → 10.10.30.20, TCP 22) nếu đã tạo. Bước 5 sẽ kiểm tra lại.

## Bước 4: Kiểm tra sạch

**Windows:**
```powershell
& { hostname; Get-Date -Format o
    "== run key";    reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run
    "== task";       schtasks /query /tn MicrosoftEdgeUpdateCheck 2>&1
    "== admins";     net localgroup administrators
    "== svc_backup"; net user svc_backup 2>&1
    "== public";     Get-ChildItem C:\Users\Public -File -Force | Select-Object Name | Out-String
    "== quarantine"; Get-ChildItem C:\ProgramData\EDRTest\Quarantine | Select-Object Name | Out-String
    "== defender";   Get-MpComputerStatus | Select-Object RealTimeProtectionEnabled, QuickScanEndTime | Format-List | Out-String
} *>&1 | Out-File -Encoding utf8 C:\EDRLab\windows-clean.txt
Get-Content C:\EDRLab\windows-clean.txt
```
**Ubuntu:**
```bash
{ hostname; date -Is; id svc_backup; getent group sudo; id devops; who; } 2>&1 | tee ~/ubuntu-clean.txt
```

| Kiểm tra | Đạt khi |
|---|---|
| Run key | không còn `OneDriveUpdate` (`OneDrive` là của Microsoft, giữ lại) |
| Task, `svc_backup` | báo không tìm thấy. Lỗi ở đây là kết quả mong muốn |
| Nhóm Administrators | chỉ còn 5 tài khoản ở cột "Giữ nguyên" |
| `C:\Users\Public` | không còn `invoice_update.ps1`, `lsass.dmp` |
| Quarantine | có 1 file `96D7F4...quar` |
| Defender | `RealTimeProtectionEnabled : True`, `QuickScanEndTime` là hôm nay |
| Ubuntu | `no such user` với `svc_backup`; nhóm sudo không còn `devops`, `svc_backup` |

**Đối chiếu trên manager** (root), để không chỉ tin vào lời khai của máy từng bị xâm nhập:
```bash
S=$(date +%F)     # ngày dọn; phải chạy trong cùng ngày
grep -E 'svc_backup|OneDriveUpdate|MicrosoftEdgeUpdateCheck|gpasswd' /var/ossec/logs/archives/archives.json \
 | jq -r --arg s "$S" 'select(.timestamp > $s and (.agent.id=="001" or .agent.id=="002")) | [.timestamp[0:19], .agent.name, (.data.win.eventdata.commandLine // .full_log // "-")[0:160]] | @tsv' \
 | sort -u | tee ~/edrlab-evidence/eradication.txt
```
Phải thấy `reg delete`, `schtasks /delete`, `net user svc_backup /delete` từ win-assets-01 và `userdel` từ ubuntu-endpoint.

- **Vai trò:** kiểm lại từng thứ đã dọn ở Bước 3. **Mọi dòng trong bảng đạt thì mới được gỡ cô lập.**
- **Thực tế:** là bằng chứng để đóng ticket. Sau đó SOC theo dõi sát máy thêm một thời gian, có alert cũ lặp lại thì mở lại vụ.

## Bước 5: Gỡ cô lập

Trên manager (root). Chỉ gỡ khi Bước 4 đạt hết và đã có bản dự phòng `.wfw` ở 3.1. Token hết hạn sau 15 phút nên đăng nhập lại:
```bash
source ~/edr-response.sh; edr_login
edr_ar 002 '["unisolate"]' "INC-01: eradication verified"
```
Đợi khoảng 1 phút, rồi kiểm tra trong máy ảo Windows:
```powershell
Test-NetConnection 1.1.1.1 -Port 443       # True
Test-NetConnection 10.99.0.1 -Port 1514    # True
Test-NetConnection 10.10.30.20 -Port 22    # False: đường lan ngang đã đóng
Test-Path C:\ProgramData\EDRTest\firewall-before-isolation.wfw                     # False: script đã dọn
Get-NetFirewallRule -DisplayName 'EDR-Isolation*' -ErrorAction SilentlyContinue    # không ra gì
Get-Content "C:\Program Files (x86)\ossec-agent\active-response\active-responses.log" -Tail 1
```
Dòng log cuối phải là `"action":"unisolate","result":"ok"` (giữa hai trường này có `target`).

| Gặp | Làm |
|---|---|
| API trả `Timeout executing API request` (3021) | Xem `/var/ossec/logs/ossec.log`. Có `Agent key already in use` lặp lại thì restart Wazuh agent trên Windows, đợi `Active` rồi gọi lại |
| API trả `Invalid token` | Token hết hạn, chạy lại `edr_login` |
| Log báo `no saved policy` hoặc vẫn mất mạng | PowerShell Admin trên máy lab: `netsh advfirewall import C:\EDRLab\firewall-before-isolation.wfw` |

- **Vai trò:** nạp lại đúng firewall trước cô lập, qua chính kênh 1514 đã giữ lại.
- **Thực tế:** trả máy cho người dùng khi đã có bằng chứng sạch và người phụ trách đồng ý.

## Bước 6: Đo thời gian và nộp

| Chỉ số | Từ | Đến | Kết quả |
|---|---|---|---|
| **Time to detect** | 14:44:41.8 ngày 21/12: chạy `-enc` (Sysmon `utcTime`) | 14:44:43.0: alert 100210 | **khoảng 1,2 giây** |
| **Time to contain** | 14:44:43 ngày 21/12: alert 100210 | 15:45:35 ngày 25/12: lệnh isolate thành công | **khoảng 4 ngày 1 giờ** |
| **Thời gian loại bỏ** | 15:45:35 ngày 25/12 | giờ trong `windows-clean.txt` | điền |

- **Time to contain ở đây là lịch làm lab**, không phải tốc độ phản ứng. Ghi rõ như vậy trong báo cáo.
- Hai lần isolate đầu (08:35 và 09:06 ngày 25/12) bị API timeout. Ghi cả vào báo cáo: kênh phản ứng cũng có thể hỏng, nên phải kiểm tra định kỳ.
- Time to detect so giờ của hai máy, nên chỉ đúng khi cả hai đồng bộ NTP.

**Gom file.** Trên manager (root), gộp nhật ký của cả hai user đã ra lệnh:
```bash
mkdir -p /tmp/buoi-5
cat /home/ubuntu/edrlab-evidence/response-actions.txt /root/edrlab-evidence/response-actions.txt > /tmp/buoi-5/response-actions.txt
cp /root/edrlab-evidence/eradication.txt /tmp/buoi-5/
chmod 755 /tmp/buoi-5; chmod 644 /tmp/buoi-5/*
```
Trên máy thật:
```powershell
New-Item -ItemType Directory -Force C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-5 | Out-Null
scp wazuh-oci:/tmp/buoi-5/* C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-5\
```
Chép thêm từ hai máy ảo, theo cách đã dùng với `triage.txt`: các file `.txt` và `.xml` trong `C:\EDRLab` thuộc bảng nộp ở đầu bài, `active-responses.log`, và `~/ubuntu-clean.txt`. **Không** chép `inc01-homes.tgz`, file `.quar` hay `lsass.dmp` vào repo.

- **Vai trò:** hai log phải khớp nhau: `response-actions.txt` là phía **ra lệnh**, `active-responses.log` là phía **thực thi**.
- **Thực tế:** thời gian phát hiện và thời gian cô lập là chỉ số SOC báo cáo hằng tháng.

### ✅ Xong Buổi 5 khi

- [ ] Có ảnh `isolation.png`, đủ `False` / `True` trên `WIN-ENDPOINT`
- [ ] Mọi dòng trong bảng Bước 4 đều đạt, trên cả hai máy
- [ ] `eradication.txt` trên manager khớp với những gì đã dọn
- [ ] Đã gỡ cô lập: `True` / `True`, agent 002 `Active`
- [ ] SSH từ Windows sang Ubuntu đã bị chặn
- [ ] Đã kết luận dump LSASS thành công hay không, và đổi mật khẩu theo kết luận đó
- [ ] Đủ file trong `nop-bai\buoi-5\`

Nhắn **"xong buổi 5"**.

---

## Câu hỏi phỏng vấn

- **Khi nào isolate, khi nào chỉ kill?** Isolate khi có lan ngang, C2, credential lộ hoặc chưa rõ phạm vi. Chỉ kill khi chắc chắn là một tiến trình đơn lẻ, không persistence, không kết nối ra ngoài.
- **Isolate rồi điều khiển máy thế nào?** EDR giữ kênh về server quản lý. Chặn cả kênh đó thì không gỡ cô lập từ xa được: đó là bug nghiêm trọng.
- **Vì sao quarantine thay vì xoá?** Giữ mẫu để phân tích, lấy IOC săn trên máy khác, khôi phục được nếu nhận nhầm.
- **API báo thành công là máy đã bị cô lập chưa?** Chưa. Đó là đã gửi lệnh. Phải thử kết nối ngay trên endpoint.
- **Có alert dump LSASS thì credential đã lộ chưa?** Chưa chắc. Alert bắt theo command line nên chỉ chứng minh có người thử. Phải kiểm tra file dump và PPL.
