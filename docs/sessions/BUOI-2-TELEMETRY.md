# Buổi 2: Telemetry, để agent thực sự "nhìn thấy" kẻ tấn công

[← Lộ trình](README.md)

**Mục tiêu:** bật đủ nguồn dữ liệu trên Windows và Linux qua cấu hình tập trung theo group, rồi chứng minh từng hành động trên endpoint sinh ra sự kiện gì.
**Thời gian:** khoảng 2,5 tiếng. **Máy:** pfSense, WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT.
**Case:** OPS-10 (cấu hình tập trung đến được agent), COMP-07 (chạy cùng Defender).
**File dùng (đã có):** `configs/wazuh/workstations.agent.conf`, `configs/wazuh/servers.agent.conf`, `configs/linux/audit-edr.rules`.

## 📌 Nộp cuối buổi: `C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-2\`

| File | Lấy ở bước | Nội dung |
|---|---|---|
| `windows-telemetry-status.txt` | 1 | trạng thái Sysmon, logging, Defender, agent |
| `group-config-sync.txt` | 3 | cấu hình group hợp lệ và đã đồng bộ xuống agent |
| `telemetry-events.txt` | 5 | sự kiện thu được khi làm 9 hành động |
| `telemetry-raw.jsonl` | 5 | sự kiện thô (Claude dùng để viết rule Buổi 3, **không** đưa lên GitHub) |
| `ghi-chu.txt` | suốt buổi | giờ làm từng hành động 1–9, hành động nào hiện alert trên dashboard, lỗi gặp |

Nộp xong nhắn **"xong buổi 2"**: Claude dựng `evidence/TELEMETRY/telemetry-map.md`, cập nhật OPS-10 và COMP-07, rồi đưa lên GitHub.

---

## Hiểu bản chất

**EDR chỉ phát hiện được thứ nó nhìn thấy.** Phần lớn giá trị của EDR nằm ở telemetry, không phải ở rule.

| Nguồn | EDR thương mại (Defender for Endpoint, CrowdStrike…) | Lab này |
|---|---|---|
| Tạo tiến trình, nạp DLL | Driver kernel đăng ký callback với Windows, thấy mọi tiến trình ngay khi tạo | Sysmon (cũng là driver) Event 1, 7; Security 4688 |
| Truy cập bộ nhớ tiến trình khác (LSASS) | Callback kernel và ETW Threat-Intelligence | Sysmon Event 10 |
| File, registry | Minifilter driver, registry callback | Sysmon 11, 12–14; Wazuh FIM |
| Mạng, DNS | WFP (Windows Filtering Platform) | Sysmon 3, 22 |
| Script bị làm rối | AMSI: thấy nội dung sau khi giải mã | PowerShell 4104 (script block logging) |
| Linux | eBPF hoặc kernel module | auditd + FIM |

Ba điểm cần nắm:
1. **Event khác alert.** Wazuh chỉ lưu sự kiện khớp rule (alert). EDR thương mại lưu toàn bộ telemetry để săn lại sau. Đây là khác biệt lớn nhất, và là lý do Buổi 6 dùng thêm Velociraptor.
2. **4688 khác Sysmon 1.** 4688 có sẵn trong Windows nhưng thiếu hash và command line của tiến trình cha. Sysmon 1 có hash, parent command line, user và integrity level.
3. **Telemetry có giá.** Mỗi nguồn thêm vào làm tăng EPS, dung lượng lưu trữ và tải CPU. Cấu hình Sysmon là sự đánh đổi giữa nhìn thấy và chi phí. Đây là việc tuning hằng ngày của kỹ sư EDR.

| Sysmon ID | Ý nghĩa | Kỹ thuật tấn công điển hình |
|---|---|---|
| 1 | Tạo tiến trình | gần như mọi thứ, PowerShell mã hoá (T1059.001) |
| 3 | Kết nối mạng | C2, tải payload |
| 7 | Nạp DLL | DLL sideloading |
| 8 | CreateRemoteThread | process injection (T1055) |
| 10 | Mở tiến trình khác | đọc LSASS lấy credential (T1003.001) |
| 11 | Tạo file | thả payload, Startup folder |
| 12/13 | Sửa registry | Run key persistence (T1547.001) |
| 22 | Truy vấn DNS | C2 theo tên miền |

---

## Bước 1: Bật telemetry trên win-assets-01 (30 phút)

