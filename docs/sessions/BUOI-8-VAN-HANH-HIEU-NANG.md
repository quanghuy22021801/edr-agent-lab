# Buổi 8: Triển khai, vận hành, hỗ trợ và hiệu năng

[← Lộ trình](README.md)

**Mục tiêu:** làm phần việc hằng ngày của kỹ sư triển khai/vận hành EDR: cài im lặng theo đợt, nâng cấp giữ nguyên danh tính agent, gỡ sạch, theo dõi sức khoẻ agent, xử lý sự cố như ticket, và đo tác động hiệu năng.
**Thời gian:** 2 buổi tối, khoảng 5 tiếng. **Máy:** pfSense, WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT. Chụp **`S8-before-lifecycle`** trước khi bắt đầu.
**Case:** OPS-01 → 06, OPS-08, OPS-11 (hỗ trợ), INST-02, INST-05, INST-09 (vòng đời), PERF-02, PERF-03, PERF-06 (hiệu năng).
**File đã có:** `automation/windows/Deploy-Agent.ps1`, `Test-AgentConnectivity.ps1`, `Collect-AgentDiagnostics.ps1`, `Measure-AgentPerformance.ps1`; `automation/linux/*`; `automation/python/edrtest/perf_analysis.py`; `support/TROUBLESHOOTING.md`, `support/TICKET-WORKFLOW.md`.
**Tạo trong buổi:** `automation/linux/agent_health_report.sh` (báo cáo sức khoẻ agent hằng ngày qua Wazuh API).

---

## Hiểu bản chất

- **Triển khai theo đợt:** pilot vài máy, rồi 10%, rồi toàn bộ. Mỗi đợt có kiểm tra trước (cổng, dung lượng đĩa, hệ điều hành, phần mềm bảo mật khác) và kiểm tra sau (agent Active, đúng group, đúng phiên bản). Có điểm dừng nếu tỷ lệ lỗi vượt ngưỡng.
- **Danh tính agent:** nâng cấp không được làm agent đăng ký lại (mất lịch sử, sinh agent trùng). Kiểm tra agent ID trước và sau.
- **Sức khoẻ đội agent:** mỗi sáng trả lời được: bao nhiêu agent Active / Disconnected / Never connected, máy nào mất kết nối quá 24 giờ, phiên bản nào lệch chuẩn. Đây là báo cáo đầu tiên khách hàng MSSP hỏi.
- **Hỗ trợ L1/L2:** triệu chứng → thu thập (checker, log) → khoanh vùng (endpoint, mạng hay server) → nguyên nhân gốc → sửa → kiểm chứng → đóng ticket kèm timeline.
- **Hiệu năng và exclusion:** EDR tốn CPU khi có nhiều sự kiện. Hai phần mềm bảo mật quét lẫn nhau gây chậm hoặc treo, nên phải cấu hình loại trừ thư mục của nhau. Nhưng mỗi exclusion là một chỗ kẻ tấn công có thể giấu file, nên phải hẹp và có lý do.

---

## Phần A: Vòng đời cài đặt (90 phút)

1. **INST-09, gỡ sạch:** gỡ agent Windows, rồi kiểm tra còn sót service, thư mục, registry, khoá trong Autoruns. Ghi mọi thứ còn sót.
2. **INST-02, cài im lặng có tham số:**
   ```powershell
   msiexec /i wazuh-agent-<VER_OLD>-1.msi /q WAZUH_MANAGER="<IP_MGR>" WAZUH_AGENT_GROUP="workstations" WAZUH_AGENT_NAME="WINDOWS-ENDPOINT" /l*v C:\EDRLab\INST-02-install.log
   NET START WazuhSvc
   ```
   Hoặc dùng `Deploy-Agent.ps1` (có kiểm tra trước và sau). Ghi agent ID mới.
3. **INST-05, nâng cấp N-1 → N:** cài bản `<VER>` im lặng đè lên. Kiểm tra: cùng agent ID, không có agent trùng tên trên manager, `ossec.conf` giữ nguyên (so hash trước và sau), group giữ nguyên.
4. **Linux:** `sudo WAZUH_MANAGER=<IP_MGR> WAZUH_AGENT_GROUP=servers apt-get install ./wazuh-agent_<VER>-1_amd64.deb`, kiểm tra tương tự.
5. **OPS-08, triển khai thử theo đợt có kịch bản:** chạy `Deploy-Agent.ps1` như một đợt pilot (lab có 1 máy Windows; nếu bật thêm Windows Server 2016 thì là 2 máy). Ghi log tập trung: máy, kiểm tra trước, kết quả, kiểm tra sau.

## Phần B: Sức khoẻ agent (30 phút)

