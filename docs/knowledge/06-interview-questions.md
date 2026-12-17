# 06. Câu hỏi phỏng vấn thường gặp

Tự trả lời thành tiếng trước khi đọc gợi ý. Mỗi câu nên kèm một ví dụ từ chính dự án này.

## Nền tảng kiểm thử

1. **Phân biệt retest và regression test.** Retest chạy lại đúng case đã fail sau khi sửa; regression chạy các case liên quan để chắc phần khác không hỏng. Ví dụ: sửa lỗi buffer thì retest OFF-05, regression OFF-01..04.
2. **Severity khác priority thế nào? Cho ví dụ severity thấp nhưng priority cao.** Lỗi chính tả trong hộp thoại gỡ cài đặt mà mọi khách hàng đều thấy, ngay trước ngày phát hành.
3. **Áp dụng phân tích giá trị biên cho tính năng nào trong dự án?** Giới hạn buffer offline: test N−1, N, N+1000.
4. **Viết test case cho chức năng cách ly máy.** Nêu: trước khi cách ly (export firewall), khi cách ly (chỉ còn đường tới server), agent vẫn báo cáo, gỡ cách ly khôi phục đúng trạng thái cũ, gọi hai lần liên tiếp, gỡ khi chưa cách ly.
5. **Khi nào dừng kiểm thử?** Khi đạt exit criteria đã thống nhất: P1 chạy 100 %, không còn lỗi Critical/High mở, hết thời gian thì báo cáo rủi ro.
6. **Developer nói "trên máy tôi chạy bình thường".** Cung cấp môi trường chính xác (snapshot, phiên bản, build), các bước tối thiểu, log và dump; đề nghị cùng tái hiện trên VM.
7. **Một bug report tốt gồm những gì?** Xem [bug-reports/TEMPLATE.md](../../bug-reports/TEMPLATE.md).

## Sản phẩm bảo mật endpoint

8. **Làm sao kiểm tra phát hiện mà không dùng mã độc thật?** File EICAR, Atomic Red Team, script mô phỏng hành vi, mẫu do đội phát triển cung cấp, tất cả trong VM cô lập.
9. **Admin cục bộ có thể tắt agent bằng những cách nào? Agent nên phản ứng ra sao?** Stop service, đổi kiểu khởi động, kill process, gỡ cài đặt, sửa config, chặn tường lửa, đổi tên binary. Agent nên chặn được, hoặc tối thiểu báo về server.
10. **Kiểm thử "agent gửi bù dữ liệu khi có mạng lại" như thế nào?** Đánh số sự kiện có mã chạy (run ID), cắt kết nối, tạo N sự kiện, nối lại, đếm số thứ tự trên server: đủ, không trùng, đúng timestamp. Thêm các case biên quanh kích thước buffer và trường hợp reboot khi đang offline.
11. **Agent làm máy chậm, bạn điều tra thế nào?** Đo baseline và có agent, Process Explorer xem luồng nào ăn CPU, WPR/WPA xem stack, Process Monitor xem file và registry bị truy cập nhiều, kiểm tra xung đột với antivirus khác.
12. **Agent có xung đột với Defender không? Kiểm tra thế nào?** Chạy cả hai, đo CPU của MsMpEng.exe và agent, kiểm tra log lỗi, thử exclusion, ghi khuyến nghị vào hướng dẫn sử dụng.
13. **Test upgrade cần kiểm tra những gì?** Giữ cấu hình và danh tính agent, không phải đăng ký lại, service chạy, binary đúng phiên bản, rollback khi lỗi giữa chừng.
14. **Gỡ cài đặt "sạch" nghĩa là gì?** Không còn service, driver, file, khóa registry, scheduled task, autorun; những gì được giữ lại phải có lý do và được ghi trong tài liệu.

## Windows / Linux

