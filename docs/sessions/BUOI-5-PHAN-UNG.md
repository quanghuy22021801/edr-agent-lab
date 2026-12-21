# Buổi 5: Phản ứng theo playbook (kill, quarantine, gỡ persistence, isolate)

[← Lộ trình](README.md)

**Mục tiêu:** xử lý INC-01 đến khi sạch bằng các hành động phản ứng gửi từ server, có lý do và người duyệt cho từng hành động; sau đó kiểm thử từng hành động như một tính năng sản phẩm (cả trường hợp lỗi).
**Thời gian:** khoảng 3 tiếng. **Máy:** win-assets-01 (002) và ubuntu-endpoint (001) đang ở trạng thái bị xâm nhập sau Buổi 4, Wazuh manager.
**Case:** DET-15, DET-16 (isolate/unisolate), DET-12, 13, 14 nếu làm phần kiểm thử thêm.
**File đã có:** `automation/active-response/edr-response.ps1` và `.cmd` (hành động phản ứng chạy trên agent).
**Tạo trong buổi:** mục "Containment, eradication, recovery" của báo cáo INC-01; `playbooks/PB-01…04` (Claude viết từ những gì bạn làm thật).

## 📌 Nộp cuối buổi: `C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-5\`

| File | Lấy ở bước | Nội dung |
|---|---|---|
| `triage.txt` | 1 | bằng chứng nhanh trước khi đụng vào máy |
| `response-actions.txt` | 2, 5 | audit trail trên manager: giờ, máy, hành động, lý do, kết quả API |
| `active-responses.log` | 2, 5 | log của agent Windows khi thực thi lệnh |
| `windows-clean.txt`, `ubuntu-clean.txt` | 4 | kiểm tra sạch sau khi dọn |
| 📷 `isolation.png` | 2 | máy đang bị cô lập nhưng vẫn `Active` trên dashboard |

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

## Bước 0: Chuẩn bị kênh phản ứng từ xa (20 phút)

EDR khác antivirus ở chỗ analyst **ra lệnh cho máy từ console trung tâm**. Với Wazuh, kênh đó là *active response*: manager gửi lệnh xuống agent qua chính kết nối 1514, agent chạy một script trong thư mục `active-response\bin` bằng quyền SYSTEM.

