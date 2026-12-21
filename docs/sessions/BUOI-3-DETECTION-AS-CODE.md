# Buổi 3: Detection as code, rule hành vi được kiểm chứng

[← Lộ trình](README.md)

**Mục tiêu:** viết rule phát hiện các kỹ thuật của chuỗi tấn công INC-01, quản lý rule trong git, CI kiểm tra tự động, và kiểm chứng từng rule bằng Atomic Red Team (cả trường hợp phải bắt lẫn trường hợp không được báo sai).
**Thời gian:** 2 buổi tối, khoảng 5 tiếng. **Máy:** Wazuh manager (Oracle), win-assets-01 (002), ubuntu-endpoint (001).
**Case:** DET-01, 03, 04, 05, 06, 07, 08 (phát hiện), DET-09 (độ trễ), DET-10 (không báo sai khi dùng bình thường).
**Tạo trong buổi:** `detections/wazuh/edr_rules.xml` (rule ID 100200–100299), `detections/coverage.csv`. Script đo độ trễ và lint rule thì để sau, chỉ làm khi bạn đã làm tay được.

## 📌 Nộp cuối buổi: `C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-3\`

| File | Lấy ở bước | Nội dung |
|---|---|---|
| `gap-before.txt` | 2 | alert của rule mặc định khi chạy từng kỹ thuật |
| `edr_rules.xml` | 3–4 | file rule đang chạy trên manager |
| `rule-tests.txt` | 5 | alert của rule mới, kèm giờ sự kiện để tính độ trễ |
| `false-positive.txt` | 6 | alert level ≥ 10 trong 30 phút dùng máy bình thường |
| `ghi-chu.txt` | suốt buổi | giờ chạy từng test, lỗi gặp, mỗi lần tinh chỉnh rule (sửa gì, vì sao) |
| 📷 `alert-100210.png` | 5 | ảnh 1 alert của rule tự viết, dùng cho README |
| 📷 `mitre-coverage.png` | 5 | ảnh trang MITRE ATT&CK của dashboard |

Chỉ 2 ảnh, đánh dấu 📷 ở đúng bước. Mọi thứ khác là file txt. Nhắn **"xong buổi 3"** để Claude viết `coverage.csv`, cập nhật case DET và đẩy lên GitHub.

## Trước khi bắt đầu (5 phút)

Rút từ lỗi thật ở Buổi 2, kiểm tra trước để khỏi mất công test lại:
```powershell
Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Sysmon/Operational'; StartTime=(Get-Date).AddHours(-1)} | Group-Object Id | Select-Object Name, Count   # phải có 11, 13, 22, không chỉ 1 và 3
```
```bash
grep logall_json /var/ossec/etc/ossec.conf                      # phải là yes
/var/ossec/bin/agent_control -l                                 # 001, 002 Active
mkdir -p ~/edrlab-evidence
```
Snapshot `S2-telemetry` cho win-assets-01 (Atomic chỉ chạy trên máy này). Thiếu ổ cứng thì xoá snapshot cũ không dùng trong VMware Snapshot Manager, hoặc dùng restore point thay thế: `Enable-ComputerRestore C:\; Checkpoint-Computer -Description S2-telemetry`.

---

## Hiểu bản chất

**Pyramid of Pain:** chặn theo hash hay IP thì kẻ tấn công đổi trong vài giây. Chặn theo **hành vi** (ví dụ "một tiến trình không phải công cụ hệ thống mở LSASS với quyền đọc bộ nhớ") thì kẻ tấn công phải đổi cả cách làm. EDR mạnh là vì phát hiện theo hành vi.

**Vòng đời một rule phát hiện:**
1. **Giả thuyết:** kẻ tấn công làm X, để lại dấu vết Y.
2. **Telemetry:** Y có thật trong log không? (đã có từ Buổi 2)
3. **Rule:** điều kiện chặt vừa đủ.
4. **Test dương tính:** chạy kỹ thuật, rule phải bắn.
5. **Test âm tính:** dùng máy bình thường, rule không được bắn.
6. **Triển khai và theo dõi:** đếm cảnh báo sai, tinh chỉnh.

**Rule Wazuh gồm:**
- `if_sid` / `if_group`: nối vào rule cha.
- `field`: điều kiện trên field đã giải mã, nên dùng `type="pcre2"`.
- `level`: 0–15.
- `mitre`: mã kỹ thuật ATT&CK.
- `frequency` / `timeframe`: tương quan nhiều sự kiện.

**EDR thương mại:** vendor cung cấp sẵn hàng nghìn rule. Khách hàng viết thêm rule riêng, ví dụ custom detection bằng KQL trên Defender hoặc custom IOA trên CrowdStrike. Kỹ năng cốt lõi giống nhau: hiểu telemetry, viết điều kiện, kiểm chứng, tinh chỉnh.

