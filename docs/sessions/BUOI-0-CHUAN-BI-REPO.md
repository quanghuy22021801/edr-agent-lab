# Buổi 0: Chuẩn bị repo, CI và công cụ

[← Lộ trình](README.md)

**Mục tiêu:** repo public có CI xanh và trình bày gọn; máy thật có đủ công cụ; lab cũ có snapshot để quay về.
**Thời gian:** khoảng 45 phút. **Máy:** máy thật; cuối buổi mở VMware.
**Bằng chứng:** không cần file riêng. Badge CI xanh trên README là bằng chứng.

---

## Hiểu bản chất

Kỹ sư triển khai không đụng vào hệ thống khi chưa có **điểm quay lại** (snapshot, backup cấu hình) và **nơi ghi lại thay đổi** (git, ticket). Trong dự án này, mỗi buổi là một commit, còn CI tự kiểm tra script và test case mỗi lần push.

---

## Bước 1: Hoàn thiện repo trên GitHub (10 phút)

Repo `quanghuy22021801/edr-agent-lab` đã có code (commit đầu tiên).

1. Tab **Actions**: workflow **CI** phải xanh cả 3 job (Python, Bash lint, PowerShell lint). Nếu đỏ, chụp đoạn lỗi gửi Claude.
2. **Settings → General**: repo phải là **Public**. Ở mục *Features*, bật **Issues**.
3. Trang chính repo, bấm bánh răng cạnh **About**:
   - Description: `EDR operations lab: deploy, detect, investigate and respond on Windows and Linux endpoints`
   - Topics: `edr`, `wazuh`, `sysmon`, `detection-engineering`, `incident-response`, `blue-team`, `soc`, `mitre-attack`
4. **Issues → Labels**: tạo `area: detection`, `area: response`, `area: agent`, `area: ops`. Label `bug` có sẵn.
5. Trang cá nhân GitHub → **Customize your pins**: chọn `edr-agent-lab`, `soc-home-lab`, `ai-soc-automation`.

## Bước 2: Tạo thư mục nộp bài (2 phút)

Bạn **không cần dùng git**. Mỗi buổi bạn chỉ lưu kết quả vào thư mục nộp bài trên máy thật, Claude rà lại, viết báo cáo và đưa lên GitHub.

```powershell
mkdir C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-1, C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-2, C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\buoi-3
```
Trong runbook, chỗ nào có **📌 LƯU** là chỗ phải lưu một file vào thư mục này, đúng tên ghi ở đó. Máy ảo nào không ghi thẳng ra máy thật được thì chép file ra qua VMware shared folder, kéo thả, hoặc `scp`.

## Bước 3: Tải công cụ (20 phút, tải song song vào `D:\edr-tools\`)

| Công cụ | Link tải trực tiếp | Buổi |
|---|---|---|
| Sysmon | https://download.sysinternals.com/files/Sysmon.zip | 2 |
| Sysinternals Suite | https://download.sysinternals.com/files/SysinternalsSuite.zip | 2–8 |
| Cấu hình sysmon-modular | https://github.com/olafhartong/sysmon-modular/releases/latest/download/sysmonconfig.xml | 2 |
| Invoke-AtomicRedTeam | https://github.com/redcanaryco/invoke-atomicredteam/archive/refs/heads/master.zip | 3–4 |
| Atomics | https://github.com/redcanaryco/atomic-red-team/archive/refs/heads/master.zip | 3–4 |
| Velociraptor | https://github.com/Velocidex/velociraptor/releases/latest: tải `...-linux-amd64` (cho Oracle) và `...-windows-amd64.exe` | 6 |
| Wazuh agent | `https://packages.wazuh.com/4.x/windows/wazuh-agent-<VER>-1.msi`, `https://packages.wazuh.com/4.x/apt/pool/main/w/wazuh-agent/wazuh-agent_<VER>-1_amd64.deb` (bản `<VER>` và bản thấp hơn một bậc) | 8 |
| ScreenToGif | https://www.screentogif.com/ | 9 |

**Vì sao dùng sysmon-modular:** cấu hình Sysmon quyết định agent nhìn thấy gì. Bản này mặc định có ghi việc truy cập LSASS (Event ID 10), cần cho Buổi 3–4; một số cấu hình phổ biến khác lọc bỏ loại này.

## Bước 4: Snapshot lab cũ (10 phút)

- VMware: chụp snapshot **`baseline-soc`** cho WINDOWS-ENDPOINT và UBUNTU-ENDPOINT.
- Oracle Cloud: **Compute → Boot volumes → Create manual backup** cho VM Wazuh, đặt tên `baseline-soc`. Đây là "snapshot" của manager.

---

## Xong khi

- [ ] CI xanh, repo Public, có About và topics, đã pin
- [ ] Có thư mục `C:\Users\ASUS\Downloads\edr-agent-lab\nop-bai\`
- [ ] Công cụ nằm trong `D:\edr-tools\`
- [ ] Snapshot `baseline-soc` trên 3 VM

## Câu hỏi phỏng vấn

- **Trước khi đổi cấu hình hệ thống của khách hàng, bạn chuẩn bị gì?** Ghi hiện trạng, có backup hoặc snapshot, có kế hoạch rollback, có phê duyệt thay đổi, và thử trên nhóm nhỏ trước.
- **Vì sao quản lý rule và cấu hình bằng git?** Biết ai sửa gì và khi nào, review được trước khi áp dụng, quay lại được bản cũ, và CI kiểm tra tự động.