**Windows:** chép `edr-response.ps1` và `edr-response.cmd` từ repo vào `C:\Program Files (x86)\ossec-agent\active-response\bin\`. Agent chỉ chạy script nằm trong thư mục này, nên kẻ tấn công không thể bắt agent chạy file tuỳ ý.

**Manager:** khai báo lệnh trong `/var/ossec/etc/ossec.conf`, đặt trước thẻ `</ossec_config>` cuối cùng:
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

**Lấy token API.** Mật khẩu user API `wazuh-wui` nằm trong file cài đặt:
```bash
tar -xOf /home/ubuntu/wazuh-install-files.tar wazuh-install-files/wazuh-passwords.txt | grep -A1 "'wazuh-wui'"
read -s -p "API password: " P; echo
TOKEN=$(curl -sk -u "wazuh-wui:$P" -X POST "https://localhost:55000/security/user/authenticate?raw=true")
echo ${#TOKEN}      # khác 0 là có token; token hết hạn sau 15 phút, hết thì chạy lại dòng này
```
`read -s` để mật khẩu không hiện trên màn hình và không nằm trong lịch sử lệnh.

**Hàm gửi lệnh có ghi audit trail.** Mỗi hành động phản ứng phải trả lời được: ai, lúc nào, làm gì, vì sao:
```bash
ar() {  # ar <agent_id> '<json args>' "<ly do>"
  echo "$(date -Is) agent=$1 args=$2 reason=\"$3\"" | tee -a ~/edrlab-evidence/response-actions.txt
  curl -sk -X PUT "https://localhost:55000/active-response?agents_list=$1" \
    -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
    -d '{"command":"!edr-response.cmd","arguments":'"$2"'}' | tee -a ~/edrlab-evidence/response-actions.txt; echo
}
```
Phần JSON để trong dấu nháy đơn vì trong nháy kép, bash hiểu `!` là lệnh gọi lại lịch sử và báo lỗi. `!edr-response.cmd` nghĩa là chạy đúng file script đó trên agent. `arguments` được agent chuyển cho script qua stdin, script đọc ra hành động và đối tượng.

## Bước 1: Thu bằng chứng nhanh (15 phút)

Thu **trước khi** cô lập hay xoá bất cứ thứ gì: tiến trình, kết nối mạng, phiên đăng nhập là những thứ mất ngay khi bạn can thiệp. Trên win-assets-01, PowerShell (Admin):
```powershell
& {
"== time";        Get-Date -Format o
"== processes";   Get-CimInstance Win32_Process | Select-Object ProcessId, ParentProcessId, Name, CommandLine | Format-Table -AutoSize | Out-String -Width 300
"== connections"; Get-NetTCPConnection -State Established | Select-Object LocalPort, RemoteAddress, RemotePort, OwningProcess | Format-Table -AutoSize
"== sessions";    query user
"== tasks";       schtasks /query /tn MicrosoftEdgeUpdateCheck /v /fo list
"== run keys";    reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run
"== admins";      net localgroup administrators
"== files";       Get-ChildItem C:\Users\Public -File | Select-Object Name, Length, LastWriteTime
"== hashes";      Get-FileHash C:\Users\Public\invoice_update.ps1, C:\Users\Public\lsass.dmp -ErrorAction SilentlyContinue | Format-List
} *>&1 | Out-File -Encoding utf8 C:\EDRLab\triage.txt
```
Hash được lấy trước khi cách ly file, để sau này săn cùng file đó trên các máy khác và chứng minh file không bị sửa trong lúc xử lý.

> **📌 LƯU** `triage.txt`.

## Bước 2: Cô lập máy Windows (15 phút)

Có lan ngang và credential đã lộ, nên **cô lập trước khi dọn**, để kẻ tấn công không phản ứng lại trong lúc bạn xử lý. Trên manager:
```bash
ar 002 '["isolate","x","10.99.0.1"]' "INC-01: LSASS dump + lateral SSH to 10.10.30.20"
```
Kết quả API phải có `"affected_items": ["002"]`. Script trên agent làm 4 việc:
1. Xuất toàn bộ chính sách firewall hiện tại ra file để khôi phục được về sau.
2. Tắt mọi rule "cho phép đi ra".
3. Thêm đúng một rule cho phép TCP 1514/1515 tới 10.99.0.1.
4. Đặt mặc định chặn cả chiều vào lẫn chiều ra.

Kết quả là máy bị cắt khỏi mọi thứ, **trừ kênh về manager**. Nhờ vậy vẫn ra lệnh được để gỡ cô lập. Đó là nguyên lý của "Isolate device" trên Defender for Endpoint và CrowdStrike.

Kiểm chứng trên Windows:
```powershell
Test-NetConnection 1.1.1.1 -Port 443 | Select-Object TcpTestSucceeded     # phải False: mất Internet, không gọi C2 được
Test-NetConnection 10.10.30.20 -Port 22 | Select-Object TcpTestSucceeded   # phải False: không lan ngang được
Test-NetConnection 10.99.0.1 -Port 1514 | Select-Object TcpTestSucceeded   # phải True: vẫn quản lý được
Get-Content 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log' -Tail 3
```
Trên manager: `/var/ossec/bin/agent_control -i 002 | grep -i status` vẫn phải `Active`.

> **📷 CHỤP** `isolation.png`: một ảnh ghép, bên trái dashboard agent 002 `Active`, bên phải cửa sổ PowerShell với các kết quả `Test-NetConnection` ở trên.

## Bước 3: Loại bỏ (40 phút)

Máy đang bị cô lập, bạn thao tác trực tiếp trên console, giống như analyst dùng "live response" của EDR. Từng việc dưới đây đi kèm lý do.

**Windows (PowerShell Admin):**
```powershell
# 1. Cách ly script độc: giữ mẫu để phân tích, chỉ Admin/SYSTEM đọc được
$q = 'C:\ProgramData\EDRTest\Quarantine'; New-Item $q -ItemType Directory -Force | Out-Null
icacls $q /inheritance:r /grant:r 'Administrators:F' 'SYSTEM:F' | Out-Null
$h = (Get-FileHash C:\Users\Public\invoice_update.ps1).Hash
Move-Item C:\Users\Public\invoice_update.ps1 "$q\$h.quar"

# 2. Xoá file dump LSASS: nó chứa credential thật, giữ lại là thêm rủi ro; hash đã có trong triage.txt
Remove-Item C:\Users\Public\lsass.dmp -Force

# 3. Gỡ persistence: cả hai điểm, sót một là kẻ tấn công quay lại sau lần đăng nhập tới
reg delete HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v OneDriveUpdate /f
schtasks /delete /tn MicrosoftEdgeUpdateCheck /f

# 4. Tài khoản do kẻ tấn công tạo: gỡ khỏi Administrators rồi xoá
net localgroup administrators svc_backup /delete
net user svc_backup /delete

# 5. Defender: chắc chắn đã bật lại, rồi quét nhanh
Set-MpPreference -DisableRealtimeMonitoring $false; Start-MpScan -ScanType QuickScan
```
Vì sao **cách ly** script mà **xoá** file dump: script là mẫu mã độc, cần giữ để phân tích và lấy IOC. File dump là dữ liệu nhạy cảm của chính mình, giữ lại không có ích gì.

Credential: LSASS đã bị dump nên **mọi tài khoản từng đăng nhập máy này phải đổi mật khẩu**, kể cả tài khoản của bạn. Trong lab, đổi mật khẩu `bunny2202` hoặc ít nhất ghi lại khuyến nghị này trong báo cáo.

**Ubuntu** (đăng nhập trực tiếp, không qua `devops`):
```bash
sudo pkill -KILL -u svc_backup; sudo pkill -KILL -u devops      # cắt mọi phiên đang mở
sudo userdel -r svc_backup                                      # xoá tài khoản kẻ tấn công tạo
sudo passwd devops                                              # đổi mật khẩu tài khoản bị lộ
sudo gpasswd -d devops sudo                                     # thu hồi quyền sudo nếu không thật sự cần
sudo ls -la /home/devops/.ssh 2>/dev/null                       # kẻ tấn công hay cài thêm SSH key để quay lại
```
Thứ tự: **cắt phiên trước**, rồi mới xoá tài khoản và đổi mật khẩu. Đổi mật khẩu không đóng được phiên SSH đang mở.

## Bước 4: Kiểm tra sạch (15 phút)

**Windows:**
```powershell
& {
"== run";    reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run
"== task";   schtasks /query /tn MicrosoftEdgeUpdateCheck 2>&1
"== admins"; net localgroup administrators
"== user";   net user svc_backup 2>&1
"== public"; Get-ChildItem C:\Users\Public -File | Select-Object Name
"== quar";   Get-ChildItem C:\ProgramData\EDRTest\Quarantine
"== av";     Get-MpComputerStatus | Select-Object RealTimeProtectionEnabled, QuickScanEndTime
} *>&1 | Out-File -Encoding utf8 C:\EDRLab\windows-clean.txt
```
**Ubuntu:**
```bash
{ id svc_backup 2>&1; getent group sudo; who; sudo ls -la /home/devops/.ssh 2>&1; } | tee ~/ubuntu-clean.txt
```
Kết quả đúng: không còn Run key, task hay user `svc_backup`; nhóm admin và nhóm sudo chỉ còn tài khoản hợp lệ; file độc đã nằm trong Quarantine.

> **📌 LƯU** `windows-clean.txt`, `ubuntu-clean.txt`.

## Bước 5: Gỡ cô lập và đo thời gian (10 phút)

Chỉ gỡ cô lập **sau khi** đã kiểm tra sạch:
```bash
ar 002 '["unisolate"]' "INC-01: eradication verified on both hosts"
```
Kiểm chứng: `Test-NetConnection 1.1.1.1 -Port 443` trở lại `True`. Chạy thử lệnh này **trước** Bước 2 để biết lúc bình thường máy ra được Internet.

Lấy log agent về: chép `C:\Program Files (x86)\ossec-agent\active-response\active-responses.log` vào `buoi-5\`.

Hai con số cho README, lấy giờ từ `alerts-timeline.txt` (Buổi 4) và `response-actions.txt`:
- **Time to detect:** từ lúc chạy `-enc` đến alert 100210 (vài giây).
- **Time to contain:** từ alert nặng đầu tiên đến lệnh isolate. Trong lab con số này dài vì bạn còn đang điều tra; ngoài đời SOC đặt mục tiêu tính bằng phút cho mức P1.

> **📌 LƯU** `response-actions.txt` (từ `~/edrlab-evidence/` trên manager, lấy về bằng `scp` như các buổi trước), `active-responses.log`. Nhắn **"xong buổi 5"**.

## Kiểm thử thêm (tuỳ chọn, nếu còn thời gian)

Thử hành động phản ứng như một tính năng sản phẩm. Mỗi ý chỉ cần một lệnh `ar`:
- **Cô lập 2 lần liên tiếp:** lần hai phải báo `already isolated`, không được làm hỏng chính sách đã lưu.
- **Gỡ cô lập khi chưa cô lập:** phải báo lỗi rõ ràng.
- **Kill tiến trình được bảo vệ** (`["kill-process","lsass"]`): Windows phải từ chối, script ghi lỗi chứ không treo.
- **Khởi động lại máy khi đang cô lập:** sau reboot máy còn bị cô lập không?

Hành vi nào không như mong đợi thì đó là bug, ghi lại để mở GitHub Issue.

---

## Kết quả phải có

- [ ] Cô lập bằng lệnh từ manager, máy vẫn `Active`, không lan ngang được
- [ ] Đã gỡ hết persistence và tài khoản của kẻ tấn công trên cả 2 máy, có file kiểm tra sạch
- [ ] Audit trail `response-actions.txt` có lý do cho từng hành động
- [ ] Ảnh `isolation.png`

## Câu hỏi phỏng vấn

- **Khi nào isolate, khi nào chỉ kill tiến trình?** Isolate khi có dấu hiệu lan ngang, C2 hoặc credential bị lộ, hay khi chưa rõ phạm vi. Chỉ kill khi đã chắc chắn là một tiến trình đơn lẻ, không có kết nối ra ngoài và không có persistence. Với máy chủ quan trọng, isolate cần chủ hệ thống đồng ý.
- **Isolate rồi thì làm sao điều khiển máy đó?** EDR giữ kênh về server quản lý (ở đây là TCP 1514/1515 tới manager). Nếu isolate chặn cả kênh này thì không thể gỡ isolate từ xa, và đó là một bug nghiêm trọng.
- **Vì sao quarantine thay vì xoá?** Giữ mẫu để phân tích, lấy IOC săn trên máy khác, và khôi phục được nếu là file hợp lệ bị nhận nhầm.
- **Sau khi dọn máy, làm sao chắc kẻ tấn công không quay lại?** Kiểm tra mọi điểm persistence (Run key, task, service, WMI, Startup), khoá tài khoản do kẻ tấn công tạo, đổi mật khẩu tài khoản bị lộ, rồi theo dõi chặt máy và tài khoản đó thêm vài ngày.
