# 08. ITSM và kỹ năng hỗ trợ

Vị trí triển khai và hỗ trợ sản phẩm bảo mật được đánh giá ở hai thứ: **xử lý đúng** và **giao tiếp rõ**. Phần này là khung ITIL tối thiểu cần nắm.

## 1. Bốn loại yêu cầu (ITIL)

| Loại | Định nghĩa | Mục tiêu |
|---|---|---|
| **Incident** | Dịch vụ đang hoạt động bị gián đoạn hoặc suy giảm | Khôi phục nhanh nhất, kể cả bằng cách tạm thời |
| **Service request** | Yêu cầu chuẩn, đã được phê duyệt sẵn (cấp tài khoản, mở cổng theo mẫu) | Thực hiện đúng quy trình, đúng hạn |
| **Problem** | Nguyên nhân gốc của một hay nhiều incident | Tìm và loại bỏ nguyên nhân để không tái diễn |
| **Change** | Thay đổi có kế hoạch, có rủi ro (nâng cấp agent, đổi firewall) | Kiểm soát rủi ro: phê duyệt, kế hoạch rollback, khung giờ |

Câu hỏi phỏng vấn kinh điển: *"Incident khác problem thế nào?"* Incident là "agent của 30 máy mất kết nối, khôi phục ngay"; problem là "vì sao đêm nào cũng mất kết nối".

## 2. Ưu tiên và SLA

- **Priority = Impact × Urgency.** Impact là phạm vi ảnh hưởng (bao nhiêu máy, máy chủ hay máy trạm, có mất bảo vệ không). Urgency là mức độ gấp.
- **SLA** có hai mốc: **thời gian phản hồi đầu tiên** và **thời gian khôi phục/giải quyết**.
- Đồng hồ SLA có thể tạm dừng khi ticket ở trạng thái "chờ khách hàng".

Bảng mẫu: [TICKET-WORKFLOW.md](../../support/TICKET-WORKFLOW.md).

## 3. Phân tầng hỗ trợ và chuyển cấp

- **L1:** tiếp nhận, phân loại, xử lý theo tài liệu (playbook, known errors).
- **L2:** chẩn đoán sâu, cấu hình phức tạp, sự cố chưa có trong tài liệu.
- **L3:** đội phát triển hoặc nhà cung cấp, sửa lỗi sản phẩm.
- **Chuyển cấp đúng lúc** là kỹ năng, không phải thất bại. Hồ sơ chuyển cấp phải đủ: triệu chứng, phạm vi, đã thử gì, log, kết quả checker. Người nhận không phải hỏi lại.

## 4. Cách làm một ticket tốt

1. **Xác nhận** đã nhận, trong hạn phản hồi.
2. **Thu thập** thông tin: máy nào, từ khi nào, gần đây thay đổi gì, kết quả checker.
3. **Khoanh vùng:** một máy hay nhiều máy? Nhiều máy cùng lúc thường là lỗi phía server hoặc mạng.
4. **Xử lý** theo playbook, ghi từng bước kèm thời gian.
5. **Xác nhận** với người yêu cầu rằng đã ổn.
6. **Đóng ticket** kèm nguyên nhân gốc. Nếu là lỗi mới thì viết bài **knowledge base** để lần sau L1 tự xử lý.

## 5. Giao tiếp

- Viết cho người không chuyên: nói **ảnh hưởng** và **việc họ cần làm**, tránh thuật ngữ thừa.
- Luôn hẹn **mốc cập nhật tiếp theo**, kể cả khi chưa có kết quả.
- Một câu hỏi mỗi lần, kèm hướng dẫn cụ thể cách lấy thông tin (lệnh nào, chụp màn hình gì).
- Không đổ lỗi; ghi sự kiện, không ghi cảm xúc.
- Mẫu tin nhắn có trong [TICKET-WORKFLOW.md](../../support/TICKET-WORKFLOW.md).

## 6. Công cụ

- **Jira Service Management** (gói Free cho tối đa 3 agent hỗ trợ): queue, SLA, portal cho khách hàng. Đủ để thực hành trong lab.
- Thường gặp ở doanh nghiệp: ServiceNow, Jira Service Management, ManageEngine ServiceDesk Plus, GLPI (mã nguồn mở). Khái niệm giống nhau, giao diện khác nhau.

## 7. Thay đổi (change) khi triển khai agent

Mỗi đợt triển khai hay nâng cấp là một change: phạm vi, lịch, người phê duyệt, cách kiểm tra sau triển khai, **kế hoạch rollback**, thông báo cho người dùng. Xem [DEPLOYMENT-GUIDE.md](../../deployment/DEPLOYMENT-GUIDE.md) mục 0 và 6.