| Kỹ thuật (INC-01) | ATT&CK | Telemetry | Case |
|---|---|---|---|
| PowerShell mã hoá | T1059.001 | Sysmon 1 (`-enc`), 4104 | DET-06 |
| Lệnh dò hệ thống từ script ở thư mục user ghi được | T1033, T1087.001, T1016 | Sysmon 1 (parent nằm trong `C:\Users\`) | DET-05 |
| Run key | T1547.001 | Sysmon 13, FIM registry | DET-03 |
| Scheduled task | T1053.005 | Sysmon 1 (`schtasks /create`), Security 4698 | DET-04 |
| Đọc bộ nhớ LSASS | T1003.001 | Sysmon 10 (target `lsass.exe`), Sysmon 1 (`comsvcs.dll MiniDump`) | (INC-01) |
| Tạo admin cục bộ | T1136.001, T1098 | Security 4720 + 4732 | DET-07 |
| Tạo user sudo trên Linux | T1136.001 | auditd `identity`, auth.log | DET-08 |
| SSH ngang sang Linux | T1021.004 | auth.log trên Ubuntu (đăng nhập từ IP Windows) | (INC-01) |
| File EICAR | – | Defender 1116 | DET-01 |

---

## Bước 1: Cài Atomic Red Team trên win-assets-01 (30 phút)

Atomic Red Team là thư viện test nhỏ. Mỗi test mô phỏng đúng một kỹ thuật ATT&CK và có lệnh dọn dẹp đi kèm. Mục đích là tạo ra **dấu vết thật** để kiểm chứng rule, thay vì đoán xem log trông thế nào.

Mở Internet tạm thời cho máy, PowerShell (Admin):
```powershell
Add-MpPreference -ExclusionPath C:\AtomicRedTeam
IEX (IWR 'https://raw.githubusercontent.com/redcanaryco/invoke-atomicredteam/master/install-atomicredteam.ps1' -UseBasicParsing)
Install-AtomicRedTeam -getAtomics
Import-Module C:\AtomicRedTeam\invoke-atomicredteam\Invoke-AtomicRedTeam.psd1 -Force
Invoke-AtomicTest T1547.001 -ShowDetailsBrief
```
- Dòng 1: Defender sẽ xoá các file test vì chúng giống mã độc. Ngoại lệ này phải ghi vào `ghi-chu.txt` và gỡ ở Buổi 9, vì trong doanh nghiệp mỗi exclusion đều là một lỗ hổng phải giải trình.
- `-ShowDetailsBrief`: liệt kê các test của kỹ thuật, **chưa chạy gì**. Luôn đọc trước khi chạy.

Cài xong thì ngắt Internet. Quy trình chạy mỗi test: `-ShowDetails` (đọc lệnh nó sẽ chạy) → `-GetPrereqs` → chạy → `-Cleanup`.

| Kỹ thuật | Test |
|---|---|
| T1547.001 | *Reg Key Run* |
| T1053.005 | test dùng `schtasks` tạo task |
| T1003.001 | *Dump LSASS.exe Memory using comsvcs.dll*. Phải tắt Real-time protection trong lúc chạy, ghi lại, rồi bật lại ngay |
| T1136.001 | *Create a new user in a command prompt*, sau đó `net localgroup Administrators <user> /add` |
| T1059.001, T1033, T1087.001 | chạy tay: tạo `C:\Users\Public\recon.ps1` chứa `whoami /all; net user; ipconfig /all`, chạy nó, rồi chạy thêm `powershell -enc dwBoAG8AYQBtAGkA` |
| T1136.001 Linux | Ubuntu: `sudo useradd -m edrsudo && sudo usermod -aG sudo edrsudo`, sau đó `sudo userdel -r edrsudo` |

## Bước 2: Đo khoảng trống trước khi viết rule (45 phút)

Trên manager, để lệnh này chạy trong lúc bạn lần lượt chạy các test ở bước 1:
```bash
sudo tail -n 0 -f /var/ossec/logs/alerts/alerts.json | jq --unbuffered -c '{t:.timestamp, agent:.agent.name, id:.rule.id, lvl:.rule.level, d:.rule.description, mitre:.rule.mitre.id}' | tee ~/edrlab-evidence/gap-before.txt
```
`alerts.json` chỉ chứa sự kiện **đã khớp rule**. Kỹ thuật nào không có dòng ở đây thì rule mặc định đang bỏ sót, dù sự kiện thô vẫn nằm trong `archives.json`. Ghi vào `ghi-chu.txt` giờ chạy từng test, để biết dòng nào ứng với test nào.

Kết quả là **gap analysis**: rule mặc định bắt được gì, bỏ sót gì, alert có level đủ cao để người trực ca để ý hay không. Đây là thứ khách hàng hỏi đầu tiên.

> **📌 LƯU** `gap-before.txt`.

## Bước 3: Viết rule (60 phút)

**Tự viết rule đầu tiên** để nắm cấu trúc. Rule bắt PowerShell chạy lệnh mã hoá:
```xml
<group name="edr,">
  <rule id="100210" level="12">
    <if_group>sysmon_event1</if_group>
    <field name="win.eventdata.image" type="pcre2">(?i)\\(powershell|pwsh)\.exe$</field>
    <field name="win.eventdata.commandLine" type="pcre2">(?i)\s-(e|ec|enc\w*)\s</field>
    <description>Encoded PowerShell command: $(win.eventdata.commandLine)</description>
    <mitre><id>T1059.001</id></mitre>
  </rule>
</group>
```
| Dòng | Ý nghĩa |
|---|---|
| `id` | rule tự viết dùng dải 100000+ để không đụng rule của Wazuh; lab này dùng 100200–100299 |
| `level` | 0–15. Từ 12 trở lên là mức người trực ca phải xem ngay |
| `if_group sysmon_event1` | chỉ xét sự kiện đã được rule Sysmon gốc nhận là "tạo tiến trình", không chạy trên mọi log nên nhẹ hơn |
| `field … image` | tiến trình là PowerShell, dù đã bị đổi tên đường dẫn |
| `field … commandLine` | có cờ `-e`, `-enc`, `-encodedcommand`. Kẻ tấn công hay viết tắt, nên regex phải bắt cả các dạng ngắn |
| `$(…)` | đưa command line vào mô tả alert, người trực ca không phải mở chi tiết |
| `mitre` | gắn kỹ thuật ATT&CK để thống kê độ phủ |

Tên field phải lấy đúng từ `telemetry-raw.jsonl` của Buổi 2 (phần dưới `data.`). Sai một chữ hoa chữ thường là rule không bao giờ bắn.

Các rule còn lại: gửi Claude `gap-before.txt` và `telemetry-raw.jsonl`, Claude viết theo đúng field thật của bạn. Với mỗi rule, bạn phải tự trả lời được bốn câu: bắt hành vi gì, vì sao chọn điều kiện này, cách nào để né nó, trường hợp nào báo sai.

## Bước 4: Triển khai rule (15 phút)

```bash
sudo nano /var/ossec/etc/rules/edr_rules.xml          # dán rule
sudo chown wazuh:wazuh /var/ossec/etc/rules/edr_rules.xml
sudo /var/ossec/bin/wazuh-analysisd -t && sudo systemctl restart wazuh-manager
```
- `wazuh-analysisd -t`: nạp thử toàn bộ rule mà không khởi động. Rule lỗi mà restart thì manager **dừng phân tích**, cả hệ thống mất phát hiện. Vì vậy dùng `&&`: kiểm tra qua mới restart.
- Rule trên log Linux (auth.log, audit) thử được ngay bằng `sudo /var/ossec/bin/wazuh-logtest`: dán một dòng log, nó in ra rule nào khớp. Rule Windows thì thử bằng cách chạy lại hành động.

> **📌 LƯU** `edr_rules.xml` (chép từ manager về).

## Bước 5: Test dương tính và độ trễ (60 phút)

Chạy lại từng kỹ thuật, mỗi kỹ thuật 3 lần, trong khi manager chạy:
```bash
sudo tail -n 0 -f /var/ossec/logs/alerts/alerts.json | jq --unbuffered -c 'select((.rule.id|tonumber) as $i | $i >= 100200 and $i <= 100299) | {alert:.timestamp, ev:(.data.win.eventdata.utcTime // .predecoder.timestamp // "-"), id:.rule.id, d:.rule.description}' | tee ~/edrlab-evidence/rule-tests.txt
```
- `select(...)`: chỉ hiện rule của bạn, bỏ nhiễu.
- **Độ trễ** (DET-09) = giờ alert (`alert`, giờ manager) trừ giờ sự kiện xảy ra trên máy (`ev`; với Sysmon là `utcTime` theo giờ UTC nên cộng 7 tiếng, với log Linux là giờ ghi trong dòng log). Phép trừ này chỉ đúng khi giờ hai bên đã đồng bộ NTP, đó là lý do lỗi giờ ở Buổi 1 phải sửa trước.
- Mỗi kỹ thuật lấy 3 lần, ghi giá trị trung vị. Trong lab vài giây là bình thường. Nếu lên hàng phút thì nghi agent đang dồn hàng đợi (Buổi 8).

> **📌 LƯU** `rule-tests.txt`.

> **📷 CHỤP 1** `alert-100210.png`: Dashboard → **Threat Hunting** → **Events**, lọc `rule.id: 100210`, mở một alert. Khung hình phải có `rule.id`, `rule.description` (có command line), `rule.mitre.id` T1059.001, `agent.name`. Che IP public nếu lộ.
>
> **📷 CHỤP 2** `mitre-coverage.png`: chạy xong mọi test, vào **MITRE ATT&CK** → **Dashboard**, khoảng thời gian 24 giờ, lọc `rule.groups: edr` (group đặt trong file rule). Ảnh cho thấy các kỹ thuật rule của bạn đã bắt. Đây là ảnh nhà tuyển dụng hiểu ngay không cần đọc.

## Bước 6: Test âm tính (DET-10) (30 phút)

Ghi giờ bắt đầu, rồi dùng máy bình thường trong 30 phút: trình duyệt, Notepad, cài một phần mềm thông thường, Windows Update. Sau đó:
```bash
sudo jq -c 'select(.rule.level >= 10 and .timestamp > "<giờ bắt đầu, ví dụ 2026-12-20T20:00>") | {t:.timestamp, id:.rule.id, d:.rule.description, cmd:.data.win.eventdata.commandLine}' /var/ossec/logs/alerts/alerts.json | tee ~/edrlab-evidence/false-positive.txt
```
Một rule báo sai trên máy bình thường thì người trực ca sẽ bỏ qua nó, kể cả lúc nó báo đúng. Mỗi alert sai: tìm điểm chung, thêm điều kiện loại trừ **hẹp nhất có thể** (ví dụ đúng đường dẫn đầy đủ của trình cài đặt, không loại trừ cả `powershell.exe`), rồi chạy lại bước 5 để chắc vẫn bắt được. Ghi từng lần tinh chỉnh vào `ghi-chu.txt`. Đây là câu chuyện phỏng vấn tốt nhất của buổi.

> **📌 LƯU** `false-positive.txt`.

## Bước 7: Gom file và nộp (10 phút)

Trên manager:
```bash
cp /var/ossec/etc/rules/edr_rules.xml ~/edrlab-evidence/
mkdir -p /tmp/buoi-3 && cp ~/edrlab-evidence/{gap-before.txt,edr_rules.xml,rule-tests.txt,false-positive.txt} /tmp/buoi-3/ && chmod 644 /tmp/buoi-3/*
```
Trên Windows (thay `ubuntu` bằng user SSH của bạn):
```powershell
scp ubuntu@10.99.0.1:/tmp/buoi-3/* C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-3\
```
Thêm 2 ảnh và `ghi-chu.txt`, gửi Claude và nhắn **"xong buổi 3"**. Giữ `logall_json` bật đến hết Buổi 4.

---

## Kết quả phải có

- [ ] Bảng gap trước khi viết rule
- [ ] `edr_rules.xml` chạy trên manager, `wazuh-analysisd -t` sạch
- [ ] Mỗi kỹ thuật có alert của rule mới và độ trễ trung vị
- [ ] 2 ảnh 📷 cho README
- [ ] Kết quả 30 phút dùng bình thường (DET-10) và các lần tinh chỉnh
- [ ] `coverage.csv` đầy đủ; 9 case DET cập nhật

## Câu hỏi phỏng vấn

- **Một rule báo quá nhiều cảnh báo sai, bạn làm gì?** Xem 20–50 alert gần nhất, tìm điểm chung (cùng tiến trình cha, cùng đường dẫn, cùng user hệ thống). Loại trừ hẹp nhất có thể (đường dẫn đầy đủ cộng chữ ký số, không loại trừ cả `powershell.exe`). Chạy lại test dương tính để chắc vẫn bắt được. Ghi lý do loại trừ để người sau hiểu.
- **Làm sao biết rule của bạn hoạt động?** Mỗi rule có một test dương tính (Atomic Red Team) và một test âm tính, có số liệu độ trễ. Rule nằm trong git và CI kiểm tra cú pháp.
- **Vì sao phát hiện theo hành vi tốt hơn theo hash?** Hash đổi chỉ cần sửa 1 byte. Hành vi như "mở LSASS với quyền đọc bộ nhớ" thì công cụ nào cũng phải làm, nên kẻ tấn công khó né hơn.
- **Atomic Red Team là gì, có rủi ro không?** Thư viện test nhỏ, mỗi test mô phỏng một kỹ thuật ATT&CK, có lệnh dọn dẹp. Rủi ro: một số test thay đổi hệ thống thật, nên chỉ chạy trong lab, có snapshot, và luôn chạy `-Cleanup`.
