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

### 0.4 Hàm ra lệnh (manager, mỗi phiên làm việc)
```bash
mkdir -p ~/edrlab-evidence
read -s -p "API password: " P; echo
TOKEN=$(curl -sk -u "edr-api:$P" -X POST "https://localhost:55000/security/user/authenticate?raw=true")
echo "${TOKEN:0:3}"   # eyJ = OK; khác = sai user/mật khẩu
ar() {  # ar <agent_id> '<json args>' "<ly do>"
  echo "$(date -Is) by=$USER agent=$1 args=$2 reason=\"$3\"" | tee -a ~/edrlab-evidence/response-actions.txt
  curl -sk -X PUT "https://localhost:55000/active-response?agents_list=$1" \
    -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
    -d '{"command":"!edr-response.cmd","arguments":'"$2"'}' | tee -a ~/edrlab-evidence/response-actions.txt; echo
}
```
- **Vai trò:** đổi mật khẩu lấy token (hết hạn sau 15 phút, hết thì chạy lại từ dòng `read`), rồi gói việc ra lệnh thành hàm `ar`. Mỗi lần gọi đều ghi giờ, người, máy, lý do và kết quả. Dấu `!` nghĩa là gọi thẳng tên file script.
- **Thực tế:** nút "Isolate" trên console EDR cũng gọi API như vậy và bắt nhập lý do. Nhật ký này trả lời câu "ai cắt mạng máy này, lúc nào, vì sao" khi audit.

**Cách khác:** ☰ → **Server management → Dev Tools**, chạy `PUT /active-response?agents_list=002` với body `{"command": "!edr-response.cmd", "arguments": ["isolate","x","10.99.0.1"]}`, rồi tự ghi nhật ký bằng tay.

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

```bash
ar 002 '["isolate","x","10.99.0.1"]' "INC-01: LSASS dump attempt + lateral SSH"
```
Phải thấy `"affected_items": ["002"]`: manager đã gửi lệnh. Máy bị cô lập thật hay chưa thì xem phần kiểm chứng bên dưới.

- **Vai trò:** cắt kẻ tấn công khỏi máy mà không tắt máy, nên RAM và file còn nguyên. Trên endpoint, script chạy lần lượt:

| Lệnh trong `edr-response.ps1` | Để làm gì |
|---|---|
| `netsh advfirewall export` | sao lưu firewall để gỡ cô lập về đúng như cũ |
| `Disable-NetFirewallRule` (outbound allow) | rule allow thắng chặn mặc định, không tắt thì vẫn lọt ra ngoài |
| `New-NetFirewallRule` TCP 1514, 1515 | giữ kênh về manager để còn gỡ được |
| `Set-NetFirewallProfile ... Block` | chặn mọi thứ còn lại, cả vào lẫn ra |

- **Thực tế:** tương đương "Network containment" của CrowdStrike hay "Isolate device" của Defender. Làm khi có lan ngang, C2 hoặc lộ credential. DC và server lõi phải có người chịu trách nhiệm duyệt.

Kiểm chứng (thao tác ở console VM, vì RDP sẽ rớt):
```powershell
Test-NetConnection 1.1.1.1 -Port 443     # False: mất Internet, không gọi C2 được
Test-NetConnection 10.99.0.1 -Port 1514  # True: vẫn quản lý được
```
Manager: `/var/ossec/bin/agent_control -i 002 | grep -i status` vẫn `Active`.
- **Vai trò:** chứng minh đủ hai vế: đã cắt mạng **và** còn điều khiển được.
- **Thực tế:** console báo "đã gửi lệnh" chưa phải là đã cô lập. Analyst phải kiểm tra rồi mới ghi vào ticket.

> **📷** `isolation.png`: dashboard agent 002 `Active` cạnh cửa sổ PowerShell với 2 kết quả trên.

## Bước 3: Loại bỏ

**Windows (PowerShell Admin, đúng user đã bị tấn công vì Run key nằm trong HKCU):**
```powershell
# 1. Cách ly script độc
$q='C:\ProgramData\EDRTest\Quarantine'; New-Item $q -ItemType Directory -Force | Out-Null
icacls $q /inheritance:r /grant:r 'Administrators:(OI)(CI)F' 'SYSTEM:(OI)(CI)F' | Out-Null
Move-Item C:\Users\Public\invoice_update.ps1 "$q\$((Get-FileHash C:\Users\Public\invoice_update.ps1).Hash).quar"
# 2. Xoá file dump nếu có
Remove-Item C:\Users\Public\lsass.dmp -Force -ErrorAction SilentlyContinue
# 3. Gỡ persistence
reg delete HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v OneDriveUpdate /f
schtasks /delete /tn MicrosoftEdgeUpdateCheck /f
# 4. Xoá tài khoản cài thêm
net localgroup administrators svc_backup /delete; net user svc_backup /delete
# 5. Bật lại Defender và quét
Set-MpPreference -DisableRealtimeMonitoring $false; Start-MpScan -ScanType QuickScan
```