Chép `Sysmon64.exe` (trong `Sysmon.zip`) và `sysmonconfig.xml` từ `D:\edr-tools\` vào `C:\EDRLab\`. PowerShell (Admin), làm từng khối:

**1a. Sysmon: cảm biến chính**
```powershell
cd C:\EDRLab
.\Sysmon64.exe -accepteula -i .\sysmonconfig.xml
Get-Service Sysmon64
Get-WinEvent -LogName Microsoft-Windows-Sysmon/Operational -MaxEvents 5 | Format-Table TimeCreated, Id -AutoSize
```
`-i` cài driver `SysmonDrv` vào kernel cùng service `Sysmon64`, rồi nạp cấu hình. Driver nhận callback từ Windows mỗi khi có tiến trình, kết nối, file, registry. Cấu hình quyết định giữ sự kiện nào. Đổi cấu hình sau này: `.\Sysmon64.exe -c .\sysmonconfig.xml`.

**1b. PowerShell script block logging (4104)**
```powershell
$k = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging'
New-Item $k -Force | Out-Null
Set-ItemProperty $k -Name EnableScriptBlockLogging -Value 1 -Type DWord
```
PowerShell ghi lại nội dung script **sau khi giải mã**, nên lệnh `-enc` hay script bị làm rối vẫn hiện nguyên hình.

**1c. Tạo tiến trình kèm command line (4688)**
```powershell
auditpol /set /subcategory:"{0CCE922B-69AE-11D9-BED3-505054503030}" /success:enable
$k = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit'
New-Item $k -Force | Out-Null
Set-ItemProperty $k -Name ProcessCreationIncludeCmdLine_Enabled -Value 1 -Type DWord
```
Nguồn dự phòng có sẵn trong Windows, dùng khi Sysmon bị gỡ. Mặc định 4688 không có command line, nên phải bật thêm khoá registry.

**1d. Quản lý tài khoản và nhóm (4720, 4732…)**
```powershell
auditpol /set /subcategory:"{0CCE9235-69AE-11D9-BED3-505054503030}" /success:enable /failure:enable
auditpol /set /subcategory:"{0CCE9237-69AE-11D9-BED3-505054503030}" /success:enable /failure:enable
```
Ghi việc tạo user và thêm vào nhóm Administrators, kỹ thuật persistence rất phổ biến. Dùng GUID thay cho tên subcategory để lệnh chạy được trên Windows mọi ngôn ngữ.

Trong doanh nghiệp, 1b–1d được đẩy bằng **Group Policy** cho cả nghìn máy, còn Sysmon thì triển khai như một phần mềm. Ở đây làm tay để hiểu từng cái.

**1e. Lưu trạng thái**
```powershell
& {
"== sysmon";   Get-Service Sysmon64 | Format-List Name, Status
"== 4104";     Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging'
"== audit";    auditpol /get /subcategory:"{0CCE922B-69AE-11D9-BED3-505054503030},{0CCE9235-69AE-11D9-BED3-505054503030},{0CCE9237-69AE-11D9-BED3-505054503030}"
"== defender"; Get-MpComputerStatus | Format-List AMServiceEnabled, RealTimeProtectionEnabled
"== agent";    Get-Service WazuhSvc | Format-List Name, Status
} *>&1 | Out-File -Encoding utf8 C:\EDRLab\windows-telemetry-status.txt
```
> **📌 LƯU** `windows-telemetry-status.txt` vào `buoi-2\`.

Script `automation/windows/Enable-EndpointTelemetry.ps1` làm đúng 1a–1e trong một lệnh (tuỳ chọn, để đối chiếu).

## Bước 2: Bật auditd trên UBUNTU-ENDPOINT (15 phút)

Chép `configs/linux/audit-edr.rules` từ repo vào `~/edrlab/` trên Ubuntu, rồi:
```bash
sudo apt-get install -y auditd
sudo cp ~/edrlab/audit-edr.rules /etc/audit/rules.d/
sudo augenrules --load
sudo auditctl -l
sudo useradd edrprobe && sudo userdel edrprobe && sudo ausearch -k identity -ts recent | tail -5
```
- `auditd` là cảm biến có sẵn trong kernel Linux, tương tự Sysmon bên Windows. Mỗi rule gắn một **key** (`-k`) để sau này lọc theo hành vi.
- `augenrules --load` gộp các file trong `rules.d` rồi nạp vào kernel. `auditctl -l` liệt kê những rule **đang chạy thật**, file có trên đĩa chưa chắc đã được nạp.
- Dòng cuối là test nhanh: tạo rồi xoá một user, sau đó tìm theo key `identity`. Có kết quả tức là cảm biến hoạt động.

Phải thấy các key `exec_user`, `identity`, `priv_change`, `persistence`, `edr_tamper`.

## Bước 3: Cấu hình tập trung theo group trên WAZUH-SIEM (20 phút)

```bash
# chép 2 file agent.conf từ repo lên server trước (scp hoặc nano)
sudo cp workstations.agent.conf /var/ossec/etc/shared/workstations/agent.conf
sudo cp servers.agent.conf     /var/ossec/etc/shared/servers/agent.conf
sudo chown wazuh:wazuh /var/ossec/etc/shared/{workstations,servers}/agent.conf
sudo /var/ossec/bin/verify-agent-conf          # phải báo OK cho cả hai
```
Vì sao làm theo group: trong doanh nghiệp không ai sửa tay `ossec.conf` trên từng máy. Cấu hình đặt ở manager, theo nhóm máy, và một thay đổi sẽ áp cho cả nghìn máy. Hai file này nói với agent:
- `workstations`: đọc kênh Sysmon, PowerShell 4104, Defender; theo dõi file ở `C:\Users\Public` và thư mục Startup; theo dõi registry Run/RunOnce/Services (những chỗ mã độc hay cài để tự chạy lại).
- `servers`: đọc `audit.log` và theo dõi các thư mục hệ thống.

`verify-agent-conf` kiểm tra cú pháp trước khi đẩy xuống. Đẩy một file XML hỏng xuống là agent mất cấu hình.

Manager tự đẩy cấu hình xuống agent; agent tự khởi động lại khi nhận cấu hình mới. Đợi 1–2 phút rồi kiểm tra:
```bash
{ sudo /var/ossec/bin/verify-agent-conf
  sudo /var/ossec/bin/agent_groups -S -i 002
  sudo /var/ossec/bin/agent_groups -S -i 001; } 2>&1 | tee ~/group-config-sync.txt
