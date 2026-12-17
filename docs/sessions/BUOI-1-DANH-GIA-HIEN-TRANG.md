# Buổi 1: Đánh giá hiện trạng trước triển khai

[← Lộ trình](README.md)

**Mục tiêu:** biết chính xác lab đang ở trạng thái nào trước khi thay đổi: phiên bản, agent, cổng, kết nối. Đầu ra là một báo cáo hiện trạng có kết luận **Go / No-go** cho Buổi 2.
**Thời gian:** khoảng 1 tiếng. **Máy:** pfSense, WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT.
**Thay đổi duy nhất:** tạo 2 group agent (bước 4). Mọi bước khác chỉ đọc.

## 📌 Nộp cuối buổi: `C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-1\`

| File | Lấy ở bước | Nội dung |
|---|---|---|
| `manager-baseline.txt` | 2 | hiện trạng manager |
| `windows-connectivity.txt` | 3 | kiểm tra agent trên Windows |
| `ubuntu-connectivity.txt` | 3 | kiểm tra agent trên Ubuntu |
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

Manager nằm trên Oracle, endpoint đi tới qua tunnel WireGuard trên pfSense. Trước khi kiểm tra agent, xem tunnel: pfSense → **VPN → WireGuard → Status** phải có *latest handshake* trong vòng 2–3 phút; từ endpoint `ping 10.99.0.1` được.

Nếu TCP 1514 không thông, kiểm tra theo thứ tự đường đi: (1) rule pfSense trên zone USER/APP_SERVER cho phép tới 10.99.0.1:1514, (2) tunnel WireGuard còn handshake, (3) iptables trên VM Oracle phải cho phép cổng đó trên `wg0`. Security List của Oracle chỉ cần mở UDP 51820, vì 1514/1515 đi bên trong tunnel. Ghi nguyên nhân tìm được vào `ghi-chu.txt`: đây là kiểu sự cố hay gặp nhất khi triển khai agent tới server trên cloud.

## Bước 2: Đọc hiện trạng manager (15 phút)