| Khối | Vai trò | Thực tế |
|---|---|---|
| 1 | Chuyển mẫu vào thư mục khoá quyền, đổi đuôi để không chạy nhầm | EDR quarantine cũng vậy: giữ mẫu để phân tích, khôi phục được nếu nhận nhầm |
| 2 | Xoá hẳn vì file chứa credential thật. Không có file thì kiểm tra dump có thành công không (Buổi 4, Bước 5) | Dump thành công: đổi mật khẩu mọi tài khoản từng đăng nhập máy này. Bị PPL chặn: chỉ cần đổi các tài khoản kẻ tấn công đã dùng |
| 3 | Gỡ **cả hai** đường quay lại, sót một là tái nhiễm | Tìm cùng tên và cùng hash trên toàn hệ thống, không chỉ máy này |
| 4 | Bỏ quyền admin rồi xoá tài khoản cửa hậu | Thường **khoá** trước, giữ SID và log cho điều tra, rồi mới xoá |
| 5 | Khôi phục lớp bảo vệ bị tắt ở Buổi 4 | Bật Tamper Protection để admin cục bộ cũng không tắt được |

**Ubuntu** (đăng nhập trực tiếp):
```bash
sudo pkill -KILL -u svc_backup; sudo pkill -KILL -u devops   # 1. cắt phiên
sudo userdel -r svc_backup                                   # 2. xoá tài khoản cửa hậu
sudo passwd devops                                           # 3. đổi mật khẩu đã lộ
sudo gpasswd -d devops sudo                                  # 4. thu quyền sudo
```
- **Vai trò:** cắt phiên **trước**, vì đổi mật khẩu không đóng được phiên SSH đang mở. Sau đó mới bịt đường vào lại.
- **Thực tế:** sao lưu home trước khi `userdel -r` vì trong đó có bằng chứng, và kiểm tra thêm `~/.ssh/authorized_keys` với cron. SSH key không mất khi đổi mật khẩu. Máy bị chiếm quyền root thì thường cài lại từ image sạch.

## Bước 4: Kiểm tra sạch

```powershell
& { hostname; Get-Date -Format o; reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run; schtasks /query /tn MicrosoftEdgeUpdateCheck 2>&1
    net localgroup administrators; net user svc_backup 2>&1; Get-ChildItem C:\Users\Public -File | Select-Object Name | Out-String
    Get-MpComputerStatus | Select-Object RealTimeProtectionEnabled | Out-String } *>&1 | Out-File -Encoding utf8 C:\EDRLab\windows-clean.txt
```
```bash
{ id svc_backup 2>&1; getent group sudo; who; } | tee ~/ubuntu-clean.txt
```
Đúng khi: không còn Run key `OneDriveUpdate`, task, `svc_backup`; nhóm admin và sudo chỉ còn tài khoản hợp lệ; RTP `True`. Lỗi "không tìm thấy" ở đây là kết quả mong muốn.

- **Vai trò:** kiểm lại từng thứ đã dọn ở Bước 3. Đây là điều kiện để được gỡ cô lập.
- **Thực tế:** là bằng chứng để đóng ticket. Sau đó SOC theo dõi sát máy thêm một thời gian, có alert cũ lặp lại thì mở lại vụ.

## Bước 5: Gỡ cô lập, đo thời gian

```bash
ar 002 '["unisolate"]' "INC-01: eradication verified"
```
`Test-NetConnection 1.1.1.1 -Port 443` trở lại `True`. Chép `C:\Program Files (x86)\ossec-agent\active-response\active-responses.log` và `~/edrlab-evidence/response-actions.txt` (dùng `scp`) vào `buoi-5\`.

- **Vai trò:** nạp lại firewall đã sao lưu. Hai log khớp nhau: `response-actions.txt` là phía **ra lệnh**, `active-responses.log` là phía **thực thi**.
- **Thực tế:** trả máy cho người dùng khi đã có bằng chứng sạch và người phụ trách đồng ý. Hai số dưới đây là chỉ số SOC báo cáo hằng tháng:
  - **Time to detect:** từ lúc chạy `-enc` đến alert 100210.
  - **Time to contain:** từ alert nặng đầu tiên đến lệnh isolate. Nếu làm Buổi 5 khác ngày với Buổi 4 thì ghi rõ, vì số này khi đó là lịch làm lab chứ không phải tốc độ phản ứng.

Nhắn **"xong buổi 5"**.

---

## Câu hỏi phỏng vấn

- **Khi nào isolate, khi nào chỉ kill?** Isolate khi có lan ngang, C2, credential lộ hoặc chưa rõ phạm vi. Chỉ kill khi chắc chắn là một tiến trình đơn lẻ, không persistence, không kết nối ra ngoài.
- **Isolate rồi điều khiển máy thế nào?** EDR giữ kênh về server quản lý. Chặn cả kênh đó thì không gỡ cô lập từ xa được: đó là bug nghiêm trọng.
- **Vì sao quarantine thay vì xoá?** Giữ mẫu để phân tích, lấy IOC săn trên máy khác, khôi phục được nếu nhận nhầm.
