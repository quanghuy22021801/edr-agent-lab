# Buổi 3: Detection as code, rule hành vi được kiểm chứng

[← Lộ trình](README.md)

**Mục tiêu:** viết rule phát hiện các kỹ thuật của chuỗi tấn công INC-01, quản lý rule trong git, CI kiểm tra tự động, và kiểm chứng từng rule bằng Atomic Red Team (cả trường hợp phải bắt lẫn trường hợp không được báo sai).
**Thời gian:** 2 buổi tối, khoảng 5 tiếng. **Máy:** pfSense, WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT.
**Case:** DET-01, 03, 04, 05, 06, 07, 08 (phát hiện), DET-09 (độ trễ), DET-10 (không báo sai khi dùng bình thường).
**Tạo trong buổi** (Claude viết dựa trên `telemetry-map.md` của bạn):
- `detections/wazuh/edr_rules.xml`: rule tuỳ chỉnh, ID 100200–100299
- `detections/coverage.csv`: ma trận kỹ thuật → telemetry → rule → kết quả
- `automation/python/edrtest/rule_lint.py` + test + bước CI
- `automation/linux/detection_latency.sh`: đo thời gian từ sự kiện đến alert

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

## Bước 1: Cài Atomic Red Team trên WINDOWS-ENDPOINT (30 phút)

Cho máy ra Internet tạm thời (hoặc chép thư mục đã tải ở Buổi 0), PowerShell (Admin):
```powershell
Add-MpPreference -ExclusionPath C:\AtomicRedTeam      # ngoại lệ Defender cho thư mục atomics, ghi lại để gỡ ở Buổi 9
IEX (IWR 'https://raw.githubusercontent.com/redcanaryco/invoke-atomicredteam/master/install-atomicredteam.ps1' -UseBasicParsing)
Install-AtomicRedTeam -getAtomics
Import-Module C:\AtomicRedTeam\invoke-atomicredteam\Invoke-AtomicRedTeam.psd1 -Force
Invoke-AtomicTest T1547.001 -ShowDetailsBrief
```
Ngắt Internet lại sau khi cài xong.

Mỗi kỹ thuật, xem danh sách test bằng `-ShowDetailsBrief`, chọn test phù hợp, rồi chạy theo thứ tự: `-GetPrereqs` → chạy → chụp → `-Cleanup`. Các test nên dùng:

