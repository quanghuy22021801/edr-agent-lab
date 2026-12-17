# 03. Linux cho người kiểm thử agent endpoint

## 1. systemd và journald

| Lệnh | Dùng để |
|---|---|
| `systemctl status wazuh-agent` | Trạng thái, PID, log gần nhất |
| `systemctl show wazuh-agent -p Restart -p NRestarts` | Chính sách tự khởi động lại và số lần đã restart (SP-11) |
| `systemctl cat wazuh-agent` | Xem file unit |
| `journalctl -u wazuh-agent --since "-2h"` | Log của service |
| `systemd-analyze`, `systemd-analyze blame`, `systemd-analyze critical-chain` | Thời gian khởi động và service nào làm chậm (PERF-07) |
| `coredumpctl list`, `coredumpctl info <pid>` | Crash dump |

`Restart=always` hoặc `on-failure` trong unit quyết định service có tự sống lại khi bị `kill -9` không.

## 2. /proc: nguồn số liệu của mọi công cụ đo

| File | Thông tin |
|---|---|
| `/proc/<pid>/stat` | Trường 14–15: utime, stime (đơn vị tick, chia cho `getconf CLK_TCK`) |
| `/proc/<pid>/status` | VmRSS (RAM thực dùng), Threads |
| `/proc/<pid>/smaps_rollup` | Private_Clean + Private_Dirty = bộ nhớ riêng (chính xác hơn RSS khi có thư viện dùng chung) |
| `/proc/<pid>/io` | read_bytes, write_bytes thực ghi xuống đĩa (cần root) |
| `/proc/<pid>/fd/` | File descriptor đang mở; số lượng tăng dần theo thời gian là dấu hiệu rò rỉ |
| `/proc/stat` | CPU toàn máy |

[measure_agent_performance.sh](../../automation/linux/measure_agent_performance.sh) đọc thẳng các file này.

## 3. Quyền file

- `rwx` cho owner, group, others; dạng số: `640` = owner đọc/ghi, group đọc, others không.
- Cấu hình agent: `/var/ossec/etc`, owner `root`, group `wazuh`. `client.keys` không được để others đọc (SP-08).
- `ls -l`, `stat`, `chmod`, `chown`, `namei -l <path>` (xem quyền dọc cả đường dẫn).

## 4. auditd

- `auditctl -w /etc/passwd -p wa -k identity`: theo dõi ghi và đổi thuộc tính.
- `auditctl -a always,exit -F arch=b64 -S execve -k exec`: ghi mọi lần chạy lệnh.
- `ausearch -k exec -ts recent`, `aureport -x --summary`.
- Rule ghi vào `/etc/audit/rules.d/*.rules` để giữ qua reboot.

## 5. Gói phần mềm

| | Debian/Ubuntu | RHEL/Rocky |
|---|---|---|
| Cài file gói | `dpkg -i x.deb` / `apt install ./x.deb` | `rpm -ivh x.rpm` / `dnf install ./x.rpm` |
| Nâng cấp | `apt install ./new.deb` | `rpm -Uvh` / `dnf upgrade` |
| Gỡ | `apt remove` (giữ config) / `apt purge` (xóa cả config) | `dnf remove` |
| Xem file của gói | `dpkg -L wazuh-agent` | `rpm -ql wazuh-agent` |
| Script cài đặt | `/var/lib/dpkg/info/wazuh-agent.*inst` | `rpm -q --scripts wazuh-agent` |

Phân biệt **remove** và **purge** là điểm hay bị hỏi (INST-11).

## 6. Tường lửa

- iptables: `iptables -I OUTPUT -p tcp -d 10.10.10.10 --dport 1514 -j DROP`, xóa bằng `-D` với đúng tham số đó.
- nftables: `nft list ruleset`.
- **DROP** làm gói tin biến mất (giống mạng chết, client phải chờ timeout). **REJECT** trả lỗi ngay. Test offline nên dùng DROP cho giống thực tế.

## 7. Tín hiệu

`SIGTERM` (15) yêu cầu dừng, tiến trình có thể dọn dẹp; `SIGKILL` (9) giết ngay, không chặn được; `SIGHUP` thường dùng để nạp lại cấu hình. Agent tốt phải xử lý SIGTERM gọn gàng, không mất dữ liệu đang ghi.

## 8. Đo hiệu năng

`top -p <pid>`, `pidstat -u -r -d -p <pid> 5`, `iostat -x 5`, `perf stat -p <pid> -- sleep 60`, `perf top -p <pid>`, `perf record -g -p <pid> -- sleep 30` rồi `perf report`. Chi tiết ở note 05.
