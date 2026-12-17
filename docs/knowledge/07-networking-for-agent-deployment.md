# 07. Mạng cho người triển khai và hỗ trợ agent

Phần lớn ticket "agent không kết nối" là lỗi mạng. Nắm chắc phần này là giải quyết được đa số sự cố.

## 1. Mô hình client-server của agent

- **Agent (client)** chủ động mở kết nối **ra** server. Server không kết nối ngược vào máy trạm. Vì vậy chỉ cần mở chiều **outbound** từ máy trạm tới server, không cần mở inbound trên máy trạm.
- **Enrollment** (đăng ký lần đầu, TCP 1515): agent gửi tên và nhận khóa. **Kết nối dữ liệu** (TCP 1514): gửi sự kiện, nhận lệnh. Hai cổng có hai mục đích khác nhau, nên triệu chứng cũng khác: không đăng ký được hay đăng ký được nhưng không gửi dữ liệu.
- **Heartbeat / keepalive:** agent gửi tín hiệu định kỳ. Server không nhận được trong một khoảng thời gian thì đánh dấu Disconnected.

## 2. IP, subnet, gateway, NAT

| Khái niệm | Cần biết |
|---|---|
| IP và subnet mask (CIDR) | `10.10.20.0/24` = 256 địa chỉ, dùng được 10.10.20.1–254 |
| Gateway | Máy ở subnet khác server phải đi qua gateway; sai gateway là không tới được server |
| Private IP | 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 |
| NAT | Nhiều máy ra ngoài bằng một IP. Server thấy mọi agent cùng một IP nguồn, nên tên agent phải là duy nhất |

Lệnh: `ipconfig /all`, `route print`, `ip a`, `ip r`.

## 3. Port, TCP và UDP

- **TCP:** có bắt tay 3 bước (SYN, SYN-ACK, ACK), tin cậy. Agent dùng TCP.
- **UDP:** không bắt tay, dùng cho DNS và NTP.
- Kiểm tra cổng: `Test-NetConnection <ip> -Port 1514` (Windows), `nc -zv <ip> 1514` hoặc `bash -c '</dev/tcp/<ip>/1514'` (Linux).
- Kết quả và ý nghĩa: **mở** thì mọi thứ thông; **bị từ chối (refused)** thì tới được máy nhưng không có dịch vụ nghe cổng đó (server chưa chạy); **timeout** thì gói tin bị chặn hoặc đi lạc (firewall DROP, sai route).
- Xem server có đang nghe không: `ss -ltnp | grep 151` trên manager.

## 4. DNS

- Phân giải tên sang IP. Bản ghi **A** (IPv4), **AAAA** (IPv6), **CNAME** (bí danh), **PTR** (IP sang tên).
- Kiểm tra: `Resolve-DnsName edr.lab.local`, `nslookup`, `dig +short`.
- Cache: `ipconfig /flushdns` khi vừa đổi bản ghi mà máy vẫn trỏ IP cũ.
- File `hosts` (`C:\Windows\System32\drivers\etc\hosts`, `/etc/hosts`) ghi đè DNS. Hãy kiểm tra file này khi máy trỏ sai mà DNS đúng.

## 5. Firewall

| Loại | Ở đâu | Ví dụ |
|---|---|---|
| Host firewall | Trên máy | Windows Defender Firewall, iptables/nftables |
| Network firewall | Giữa các mạng | pfSense, FortiGate, Palo Alto |
| Stateful | Nhớ kết nối đã mở, cho gói trả về tự động | Hầu hết firewall hiện nay |

Một yêu cầu mở cổng chuẩn gồm: **nguồn, đích, cổng/giao thức, hành động, lý do, thời hạn**. Xem mẫu trong [NETWORK-REQUIREMENTS.md](../../deployment/NETWORK-REQUIREMENTS.md).

## 6. Proxy

- **Forward proxy (web proxy):** máy trạm ra Internet qua proxy, chủ yếu cho HTTP/HTTPS.
- Agent dùng TCP thô trên 1514/1515, không phải HTTP, nên **không đi qua web proxy được**. Cần đường đi thẳng qua firewall hoặc một bộ chuyển tiếp TCP.
- Biến môi trường `HTTP_PROXY`/`HTTPS_PROXY` và cấu hình proxy của Windows (`netsh winhttp show proxy`) chỉ ảnh hưởng tới phần tải bộ cài qua HTTPS.

## 7. TLS và chứng chỉ (mức cần biết)

- Mã hóa đường truyền, xác thực server bằng chứng chỉ.
- Lỗi hay gặp: chứng chỉ hết hạn, tên trên chứng chỉ không khớp tên đang truy cập, máy không tin CA đã ký, **đồng hồ máy sai** (chứng chỉ bị coi là chưa có hiệu lực hoặc đã hết hạn).

## 8. Thời gian (NTP)

Lệch giờ làm sự kiện bị xếp sai thứ tự, cảnh báo tương quan sai, có thể làm hỏng TLS. Windows: `w32tm /query /status`, `w32tm /resync`. Linux: `timedatectl`, `chronyc tracking`.

## 9. Quy trình chẩn đoán từ dưới lên

1. Máy có IP, gateway đúng không? (`ipconfig`)
2. Phân giải được tên server không? (DNS)
3. Ping được server không? (có thể bị chặn ICMP, nên không kết luận chỉ từ ping)
4. Cổng 1514/1515 mở không? (`Test-NetConnection`)
5. Server có đang nghe không? (`ss -ltnp` trên server)
6. Agent log nói gì?

Luôn đi theo thứ tự này. Đừng sửa cấu hình agent trước khi chắc chắn mạng thông.