`agent_health_report.sh` (tạo trong buổi) gọi Wazuh API, xuất bảng Markdown: agent, IP, hệ điều hành, phiên bản, group, trạng thái, lần keepalive cuối, cảnh báo (mất kết nối > 1 giờ, lệch phiên bản). Chạy trước và sau phần C để thấy agent chuyển trạng thái. Lưu kết quả vào `evidence/OPS/`.

## Phần C: Gây lỗi và xử lý như ticket (120 phút)

Mỗi lỗi là **một GitHub Issue** dùng label `area: ops`. Viết như người dùng báo ("máy tôi không thấy trên dashboard"), rồi xử lý theo [TICKET-WORKFLOW.md](../../support/TICKET-WORKFLOW.md):

| Case | Gây lỗi | Đầu mối chẩn đoán |
|---|---|---|
| OPS-01 | Rule pfSense hoặc firewall chặn TCP 1514 | Checker: `TCP 1514 reachable` FAIL |
| OPS-02 | Sai địa chỉ manager trong `ossec.conf` | Checker: `Manager address`; `ossec.log` báo không kết nối được |
| OPS-03 | Dùng tên miền cho manager, rồi làm hỏng DNS | Checker: `DNS resolution` FAIL |
| OPS-04 | Lệch giờ endpoint 2 tiếng | Checker: `Clock offset`; alert hiện sai giờ trên dashboard |
| OPS-05 | Đăng ký agent mới trùng tên agent cũ | Manager từ chối đăng ký; `ossec.log` báo trùng tên |
| OPS-06 | Làm hỏng XML trong `ossec.conf` | Service không chạy; `ossec.log` báo lỗi cú pháp |
| OPS-11 | Chặn 1514 trên Ubuntu (`ufw`) | `check_agent_connectivity.sh` |

Mỗi ticket đóng phải có:
- triệu chứng
- bằng chứng (output checker, dòng log)
- nguyên nhân gốc
- cách sửa
- kiểm chứng (chạy lại checker, 0 FAIL)
- thời gian xử lý

Gặp tình huống chưa có trong `TROUBLESHOOTING.md` thì bổ sung vào đó.

## Phần D: Hiệu năng (60 phút)

1. **PERF-02, lúc rảnh (Windows):** `Measure-AgentPerformance.ps1` đo CPU và RAM của tiến trình agent trong 10 phút, máy không làm gì.
2. **PERF-03, lúc có tải:** đo trong lúc sinh nhiều sự kiện (ví dụ tạo và xoá hàng nghìn file trong thư mục có FIM realtime, chạy nhiều tiến trình). Ghi số sự kiện mỗi giây.
3. **PERF-06 (Linux):** `measure_agent_performance.sh`, rảnh và có tải.
4. Phân tích: `python -m edrtest.perf_analysis <file csv>` → trung bình, p95, max. So sánh rảnh và có tải. Ghi một nhận xét: tải đến từ đâu (FIM realtime, Sysmon, đọc event log) và cách giảm.

Commit: `session 8: deployment lifecycle, fleet health, support tickets, performance`. Quay về `S5-response-ready`.

---

## Kết quả phải có

- [ ] Vòng đời: log cài im lặng, agent ID trước và sau nâng cấp, danh sách còn sót khi gỡ
- [ ] Báo cáo sức khoẻ agent trước và sau
- [ ] 7 ticket đóng có nguyên nhân gốc và thời gian xử lý
- [ ] Số liệu CPU/RAM rảnh và có tải (Windows, Linux) cho bảng README
- [ ] Các case OPS, INST, PERF cập nhật

## Câu hỏi phỏng vấn

- **Khách báo "200 máy không lên dashboard sau khi triển khai", bạn làm gì?** Hỏi phạm vi (một subnet hay rải rác, cùng thời điểm hay không). Lấy 1–2 máy chạy checker. Lỗi giống nhau ở cùng subnet thì nghi firewall hoặc định tuyến (TCP 1514/1515). Rải rác thì nghi DNS, giờ hệ thống, hoặc đăng ký trùng tên. Song song kiểm tra phía server: manager có nghe cổng không, có quá tải không. Sửa trên một máy, kiểm chứng, rồi áp cho cả nhóm.
- **Nâng cấp agent cho 1000 máy thế nào cho an toàn?** Thử trên lab, rồi pilot 1–2% gồm đủ loại máy, theo dõi 24–48 giờ (Active, CPU, lỗi), rồi triển khai theo đợt có điểm dừng. Kiểm tra agent ID không đổi, có kế hoạch rollback.
- **Ứng dụng của khách chạy chậm từ khi cài EDR?** Đo trước và sau (CPU, I/O, thời gian thao tác), xác định nguồn tải (quét file, giám sát thư mục hay log). Đề xuất exclusion hẹp nhất có thể, có phê duyệt và có ghi lý do, rồi đo lại.