```
> **📌 LƯU** `group-config-sync.txt` vào `buoi-2\`.
Phải báo đã đồng bộ (synchronized). Trên Windows, mở `C:\Program Files (x86)\ossec-agent\shared\agent.conf` thấy đúng nội dung. Đó là bằng chứng cho **OPS-10**.

## Bước 4: Bật lưu toàn bộ sự kiện tạm thời (5 phút)

Để thấy cả sự kiện không thành alert (cần cho bước 5 và Buổi 3), trên WAZUH-SIEM sửa `/var/ossec/etc/ossec.conf`, trong khối `<global>`:
```xml
<logall_json>yes</logall_json>
```
`sudo systemctl restart wazuh-manager`.

Bản chất: mặc định manager **chỉ lưu sự kiện khớp rule** (vào `alerts.json`), còn lại bỏ đi. Bật `logall_json` thì giữ **mọi** sự kiện. Đây chính là khác biệt giữa SIEM thông thường và EDR: EDR lưu toàn bộ telemetry để săn lại về sau. Sự kiện thô sẽ nằm ở `/var/ossec/logs/archives/archives.json`. **Nhớ tắt lại ở cuối Buổi 4**, vì file này lớn rất nhanh.

## Bước 5: Bản đồ telemetry, phần quan trọng nhất của buổi (60 phút)

Làm từng hành động vô hại dưới đây, rồi tìm sự kiện tương ứng. Trên WAZUH-SIEM:
```bash
sudo tail -n 0 -f /var/ossec/logs/archives/archives.json | jq --unbuffered -c '{t:.timestamp, a:.agent.name, id:.data.win.system.eventID, img:.data.win.eventdata.image, cmd:.data.win.eventdata.commandLine}' | tee ~/telemetry-events.txt
```
`tail -n 0 -f` chỉ đọc sự kiện mới. `jq` rút 5 field: giờ, máy, Event ID, tiến trình, command line. Đây là các field bạn sẽ dùng để viết rule ở Buổi 3.

Để lệnh này chạy suốt bước 5, xong thì bấm Ctrl+C.
(nếu `jq` chưa có: `sudo apt-get install -y jq`)

| # | Hành động trên endpoint | Nguồn và Event ID mong đợi |
|---|---|---|
| 1 | `cmd.exe /c whoami` | Sysmon 1, Security 4688 |
| 2 | `powershell -enc dwBoAG8AYQBtAGkA` (là `whoami` mã hoá) | Sysmon 1 (command line còn mã hoá), PowerShell 4104 (thấy `whoami` đã giải mã) |
| 3 | `Test-NetConnection 10.99.0.1 -Port 443` và `Resolve-DnsName edrlab-test.local` | Sysmon 3 (kết nối mạng), 22 (truy vấn DNS) |
| 4 | Tạo file `C:\Users\Public\test.txt` | Sysmon 11, Wazuh FIM (syscheck) |
| 5 | `reg add HKLM\Software\Microsoft\Windows\CurrentVersion\Run /v EDRTest /d calc.exe /f`, sau đó xoá đi | Sysmon 13, Wazuh FIM registry |
| 6 | `net user edrtest P@ssw0rd123! /add`, sau đó `net user edrtest /delete` | Security 4720, 4726 |
| 7 | Ghi file EICAR vào `C:\Users\Public\` (Defender đang bật): chuỗi chuẩn lấy ở eicar.org, dùng `Set-Content` | Defender 1116/1117 → **COMP-07** |
| 8 | Ubuntu: `sudo useradd edrtest && sudo userdel edrtest` | auditd key `identity` |
| 9 | Ubuntu: `echo test \| sudo tee /etc/cron.d/edrtest && sudo rm /etc/cron.d/edrtest` | auditd `persistence`, Wazuh FIM |

Mỗi hành động: ghi giờ vào `ghi-chu.txt`, đợi khoảng 30 giây, xem dashboard có alert không và ghi lại (có/không, mô tả alert).

Làm xong 9 hành động, lấy sự kiện thô để Claude đọc đúng tên field:
```bash
sudo grep -E 'edrtest|EDRTest|whoami|dwBoAG8A|EICAR|test\.txt|cron\.d' /var/ossec/logs/archives/archives.json > ~/telemetry-raw.jsonl
wc -l ~/telemetry-raw.jsonl
```
> **📌 LƯU** `telemetry-events.txt` và `telemetry-raw.jsonl` vào `buoi-2\`.

Dòng 2 là dòng đáng giá nhất khi phỏng vấn: cùng một lệnh, Sysmon chỉ thấy chuỗi base64, còn 4104 thấy nội dung thật.

## Bước 6: Nộp và snapshot (5 phút)

1. Kiểm tra thư mục `buoi-2\` đủ 5 file như bảng ở đầu.
2. Nhắn Claude **"xong buổi 2"**.
3. **Giữ** `logall_json` bật (Buổi 3–4 cần), nhưng kiểm tra dung lượng: `du -sh /var/ossec/logs/archives/`.
4. VMware: snapshot **`S2-telemetry`** cho 2 endpoint; Oracle: boot-volume backup `S2-telemetry` cho VM Wazuh (vì đã sửa `ossec.conf` và group config).

---

## Xong khi

- [ ] Sysmon, 4104, 4688 có command line, auditd đều bật
- [ ] Hai agent nhận đúng `agent.conf` theo group
- [ ] Thư mục `buoi-2\` đủ 5 file; snapshot `S2-telemetry`

## Câu hỏi phỏng vấn

- **Vì sao EDR cần driver kernel?** Để thấy sự kiện ngay khi xảy ra và trước khi tiến trình độc kịp xoá dấu vết. Driver dùng callback do Windows cung cấp (tạo tiến trình, nạp image, mở handle, registry, file qua minifilter), nên chặn được chứ không chỉ ghi lại. Đọc log sau khi đã ghi thì chậm hơn và kẻ tấn công có thể xoá log.
- **Kẻ tấn công dùng `powershell -enc`, bạn thấy nội dung bằng cách nào?** Script block logging (4104) và AMSI ghi lại nội dung sau khi PowerShell giải mã. Command line chỉ thấy chuỗi base64.
- **Event 4688 và Sysmon 1 khác nhau thế nào?** Sysmon 1 có hash file, parent command line, ProcessGuid để nối cây tiến trình. 4688 phải bật thêm mới có command line.
- **Wazuh có phải EDR không?** Wazuh là XDR/SIEM mã nguồn mở có agent. Nó làm được phát hiện và phản ứng ở mức cơ bản, nhưng thiếu sensor kernel riêng, chặn theo thời gian thực, lưu trữ telemetry đầy đủ để săn, và tự bảo vệ mạnh. Lab này đo đúng những khoảng trống đó.