| Kỹ thuật | Test (tìm theo tên trong `-ShowDetailsBrief`) |
|---|---|
| T1547.001 | *Reg Key Run* |
| T1053.005 | test dùng `schtasks` tạo task |
| T1003.001 | *Dump LSASS.exe Memory using comsvcs.dll* (cần tắt Real-time protection của Defender trong lúc chạy, ghi lại và bật lại ngay) |
| T1136.001 | *Create a new user in a command prompt*, sau đó thêm vào nhóm Administrators bằng `net localgroup` |
| T1059.001, T1033, T1087.001 | chạy tay: `powershell -enc ...`, `whoami /all`, `net user`, `ipconfig /all` từ một file `.ps1` đặt trong `C:\Users\Public\` |

## Bước 2: Đo khoảng trống TRƯỚC khi viết rule (45 phút)

Chạy từng kỹ thuật trên với **rule mặc định** của Wazuh. Với mỗi kỹ thuật ghi: có alert không, rule ID, level, có map ATT&CK không. Lệnh xem alert mới:
```bash
sudo tail -n 0 -f /var/ossec/logs/alerts/alerts.json | jq -c '{t:.timestamp, id:.rule.id, lvl:.rule.level, d:.rule.description, mitre:.rule.mitre.id}'
```
Bảng này là **gap analysis**: rule mặc định bắt được gì, bỏ sót gì. Đây là thứ khách hàng và người phỏng vấn muốn thấy nhất.

## Bước 3: Viết rule (Claude viết, bạn đọc hiểu) (45 phút)

Gửi Claude file `telemetry-map.md`, file `evidence/raw/samples.jsonl` và bảng gap ở bước 2. Claude viết `edr_rules.xml` dựa đúng trên tên field thật của bạn, và giải thích từng rule.

**Bạn phải tự giải thích được mỗi rule:** bắt hành vi gì, vì sao chọn điều kiện đó, trường hợp nào sẽ bỏ sót, trường hợp nào có thể báo sai.

## Bước 4: Triển khai rule (15 phút)

```bash
sudo cp edr_rules.xml /var/ossec/etc/rules/edr_rules.xml
sudo chown wazuh:wazuh /var/ossec/etc/rules/edr_rules.xml
sudo /var/ossec/bin/wazuh-analysisd -t        # kiểm tra cú pháp, không có lỗi mới restart
sudo systemctl restart wazuh-manager
```
Với rule trên log Linux (auth.log), có thể thử nhanh bằng `sudo /var/ossec/bin/wazuh-logtest` rồi dán một dòng log mẫu.

## Bước 5: Test dương tính và độ trễ (60 phút)

Chạy lại từng kỹ thuật. Mỗi kỹ thuật:
1. Ghi giờ bắt đầu.
2. Chạy test.
3. Đợi alert của rule mới, chụp alert trên dashboard (thấy rule ID, mô tả, MITRE).
4. `-Cleanup`.

Độ trễ (**DET-09**): script `detection_latency.sh` (tạo trong buổi) so thời gian sự kiện trên endpoint với thời gian alert trên manager, cho từng lần chạy, rồi tính trung vị và p95. Chạy mỗi kỹ thuật 3 lần để có số liệu.

## Bước 6: Test âm tính (DET-10) (30 phút)

Dùng WINDOWS-ENDPOINT bình thường trong 30 phút: mở trình duyệt, Office/Notepad, cài một phần mềm thông thường, chạy Windows Update nếu có. Đếm alert level ≥ 10 trong khoảng thời gian đó:
```bash
sudo jq -c 'select(.rule.level >= 10) | {t:.timestamp, id:.rule.id, d:.rule.description}' /var/ossec/logs/alerts/alerts.json | awk -v s="<giờ bắt đầu ISO>" '$0 > s'
```
Mỗi alert sai: ghi nguyên nhân, tinh chỉnh rule (thêm điều kiện loại trừ), chạy lại cả test dương tính để chắc không làm mất phát hiện. **Ghi lại cả quá trình tinh chỉnh.** Đây là câu chuyện phỏng vấn tốt nhất của buổi.

## Bước 7: Ghi kết quả (30 phút)

- Điền `detections/coverage.csv`: trước/sau, rule ID, độ trễ trung vị.
- Cập nhật DET-01, 03, 04, 05, 06, 07, 08, 09, 10 trong CSV.
- Đẩy lên GitHub, kiểm tra job lint rule trên CI xanh.
- **Giữ** `logall_json` bật đến hết Buổi 4 (cần cho điều tra), nhưng kiểm tra dung lượng: `du -sh /var/ossec/logs/archives/`.
- Commit: `session 3: detection rules as code, validated with Atomic Red Team`.

---

## Kết quả phải có

- [ ] Bảng gap trước khi viết rule
- [ ] `edr_rules.xml` trong repo, CI lint xanh
- [ ] Mỗi kỹ thuật: ảnh alert và bản ghi độ trễ
- [ ] Kết quả 30 phút dùng bình thường (DET-10) và các lần tinh chỉnh
- [ ] `coverage.csv` đầy đủ; 9 case DET cập nhật

## Câu hỏi phỏng vấn

- **Một rule báo quá nhiều cảnh báo sai, bạn làm gì?** Xem 20–50 alert gần nhất, tìm điểm chung (cùng tiến trình cha, cùng đường dẫn, cùng user hệ thống). Loại trừ hẹp nhất có thể (đường dẫn đầy đủ cộng chữ ký số, không loại trừ cả `powershell.exe`). Chạy lại test dương tính để chắc vẫn bắt được. Ghi lý do loại trừ để người sau hiểu.
- **Làm sao biết rule của bạn hoạt động?** Mỗi rule có một test dương tính (Atomic Red Team) và một test âm tính, có số liệu độ trễ. Rule nằm trong git và CI kiểm tra cú pháp.
- **Vì sao phát hiện theo hành vi tốt hơn theo hash?** Hash đổi chỉ cần sửa 1 byte. Hành vi như "mở LSASS với quyền đọc bộ nhớ" thì công cụ nào cũng phải làm, nên kẻ tấn công khó né hơn.
- **Atomic Red Team là gì, có rủi ro không?** Thư viện test nhỏ, mỗi test mô phỏng một kỹ thuật ATT&CK, có lệnh dọn dẹp. Rủi ro: một số test thay đổi hệ thống thật, nên chỉ chạy trong lab, có snapshot, và luôn chạy `-Cleanup`.
