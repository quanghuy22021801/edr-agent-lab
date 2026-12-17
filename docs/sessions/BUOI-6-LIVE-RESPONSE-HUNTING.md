# Buổi 6: Live response và hunting với Velociraptor

[← Lộ trình](README.md)

**Mục tiêu:** bổ sung phần EDR mà Wazuh thiếu: hỏi trạng thái endpoint ngay lúc này, thu gói bằng chứng từ xa, và săn một IOC trên toàn bộ máy cùng lúc. Dùng lại trạng thái bị xâm nhập của INC-01.
**Thời gian:** khoảng 3 tiếng. **Máy:** pfSense, WAZUH-SIEM (cài thêm Velociraptor server), WINDOWS-ENDPOINT và UBUNTU-ENDPOINT ở snapshot `S4-compromised`.
**Tạo trong buổi:** `hunting/README.md` (các truy vấn đã chạy, kết quả, so sánh với Wazuh), `hunting/HUNT-01-inc01-iocs.md`.

---

## Hiểu bản chất

| | Telemetry và alert (Wazuh) | Live response (Velociraptor) |
|---|---|---|
| Trả lời câu hỏi | Chuyện gì **đã** xảy ra, nếu đã được ghi và khớp rule | Máy **đang** có gì: tiến trình, kết nối, task, file, registry |
| Khi rule bỏ sót | Không thấy gì | Vẫn tìm được nếu biết hỏi gì |
| Phạm vi | Từng alert | Một câu hỏi gửi tới mọi máy (**hunt**) |

- **Thứ tự dễ mất của bằng chứng (order of volatility):** bộ nhớ → tiến trình và kết nối mạng → file tạm → ổ đĩa → log. Thu cái dễ mất trước.
- **Triage collection:** thay vì chép cả ổ đĩa, thu nhóm file có giá trị điều tra (event log, prefetch, registry hive, lịch sử trình duyệt, task). Velociraptor có sẵn bộ *KapeFiles.Targets* cho việc này.
- **EDR thương mại:** Defender có *Live Response* và *Collect investigation package*; CrowdStrike có *Real Time Response*. Velociraptor là công cụ mã nguồn mở mà nhiều đội IR dùng thật, truy vấn bằng VQL.

---

## Bước 1: Cài Velociraptor server trên WAZUH-SIEM (40 phút)

Chép binary Linux (đã tải ở Buổi 0) lên WAZUH-SIEM:
```bash
mkdir -p ~/velo && cd ~/velo
# nếu file tải về có đuôi .gz (bản musl): gunzip velociraptor-*.gz trước
chmod +x velociraptor-*-linux-amd64* && mv velociraptor-*-linux-amd64* velociraptor
./velociraptor config generate -i
```
Trả lời trình hướng dẫn:
- Kiểu triển khai: **Self Signed SSL**.
- Địa chỉ frontend: `<IP_MGR>`. Cổng frontend 8000, GUI 8889 (mặc định).
- Tạo user admin (ghi mật khẩu vào trình quản lý mật khẩu, **không** commit).
- File: `server.config.yaml`.

Mặc định server chỉ nghe trên `127.0.0.1`. Sửa `server.config.yaml`: `Frontend.bind_address` thành `0.0.0.0` (để client kết nối); `GUI.bind_address` thành `0.0.0.0` chỉ khi cần mở GUI từ máy thật, và khi đó **chỉ cho phép IP admin trên pfSense**.
```bash
./velociraptor debian server --config ./server.config.yaml
sudo dpkg -i velociraptor_server_*_amd64.deb
systemctl status velociraptor_server.service
```
Mở `https://<IP_MGR>:8889`, đăng nhập.

Trên pfSense, thêm rule: endpoint → `<IP_MGR>` TCP 8000; máy admin → `<IP_MGR>` TCP 8889. Chụp lại rule (cập nhật `deployment/NETWORK-REQUIREMENTS.md`).

**RAM:** Velociraptor server nhẹ, nhưng WAZUH-SIEM đang chạy indexer. Theo dõi `free -m`; nếu thiếu RAM, tạm dừng `wazuh-dashboard` trong buổi này.

## Bước 2: Cài client lên endpoint (20 phút)

