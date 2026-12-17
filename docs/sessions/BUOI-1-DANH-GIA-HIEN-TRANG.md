# Buổi 1: Đánh giá hiện trạng trước triển khai

[← Lộ trình](README.md)

**Mục tiêu:** biết chính xác lab đang ở trạng thái nào trước khi thay đổi: phiên bản, agent, cổng, kết nối. Đầu ra là một báo cáo hiện trạng có kết luận **Go / No-go** cho Buổi 2.
**Thời gian:** khoảng 1 tiếng. **Máy:** pfSense, WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT.
**Thay đổi duy nhất:** tạo 2 group agent (bước 4). Mọi bước khác chỉ đọc.

## 📌 Nộp cuối buổi: `C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-1\`

| File | Lấy ở bước | Nội dung |
|---|---|---|
| `manager-baseline.txt` | 2 | output script thu thập trên WAZUH-SIEM |
| `windows-connectivity.txt` | 3 | output checker trên Windows |
| `ubuntu-connectivity.txt` | 3 | output checker trên Ubuntu |
| `groups.txt` | 4 | danh sách agent trong 2 group |
| `ghi-chu.txt` | suốt buổi | 3 IP, trạng thái tunnel WireGuard, lỗi gặp và cách đã sửa (vài dòng là đủ) |

Không cần chụp ảnh. Nộp xong thì nhắn Claude **"xong buổi 1"**: Claude rà file, xoá thông tin nhạy cảm, viết báo cáo `evidence/BASELINE/current-state.md` (tiếng Anh, có kết luận Go/No-go) và đưa lên GitHub.

---

## Hiểu bản chất

Đến hệ thống của khách hàng, việc đầu tiên **không phải là cài**. Phải trả lời được: đang chạy phiên bản gì, bao nhiêu agent đang kết nối, mạng có mở đúng cổng không, có gì đang hỏng sẵn. Không có hiện trạng thì không biết lỗi phát sinh sau đó là do mình hay có từ trước, và không có điểm so sánh để chứng minh mình đã cải thiện được gì.

| Cổng | Dùng cho |
|---|---|
| TCP 1514 | agent gửi sự kiện, manager gửi lệnh phản ứng |
| TCP 1515 | đăng ký agent (chỉ cần lúc đăng ký) |
| TCP 55000 | Wazuh API |
| TCP 443 | dashboard |

---

## Bước 1: Bật máy, ghi IP (10 phút)

Bật **pfSense** trước, rồi **WAZUH-SIEM** (đợi 2–3 phút cho indexer lên), sau đó hai endpoint.

IP theo sơ đồ SOC V4: `<IP_MGR>` = 10.99.0.1 (Wazuh trên Oracle, qua WireGuard), `<IP_WIN>` = 10.10.50.30 (win-assets-01, agent 005), `<IP_UBU>` = 10.10.30.20 (agent 001). Kiểm tra lại bằng `hostname -I` / `ipconfig`; khác thì ghi vào `ghi-chu.txt`.

Manager nằm trên Oracle, endpoint đi tới qua tunnel WireGuard trên pfSense. Trước khi chạy checker, kiểm tra tunnel: pfSense → **VPN → WireGuard → Status** phải có *latest handshake* trong vòng 2–3 phút; từ endpoint `ping 10.99.0.1` được.

Nếu checker báo `TCP 1514` FAIL, kiểm tra theo thứ tự đường đi: (1) rule pfSense trên zone USER/APP_SERVER cho phép tới 10.99.0.1:1514, (2) tunnel WireGuard còn handshake, (3) Security List/NSG của Oracle mở 1514 cho subnet WireGuard, (4) firewall trên chính VM Oracle (`sudo iptables -L INPUT -n`). Ghi nguyên nhân tìm được vào `ghi-chu.txt`: đây là kiểu sự cố hay gặp nhất khi triển khai agent tới server trên cloud.

## Bước 2: Thu thập trên WAZUH-SIEM (10 phút)

Chép `automation/linux/collect_manager_baseline.sh` lên server (scp, hoặc mở `nano` rồi dán), rồi:
```bash
mkdir -p ~/edrlab && cd ~/edrlab
sed -i 's/\r$//' collect_manager_baseline.sh && chmod +x collect_manager_baseline.sh
sudo ./collect_manager_baseline.sh
```
Script chỉ đọc và ghi mọi thứ vào một file `~/edrlab-evidence/BASELINE-...-manager.txt`.

> **📌 LƯU** file đó thành `buoi-1\manager-baseline.txt`.

Mở file, lấy (ghi vào `ghi-chu.txt`):

| Tìm | Ghi |
|---|---|
| `WAZUH_VERSION="v4.x.y"` | `<VER>` = `4.x.y`; `<VER_OLD>` = bản patch thấp hơn một bậc |
| Mục *Danh sách agent* | `<WIN_ID>`, `<UBU_ID>` (dạng `001`) |
| Mục *Trạng thái kết nối agent* | Active / Disconnected |
| Mục *Cổng đang nghe* | có 1514, 1515, 55000, 443 |
| Mục *Dịch vụ systemd* | cả 4 dịch vụ `active` |