15. **Event ID 4625, 4688, 7045, 1102 là gì?** Xem note 02.
16. **Working Set khác Private Bytes thế nào?** Xem note 05.
17. **Vì sao `% Processor Time` của một tiến trình có thể vượt 100 %?** Vì tính theo một lõi; phải chia cho số lõi.
18. **Process Monitor và Process Explorer khác nhau thế nào?** Explorer: ảnh chụp trạng thái tiến trình (cây, luồng, handle, DLL). Monitor: ghi theo thời gian mọi thao tác file, registry, mạng, tiến trình.
19. **Lấy crash dump của một service thế nào?** ProcDump `-ma -e`, hoặc WER LocalDumps; trên Linux là `coredumpctl`.
20. **`apt remove` khác `apt purge`?** Remove giữ file cấu hình, purge xóa cả cấu hình.
21. **iptables DROP khác REJECT?** DROP lặng lẽ bỏ gói tin (client chờ timeout); REJECT trả lỗi ngay.

## Tự động hóa và công cụ

22. **Bạn tự động hóa phần nào, phần nào giữ thủ công? Vì sao?** Tự động phần lặp lại và đo đạc (hiệu năng, offline, thu thập chẩn đoán, kiểm tra test case, tạo báo cáo). Giữ thủ công phần cần quan sát và phán đoán (exploratory, giao diện, tự bảo vệ trên server).
23. **CI của dự án làm gì?** Chạy unit test, kiểm tra test case so với test plan, lint PowerShell và Bash, sinh bản xem trước báo cáo phát hành.
24. **Dùng snapshot VM thế nào cho đúng?** Mỗi case bắt đầu từ snapshot ghi trong precondition; không chụp snapshot khi đang đo hiệu năng; đặt tên có ngày và phiên bản.
25. **Vì sao một người theo SOC lại hợp với vị trí test EDR?** Hiểu dữ liệu agent sinh ra được dùng thế nào trong điều tra, biết kỹ thuật tấn công cần phát hiện, đọc được log Windows và Linux, nên test đúng cái người dùng cuối (analyst) cần.

## Triển khai và hỗ trợ

26. **Agent cài xong nhưng không hiện trên server. Bạn kiểm tra theo thứ tự nào?** Service chạy chưa → địa chỉ server trong config → DNS → cổng 1515 (đăng ký) và 1514 (dữ liệu) → log agent → đăng ký có bị từ chối (trùng tên) không. Xem [TROUBLESHOOTING.md](../../support/TROUBLESHOOTING.md).
27. **`Test-NetConnection` báo timeout và báo refused khác nhau thế nào?** Timeout: gói tin bị chặn hoặc đi lạc (firewall, route). Refused: tới được máy nhưng không có dịch vụ nghe cổng đó.
28. **30 máy cùng mất kết nối lúc 2 giờ sáng. Bạn nghĩ tới gì đầu tiên?** Nhiều máy cùng lúc thì nghi phía server, mạng hoặc một thay đổi có lịch (backup, cập nhật firewall), không phải từng máy. Kiểm tra server và lịch change trước.
29. **Vì sao agent không đi qua web proxy được?** Agent dùng TCP thô trên 1514/1515, không phải HTTP; cần đường firewall thẳng.
30. **Incident khác problem? Service request khác change?** Xem note 08.
31. **Cách xác định priority cho một ticket?** Impact × urgency; nêu ví dụ P1 (máy chủ mất bảo vệ) và P4 (một máy trạm hỏi cách xem phiên bản).
32. **Bạn triển khai agent cho 500 máy thế nào?** Kiểm tra mạng và cổng, pilot 2–5 máy theo từng loại, theo dõi 24 giờ, triển khai theo đợt bằng script hoặc GPO/công cụ phân phối, ghi nhật ký triển khai, có kế hoạch rollback, báo cáo máy chưa triển khai được.
33. **Phân quyền console EDR thế nào cho an toàn?** Tài khoản theo tên, không dùng chung; vai trò tối thiểu (xem, phản ứng, vận hành, quản trị); chỉ 2 người có quyền admin; rà soát định kỳ; mọi thay đổi qua ticket.
34. **EDR, XDR, SIEM, SOAR khác nhau thế nào?** Xem note 04 mục 7.
35. **Khách hàng phàn nàn máy chậm từ khi cài agent. Bạn xử lý ra sao?** Ghi nhận, đo CPU/RAM của agent và của antivirus khác, xem agent đang quét gì (Process Monitor), điều chỉnh phạm vi quét và exclusion, nếu cần thì thu trace gửi L3; báo lại kết quả bằng số liệu.