1. GUI → **Server Artifacts** → chạy `Server.Utils.CreateMSI` → tải MSI ở tab *Uploaded Files* → cài trên WINDOWS-ENDPOINT (quyền admin). Client chạy thành service *Velociraptor*.
2. Tương tự với `Server.Utils.CreateLinuxPackages` → cài gói `.deb` trên UBUNTU-ENDPOINT.
3. Trên GUI, ô tìm client gõ `all`: phải thấy cả 2 máy online.

## Bước 3: Live response trên WINDOWS-ENDPOINT (45 phút)

Chọn client Windows → **Collected** → **New collection**. Tên artifact có thể khác chút theo phiên bản, tìm theo từ khoá trong ô tìm kiếm:

| Artifact | Câu hỏi trả lời | Đối chiếu INC-01 |
|---|---|---|
| `Windows.System.Pslist` | Tiến trình nào đang chạy, từ đường dẫn nào? | tiến trình từ `C:\Users\Public` |
| `Windows.Network.Netstat` | Kết nối nào đang mở? | phiên SSH sang Ubuntu |
| `Windows.Sys.StartupItems` hoặc tìm "Autoruns" | Có gì tự chạy khi khởi động? | `OneDriveUpdate` |
| `Windows.System.TaskScheduler` | Có task nào lạ? | `MicrosoftEdgeUpdateCheck` (chi tiết action mà Wazuh không cho thấy) |
| `Windows.Search.FileFinder` (glob `C:\Users\Public\**`, `C:\Windows\Temp\**`) | File lạ ở đâu, hash là gì? | script và file dump LSASS |
| `Windows.KapeFiles.Targets` (chọn bộ triage cơ bản) | Gói bằng chứng để phân tích sau | lưu ở `evidence/raw/` (không commit), ghi SHA-256 |

Với mỗi artifact: chụp kết quả, ghi **cái gì Velociraptor thấy mà Wazuh không có alert**. Đây là phần giá trị nhất của buổi.

## Bước 4: Hunt trên toàn bộ máy (40 phút)

**Hunt Manager** → **New Hunt** → chọn artifact → chạy trên mọi client:

1. Tìm file theo **tên và hash** của `invoice_update.ps1` (Windows.Search.FileFinder, có tính hash).
2. Tìm **tài khoản `svc_backup`** trên mọi máy (artifact liệt kê user cục bộ cho Windows và Linux; tìm theo từ khoá "Users").
3. Tìm **khoá SSH lạ** hoặc phiên đăng nhập gần đây trên Linux (tìm theo "SSH", "Login").

Ghi `hunting/HUNT-01-inc01-iocs.md`: giả thuyết, artifact dùng, số máy đã hỏi, số máy khớp, kết luận phạm vi. So với phần phạm vi ở Buổi 4: hunt có tìm thấy thêm gì không?

## Bước 5: Ghi kết quả (15 phút)

- Bổ sung phát hiện mới vào báo cáo INC-01 (mục 4, 6, 9).
- Endpoint trở về `S5-response-ready`.
- Gỡ client Velociraptor khỏi endpoint nếu thiếu RAM, hoặc giữ lại cho Buổi 7.
- Commit: `session 6: live response and fleet hunt with Velociraptor`.

---

## Kết quả phải có

- [ ] Velociraptor server chạy, 2 client online, rule pfSense cập nhật
- [ ] Kết quả 5–6 artifact live response, kèm bảng "Velociraptor thấy, Wazuh không thấy"
- [ ] Gói triage có SHA-256 trong `evidence/SHA256SUMS.txt` (file nằm ở `evidence/raw/`)
- [ ] `hunting/HUNT-01-inc01-iocs.md`

## Câu hỏi phỏng vấn

- **Live response khác gì đọc alert?** Alert chỉ có những gì đã khớp rule. Live response hỏi trực tiếp trạng thái hiện tại của máy, nên vẫn tìm được dấu vết khi rule bỏ sót.
- **Bạn có 500 máy và một hash độc, làm sao biết máy nào bị?** Chạy một hunt tìm file theo hash (và theo tên, đường dẫn, vì hash dễ đổi) trên mọi máy. Đồng thời tìm trong telemetry lịch sử, vì file có thể đã bị xoá.
- **Thu bằng chứng theo thứ tự nào?** Từ dễ mất nhất đến ít mất nhất: bộ nhớ, tiến trình và mạng, file tạm, ổ đĩa, log, bản sao lưu. Ghi hash của mọi thứ thu được để bảo đảm tính toàn vẹn.