| Nếu | Làm |
|---|---|
| Thiếu cổng 1514/1515 | `sudo systemctl status wazuh-manager`, rồi `sudo tail -50 /var/ossec/logs/ossec.log` |
| `wazuh-indexer` không active | thường do thiếu RAM: cho VM ít nhất 6 GB, `sudo systemctl restart wazuh-indexer` |
| Agent Disconnected | để đó, bước 3 sẽ chỉ ra nguyên nhân |

## Bước 3: Kiểm tra kết nối trên hai endpoint (15 phút)

**WINDOWS-ENDPOINT:** chép thư mục `automation\` của repo vào `C:\EDRLab\automation\`. Mở PowerShell (Admin):
```powershell
Set-ExecutionPolicy -Scope Process Bypass
cd C:\EDRLab\automation\windows
.\Test-AgentConnectivity.ps1 -Manager <IP_MGR> *>&1 | Out-File -Encoding utf8 C:\EDRLab\windows-connectivity.txt
"FAIL count: $LASTEXITCODE"; Get-Content C:\EDRLab\windows-connectivity.txt
```
(`*>&1 | Out-File -Encoding utf8` để file là UTF-8; dùng `*>` thì PowerShell 5.1 ghi UTF-16 và GitHub hiện thành file nhị phân.)

**UBUNTU-ENDPOINT:** chép `automation/linux/*.sh` vào `~/edrlab/`:
```bash
cd ~/edrlab && sed -i 's/\r$//' *.sh && chmod +x *.sh
sudo ./check_agent_connectivity.sh <IP_MGR> | tee ~/ubuntu-connectivity.txt
```

> **📌 LƯU** `windows-connectivity.txt` và `ubuntu-connectivity.txt` vào `buoi-1\`.

Mỗi checker in PASS / WARN / FAIL cho từng mục kèm cách sửa; mã thoát bằng số FAIL.

| Kết quả | Xử lý |
|---|---|
| `Clock offset` WARN "could not read server time" | bình thường trên PowerShell 5.1; tự so giờ hai máy, lệch dưới 1 phút là được |
| `TCP 1515` WARN khi agent đã đăng ký | chấp nhận được |
| `Service running` FAIL | `Start-Service WazuhSvc`; nếu lại dừng thì đọc 50 dòng cuối `ossec.log` |
| `Manager address` FAIL | sửa `<address>` trong `ossec.conf`, restart agent |
| `TCP 1514` FAIL | rule pfSense hoặc firewall máy; trên manager kiểm tra `ss -ltnp \| grep 1514` |
| `Agent registered` FAIL | đăng ký lại theo `deployment/DEPLOYMENT-GUIDE.md` |

Sửa được lỗi nào thì **chạy lại checker**, lưu đè file txt, và ghi vào `ghi-chu.txt` một dòng: vấn đề → nguyên nhân → cách sửa. Lỗi thật đã xử lý là phần giá trị nhất của báo cáo.

## Bước 4: Tạo group và gán agent (5 phút)

Trên WAZUH-SIEM:
```bash
sudo /var/ossec/bin/agent_groups -a -g workstations -q
sudo /var/ossec/bin/agent_groups -a -g servers -q
sudo /var/ossec/bin/agent_groups -a -i <WIN_ID> -g workstations -q
sudo /var/ossec/bin/agent_groups -a -i <UBU_ID> -g servers -q
{ sudo /var/ossec/bin/agent_groups -l -g workstations; sudo /var/ossec/bin/agent_groups -l -g servers; } | tee ~/edrlab-evidence/groups.txt
```

> **📌 LƯU** `groups.txt` vào `buoi-1\`.
Group dùng để đẩy cấu hình khác nhau cho máy trạm và máy chủ ở Buổi 2, đúng như doanh nghiệp chia chính sách theo nhóm máy.

## Bước 5: Nộp và snapshot (5 phút)

1. Kiểm tra thư mục `buoi-1\` đủ 5 file như bảng ở đầu.
2. Nhắn Claude **"xong buổi 1"**.
3. VMware: snapshot **`S1-assessed`** cho 2 endpoint (manager chỉ thêm group, chưa cần backup).

---

## Xong khi

- [ ] Đã có `<VER>`, `<VER_OLD>`, `<WIN_ID>`, `<UBU_ID>`, 3 IP
- [ ] Thư mục `buoi-1\` đủ 5 file
- [ ] Hai checker 0 FAIL, hoặc FAIL đã ghi rõ nguyên nhân
- [ ] 2 group đã gán agent; snapshot `S1-assessed`

## Kể khi phỏng vấn (30 giây)

"Trước khi triển khai EDR, tôi làm đánh giá hiện trạng như khi nhận hệ thống của khách hàng: ghi phiên bản manager và agent, kiểm tra các cổng 1514/1515/55000, chạy script kiểm tra kết nối tôi viết cho cả Windows và Linux. Script trả PASS/WARN/FAIL kèm cách sửa, mã thoát bằng số lỗi nên dùng được để chặn một đợt triển khai hỏng. Đầu ra là báo cáo hiện trạng có kết luận Go/No-go và snapshot để rollback."

Gửi Claude sau buổi: dòng `WAZUH_VERSION` và các dòng không PASS của hai checker.
