# Buổi 9: Báo cáo, demo và đóng gói để nộp hồ sơ

[← Lộ trình](README.md)

**Mục tiêu:** biến kết quả thật thành thứ nhà tuyển dụng đọc trong 30 giây: README có số liệu và demo, báo cáo sự cố hoàn chỉnh, phân tích khoảng trống của Wazuh so với EDR thương mại, và CV cập nhật.
**Thời gian:** khoảng 4 tiếng. **Máy:** tất cả máy cần cho demo.
**Case:** OPS-12 (sự cố P1 nhiều máy), báo cáo phát hành.
**Tạo trong buổi:** `docs/EDR-GAP-ANALYSIS.md`, `reports/release-<VER>.md`, `docs/img/demo.gif`.

---

## Hiểu bản chất

Khách hàng và quản lý không đọc log. Họ cần biết: **đã bảo vệ được gì, chưa được gì, rủi ro còn lại là gì, nên làm gì tiếp.** Viết báo cáo rõ ràng cho người không chuyên là kỹ năng được hỏi trong mọi JD (giao tiếp, báo cáo).

---

## Bước 1: OPS-12, sự cố P1 nhiều máy (30 phút)

Dừng `wazuh-manager` khoảng 5 phút. Mở ticket P1 "tất cả agent mất kết nối". Chẩn đoán: mọi agent cùng lúc → nghi phía server. Khôi phục, kiểm tra agent về Active và sự kiện trong lúc mất kết nối được gửi bù. Đóng ticket có timeline và thông báo mẫu gửi khách hàng (mở đầu, trong lúc xử lý, khi xong).

## Bước 2: Hoàn thiện báo cáo INC-01 (30 phút)

Đọc lại toàn bộ `incidents/INC-01/README.md`. Executive summary phải đọc được bởi người không chuyên. Mỗi kết luận có link đến bằng chứng.

## Bước 3: Phân tích khoảng trống Wazuh và EDR thương mại (45 phút)

`docs/EDR-GAP-ANALYSIS.md`, mỗi dòng dựa trên **kết quả đo được** trong lab:

| Năng lực | EDR thương mại | Wazuh trong lab (bằng chứng) | Biện pháp bù đã làm |
|---|---|---|---|
| Telemetry | | Buổi 2 | Sysmon, 4104, auditd |
| Phát hiện | | Buổi 3: x/y kỹ thuật, độ trễ | Rule tuỳ chỉnh |
| Phản ứng | | Buổi 5 | `edr-response.ps1` |
| Live response, hunting | | Buổi 6 | Velociraptor |
| Tự bảo vệ | | Buổi 7: số cách tắt được, có bị phát hiện không | Rule tamper |
| Mất kết nối | | Buổi 7: số sự kiện mất | |
| Vận hành | | Buổi 8 | Script sức khoẻ agent |

Kết thúc bằng 3 khuyến nghị nếu một doanh nghiệp định dùng Wazuh làm EDR.

## Bước 4: Báo cáo kiểm thử (20 phút)

```bash
cd automation/python
python -m edrtest.report ../../test-cases --release "<VER>" --out ../../reports/release-<VER>.md
```
Viết tay các mục: tóm tắt, số liệu hiệu năng, bug còn mở (link GitHub Issues), khuyến nghị.

## Bước 5: Demo (45 phút)

- **GIF 15–20 giây** (ScreenToGif), lưu `docs/img/demo.gif`, chia đôi màn hình: Windows chạy bước Run key hoặc LSASS → alert hiện trên dashboard → `edr-respond.sh ... isolate` → ping thất bại → unisolate → ping thành công.
- **Video 60–90 giây** (OBS) có thuyết minh ngắn, đăng YouTube ở chế độ *Unlisted*.

## Bước 6: Cập nhật README và dọn dẹp (45 phút)

1. Bảng **Results:** thay mọi `_pending_` bằng số thật. Chưa làm thì ghi "not executed", không bịa.
2. Thêm GIF ngay dưới tiêu đề, link video, link báo cáo INC-01.
3. Cột **Status** trong Roadmap: cập nhật theo thực tế.
4. Dòng `> **Status:**` ở đầu README: đổi thành tóm tắt kết quả, ví dụ "45 core cases executed: x Pass, y Fail (z bugs filed)".
5. `docs/JD-COVERAGE.md`: điền cột Evidence.
6. **Dọn dẹp:**
   - gỡ exclusion Defender: `Remove-MpPreference -ExclusionPath C:\AtomicRedTeam`
   - kiểm tra không còn mật khẩu, token hay khoá trong repo: `git grep -n -i -E "password|passwd|token|secret|api_pass"`
   - cập nhật `evidence/SHA256SUMS.txt`
   - CI xanh
7. Tag phiên bản: `git tag v1.0 && git push --tags`.

## Bước 7: CV và nộp hồ sơ (30 phút)

Ba dòng CV, mỗi dòng có số thật, ví dụ khung:
- *Built an EDR operations lab on Wazuh: x custom ATT&CK detections validated with Atomic Red Team, median detection latency y s, z false positives after tuning.*
- *Investigated and contained a simulated workstation intrusion (credential dumping, lateral SSH) end to end; time to contain t min; host isolation and response actions via API with audit trail.*
- *Assessed agent resilience: n tamper techniques tested, m gaps filed with compensating detections; resolved 7 deployment/support incidents with root cause.*

Câu chuyện phỏng vấn chính là INC-01 theo STAR: tình huống, nhiệm vụ, hành động, kết quả có số.

---

## Kết quả phải có

- [ ] README có GIF, link video, bảng số thật
- [ ] INC-01, gap analysis, báo cáo phát hành hoàn chỉnh
- [ ] Không còn bí mật trong repo, CI xanh, tag `v1.0`
- [ ] CV cập nhật, bắt đầu nộp

## Câu hỏi phỏng vấn

- **Kể một sự cố bạn đã xử lý.** Dùng INC-01: alert đầu tiên, cách xác nhận là thật, cây tiến trình, phạm vi, thứ tự ngăn chặn, thời gian ngăn chặn, bài học (một khoảng trống phát hiện và rule đã thêm).
- **Wazuh có thay được EDR thương mại không?** Trả lời bằng bảng gap analysis: làm được gì (có số đo), thiếu gì (tự bảo vệ, chặn realtime, lưu telemetry để săn), cần bổ sung gì.