SSH vào VM Wazuh trên Oracle. Chạy cả khối, mọi output gom vào một file:
```bash
mkdir -p ~/edrlab-evidence && cd ~/edrlab-evidence
{
echo "== 1 version";    sudo /var/ossec/bin/wazuh-control info
echo "== 2 daemons";    sudo /var/ossec/bin/wazuh-control status
echo "== 3 services";   systemctl is-active wazuh-manager wazuh-indexer wazuh-dashboard filebeat
echo "== 4 agents";     sudo /var/ossec/bin/agent_control -l
echo "== 5 ports";      sudo ss -ltnp | grep -E ':(1514|1515|55000|443|9200)\b'
echo "== 6 firewall";   sudo iptables -S INPUT | head -30
echo "== 7 resources";  df -h /; free -m
echo "== 8 errors";     sudo grep -iE 'error|warn' /var/ossec/logs/ossec.log | tail -30
} 2>&1 | tee manager-baseline.txt
```
> **📌 LƯU** `manager-baseline.txt` vào `buoi-1\`.

| # | Kiểm tra gì | Vì sao quan trọng | Bình thường trông thế nào |
|---|---|---|---|
| 1 | Phiên bản manager | Agent không được mới hơn manager; nâng cấp phải theo đúng phiên bản | `WAZUH_VERSION="v4.x.y"` → ghi `<VER>` |
| 2 | Các tiến trình con | `analysisd` hỏng thì không có alert, `remoted` hỏng thì agent không gửi được gì | tất cả `is running` |
| 3 | Dịch vụ | Indexer chết thì dashboard trống, dù manager vẫn nhận log | 4 dòng `active` |
| 4 | Danh sách agent | Biết máy nào đang được giám sát, máy nào mất | agent 001, 002 `Active` |
| 5 | Cổng đang nghe | 1514 nhận sự kiện, 1515 đăng ký, 55000 API | đủ các cổng |
| 6 | Firewall trên VM | Image Oracle chặn mặc định; cổng nghe rồi vẫn có thể bị chặn | có rule ACCEPT cho 1514/1515 |
| 7 | Đĩa, RAM | Đĩa đầy thì indexer khoá ghi, alert dừng mà không báo lỗi rõ | còn > 20% đĩa |
| 8 | Lỗi gần đây | Dấu hiệu sự cố có sẵn trước khi bạn đụng vào | ít hoặc không có lỗi lặp lại |

Xem chi tiết một agent: `sudo /var/ossec/bin/agent_control -i 002` cho biết phiên bản agent, lần keepalive cuối, hệ điều hành.

## Bước 3: Kiểm tra agent trên hai endpoint (20 phút)

Đây là quy trình chẩn đoán đi **từ trong máy ra ngoài mạng**: agent có chạy không → cấu hình trỏ đúng chưa → mạng có thông không → server có nhận không. Mọi sự cố "máy không lên dashboard" đều dò theo thứ tự này.

**win-assets-01**, PowerShell (Admin):
```powershell
$A = 'C:\Program Files (x86)\ossec-agent'
& {
"== 1 service";    Get-Service WazuhSvc | Format-List Name, Status, StartType
"== 2 manager";    Select-String -Path "$A\ossec.conf" -Pattern '<address>'
"== 3 network";    Test-NetConnection 10.99.0.1 -Port 1514 | Format-List RemoteAddress, TcpTestSucceeded
                   Test-NetConnection 10.99.0.1 -Port 1515 | Format-List TcpTestSucceeded
"== 4 route";      tracert -d -h 6 10.99.0.1
"== 5 fw block";   $r = Get-NetFirewallRule -Direction Outbound -Action Block -Enabled True -ErrorAction SilentlyContinue; if ($r) { $r.DisplayName } else { "no local block" }
"== 6 registered"; (Get-Item "$A\client.keys").Length -gt 0
"== 7 agent log";  Get-Content "$A\ossec.log" -Tail 300 | Select-String 'ERROR|WARN|Connected to' | Select-Object -Last 10
"== 8 clock";      Get-Date -Format o; w32tm /query /status | Select-String 'Source|Last Successful'
} *>&1 | Out-File -Encoding utf8 C:\EDRLab\windows-connectivity.txt
Get-Content C:\EDRLab\windows-connectivity.txt
```

**Ubuntu**, terminal:
```bash
{
echo "== 1 service";    systemctl is-active wazuh-agent; systemctl is-enabled wazuh-agent
echo "== 2 manager";    sudo grep '<address>' /var/ossec/etc/ossec.conf
echo "== 3 network";    for p in 1514 1515; do timeout 3 bash -c "</dev/tcp/10.99.0.1/$p" && echo "$p open" || echo "$p CLOSED"; done
echo "== 4 route";      tracepath -n -m 6 10.99.0.1
echo "== 5 fw block";   sudo iptables -S OUTPUT | grep -E '151[45]' || echo "no local block"
echo "== 6 registered"; sudo test -s /var/ossec/etc/client.keys && echo yes || echo NO
echo "== 7 agent log";  sudo tail -300 /var/ossec/logs/ossec.log | grep -iE 'error|warn|connected to' | tail -10
echo "== 8 clock";      timedatectl | grep -E 'Local time|synchronized'
} 2>&1 | tee ~/ubuntu-connectivity.txt
```
> **📌 LƯU** `windows-connectivity.txt` và `ubuntu-connectivity.txt` vào `buoi-1\`.

| # | Kiểm tra | Nếu hỏng thì nghĩa là | Sửa |
|---|---|---|---|
| 1 | Service chạy, tự khởi động | Agent tắt; nếu bị tắt mà không ai làm thì có thể là tấn công (Buổi 7) | `Start-Service WazuhSvc` / `systemctl start wazuh-agent`, rồi đọc log |
| 2 | Địa chỉ manager trong `ossec.conf` | Agent gửi sai chỗ; hay gặp sau khi đổi IP server (như lúc bạn chuyển Wazuh lên Oracle) | sửa `<address>` thành 10.99.0.1, restart agent |
| 3 | TCP 1514/1515 tới manager | Mạng chặn ở đâu đó trên đường đi | dò theo bước 4 |
| 4 | Đường đi | Gói tin đi: endpoint → pfSense → tunnel WireGuard → Oracle. Toàn `*` là bình thường nếu pfSense không cho ICMP; khi đó lấy kết quả TCP ở mục 3 làm chuẩn | rule pfSense, handshake WireGuard, iptables trên `wg0` của VM Oracle |
| 5 | Rule chặn trên chính máy | Ai đó (hoặc mã độc) chặn agent bằng firewall máy | xoá rule, ghi lại ai tạo |
| 6 | Đã đăng ký (có `client.keys`) | Chưa có danh tính với manager. **Không mở file này**: nó chứa khoá bí mật của agent | đăng ký lại, cần TCP 1515 |
| 7 | Log agent | `Connected to the server` là tốt; `Unable to connect` hoặc `Invalid key` chỉ ra nguyên nhân | tra [TROUBLESHOOTING.md](../../support/TROUBLESHOOTING.md) |
| 8 | Giờ hệ thống | Lệch giờ thì alert hiện sai thời điểm, timeline điều tra sai | đồng bộ NTP |

Phía server xác nhận lại: `sudo /var/ossec/bin/agent_control -i 002` và `-i 001` phải là `Active`, keepalive trong vòng 1 phút.

Sửa được lỗi nào thì chạy lại khối lệnh, lưu đè file txt, và ghi một dòng vào `ghi-chu.txt`: vấn đề → nguyên nhân → cách sửa. Lỗi thật đã xử lý là phần đáng giá nhất của báo cáo.

**Đối chiếu bằng script (tuỳ chọn):** `automation/windows/Test-AgentConnectivity.ps1` và `automation/linux/check_agent_connectivity.sh` làm đúng các bước trên và in PASS/WARN/FAIL. Trong công việc thật, script như vậy dùng để kiểm tra hàng trăm máy sau một đợt triển khai. Phải hiểu được bước làm tay thì mới tin được script.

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
- [ ] Hai endpoint thông 1514/1515, agent Active; lỗi nào còn lại đã ghi rõ nguyên nhân
- [ ] 2 group đã gán agent; snapshot `S1-assessed`

## Kể khi phỏng vấn (30 giây)

"Trước khi triển khai EDR, tôi làm đánh giá hiện trạng như khi nhận hệ thống của khách hàng: phiên bản manager và agent, cổng, firewall trên server cloud, rồi dò kết nối của từng agent theo thứ tự service → cấu hình → mạng qua pfSense và tunnel WireGuard → server. Sau đó tôi đóng gói các bước đó thành script kiểm tra cho Windows và Linux để dùng khi triển khai hàng loạt. Đầu ra là báo cáo hiện trạng có kết luận Go/No-go và snapshot để rollback."

Gửi Claude sau buổi: chỉ cần nộp file, Claude tự đọc.
